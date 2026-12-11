--[[
Graphics Settings Suite for DRAGON QUEST MONSTERS: The Withered World (demo). Needs Mod Hub.
Removes the rolling / curved world and adds graphics options: curve, terrain, fog, depth blur, field of view, render
distance and monster spawn distance, with presets and custom presets. The options are in the Mod Hub menu (default
key F4); Mod Hub also stores the settings.
]]

local VERSION = "1.2.2"

-- Make "require('gss.x')" find our files regardless of how UE4SS set package.path (relative paths: Lua can't open
-- the game folder's full-width "４"). Mod Hub's folder too: its client library lives there.
for _, dir in ipairs({ "ue4ss/Mods/GraphicsSettingsSuite/Scripts/", "Mods/GraphicsSettingsSuite/Scripts/",
    "ue4ss/Mods/ModHub/Scripts/", "Mods/ModHub/Scripts/" }) do
    package.path = dir .. "?.lua;" .. package.path
end

local util = require("gss.util")
local log = util.log

local okHub, hub = pcall(require, "modhub.client")
if not okHub then
    log("v%s: Mod Hub is not installed. Graphics Settings Suite needs it (its options are in the Mod Hub menu): " ..
        "nothing changes.", VERSION)
    return
end

local settings = require("gss.settings")
local modules = require("gss.modules")

settings.hub = hub
hub.register(settings.schema(VERSION))
log("v%s loaded: options are in the Mod Hub menu", VERSION)

hub.onApply(function(_, active, changed, first)
    if first then
        log("settings from Mod Hub: mod %s", active and "active" or "switched OFF")
    else
        for _, id in ipairs(changed) do
            local d = settings.byId[id]
            if d then log("%s = %s", id, settings.valueText(d, settings.get(id))) end
        end
    end
    local ok, err = pcall(modules.applyAll)
    if not ok then log("applying the settings failed: %s", tostring(err)) end
end)

local errors = 0
local function tick()
    hub.tick()
    -- nothing is touched before the hub has sent the settings (a few frames after the start): the startup-only
    -- spawn distance is taken from the first values the game gets
    if not hub.connected() then return end
    local ok, err = pcall(modules.tick)
    if not ok then
        errors = errors + 1
        if errors <= 5 or errors % 1000 == 0 then log("error #%d: %s", errors, tostring(err)) end
    end
end

if EngineTickAvailable then
    LoopInGameThreadAfterFrames(1, function() tick(); return false end)
else
    LoopInGameThreadWithDelay(10, function() tick(); return false end)
end
