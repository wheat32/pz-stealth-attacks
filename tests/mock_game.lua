-- Minimal stand-ins for the Project Zomboid Lua API the mod uses, so its logic can be tested with
-- a plain Lua 5.1 interpreter. Not shipped with the mod.

local Mock = {}

local MOD_LUA = "Contents/mods/ConfigurableStealthAttacks/common/media/lua/"
package.path = MOD_LUA .. "shared/?.lua;" .. package.path

-- Rounds to the nearest 32-bit float, the way the game stores health.
function Mock.f32(x)
    if x == 0 then return 0 end
    local m, e = math.frexp(x)
    m = math.floor(m * 2 ^ 24 + 0.5) / 2 ^ 24
    return math.ldexp(m, e)
end
local f32 = Mock.f32

function Mock.Player(opts)
    opts = opts or {}
    local p = {
        class = "IsoPlayer",
        name = opts.name or "Tester",
        localPlayer = opts.localPlayer ~= false,
        shove = opts.shove or false,
        aimAtFloor = opts.aimAtFloor or false,
    }
    function p:isDoShove() return self.shove end
    function p:isAimAtFloor() return self.aimAtFloor end
    function p:isLocalPlayer() return self.localPlayer end
    function p:getUsername() return self.name end
    -- The game's isBehind: true when this player is behind the zombie (set `behind` on the zombie).
    function p:isBehind(z) return z.behind == true end
    return p
end

-- A zombie with float health. `writes` counts setHealth calls.
function Mock.Zombie(opts)
    opts = opts or {}
    local z = { class = "IsoZombie", health = f32(opts.health or 1.8), target = opts.target, behind = opts.behind,
                writes = 0 }
    function z:getHealth() return self.health end
    function z:setHealth(v) self.writes = self.writes + 1; self.health = f32(v) end
    function z:isDead() return self.health <= 0 end
    function z:getTarget() return self.target end
    return z
end

function Mock.Weapon(fullType, ranged)
    local w = { class = "HandWeapon", fullType = fullType or "Base.Axe", ranged = ranged or false }
    function w:isRanged() return self.ranged end
    function w:getFullType() return self.fullType end
    return w
end

-- One hit, the way IsoGameCharacter.Hit and CombatManager run it: OnWeaponHitCharacter, then the
-- damage (health never goes below 0), then the death check (the game kills the zombie), then the
-- zombie turns on its attacker, then OnWeaponHitXp unless `opts.xp` is false.
function Mock.hit(attacker, zombie, weapon, damage, opts)
    opts = opts or {}
    Mock.fire("OnWeaponHitCharacter", attacker, zombie, weapon, damage)
    if not opts.ignoreDamage then
        zombie.health = f32(math.max(0, zombie.health - f32(damage)))
    end
    if zombie.health <= 0 then
        zombie.killedBy = zombie.killedBy or attacker
    else
        zombie.target = attacker
    end
    if opts.xp ~= false and not opts.ignoreDamage then
        Mock.fire("OnWeaponHitXp", attacker, weapon, zombie, damage, 1)
    end
end

function Mock.install()
    Mock.handlers = {}
    Mock.client, Mock.server = false, false
    Mock.printed = {}
    Mock.halo = {}
    Mock.rolls = {}

    SandboxVars = { ConfigurableStealthAttacks = {} }

    function instanceof(obj, className) return type(obj) == "table" and obj.class == className end
    function isClient() return Mock.client end
    function isServer() return Mock.server end
    -- Returns queued values in order (as a fraction of the range), else the middle.
    function ZombRandFloat(low, high)
        local fraction = table.remove(Mock.rolls, 1) or 0.5
        return low + (high - low) * fraction
    end
    function getText(key) return "<" .. key .. ">" end
    HaloTextHelper = {
        addGoodText = function(player, text) Mock.halo[#Mock.halo + 1] = { player = player, text = text } end,
    }
    print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
        Mock.printed[#Mock.printed + 1] = table.concat(parts, " ")
    end

    Events = setmetatable({}, {
        __index = function(t, name)
            local event = {
                Add = function(fn)
                    Mock.handlers[name] = Mock.handlers[name] or {}
                    table.insert(Mock.handlers[name], fn)
                end,
            }
            rawset(t, name, event)
            return event
        end,
    })

    -- Fresh copies of the mod's modules for every test.
    for name in pairs(package.loaded) do
        if name:find("^ConfigurableStealthAttacks") then package.loaded[name] = nil end
    end
end

function Mock.fire(eventName, ...)
    for _, fn in ipairs(Mock.handlers[eventName] or {}) do fn(...) end
end

function Mock.countPrinted(pattern)
    local n = 0
    for _, line in ipairs(Mock.printed) do
        if line:find(pattern) then n = n + 1 end
    end
    return n
end

return Mock
