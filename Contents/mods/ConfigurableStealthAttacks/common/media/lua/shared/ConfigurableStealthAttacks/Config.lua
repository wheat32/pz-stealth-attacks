-- Sandbox settings, read fresh every time so changes from the Admin Panel apply right away.

local Config = {}

Config.LOG_PREFIX = "[ConfigurableStealthAttacks] "

Config.DEFAULTS = {
    MinMultiplier = 2.0,
    MaxMultiplier = 3.0,
    InstantKill = false,
    BehindCountsAsUnaware = false,
    IncludeFirearms = false,
    ShowText = true,
}

Config.MIN_MULTIPLIER = 1.0
Config.MAX_MULTIPLIER = 10.0

local function clamp(value, low, high)
    if value < low then return low end
    if value > high then return high end
    return value
end

function Config.get(name)
    local vars = SandboxVars and SandboxVars.ConfigurableStealthAttacks
    local value = vars and vars[name]
    if value == nil then
        return Config.DEFAULTS[name]
    end
    return value
end

local function multiplier(name)
    local value = tonumber(Config.get(name)) or Config.DEFAULTS[name]
    return clamp(value, Config.MIN_MULTIPLIER, Config.MAX_MULTIPLIER)
end

-- The lowest and highest damage multiplier, in order even if the settings are swapped.
function Config.multiplierRange()
    local low, high = multiplier("MinMultiplier"), multiplier("MaxMultiplier")
    if low > high then low, high = high, low end
    return low, high
end

-- A random multiplier between the minimum and maximum, evenly spread.
function Config.rollMultiplier()
    local low, high = Config.multiplierRange()
    if high <= low then return low end
    return low + (high - low) * ZombRandFloat(0, 1)
end

function Config.instantKill()
    return Config.get("InstantKill") == true
end

-- Every hit from behind a zombie is a sneak attack, even if it has noticed you.
function Config.behindCountsAsUnaware()
    return Config.get("BehindCountsAsUnaware") == true
end

function Config.includeFirearms()
    return Config.get("IncludeFirearms") == true
end

function Config.showText()
    return Config.get("ShowText") == true
end

function Config.describe()
    local parts = {}
    if Config.instantKill() then
        parts[#parts + 1] = "sneak attacks are instant kills"
    else
        local low, high = Config.multiplierRange()
        if high <= 1 then
            parts[#parts + 1] = "critical damage off (both multipliers 1.0)"
        elseif low == high then
            parts[#parts + 1] = string.format("sneak attacks do %gx damage", low)
        else
            parts[#parts + 1] = string.format("sneak attacks do %gx to %gx damage", low, high)
        end
    end
    if Config.behindCountsAsUnaware() then
        parts[#parts + 1] = "every hit from behind counts"
    end
    parts[#parts + 1] = Config.includeFirearms() and "firearms included" or "melee only"
    parts[#parts + 1] = Config.showText() and "text shown" or "text hidden"
    return table.concat(parts, ", ")
end

return Config
