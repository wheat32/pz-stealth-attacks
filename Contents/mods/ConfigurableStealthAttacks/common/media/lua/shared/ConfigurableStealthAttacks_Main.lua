-- Configurable Stealth Attacks: wiring. See ConfigurableStealthAttacks/Crits.lua for how sneak attacks do their damage.

local Config = require "ConfigurableStealthAttacks/Config"
local Crits = require "ConfigurableStealthAttacks/Crits"

local SETTINGS_CHECK_TICKS = 300
local ticks = 0
local lastSettings = nil

-- Logs the settings in effect when a world starts and whenever an admin changes them.
local function logSettings()
    local settings = Config.describe()
    if settings ~= lastSettings then
        lastSettings = settings
        print(Config.LOG_PREFIX .. "Settings: " .. settings .. ".")
    end
end

local function onTick()
    Crits.settleAll()
    ticks = ticks + 1
    if ticks % SETTINGS_CHECK_TICKS == 0 then logSettings() end
end

-- One broken handler shouldn't spam the log every hit or frame, or stop the game.
local function guarded(name, fn)
    local failed = false
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok and not failed then
            failed = true
            print(Config.LOG_PREFIX .. name .. " failed: " .. tostring(err))
        end
    end
end

Events.OnGameStart.Add(logSettings)
if Events.OnServerStarted then
    Events.OnServerStarted.Add(logSettings)
end
Events.OnWeaponHitCharacter.Add(guarded("OnWeaponHitCharacter handler", Crits.onWeaponHitCharacter))
Events.OnWeaponHitXp.Add(guarded("OnWeaponHitXp handler", Crits.onWeaponHitXp))
Events.OnTick.Add(guarded("tick handler", onTick))
