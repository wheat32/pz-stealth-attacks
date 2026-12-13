-- In-engine self-test. tests/server_smoke.sh copies this into a throwaway copy of the mod (never
-- the shipped one) and boots a dedicated server, so the mod runs inside the game's real hit
-- code: IsoZombie.Hit, the damage formula and the death check. Results are printed with the
-- prefix below.

local Config = require "ConfigurableStealthAttacks/Config"
local Crits = require "ConfigurableStealthAttacks/Crits"

local PREFIX = "[ConfigurableStealthAttacks-selftest] "
local passed, failed = 0, 0

local function check(label, ok, detail)
    if ok then passed = passed + 1 else failed = failed + 1 end
    print(PREFIX .. (ok and "PASS " or "FAIL ") .. label .. (detail ~= nil and (" (" .. tostring(detail) .. ")") or ""))
end

local function setOption(name, value)
    local sandbox = getSandboxOptions()
    sandbox:set("ConfigurableStealthAttacks." .. name, value)
    sandbox:toLua()
end

local function checkApi()
    check("OnWeaponHitCharacter event exists", Events.OnWeaponHitCharacter ~= nil)
    check("OnWeaponHitXp event exists", Events.OnWeaponHitXp ~= nil)
    check("HaloTextHelper.addGoodText exists", HaloTextHelper ~= nil and HaloTextHelper.addGoodText ~= nil)
    local roll = ZombRandFloat(0, 1)
    check("ZombRandFloat(0, 1) is in range", type(roll) == "number" and roll >= 0 and roll <= 1, roll)
    check("string.format %.2f works", string.format("%.2f", 1.756) == "1.76", string.format("%.2f", 1.756))
    local vars = SandboxVars.ConfigurableStealthAttacks
    check("sandbox defaults reach SandboxVars", vars ~= nil and vars.MinMultiplier == 1.5 and vars.MaxMultiplier == 2
        and vars.InstantKill == false and vars.BehindCountsAsUnaware == false
        and vars.IncludeFirearms == false and vars.ShowText == true,
        vars and (tostring(vars.MinMultiplier) .. "/" .. tostring(vars.MaxMultiplier)))
end

local function makePlayer()
    local ok, player = pcall(function()
        return IsoPlayer.new(getCell(), SurvivorFactory.CreateSurvivor(), 0, 0, 0)
    end)
    if ok and player then return player end
    print(PREFIX .. "note: could not create a player on the server: " .. tostring(player))
    return nil
end

-- One real hit with an axe on a fresh zombie with 10 health. Returns the health it lost, or nil
-- and the error if the game's hit code failed on a zombie that isn't standing in the world.
local function hit(player, axe, aware, place)
    local zombie = IsoZombie.new(getCell())
    zombie:setHealth(10)
    zombie:setTarget(aware and player or nil)
    if place then place(zombie) end
    local ok, err = pcall(function() zombie:Hit(axe, player, 0.4, false, 1.0) end)
    Crits.settleAll() -- what the next tick does when OnWeaponHitXp hasn't fired
    if not ok and zombie:getHealth() == 10 then return nil, err end
    if not ok then print(PREFIX .. "note: the hit finished with an error: " .. tostring(err)) end
    return 10 - zombie:getHealth(), zombie
end

-- A zombie chasing the player, one tile east of them, facing away (east) or towards them (west).
local function placeEast(facingAway)
    return function(zombie)
        zombie:setX(1)
        zombie:setY(0)
        zombie:setForwardDirection(facingAway and 1 or -1, 0)
    end
end

local function checkBehind(player, axe)
    player:setX(0)
    player:setY(0)
    local probe = IsoZombie.new(getCell())
    placeEast(true)(probe)
    check("the game's isBehind sees the player behind a zombie facing away", player:isBehind(probe) == true)
    placeEast(false)(probe)
    check("the game's isBehind doesn't when it faces the player", player:isBehind(probe) == false)

    setOption("MinMultiplier", 2.0)
    setOption("MaxMultiplier", 2.0)
    local behindOff = hit(player, axe, true, placeEast(true))
    local frontOff = hit(player, axe, true, placeEast(false))
    setOption("BehindCountsAsUnaware", true)
    local behindOn = hit(player, axe, true, placeEast(true))
    local frontOn = hit(player, axe, true, placeEast(false))
    check("behind option: a chasing zombie hit from behind takes 2x",
        behindOff ~= nil and behindOn ~= nil and math.abs(behindOn - 2 * behindOff) < 1e-4,
        tostring(behindOn) .. " vs " .. tostring(behindOff))
    check("behind option: a chasing zombie hit from the front takes normal damage",
        frontOff ~= nil and frontOn ~= nil and math.abs(frontOn - frontOff) < 1e-4,
        tostring(frontOn) .. " vs " .. tostring(frontOff))
    setOption("InstantKill", true)
    local _, killed = hit(player, axe, true, placeEast(true))
    check("behind option with instant kills: a chasing zombie hit from behind dies",
        killed ~= nil and killed:isDead(), killed and killed:getHealth())
    setOption("InstantKill", false)
    setOption("BehindCountsAsUnaware", false)
end

local function checkHits()
    local player = makePlayer()
    check("a player can be created for the hit checks", player ~= nil)
    if not player then return end
    local axe = instanceItem("Base.Axe")
    check("an axe can be created", axe ~= nil and instanceof(axe, "HandWeapon"))
    if not axe then return end

    setOption("MinMultiplier", 2.0)
    setOption("MaxMultiplier", 2.0)
    local normal, err = hit(player, axe, true)
    check("a real hit on an aware zombie does damage", normal ~= nil and normal > 0, normal or err)
    if not normal then return end
    local sneak = hit(player, axe, false)
    check("a real hit on an unaware zombie does 2x the damage", sneak ~= nil and math.abs(sneak - 2 * normal) < 1e-4,
        tostring(sneak) .. " vs " .. normal)

    setOption("MinMultiplier", 1.5)
    setOption("MaxMultiplier", 1.5)
    local scaled = hit(player, axe, false)
    check("1.5x works too", scaled ~= nil and math.abs(scaled - 1.5 * normal) < 1e-4, tostring(scaled) .. " vs " .. normal)

    setOption("InstantKill", true)
    local _, killed = hit(player, axe, false)
    check("instant kill: the game's own death check kills a 10-health zombie",
        killed ~= nil and killed:getHealth() <= 0 and killed:isDead(), killed and killed:getHealth())
    local aware = hit(player, axe, true)
    check("instant kill: an aware zombie takes normal damage", aware ~= nil and math.abs(aware - normal) < 1e-4,
        tostring(aware) .. " vs " .. normal)
    setOption("InstantKill", false)
    checkBehind(player, axe)
    setOption("MinMultiplier", 1.5)
    setOption("MaxMultiplier", 2.0)
end

local function run()
    print(PREFIX .. "starting; isServer=" .. tostring(isServer()) .. " isClient=" .. tostring(isClient()))
    for _, step in ipairs({ checkApi, checkHits }) do
        local ok, err = pcall(step)
        if not ok then check("step crashed: " .. tostring(err), false) end
    end
    print(PREFIX .. "Config now: " .. Config.describe())
    print(PREFIX .. "DONE " .. passed .. " passed, " .. failed .. " failed")
end

Events.OnServerStarted.Add(run)
