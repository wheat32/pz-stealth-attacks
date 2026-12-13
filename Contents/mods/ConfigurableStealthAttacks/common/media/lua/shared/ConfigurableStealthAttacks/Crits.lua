-- Sneak attack critical hits.
--
-- The game fires OnWeaponHitCharacter inside IsoGameCharacter.Hit, once the hit's damage is
-- worked out but before it comes off the zombie's health and before the death check. Lua
-- can't change the damage it's given, so the mod changes the health instead:
--
-- * Where the game decides deaths (single-player, or the server in multiplayer) the zombie's
--   health is divided by the multiplier just before the hit and multiplied back just after.
--   A hit of D on health H leaves (H/m - D) * m = H - m*D: exactly m times the damage. The
--   game's own death check sees H/m - D <= 0 exactly when H - m*D <= 0, so the game kills
--   the zombie itself, with its own kill count, animation and drops. "Just after" is
--   OnWeaponHitXp, which the game fires straight after the hit. The next hit on the same
--   zombie, or the next tick, settles the hits it skips (extra shotgun pellets, hits that
--   do no damage).
-- * Multiplayer clients never kill zombies, they wait for the server. But the client that
--   runs a zombie sends its health to the server, so clients add the same extra damage,
--   (m - 1) times what the hit took off, on the next tick.

local Config = require "ConfigurableStealthAttacks/Config"

local Crits = {}

-- An instant kill divides health by this, so any hit that does damage kills.
Crits.KILL_SCALE = 1e9

-- On a multiplayer client, a crit that would kill leaves this much health: the server makes
-- the kill, and if it saw the hit differently the zombie dies to the next one.
Crits.CLIENT_HEALTH_FLOOR = 0.01

local pending = {}  -- zombie -> crit applied to a hit, waiting to be settled
local decided = {}  -- zombie -> { player, scale }: sneak attacks decided this tick
local active = false

local function decidesDeaths()
    return not isClient()
end

-- A zombie has noticed a player when it's chasing or attacking them. Zombies that are
-- wandering, following a noise, eating, lying in wait, or after someone else haven't.
function Crits.hasNoticed(zombie, player)
    return zombie:getTarget() == player
end

-- Whether a hit is a sneak attack: the zombie hasn't noticed the player, or (with the option on)
-- the player is behind it. isBehind is the game's own test, the one its combat code uses to
-- mark a hit as from behind: within about 53 degrees of straight behind the zombie.
function Crits.isSneakAttack(zombie, player)
    if not Crits.hasNoticed(zombie, player) then return true end
    return Config.behindCountsAsUnaware() and player:isBehind(zombie)
end

local function isShove(player)
    return player:isDoShove() and not player:isAimAtFloor()
end

function Crits.canSneakAttack(player, weapon)
    if isShove(player) then return false end
    if weapon and weapon:isRanged() and not Config.includeFirearms() then return false end
    return true
end

-- The damage multiplier for this hit (KILL_SCALE for an instant kill), or nil for a normal
-- hit. The second result is true when the sneak attack was decided by this hit. All hits of
-- one attack on one zombie get the same answer: every pellet of a shotgun blast, though the
-- first one makes the zombie notice its attacker.
function Crits.decide(player, zombie, weapon)
    local earlier = decided[zombie]
    if earlier and earlier.player == player then return earlier.scale, false end
    if not Crits.canSneakAttack(player, weapon) or not Crits.isSneakAttack(zombie, player) then return nil end
    local scale = Config.instantKill() and Crits.KILL_SCALE or Config.rollMultiplier()
    if scale <= 1 then return nil end
    decided[zombie] = { player = player, scale = scale }
    active = true
    return scale, true
end

local function describeScale(scale)
    if scale >= Crits.KILL_SCALE then return "instant kill" end
    return string.format("x%.2f", scale)
end

local function describeAttacker(player, weapon)
    local ok, name = pcall(function() return player:getUsername() end)
    local who = (ok and name and name ~= "") and name or "a player"
    local okWeapon, weaponType = pcall(function() return weapon:getFullType() end)
    return who .. " with " .. ((okWeapon and weaponType) or "an unknown weapon")
end

local function log(crit, outcome)
    print(string.format("%sSneak attack (%s) by %s: zombie health %.2f -> %s.", Config.LOG_PREFIX,
        describeScale(crit.scale), describeAttacker(crit.player, crit.weapon), crit.before, outcome))
end

local function healthChange(health, vanillaHealth, note)
    return string.format("%.2f (%.2f without the crit)%s", health, vanillaHealth, note or "")
end

-- Finishes a crit once the game has applied the hit.
local function settle(zombie, crit)
    pending[zombie] = nil
    local now = zombie:getHealth()
    if crit.scaled then
        if now == crit.scaledTo then
            -- The hit did no damage: put the health back exactly as it was.
            zombie:setHealth(crit.before)
        elseif now > 0 then
            local health = now * crit.scale
            zombie:setHealth(health)
            log(crit, healthChange(health, crit.before - (crit.scaledTo - now)))
        else
            -- Killed by the hit: the game has already dealt with it.
            log(crit, "killed")
        end
    else
        local dealt = crit.before - now
        if dealt > 0 and now > 0 then
            local health = now - (crit.scale - 1) * dealt
            local note = ""
            if health < Crits.CLIENT_HEALTH_FLOOR then
                health = math.min(now, Crits.CLIENT_HEALTH_FLOOR)
                note = " (the server makes the kill)"
            end
            zombie:setHealth(health)
            log(crit, healthChange(health, now, note))
        end
    end
end

local function showText(player)
    if not Config.showText() or not player:isLocalPlayer() then return end
    HaloTextHelper.addGoodText(player, getText("IGUI_ConfigurableStealthAttacks_SneakAttack"))
end

-- OnWeaponHitCharacter(attacker, target, weapon, damage): just before a hit lands.
function Crits.onWeaponHitCharacter(attacker, target, weapon, damage)
    if not instanceof(target, "IsoZombie") or not instanceof(attacker, "IsoPlayer") then return end
    local earlier = pending[target]
    if earlier and earlier.scaled then
        settle(target, earlier) -- an earlier pellet of this blast
        earlier = nil
    end
    local health = target:getHealth()
    if health <= 0 or target:isDead() then return end
    local scale, fresh = Crits.decide(attacker, target, weapon)
    if not scale then return end
    if fresh then showText(attacker) end
    if decidesDeaths() then
        target:setHealth(health / scale)
        pending[target] = { scaled = true, scale = scale, before = health, scaledTo = target:getHealth(),
                            player = attacker, weapon = weapon }
    elseif not earlier then
        -- Later pellets add to the first one's damage, which is measured from here.
        pending[target] = { scaled = false, scale = scale, before = health, player = attacker, weapon = weapon }
    end
    active = true
end

-- OnWeaponHitXp(attacker, weapon, target, damage, hitCount): just after a hit landed.
function Crits.onWeaponHitXp(attacker, weapon, target, damage)
    local crit = target and pending[target]
    if crit then settle(target, crit) end
end

-- Settles every crit still waiting, and forgets this tick's decisions.
function Crits.settleAll()
    if not active then return end
    local waiting = {}
    for zombie, crit in pairs(pending) do waiting[#waiting + 1] = { zombie, crit } end
    for _, entry in ipairs(waiting) do settle(entry[1], entry[2]) end
    pending = {}
    decided = {}
    active = false
end

-- For tests: the crit waiting on a zombie, if any.
function Crits.pendingFor(zombie)
    return pending[zombie]
end

return Crits
