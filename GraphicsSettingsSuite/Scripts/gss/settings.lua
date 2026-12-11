-- Graphics Settings Suite: the option definitions and the values from Mod Hub (which draws the menu and stores the
-- settings: presets, Custom 1-3, Mod active). modules.lua applies them.
local util = require("gss.util")
local GAME = util.GAME

local M = {}

M.hub = nil -- the Mod Hub client (main.lua)

-- Every option of the mod, grouped into the menu's tabs (a { section = name } entry starts a tab).
-- `values` are the steps the menu offers (the slider snaps to them).
-- `check = { on = a, off = b }` shows the option as a checkbox (ticked = a); Mod Hub stores true / false for it and
-- M.get() turns that back into a / b, so modules.lua sees the values it always did.
-- kinds (modules.lua): curve | edgefix | rim | landfull | fog | fogparam | dof | fov | cvar | nocull | dt
M.DEFS = {
    { section = "Curve" },
    { id = "curve.strength", label = "Curve strength", kind = "curve", default = GAME,
      values = { GAME, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0 }, percent = true,
      help = "game = vanilla curve (the mod hands off). Further right lowers it down to 0% = completely flat. " ..
             "Maps that are flat by design stay flat." },
    { id = "curve.edgeFix", label = "Curve edge fix", kind = "edgefix", default = "on",
      values = { "on", "off" }, check = { on = "on", off = "off" },
      help = "Only with a partial curve (10%-90%): stops terrain, trees and objects blinking out at the top of the screen " ..
             "near the horizon (turns off the engine's culling there; costs some GPU)." },

    { section = "Terrain" },
    { id = "landscape.rim", label = "Distance rim light", kind = "rim", default = GAME,
      values = { GAME, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0 }, percent = true,
      help = "Pale glow on far terrain (made for the curved horizon). 0% looks best when flat." },
    { id = "landscape.fullDetail", label = "Terrain full detail", kind = "landfull", default = false,
      values = { false, true }, check = { on = true, off = false },
      help = "Forces the terrain to its highest detail everywhere (removes far artifacts; costs some GPU). " ..
             "Terrain detail distance is not used while this is on." },
    { id = "landscape.lod", label = "Terrain detail distance", kind = "cvar", cvar = "r.LandscapeLODDistributionScale",
      default = GAME, values = { GAME, 2, 3, 4, 6, 8 }, multiplier = true, disabledBy = "landscape.fullDetail",
      disabledText = "not used: terrain full detail is on",
      help = "Keeps detailed terrain farther away; fixes most far terrain poking through cliffs." },

    { section = "Fog & blur" },
    { id = "landscape.fog", label = "Distance fog", kind = "fog", default = GAME,
      values = { GAME, 0 }, offText = "off", check = { on = GAME, off = 0 },
      help = "The map's depth fog. Untick to remove it (the mod keeps it off through weather and area changes)." },
    { id = "landscape.fogThickness", label = "Fog thickness", kind = "fogparam", param = "FogOpacity", default = GAME,
      values = { 2.0, 1.9, 1.8, 1.7, 1.6, 1.5, 1.4, 1.3, 1.2, 1.1, GAME, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1 }, percent = true,
      disabledBy = "landscape.fog", disabledIf = 0, disabledText = "not used: distance fog is off",
      help = "How thick the distance fog is: left thicker, right thinner (game = vanilla, in the middle)." },
    { id = "landscape.fogDistance", label = "Fog distance", kind = "fogparam", param = "GradientDistance", default = GAME,
      values = { 0.5, 0.6, 0.7, 0.8, 0.9, GAME, 1.1, 1.2, 1.3, 1.4, 1.5, 1.6, 1.7, 1.8, 1.9, 2.0, 2.5, 3, 4, 5, 6 }, multiplier = true,
      disabledBy = "landscape.fog", disabledIf = 0, disabledText = "not used: distance fog is off",
      help = "How far away the fog builds up: further right = the fog starts farther away (game = vanilla)." },
    { id = "view.dof", label = "Depth blur (indoors)", kind = "dof", default = GAME,
      values = { GAME, 2, 4, 8, 0 }, offText = "off", multiplier = true,
      help = "The game's distance blur in dungeons and indoors. x2/x4/x8 moves where it starts and ends farther away; off removes it." },

    { section = "View" },
    { id = "view.fov", label = "Field of view", kind = "fov", default = GAME,
      values = { -10, -5, GAME, 5, 10, 15, 20, 30 }, degrees = true,
      help = "Added to the game's camera angle (vanilla 64 degrees). Larger = wider view; the zoom levels keep working. Battles and cutscenes keep the game's angle." },
    -- (No motion blur option: the game never uses motion blur.)
    { id = "render.noCullLimits", label = "Remove object draw limits", kind = "nocull",
      default = false, values = { false, true }, check = { on = true, off = false },
      help = "Every object is drawn at any distance. View distance is not used while this is on." },
    { id = "render.view", label = "View distance", kind = "cvar", cvar = "r.ViewDistanceScale",
      default = GAME, values = { GAME, 3, 4, 6, 8, 12, 16 }, multiplier = true, disabledBy = "render.noCullLimits",
      disabledText = "not used: draw limits are removed",
      help = "How far away objects are still drawn (the game itself uses x2)." },
    -- (No grass / foliage cull distance options: the fields have no landscape grass, and foliage cull distances are
    --  covered by View distance / Remove object draw limits.)
    -- (No "Foliage detail distance" (foliage.LODDistanceScale) since 1.2.1: the game's own near-camera fade of many plants
    --  (Use_CameraDithering, e.g. the Taiboku bamboo) grows with it, so x2 / x4 made bamboo far in front of the
    --  character vanish. MOD_PLAN.md section 39.)
    { id = "render.meshDetail", label = "Mesh detail (lower = more)", kind = "cvar", cvar = "r.StaticMeshLODDistanceScale",
      default = GAME, values = { GAME, 0.25, 0.1 },
      help = "Mesh detail distance scale: lower keeps detailed meshes farther away (the game uses 0.5)." },
    { id = "render.shadows", label = "Shadow distance", kind = "cvar", cvar = "r.Shadow.DistanceScale",
      default = GAME, values = { GAME, 2, 4 }, multiplier = true,
      help = "Draws shadows farther away." },

    { section = "Monsters" },
    -- Only the spawn radius is changed. DT_FieldMap's other distances are left alone on purpose: culling_distance showed
    -- no visible effect on its own; significance_max_distance (the activation range) x3 or more at game start hides the
    -- teleport plants, and so do higher significance counts (significance_num_str / lazy_significance_num_str).
    { id = "monsters.spawn", label = "Spawn distance", kind = "dt",
      fields = { "enable_spawn_by_distance_to_player" },
      default = 1, values = { 0.5, 1, 1.5, 2, 3, 4 }, multiplier = true, startupOnly = true, max = 4,
      help = "How far away monsters spawn (vanilla 40 m; x4 gives about 90 m). Read by the game at startup: " ..
             "restart the game after changing it." },

}

-- tabs in menu order; every def gets d.tab
M.TABS = {}
do
    local tab = nil
    for _, d in ipairs(M.DEFS) do
        if d.section then
            tab = d.section
            M.TABS[#M.TABS + 1] = tab
        else
            d.tab = tab
        end
    end
end

M.byId = {}
for _, d in ipairs(M.DEFS) do
    if d.id then M.byId[d.id] = d end
end

-- presets in menu order (Vanilla first: the game unchanged); values in this mod's own terms
M.PRESET_ORDER = { "Vanilla", "Light curve", "Gentle curve", "Balanced", "Flat", "Flat maximum" }
M.PRESETS = {
        -- everything as the game ships it
        ["Vanilla"] = {},

        -- curve 70%: takes the edge off the roll, otherwise close to vanilla
        ["Light curve"] = {
            ["curve.strength"] = 0.7,
            ["curve.edgeFix"] = "on",
            ["landscape.rim"] = 0.7,
            ["landscape.lod"] = 2,
            ["view.dof"] = 0,
            ["render.view"] = 3,
            ["monsters.spawn"] = 1.5,
        },

        -- curve 50%: clearly calmer, farther view
        ["Gentle curve"] = {
            ["curve.strength"] = 0.5,
            ["curve.edgeFix"] = "on",
            ["landscape.rim"] = 0.5,
            ["landscape.lod"] = 4,
            ["landscape.fogThickness"] = 0.8,
            ["view.dof"] = 0,
            ["render.view"] = 4,
            ["render.shadows"] = 2,
            ["monsters.spawn"] = 2,
        },

        -- curve 20%: only a hint of the curve, far detailed view, monsters x3
        ["Balanced"] = {
            ["curve.strength"] = 0.2,
            ["curve.edgeFix"] = "on",
            ["landscape.rim"] = 0.2,
            ["landscape.fullDetail"] = true,
            ["landscape.fogThickness"] = 0.6,
            ["view.dof"] = 0,
            ["render.view"] = 6,
            ["render.meshDetail"] = 0.25,
            ["render.shadows"] = 2,
            ["monsters.spawn"] = 3,
        },

        -- completely flat, lighter fog pushed back, far view
        ["Flat"] = {
            ["curve.strength"] = 0,
            ["landscape.rim"] = 0,
            ["landscape.fullDetail"] = true,
            ["landscape.fogThickness"] = 0.6,
            ["landscape.fogDistance"] = 1.5,
            ["view.dof"] = 0,
            ["render.view"] = 8,
            ["render.meshDetail"] = 0.25,
            ["render.shadows"] = 2,
            ["monsters.spawn"] = 3,
        },

        -- flat, no fog, no draw limits, everything at maximum (strong PCs)
        ["Flat maximum"] = {
            ["curve.strength"] = 0,
            ["landscape.rim"] = 0,
            ["landscape.fullDetail"] = true,
            ["landscape.fog"] = 0,
            ["view.dof"] = 0,
            ["render.noCullLimits"] = true,
            ["render.meshDetail"] = 0.1,
            ["render.shadows"] = 4,
            ["monsters.spawn"] = 4,
        },
}

-- ---------------------------------------------------------------- what Mod Hub gets

local function toHub(d, v)
    if d.check then return v == d.check.on end
    return v
end

function M.schema(version)
    local options = {}
    for _, d in ipairs(M.DEFS) do
        if d.id then
            local o = { id = d.id, tab = d.tab, label = d.label, help = d.help, startupOnly = d.startupOnly,
                disabledBy = d.disabledBy, disabledText = d.disabledText }
            if d.check then
                o.kind, o.default = "bool", toHub(d, d.default)
            else
                local fmt = { d.percent and "pct" or (d.multiplier and "mult" or (d.degrees and "deg" or "num")) }
                if d.percent then fmt.scale = 100 end
                if d.offText then fmt.zero = d.offText end
                o.kind, o.slider, o.values, o.default, o.fmt = "list", true, d.values, d.default, fmt
            end
            if d.disabledBy then
                local by = M.byId[d.disabledBy]
                local when = d.disabledIf
                if when == nil then when = true end
                if by.check then
                    o.disabledIf = when == by.check.on
                else
                    o.disabledIf = when
                end
            end
            options[#options + 1] = o
        end
    end
    local presets = {}
    for _, name in ipairs(M.PRESET_ORDER) do
        local values = {}
        for id, v in pairs(M.PRESETS[name] or {}) do
            if M.byId[id] then values[id] = toHub(M.byId[id], v) end
        end
        presets[#presets + 1] = { name = name, values = values }
    end
    return {
        protocol = 1, id = "GraphicsSettingsSuite", name = "Graphics Settings Suite", version = version,
        onlineSafe = true, -- visual only: keeps running online if Mod Hub's "Pause visual mods too" is off
        description = "Removes the rolling / curved world; terrain, fog, depth blur, field of view, render distance " ..
            "and monster spawn distance.",
        tabs = M.TABS, options = options, presets = presets,
    }
end

-- ---------------------------------------------------------------- values

-- the option's value in this mod's terms (the default until Mod Hub sent values)
function M.get(id)
    local d = M.byId[id]
    if not d then return nil end
    if not (M.hub and M.hub.connected()) then return d.default end
    local v = M.hub.get(id)
    if d.check then
        if v == nil then return d.default end
        if v then return d.check.on end
        return d.check.off
    end
    if v == nil then return d.default end
    return v
end

function M.isActive() return M.hub ~= nil and M.hub.isActive() end

-- The value the mod should currently act on (defaults when the mod is switched off).
function M.effective(id)
    if not M.isActive() then return M.byId[id].default end
    return M.get(id)
end

-- for the log
function M.valueText(def, v)
    if v == GAME then return "game" end
    if type(v) == "string" then return v end
    if def.kind == "nocull" or def.kind == "landfull" then return v and "ON" or "off" end
    if def.offText and v == 0 then return def.offText end
    if def.degrees then return string.format("%+d deg", v) end
    if def.percent then return string.format("%d%%", math.floor(v * 100 + 0.5)) end
    if def.multiplier then return "x" .. util.fmt(v) end
    return util.fmt(v)
end

return M
