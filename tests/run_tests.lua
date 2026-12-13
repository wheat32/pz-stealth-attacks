-- Run from the repository root:  lua5.1 tests/run_tests.lua

package.path = "tests/?.lua;" .. package.path
local Mock = require "mock_game"
local say = print -- the mock replaces print to capture the mod's log lines

local tests, failures = {}, 0
local function test(name, fn) tests[#tests + 1] = { name = name, fn = fn } end

local function eq(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function near(actual, expected, tolerance, label)
    if math.abs(actual - expected) > tolerance then
        error(string.format("%s: expected %.9g +/- %.3g, got %.9g", label or "value", expected, tolerance, actual), 2)
    end
end

-- Loads the whole mod the way the game does: modules, then the wiring file.
local function loadMod(settings)
    Mock.install()
    for k, v in pairs(settings or {}) do SandboxVars.ConfigurableStealthAttacks[k] = v end
    local mod = {
        Config = require "ConfigurableStealthAttacks/Config",
        Crits = require "ConfigurableStealthAttacks/Crits",
    }
    dofile("Contents/mods/ConfigurableStealthAttacks/common/media/lua/shared/ConfigurableStealthAttacks_Main.lua")
    return mod
end

local function tick() Mock.fire("OnTick") end

local DOUBLE = { MinMultiplier = 2, MaxMultiplier = 2 }
local function with(base, extra)
    local t = {}
    for k, v in pairs(base) do t[k] = v end
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end
local DOUBLE_GUNS = with(DOUBLE, { IncludeFirearms = true })

---------------------------------------------------------------------------
-- Config

test("defaults: 1.5x to 2x, no instant kill, behind doesn't count, melee only, text shown", function()
    local mod = loadMod()
    local low, high = mod.Config.multiplierRange()
    eq(low, 1.5, "min")
    eq(high, 2, "max")
    eq(mod.Config.instantKill(), false, "instant kill")
    eq(mod.Config.behindCountsAsUnaware(), false, "behind")
    eq(mod.Config.includeFirearms(), false, "firearms")
    eq(mod.Config.showText(), true, "text")
end)

test("multipliers are clamped to 1..10 and swapped if the minimum is above the maximum", function()
    local mod = loadMod({ MinMultiplier = 0.2, MaxMultiplier = 50 })
    local low, high = mod.Config.multiplierRange()
    eq(low, 1, "min clamped")
    eq(high, 10, "max clamped")
    SandboxVars.ConfigurableStealthAttacks.MinMultiplier = 3
    SandboxVars.ConfigurableStealthAttacks.MaxMultiplier = 1.25
    low, high = mod.Config.multiplierRange()
    eq(low, 1.25, "swapped min")
    eq(high, 3, "swapped max")
end)

test("the roll spreads evenly between the minimum and maximum", function()
    local mod = loadMod()
    Mock.rolls = { 0, 0.4, 0.999 }
    near(mod.Config.rollMultiplier(), 1.5, 1e-12, "bottom")
    near(mod.Config.rollMultiplier(), 1.7, 1e-12, "40%")
    near(mod.Config.rollMultiplier(), 1.9995, 1e-12, "top")
    SandboxVars.ConfigurableStealthAttacks.MinMultiplier = 1.8
    SandboxVars.ConfigurableStealthAttacks.MaxMultiplier = 1.8
    eq(mod.Config.rollMultiplier(), 1.8, "fixed")
end)

---------------------------------------------------------------------------
-- Single-player: who gets a sneak attack

test("a zombie that hasn't noticed you takes the multiplied damage", function()
    loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 0.8, 1e-6, "health after a 2x hit of 0.5")
    eq(z.killedBy, nil, "still alive")
end)

test("the default roll lands between 1.5x and 2x", function()
    loadMod()
    local p = Mock.Player()
    local z1, z2 = Mock.Zombie({ health = 1.8 }), Mock.Zombie({ health = 1.8 })
    Mock.rolls = { 0, 1 }
    Mock.hit(p, z1, Mock.Weapon(), 0.4)
    Mock.hit(p, z2, Mock.Weapon(), 0.4)
    near(z1.health, 1.8 - 1.5 * 0.4, 1e-6, "1.5x")
    near(z2.health, 1.8 - 2.0 * 0.4, 1e-6, "2x")
end)

test("a zombie chasing or attacking you takes normal damage", function()
    loadMod(DOUBLE)
    local p = Mock.Player()
    local z = Mock.Zombie({ health = 1.8, target = p })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 1.3, 1e-6, "health")
    eq(z.writes, 0, "the mod never touched it")
end)

test("a zombie after someone else hasn't noticed you", function()
    loadMod(DOUBLE)
    local you, friend = Mock.Player({ name = "you" }), Mock.Player({ name = "friend" })
    local z = Mock.Zombie({ health = 1.8, target = friend })
    Mock.hit(you, z, Mock.Weapon(), 0.5)
    near(z.health, 0.8, 1e-6, "health")
end)

test("once hit, the zombie has noticed you: the next attack is normal", function()
    loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    tick()
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 0.3, 1e-6, "2x then 1x")
end)

test("the game makes the kill when the multiplied damage is enough", function()
    loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 0.9 })
    Mock.hit(p, z, Mock.Weapon(), 0.5) -- 0.5 alone leaves 0.4; doubled it kills
    eq(z.killedBy, p, "killed by the game's own death check")
    eq(z.health, 0, "health")
    tick()
    eq(z.health, 0, "still dead after the tick")
end)

test("damage that just falls short leaves the exact remainder", function()
    loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.0 })
    Mock.hit(p, z, Mock.Weapon(), 0.49)
    eq(z.killedBy, nil, "alive")
    near(z.health, 0.02, 1e-6, "health")
end)

test("shoves are never sneak attacks; stomps are", function()
    loadMod(DOUBLE)
    local shover = Mock.Player({ shove = true })
    local z = Mock.Zombie({ health = 1.8 })
    Mock.hit(shover, z, Mock.Weapon("Base.BareHands"), 0.1)
    near(z.health, 1.7, 1e-6, "shove")
    local stomper = Mock.Player({ shove = true, aimAtFloor = true })
    local lying = Mock.Zombie({ health = 1.8 })
    Mock.hit(stomper, lying, Mock.Weapon("Base.BareHands"), 0.3)
    near(lying.health, 1.2, 1e-6, "stomp")
end)

test("firearms don't crit by default, only when Firearms Can Sneak Attack is on", function()
    loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon("Base.Pistol", true), 0.5)
    near(z.health, 1.3, 1e-6, "firearm, default")
    local z2 = Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z2, Mock.Weapon("Base.Axe"), 0.5)
    near(z2.health, 0.8, 1e-6, "melee, default")
    loadMod(with(DOUBLE, { IncludeFirearms = true }))
    p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon("Base.Pistol", true), 0.5)
    near(z.health, 0.8, 1e-6, "firearm, option on")
end)

test("both multipliers at 1.0 turn critical damage off", function()
    loadMod({ MinMultiplier = 1, MaxMultiplier = 1 })
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 1.3, 1e-6, "health")
    eq(z.writes, 0, "no writes")
end)

test("only zombies hit by players are affected", function()
    loadMod(DOUBLE)
    local npc = { class = "IsoZombie" }
    local z = Mock.Zombie({ health = 1.8 })
    Mock.hit(npc, z, Mock.Weapon(), 0.5)
    near(z.health, 1.3, 1e-6, "attacker isn't a player")
    local p = Mock.Player()
    local other = Mock.Player()
    other.health = 1
    Mock.fire("OnWeaponHitCharacter", p, other, Mock.Weapon(), 0.5)
    eq(other.writes, nil, "target isn't a zombie")
end)

---------------------------------------------------------------------------
-- Attacks From Behind Are Sneak Attacks

test("behind, option off (default): a zombie chasing you takes normal damage from behind", function()
    loadMod(DOUBLE)
    local p = Mock.Player()
    local z = Mock.Zombie({ health = 1.8, target = p, behind = true })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 1.3, 1e-6, "health")
end)

test("behind, option on: a zombie chasing you takes critical damage from behind, not from the front", function()
    loadMod(with(DOUBLE, { BehindCountsAsUnaware = true }))
    local p = Mock.Player()
    local behind = Mock.Zombie({ health = 1.8, target = p, behind = true })
    Mock.hit(p, behind, Mock.Weapon(), 0.5)
    near(behind.health, 0.8, 1e-6, "from behind")
    local front = Mock.Zombie({ health = 1.8, target = p })
    Mock.hit(p, front, Mock.Weapon(), 0.5)
    near(front.health, 1.3, 1e-6, "from the front")
    local unaware = Mock.Zombie({ health = 1.8 })
    Mock.hit(p, unaware, Mock.Weapon(), 0.5)
    near(unaware.health, 0.8, 1e-6, "unaware zombies still count from the front")
end)

test("behind, option on, with instant kills: a hit from behind kills a zombie chasing you", function()
    loadMod({ BehindCountsAsUnaware = true, InstantKill = true })
    local p = Mock.Player()
    local z = Mock.Zombie({ health = 50, target = p, behind = true })
    Mock.hit(p, z, Mock.Weapon(), 0.1)
    eq(z.killedBy, p, "killed")
end)

test("behind, option on: shoves from behind still don't count", function()
    loadMod(with(DOUBLE, { BehindCountsAsUnaware = true }))
    local p = Mock.Player({ shove = true })
    local z = Mock.Zombie({ health = 1.8, target = p, behind = true })
    Mock.hit(p, z, Mock.Weapon("Base.BareHands"), 0.1)
    near(z.health, 1.7, 1e-6, "health")
end)

---------------------------------------------------------------------------
-- Instant kill

test("instant kill: any damaging hit on an unaware zombie kills it, whatever its health", function()
    loadMod({ InstantKill = true })
    local p, z = Mock.Player(), Mock.Zombie({ health = 500 })
    Mock.hit(p, z, Mock.Weapon("Base.BareHands"), 0.01)
    eq(z.killedBy, p, "killed")
end)

test("instant kill: an aware zombie takes normal damage", function()
    loadMod({ InstantKill = true })
    local p = Mock.Player()
    local z = Mock.Zombie({ health = 1.8, target = p })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 1.3, 1e-6, "health")
end)

test("instant kill: a hit that does no damage leaves the zombie exactly as it was", function()
    loadMod({ InstantKill = true })
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.7 })
    local before = z.health
    Mock.hit(p, z, Mock.Weapon(), 0.5, { ignoreDamage = true })
    tick()
    eq(z.health, before, "health restored bit for bit")
    eq(z.killedBy, nil, "alive")
end)

test("instant kill overrides the multipliers", function()
    loadMod({ InstantKill = true, MinMultiplier = 1, MaxMultiplier = 1 })
    local p, z = Mock.Player(), Mock.Zombie({ health = 3 })
    Mock.hit(p, z, Mock.Weapon(), 0.2)
    eq(z.killedBy, p, "killed")
end)

---------------------------------------------------------------------------
-- Settling: health is only ever scaled for the length of one hit

test("health is back to its true value as soon as the hit is over", function()
    local mod = loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    eq(mod.Crits.pendingFor(z), nil, "settled by OnWeaponHitXp")
    near(z.health, 0.8, 1e-6, "health")
end)

test("a hit that does no damage (no OnWeaponHitXp) is settled on the next tick, unchanged", function()
    local mod = loadMod(DOUBLE)
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    local before = z.health
    Mock.hit(p, z, Mock.Weapon(), 0.5, { ignoreDamage = true })
    eq(mod.Crits.pendingFor(z) ~= nil, true, "waiting")
    tick()
    eq(z.health, before, "restored exactly")
end)

test("a shotgun blast: every pellet on an unaware zombie crits, though only the first gives XP", function()
    loadMod(DOUBLE_GUNS)
    local p = Mock.Player()
    local shotgun = Mock.Weapon("Base.Shotgun", true)
    local z, z2 = Mock.Zombie({ health = 3 }), Mock.Zombie({ health = 3 })
    Mock.hit(p, z, shotgun, 0.3)
    Mock.hit(p, z, shotgun, 0.3, { xp = false })
    Mock.hit(p, z, shotgun, 0.3, { xp = false })
    Mock.hit(p, z2, shotgun, 0.4, { xp = false })
    near(z2.health, 3 / 2 - 0.4, 1e-6, "second zombie still scaled until the tick")
    tick()
    near(z.health, 3 - 2 * 0.9, 1e-5, "three pellets, all doubled")
    near(z2.health, 3 - 2 * 0.4, 1e-5, "second zombie settled on the tick")
end)

test("a shotgun blast that kills partway: the later pellets hit a dead zombie", function()
    loadMod(DOUBLE_GUNS)
    local p = Mock.Player()
    local shotgun = Mock.Weapon("Base.Shotgun", true)
    local z = Mock.Zombie({ health = 1.0 })
    Mock.hit(p, z, shotgun, 0.3)
    Mock.hit(p, z, shotgun, 0.3, { xp = false }) -- total 1.2 doubled: dead here
    Mock.hit(p, z, shotgun, 0.3, { xp = false })
    tick()
    eq(z.killedBy, p, "killed")
    eq(z.health, 0, "health")
end)

test("health keeps float precision through many sneak attacks", function()
    loadMod({ MinMultiplier = 1.7, MaxMultiplier = 1.7 })
    local p = Mock.Player()
    for i = 1, 200 do
        local h = 0.5 + i * 0.013
        local z = Mock.Zombie({ health = h })
        Mock.hit(p, z, Mock.Weapon(), 0.2)
        near(z.health, Mock.f32(h) - 1.7 * Mock.f32(0.2), 2e-6, "zombie " .. i)
        tick()
    end
end)

---------------------------------------------------------------------------
-- Multiplayer

test("server: same as single-player, the server's own death check makes the kill", function()
    loadMod(DOUBLE)
    Mock.server = true
    local p = Mock.Player({ localPlayer = false })
    local z, z2 = Mock.Zombie({ health = 1.8 }), Mock.Zombie({ health = 0.9 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    Mock.hit(p, z2, Mock.Weapon(), 0.5)
    near(z.health, 0.8, 1e-6, "survivor")
    eq(z2.killedBy, p, "kill")
    eq(#Mock.halo, 0, "no text on the server")
end)

test("client: the hit lands as normal, then the extra damage follows on the next tick", function()
    local mod = loadMod(DOUBLE)
    Mock.client = true
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5, { xp = false })
    near(z.health, 1.3, 1e-6, "right after the hit")
    tick()
    near(z.health, 0.8, 1e-6, "after the tick")
    eq(mod.Crits.pendingFor(z), nil, "settled")
end)

test("client: a crit that would kill leaves the kill to the server", function()
    loadMod(DOUBLE)
    Mock.client = true
    local p, z = Mock.Player(), Mock.Zombie({ health = 0.9 })
    Mock.hit(p, z, Mock.Weapon(), 0.5, { xp = false })
    tick()
    near(z.health, 0.01, 1e-6, "floor")
    eq(z.killedBy, nil, "the client kills nothing")
end)

test("client: instant kill also leaves the kill to the server", function()
    loadMod({ InstantKill = true })
    Mock.client = true
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5, { xp = false })
    tick()
    near(z.health, 0.01, 1e-6, "floor")
end)

test("client: shotgun pellets are measured together", function()
    loadMod(DOUBLE_GUNS)
    Mock.client = true
    local p, z = Mock.Player(), Mock.Zombie({ health = 3 })
    local shotgun = Mock.Weapon("Base.Shotgun", true)
    for _ = 1, 3 do Mock.hit(p, z, shotgun, 0.3, { xp = false }) end
    tick()
    near(z.health, 3 - 2 * 0.9, 1e-5, "health")
end)

test("client: a hit that does no damage adds nothing", function()
    loadMod(DOUBLE)
    Mock.client = true
    local p, z = Mock.Player(), Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5, { ignoreDamage = true })
    tick()
    eq(z.writes, 0, "no writes")
end)

---------------------------------------------------------------------------
-- Text and logging

test("text: once per attack, for your own character only, and not when turned off", function()
    loadMod(DOUBLE_GUNS)
    local p = Mock.Player()
    local shotgun = Mock.Weapon("Base.Shotgun", true)
    local z = Mock.Zombie({ health = 5 })
    Mock.hit(p, z, shotgun, 0.1)
    Mock.hit(p, z, shotgun, 0.1, { xp = false })
    eq(#Mock.halo, 1, "one line for the blast")
    eq(Mock.halo[1].text, "<IGUI_ConfigurableStealthAttacks_SneakAttack>", "text")
    eq(Mock.halo[1].player, p, "over the attacker")
    tick()
    local remote = Mock.Player({ localPlayer = false })
    Mock.hit(remote, Mock.Zombie(), Mock.Weapon(), 0.1)
    eq(#Mock.halo, 1, "not for another player's attack")
    SandboxVars.ConfigurableStealthAttacks.ShowText = false
    Mock.hit(p, Mock.Zombie(), Mock.Weapon(), 0.1)
    eq(#Mock.halo, 1, "turned off")
end)

test("each sneak attack is logged with its multiplier and result", function()
    loadMod({ MinMultiplier = 1.75, MaxMultiplier = 1.75 })
    local p = Mock.Player({ name = "Kate" })
    Mock.hit(p, Mock.Zombie({ health = 1.8 }), Mock.Weapon("Base.Axe"), 0.4)
    eq(Mock.printed[#Mock.printed],
        "[ConfigurableStealthAttacks] Sneak attack (x1.75) by Kate with Base.Axe: zombie health 1.80 -> 1.10 (1.40 without the crit).",
        "survivor")
    Mock.hit(p, Mock.Zombie({ health = 0.5 }), Mock.Weapon("Base.Axe"), 0.4)
    eq(Mock.printed[#Mock.printed],
        "[ConfigurableStealthAttacks] Sneak attack (x1.75) by Kate with Base.Axe: zombie health 0.50 -> killed.", "kill")
end)

test("settings are logged at start and when they change", function()
    loadMod()
    Mock.fire("OnGameStart")
    eq(Mock.printed[#Mock.printed],
        "[ConfigurableStealthAttacks] Settings: sneak attacks do 1.5x to 2x damage, melee only, text shown.", "start")
    SandboxVars.ConfigurableStealthAttacks.InstantKill = true
    SandboxVars.ConfigurableStealthAttacks.BehindCountsAsUnaware = true
    SandboxVars.ConfigurableStealthAttacks.IncludeFirearms = true
    for _ = 1, 300 do tick() end
    eq(Mock.printed[#Mock.printed],
        "[ConfigurableStealthAttacks] Settings: sneak attacks are instant kills, every hit from behind counts, firearms included, text shown.",
        "changed")
end)

test("a failing handler is logged once and doesn't stop later hits", function()
    loadMod(DOUBLE)
    local p = Mock.Player()
    local broken = Mock.Zombie()
    broken.getTarget = function() error("boom") end
    Mock.hit(p, broken, Mock.Weapon(), 0.1)
    Mock.hit(p, broken, Mock.Weapon(), 0.1)
    eq(Mock.countPrinted("OnWeaponHitCharacter handler failed"), 1, "logged once")
    local z = Mock.Zombie({ health = 1.8 })
    Mock.hit(p, z, Mock.Weapon(), 0.5)
    near(z.health, 0.8, 1e-6, "later hits still crit")
end)

---------------------------------------------------------------------------

for _, t in ipairs(tests) do
    local ok, err = pcall(t.fn)
    if ok then
        say("PASS " .. t.name)
    else
        failures = failures + 1
        say("FAIL " .. t.name .. "\n     " .. tostring(err))
    end
end
say(string.format("\n%d tests, %d failed", #tests, failures))
os.exit(failures == 0 and 0 or 1)
