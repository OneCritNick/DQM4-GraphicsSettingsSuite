-- Graphics Settings Suite: applies the settings to the game. Each module is independent.
local util = require("gss.util")
local game = require("gss.game")
local settings = require("gss.settings")
local GAME = util.GAME
local log, fmt = util.log, util.fmt

local M = {}

local st = {
    frame = 0, time = 0.0,
    world = nil, worldSince = 0.0,
    mapKnown = false, captureAt = nil,
    base = { curve = nil, rim = nil },   -- the game's own values for the current map
    mpcWritten = { curve = false, rim = false },
    cvars = {},                          -- id -> { base = game value, applied = our value }
    dt = { addr = nil, orig = {}, applied = {}, reloads = -1 },
    noCull = { on = false, orig = {}, nextPass = 0.0 },
}
M.state = st

-- ---------------------------------------------------------------- curve + rim (MPC, per map)

local function captureBases()
    st.base.curve = game.getParam("TotalOffsetMultiplier")
    st.base.rim = game.getParam("LandscapeRim Strength")
    st.mapKnown = true
    st.captureAt = nil
    log("map %s: captured game values curve=%s rim=%s", tostring(st.world), fmt(st.base.curve), fmt(st.base.rim))
end

local function onWorldChange(name)
    st.world, st.worldSince = name, st.time
    st.mpcWritten = { curve = false, rim = false }
    -- objects that survive the map change get their originals back (the next pass re-applies what is wanted)
    if st.restoreCull then st.restoreCull() else st.noCull.orig = {} end
    st.noCull.nextPass = st.time + 3.0
    st.ppComps = nil      -- re-find post-process components in the new world
    st.ppVols = nil
    -- new world, new terrain components: originals back on surviving ones, then a fresh pass right away (+ one later)
    if st.restoreLand then st.restoreLand(); st.land.on = false end
    -- fog parameters: base/written stay keyed per MID address (a MID that survives the map change must not have our
    -- scaled value re-recorded as its original; a new MID at a reused address differs from what we wrote anyway)
    if st.fogp then st.fogp.logged = {} end
    if st.fovReset then st.fovReset() end -- defined further down (locals declared later are not visible here)
    st.land.nextPass = st.time + 3.0
    -- depth blur: entries are keyed per post-process holder, so they are NOT reset here (resetting made the mod
    -- re-record its own "off" weight as the game's). The MPC base is re-checked against what we last wrote.
    st.dof.mpcRecheck, st.dof.logged = true, false
    st.ppLogAt = st.time + 4.0
    local row = game.fieldMapRowFor(name)
    if row then
        st.base.curve = row.curved and 1.0 or 0.0
        st.base.rim = type(row.rim) == "number" and row.rim or nil
        st.mapKnown, st.captureAt = true, nil
        log("map %s (%s): curved=%s rim=%s", name, row.id, tostring(row.curved), fmt(st.base.rim))
    else
        -- unknown map (battle, title...): wait for the game to set its values, then capture them
        st.base.curve, st.base.rim = nil, nil
        st.mapKnown, st.captureAt = false, st.time + 3.0
        log("map %s: not in DT_FieldMap, capturing the game's values in 3 s", name)
    end
end

-- ---------------------------------------------------------------- Monster Marathon (full game)
-- The Monster Marathons (the DLC "expedition" minigame: BP_ExpeditionMinigame, its screens W_ExpeditionMinigame*, its own
-- level SystemLevel/L_ExpeditionMinigame) must be shown with the game's own curve: while one runs, the curve setting
-- counts as "game" (the curve is handed back once, the edge fix released) and the player's setting returns afterwards.
-- Found in game (2026-12-01): the minigame actor appears first (the earliest signal) but stays until the player leaves
-- the Farm, so it only starts a marathon. The marathon lasts while one of its screens is shown (race HUD, start, results)
-- and ends once, after a screen was seen, none has been shown for two checks in a row (back on the field). Checked every
-- 30 frames; signal changes are logged.
st.marathon = false
st.marathonSignals = nil
st.marathonSeenScreen = false
st.marathonQuiet = 0

local MARATHON_SCREENS = { "W_ExpeditionMinigame_C", "W_ExpeditionMinigame_Start_C", "W_ExpeditionMinigame_Result_C",
    "W_ExpeditionMinigame_Result_Acquisition_C", "W_ExpeditionMinigame_AcquiredItems_C" }

local function instanceCount(cls, needShown)
    local ok, list = pcall(FindAllOf, cls)
    if not ok or type(list) ~= "table" then return 0 end
    local n = 0
    for _, o in ipairs(list) do
        if game.valid(o) then
            local okN, name = pcall(function() return o:GetFName():ToString() end)
            local isDefault = okN and type(name) == "string" and name:find("^Default__") ~= nil
            if not isDefault then
                if not needShown then
                    n = n + 1
                else
                    local okV, vis = pcall(function() return o:IsVisible() end)
                    local okP, inVp = pcall(function() return o:IsInViewport() end)
                    if okV and vis == true and okP and inVp == true then n = n + 1 end
                end
            end
        end
    end
    return n
end

-- true when the marathon state changed
local function checkMarathon()
    local actor = instanceCount("BP_ExpeditionMinigame_C", false)
    local shown, parts = 0, {}
    for _, cls in ipairs(MARATHON_SCREENS) do
        local n = instanceCount(cls, true)
        shown = shown + n
        if n > 0 then
            local short = cls:gsub("_C$", ""):gsub("^W_ExpeditionMinigame_?", "")
            parts[#parts + 1] = short == "" and "RaceHUD" or short
        end
    end
    local signals = string.format("minigame actor %d, screens shown: %s", actor, #parts > 0 and table.concat(parts, " ") or "none")
    if signals ~= st.marathonSignals then
        if st.marathonSignals ~= nil or actor + shown > 0 then log("Monster Marathon signals: %s", signals) end
        st.marathonSignals = signals
    end
    local on
    if actor == 0 then
        on, st.marathonSeenScreen, st.marathonQuiet = false, false, 0
    elseif shown > 0 then
        on, st.marathonSeenScreen, st.marathonQuiet = true, true, 0
    elseif not st.marathonSeenScreen then
        on = st.marathon or not st.marathonEndedHere -- starting: the actor comes before the first screen
    else
        st.marathonQuiet = st.marathonQuiet + 1
        on = st.marathonQuiet < 2
        if not on then st.marathonSeenScreen, st.marathonEndedHere = false, true end
    end
    if actor == 0 then st.marathonEndedHere = false end
    if on == st.marathon then return false end
    st.marathon = on
    log(on and "Monster Marathon started: the game's own curve until it ends"
        or "Monster Marathon ended: curve setting applies again")
    return true
end

-- the curve setting the mod acts on: "game" during a Monster Marathon
local function curveSetting()
    if st.marathon then return GAME end
    return settings.effective("curve.strength")
end

local function applyMpc()
    if not st.mapKnown then return end
    local s = curveSetting()
    if s ~= GAME and st.base.curve then
        game.setParam("TotalOffsetMultiplier", st.base.curve * s)
        st.mpcWritten.curve = true
    elseif s == GAME and st.mpcWritten.curve and st.base.curve then
        game.setParam("TotalOffsetMultiplier", st.base.curve) -- hand back once
        st.mpcWritten.curve = false
    end
    local r = settings.effective("landscape.rim")
    if r ~= GAME and st.base.rim then
        game.setParam("LandscapeRim Strength", st.base.rim * r)
        st.mpcWritten.rim = true
    elseif r == GAME and st.mpcWritten.rim and st.base.rim then
        game.setParam("LandscapeRim Strength", st.base.rim)
        st.mpcWritten.rim = false
    end
end

-- ---------------------------------------------------------------- distance fog (post-process blendable)

-- The map's depth fog is a MaterialInstanceDynamic of PPMI_Depth_Fog_* / PPMI_Depth_*_Fog_* in the weighted
-- blendables of the weather system's PostProcessComponents. The game swaps in a fresh MID (weight 1) whenever
-- weather / time / area changes, so this runs periodically.
local function isDepthFog(name)
    return name:find("PPMI_Depth", 1, true) ~= nil and name:find("Fog", 1, true) ~= nil
end

-- Sets the fog blendable weight on one PostProcessComponent; returns how many entries changed.
local function fogOnComponent(comp, target)
    local changed = 0
    if not game.valid(comp) then return 0 end
    pcall(function()
        comp.Settings.WeightedBlendables.Array:ForEach(function(_, e)
            local b = e:get()
            -- Blendable slots can be empty (null object), e.g. right after a map load. Calling GetFName()
            -- on a null object crashes the game natively (UE4SS reads address 0x18), so check IsValid first.
            local o = b.Object
            local name = nil
            if o ~= nil and o:IsValid() then
                local okN, n = pcall(function() return o:GetFName():ToString() end)
                if okN then name = n end
            end
            if name and isDepthFog(name) and math.abs((b.Weight or 0) - target) > 1e-4 then
                b.Weight = target
                changed = changed + 1
            end
        end)
    end)
    return changed
end

local function fogTarget()
    local v = settings.effective("landscape.fog")
    if v == GAME then return nil end
    return v
end

-- Cached list of PostProcessComponents (refreshed every second and on map change), so the per-frame
-- fog check stays cheap.
local function ppComponents()
    if not st.ppComps or st.time >= (st.ppCompsAt or 0) then
        st.ppComps = FindAllOf("PostProcessComponent") or {}
        st.ppCompsAt = st.time + 1.0
    end
    return st.ppComps
end

-- The weather system is native C++ (class WeatherSystem). On every weather / area change it reads the
-- weather's row from its DataTable (DT_WeatherInfo_*, property _weather_data) and creates a fresh fog MID from
-- the fog material referenced there. That MID gets rendered for one frame before our start-of-frame check
-- can zero it. So with fog off we also blank those fog material references in the weather tables: the game
-- then has no fog to create. (Empty material slots are normal: sunny weather already has one.)
-- The per-frame zeroing above stays as the safety net. "game" restores the original references.
st.wfog = {} -- dt address -> { dt = DataTable, entries = { { row = name, field = name, obj = UObject } } }

local function weatherTables()
    local list = {}
    for _, a in ipairs(FindAllOf("WeatherSystem") or {}) do
        if game.valid(a) then
            local ok, dt = pcall(function() return a._weather_data end)
            if ok and game.valid(dt) then list[#list + 1] = dt end
        end
    end
    return list
end

local function objName(v)
    local t = type(v)
    if t ~= "userdata" and t ~= "table" then return nil end
    local okV, isValid = pcall(function() return v:IsValid() end)
    if not (okV and isValid) then return nil end
    local okN, n = pcall(function() return v:GetFName():ToString() end)
    return okN and n or nil
end

local function patchWeatherTable(dt)
    local rec = { dt = dt, entries = {} }
    local fields = {}
    for _, f in ipairs(game.structFields(game.rowStructName(dt))) do
        if f.type == "ObjectProperty" or f.type == "SoftObjectProperty" then fields[#fields + 1] = f.name end
    end
    pcall(function()
        dt:ForEachRow(function(rowName, row)
            for _, field in ipairs(fields) do
                local okV, v = pcall(function() return row[field] end)
                local name = okV and objName(v)
                if name and isDepthFog(name) then
                    local okW = pcall(function() row[field] = nil end)
                    local okR, readBack = pcall(function() return row[field] end)
                    local cleared = okW and (not okR or objName(readBack) == nil)
                    if cleared then
                        rec.entries[#rec.entries + 1] = { row = tostring(rowName), field = field, obj = v }
                    else
                        log("weather fog: could not clear %s.%s (%s)", tostring(rowName), field, name)
                    end
                end
            end
        end)
    end)
    local dtName = objName(dt) or "?"
    log("weather fog: removed %d fog material reference(s) from %s (%d object fields checked)", #rec.entries, dtName, #fields)
    return rec
end

local function restoreWeatherTable(rec)
    if not game.valid(rec.dt) then return 0 end
    local n = 0
    for _, e in ipairs(rec.entries) do
        local okR, row = pcall(function() return rec.dt:FindRow(e.row) end)
        if okR and row and game.valid(e.obj) and pcall(function() row[e.field] = e.obj end) then n = n + 1 end
    end
    return n
end

local function applyWeatherFog()
    local off = fogTarget() ~= nil
    if off then
        for _, dt in ipairs(weatherTables()) do
            local key = tostring(dt:GetAddress())
            if not st.wfog[key] then st.wfog[key] = patchWeatherTable(dt) end
        end
    else
        for key, rec in pairs(st.wfog) do
            local n = restoreWeatherTable(rec)
            if #rec.entries > 0 then log("weather fog: restored %d reference(s)", n) end
            st.wfog[key] = nil
        end
    end
end

local function applyFog()
    local v = settings.effective("landscape.fog")
    if v == GAME and not st.fogWritten then return end
    local target = (v == GAME) and 1.0 or v
    local changed = 0
    for _, comp in ipairs(ppComponents()) do
        changed = changed + fogOnComponent(comp, target)
    end
    if v == GAME then
        st.fogWritten = false
        if changed > 0 then log("distance fog handed back to the game (%d)", changed) end
    else
        st.fogWritten = true
        if changed > 0 and not st.fogLogged then
            log("distance fog set to %s (%d blendables)", fmt(target), changed)
            st.fogLogged = true
        end
    end
end

-- ---------------------------------------------------------------- depth blur (the game's Gaussian DOF)

-- Dungeons / interiors use the game's own depth blur: post-process materials PPMI_GaussianFilterDOF_* with
-- Near/Far Start/End distances baked in, and MPC_GaussianFileterDOF for the MPC-driven variant.
-- off   -> blendable weight 0 (and MPC start distances pushed out of reach)
-- xN    -> our own MID copy of the game's material with the distances multiplied, swapped into the slot
-- game  -> original material and weight restored
local DOF_MPC = "/Game/3D/MasterMaterial/ParameterCollection/MPC_GaussianFileterDOF.MPC_GaussianFileterDOF"
local DOF_PARAMS = { "NearStartDistance", "NearEndDistance", "FarStartDistance", "FarEndDistance" }
st.dof = { entries = {}, mpcBase = nil, written = false, logged = false }

local function isDof(name) return name:find("GaussianFilterDOF", 1, true) ~= nil end

local function ppVolumes()
    if not st.ppVols or st.time >= (st.ppVolsAt or 0) then
        st.ppVols = FindAllOf("PostProcessVolume") or {}
        st.ppVolsAt = st.time + 2.0
    end
    return st.ppVols
end

-- calls fn(holder, index, blendableStruct, objectName) for every non-empty blendable of components + volumes
local function forEachBlendable(fn)
    local lists = { ppComponents(), ppVolumes() }
    for _, list in ipairs(lists) do
        for _, h in ipairs(list) do
            if game.valid(h) then
                pcall(function()
                    h.Settings.WeightedBlendables.Array:ForEach(function(i, e)
                        local b = e:get()
                        local name = objName(b.Object)
                        if name then fn(h, i, b, name) end
                    end)
                end)
            end
        end
    end
end

local function makeDofMid(parent, mult)
    local mid = game.createMID(parent)
    if not mid then return nil end
    for _, p in ipairs(DOF_PARAMS) do
        local ok, v = pcall(function() return mid:K2_GetScalarParameterValue(game.N(p)) end)
        if ok and type(v) == "number" and v > 0 then
            pcall(function() mid:SetScalarParameterValue(game.N(p), v * mult) end)
        end
    end
    return mid
end

local function sameObj(a, b)
    if not (game.valid(a) and game.valid(b)) then return false end
    return a:GetAddress() == b:GetAddress()
end

local function applyDofMpc(v)
    if not game.obj(DOF_MPC) then return end
    st.dof.mpcWritten = st.dof.mpcWritten or {}
    if v ~= GAME and (not st.dof.mpcBase or st.dof.mpcRecheck) then
        -- (re)capture the game's values, but never take a value we wrote ourselves as the game's
        st.dof.mpcBase = st.dof.mpcBase or {}
        for _, p in ipairs(DOF_PARAMS) do
            local cur = game.getParamOf(DOF_MPC, p)
            local mine = st.dof.mpcWritten[p]
            if type(cur) == "number" and not (mine and math.abs(cur - mine) < 1e-3) then
                st.dof.mpcBase[p] = cur
            end
        end
        st.dof.mpcRecheck = false
    end
    if not st.dof.mpcBase then return end
    for _, p in ipairs(DOF_PARAMS) do
        local base = st.dof.mpcBase[p]
        if type(base) == "number" then
            local target = base
            if v == 0 then target = 1.0e7 elseif v ~= GAME then target = base * v end
            game.setParamOf(DOF_MPC, p, target)
            st.dof.mpcWritten[p] = (v ~= GAME) and target or nil
        end
    end
    if v == GAME then st.dof.mpcBase = nil end
end

local function applyDof()
    local v = settings.effective("view.dof")
    if v == GAME and not st.dof.written then return end
    local n = 0
    forEachBlendable(function(h, i, b, name)
        local key = tostring(h:GetAddress()) .. "#" .. tostring(i)
        local e = st.dof.entries[key]
        local isOurs = e ~= nil and e.mid ~= nil and sameObj(b.Object, e.mid)
        if not isOurs and not isDof(name) then return end
        if not isOurs and not (e ~= nil and sameObj(b.Object, e.orig)) then
            -- a game material we don't track yet (first time, or the game replaced it). If the slot still holds
            -- the material we already track (e.g. after "off"), keep the recorded original weight instead of
            -- re-recording our own modified weight as the "original".
            e = { orig = b.Object, origWeight = b.Weight or 1.0 }
            st.dof.entries[key] = e
        end
        if v == GAME then
            if game.valid(e.orig) then b.Object = e.orig end
            b.Weight = e.origWeight
            st.dof.entries[key] = nil
        elseif v == 0 then
            if isOurs and game.valid(e.orig) then b.Object = e.orig end
            b.Weight = 0
        else
            if not (e.mid and e.mult == v and game.valid(e.mid)) then
                e.mid = makeDofMid(e.orig, v)
                e.mult = v
            end
            if e.mid then
                b.Object = e.mid
                b.Weight = e.origWeight
            end
        end
        n = n + 1
    end)
    pcall(applyDofMpc, v)
    st.dof.written = v ~= GAME
    if n > 0 and not st.dof.logged then
        st.dof.logged = true
        log("depth blur: %s on %d post-process slot(s)", settings.valueText(settings.byId["view.dof"], v), n)
    end
end

-- Once per map: list every post-process material in use (helps find effects like fog / blur on new maps).
local function logPostProcess()
    local parts = {}
    forEachBlendable(function(h, i, b, name)
        parts[#parts + 1] = string.format("%s(w=%s)", name, fmt(b.Weight))
    end)
    log("post-process on %s: %s", tostring(st.world), #parts > 0 and table.concat(parts, ", ") or "none")
end

-- ---------------------------------------------------------------- console variables

local function applyCvar(def, watchdog)
    local c = st.cvars[def.id]
    if not c then
        c = {}
        st.cvars[def.id] = c
    end
    local v = settings.effective(def.id)
    local cur = game.getCvar(def.cvar, def.int)
    if v == GAME then
        if c.applied ~= nil then
            if c.base ~= nil then game.setCvar(def.cvar, c.base, def.int) end
            c.applied = nil
        end
        return
    end
    if c.applied == nil then c.base = cur end
    if cur == nil or math.abs(cur - v) > 1e-4 then
        if watchdog and c.applied ~= nil then
            -- the game changed it (e.g. graphics settings applied): remember its new value for "game"
            c.base = cur
            log("%s was set to %s by the game, re-applying %s", def.cvar, fmt(cur), fmt(v))
        end
        game.setCvar(def.cvar, v, def.int)
    end
    c.applied = v
end

-- ---------------------------------------------------------------- DT_FieldMap (monsters)

local function scaleValue(orig, mult)
    if type(orig) == "number" then
        local r = orig * mult
        if math.type(orig) == "integer" then r = math.floor(r + 0.5) end
        return r
    elseif type(orig) == "string" then
        return (orig:gsub("%d+", function(n) return tostring(math.floor(tonumber(n) * mult + 0.5)) end))
    end
    return nil
end

-- Value a DT setting should have in the table right now. Settings marked startupOnly (spawn distance) are
-- read by the game once at startup, so the table keeps the value the mod started with: changing it mid-session
-- would put the table and the game's own copy out of sync (that is what hid the teleport plants).
st.startup = {}
local function dtValue(def)
    if def.startupOnly then
        if st.startup[def.id] == nil then st.startup[def.id] = settings.effective(def.id) end
        return st.startup[def.id]
    end
    return settings.effective(def.id)
end

-- true when a startup-only setting was changed and needs a game restart to take effect
function M.pendingRestart(id)
    local def = settings.byId[id]
    if not (def and def.startupOnly) or st.startup[id] == nil then return false end
    return settings.effective(id) ~= st.startup[id]
end

local function applyDt(force)
    local dt = game.fieldMapDT()
    if not dt then return end
    -- The game doesn't keep DT_FieldMap loaded: it is garbage-collected about once a minute and reloaded
    -- (by us, and by the game when it reads it). After a reload the patch must be re-applied.
    -- The original values are captured ONCE (from the first, unmodified table) and never re-captured,
    -- so a re-apply can never compound (x8 of x8).
    local addr = dt:GetAddress()
    if addr ~= st.dt.addr then
        st.dt.addr = addr
        st.dt.applied = {}
        st.dt.reloads = (st.dt.reloads or -1) + 1
        force = true
        if st.dt.reloads == 0 then
            local parts = {}
            for _, def in ipairs(settings.DEFS) do
                if def.kind == "dt" then parts[#parts + 1] = def.id .. " x" .. fmt(dtValue(def)) end
            end
            log("DT_FieldMap patched at frame %d (world %s): %s", st.frame, tostring(game.worldName()), table.concat(parts, ", "))
        end
    end
    for _, def in ipairs(settings.DEFS) do
        if def.kind == "dt" then
            local mult = dtValue(def)
            if force or st.dt.applied[def.id] ~= mult then
                local n = 0
                for _, field in ipairs(def.fields) do
                    local orig = st.dt.orig[field]
                    if not orig then
                        orig = {}
                        dt:ForEachRow(function(name, row) orig[tostring(name)] = game.rowValue(row, field) end)
                        st.dt.orig[field] = orig
                    end
                    dt:ForEachRow(function(name, row)
                        local nv = scaleValue(orig[tostring(name)], mult)
                        if nv ~= nil and pcall(function() row[field] = nv end) then n = n + 1 end
                    end)
                end
                if not force and (st.dt.applied[def.id] ~= nil or mult ~= 1) then
                    log("%s x%s (%d values)", def.label, fmt(mult), n)
                end
                st.dt.applied[def.id] = mult
            end
        end
    end
end

-- ---------------------------------------------------------------- per-object draw limits

local function noCullPass()
    local n = 0
    for _, c in ipairs(FindAllOf("PrimitiveComponent") or {}) do
        local ok, d = pcall(function() return c.CachedMaxDrawDistance end)
        if ok and type(d) == "number" and d > 0 then
            local key = tostring(c:GetAddress()) .. "p"
            if not st.noCull.orig[key] then st.noCull.orig[key] = { obj = c, kind = "prim", a = d } end
            if pcall(function() c:SetCullDistance(0) end) then n = n + 1 end
        end
    end
    for _, c in ipairs(FindAllOf("InstancedStaticMeshComponent") or {}) do
        local ok, s, e = pcall(function() return c.InstanceStartCullDistance, c.InstanceEndCullDistance end)
        if ok and type(e) == "number" and (e > 0 or (s or 0) > 0) then
            local key = tostring(c:GetAddress()) .. "i"
            if not st.noCull.orig[key] then st.noCull.orig[key] = { obj = c, kind = "ism", a = s, b = e } end
            if pcall(function() c:SetCullDistances(0, 0) end) then n = n + 1 end
        end
    end
    return n
end

local function restoreCull()
    local n = 0
    for _, o in pairs(st.noCull.orig) do
        if game.valid(o.obj) then
            if o.kind == "prim" then
                pcall(function() o.obj:SetCullDistance(o.a) end)
            else
                pcall(function() o.obj:SetCullDistances(o.a or 0, o.b or 0) end)
            end
            n = n + 1
        end
    end
    st.noCull.orig = {}
    return n
end

st.restoreCull = restoreCull

local function applyNoCull(periodic)
    local want = settings.effective("render.noCullLimits") == true
    if want then
        if not st.noCull.on or (periodic and st.time >= st.noCull.nextPass) then
            local n = noCullPass()
            -- log the big first pass per map only; later passes just catch newly spawned objects
            if n > 200 or not st.noCull.on then log("draw limits removed on %d objects", n) end
            st.noCull.on = true
            st.noCull.nextPass = st.time + 10.0
        end
    elseif st.noCull.on then
        log("draw limits restored on %d objects", restoreCull())
        st.noCull.on = false
    end
end

-- ---------------------------------------------------------------- terrain full detail (landscape forced LOD)

-- Far terrain uses low-detail LODs that poke through the distant cliff meshes (hidden by the curve in vanilla).
-- ULandscapeComponent::SetForcedLOD(0) forces the highest detail; it updates the render data itself.
-- Original ForcedLOD values (normally -1 = automatic) are restored when switched off.
st.land = { orig = {}, on = false, nextPass = 0.0 }

local function landscapePass()
    local n = 0
    for _, c in ipairs(FindAllOf("LandscapeComponent") or {}) do
        if game.valid(c) then
            local key = tostring(c:GetAddress())
            if not st.land.orig[key] then
                local ok, f = pcall(function() return c.ForcedLOD end)
                st.land.orig[key] = { obj = c, v = (ok and type(f) == "number") and f or -1 }
                if pcall(function() c:SetForcedLOD(0) end) then n = n + 1 end
            end
        end
    end
    return n
end

function st.restoreLand()
    local n = 0
    for _, o in pairs(st.land.orig) do
        if game.valid(o.obj) and pcall(function() o.obj:SetForcedLOD(o.v) end) then n = n + 1 end
    end
    st.land.orig = {}
    return n
end

local function applyLandscapeDetail(periodic)
    local want = settings.effective("landscape.fullDetail") == true
    if want then
        if not st.land.on or (periodic and st.time >= st.land.nextPass) then
            local n = landscapePass()
            if n > 0 then log("terrain full detail: %d terrain components forced to LOD 0", n) end
            st.land.on = true
            st.land.nextPass = st.time + 5.0
        end
    elseif st.land.on then
        log("terrain full detail off: %d components restored", st.restoreLand())
        st.land.on = false
    end
end

-- ---------------------------------------------------------------- field of view (offset on the game's camera)

-- The field camera is the pawn's FollowCamera (CameraComponent). We add an offset to the game's own FOV:
-- if the current value equals what we wrote last, the game hasn't changed it; otherwise the game set a new
-- base (zoom level, cutscene...) and we offset that. If the camera manager ignores the component's FOV
-- (checked once ~1 s after the first write), fall back to the engine's "fov" lock (absolute: base + offset).
st.fov = { base = nil, written = nil, cam = nil, mode = "component", checkAt = nil, lockBase = nil }

local function short(o)
    if not game.valid(o) then return "none" end
    local ok, n = pcall(function() return o:GetFName():ToString() end)
    return ok and n or "?"
end

local function cameraManager()
    local pc = game.playerController()
    local okM, cm = pcall(function() return pc and pc.PlayerCameraManager end)
    if okM and game.valid(cm) then return cm end
    return nil
end

local function managerFov()
    local cm = cameraManager()
    if not cm then return nil end
    local ok, f = pcall(function() return cm:GetFOVAngle() end)
    return (ok and type(f) == "number") and f or nil
end

local function viewTarget()
    local cm = cameraManager()
    if not cm then return nil end
    local ok, t = pcall(function() return cm.ViewTarget.Target end)
    if ok and game.valid(t) then return t end
    return nil
end

local function ownerOf(c)
    local ok, o = pcall(function() return c:GetOwner() end)
    if ok and game.valid(o) then return o end
    return nil
end

-- The camera whose FOV the game renders with: the pawn's FollowCamera, else an active CameraComponent on the
-- camera manager's view target. Returns camera, description.
local function activeCamera()
    local pc = game.playerController()
    local okP, pawn = pcall(function() return pc and pc.Pawn end)
    if okP and game.valid(pawn) then
        local okC, cam = pcall(function() return pawn.FollowCamera end)
        if okC and game.valid(cam) then return cam, "pawn FollowCamera" end
    end
    local target = viewTarget()
    if target then
        local addr = target:GetAddress()
        for _, c in ipairs(FindAllOf("CameraComponent") or {}) do
            if game.valid(c) then
                local o = ownerOf(c)
                local okA, active = pcall(function() return c:IsActive() end)
                if o and o:GetAddress() == addr and (not okA or active) then
                    return c, "camera of view target " .. short(target)
                end
            end
        end
    end
    return nil, nil
end

-- One-time picture of the camera setup (logged when the FOV option is first used on a map).
local function fovDiagnose()
    local pc = game.playerController()
    local okP, pawn = pcall(function() return pc and pc.Pawn end)
    local cm = cameraManager()
    local parts = {}
    for _, c in ipairs(FindAllOf("CameraComponent") or {}) do
        if game.valid(c) then
            local okF, f = pcall(function() return c.FieldOfView end)
            local okA, active = pcall(function() return c:IsActive() end)
            parts[#parts + 1] = string.format("%s.%s(fov %s%s)", short(ownerOf(c)), short(c), okF and fmt(f) or "?",
                (okA and not active) and ", inactive" or "")
        end
    end
    local function cmVal(name)
        local ok, v = pcall(function() return cm[name] end)
        return ok and fmt(v) or "?"
    end
    log("fov diag: pawn=%s view target=%s manager=%s fov=%s DefaultFOV=%s LockedFOV=%s",
        short(okP and pawn or nil), short(viewTarget()), short(cm), fmt(managerFov()),
        cm and cmVal("DefaultFOV") or "?", cm and cmVal("LockedFOV") or "?")
    log("fov diag: cameras: %s", #parts > 0 and table.concat(parts, ", ") or "none")
end

-- Field of view = the game's own FOV + offset.
-- Component mode: write the active camera component's FieldOfView (re-offsets when the game changes it).
-- Lock mode (if no camera is found, or the camera manager ignores the component): engine "fov <n>" exec,
-- which locks the camera manager's FOV; "fov 0" releases it.
st.fov = { base = nil, written = nil, cam = nil, mode = nil, checkAt = nil, lockBase = nil, diag = false }

local function fovReset()
    local f = st.fov
    if f.mode == "lock" and f.written then game.exec("fov 0") end
    st.fov = { diag = false }
end
st.fovReset = fovReset

local function applyFov()
    local off = settings.effective("view.fov")
    local f = st.fov
    if off == GAME then
        if f.mode == "lock" and f.written then
            game.exec("fov 0")
            log("field of view: fov lock released")
        elseif f.mode == "component" and f.written and f.base and game.valid(f.cam) then
            pcall(function() f.cam:SetFieldOfView(f.base) end)
        end
        f.written = nil
        f.mode = nil
        return
    end
    if not f.diag then
        f.diag = true
        pcall(fovDiagnose)
    end

    if f.mode == nil then
        local cam, desc = activeCamera()
        if cam then
            f.mode, f.cam = "component", cam
            log("field of view: using %s", desc)
        else
            local seen = managerFov()
            if not seen then return end -- camera manager not ready yet
            f.mode, f.lockBase = "lock", seen
            log("field of view: no camera component found -> engine fov lock (game fov %s)", fmt(seen))
        end
    end

    if f.mode == "lock" then
        local target = f.lockBase + off
        if not f.written or math.abs(f.written - target) > 0.01 then
            game.exec(string.format("fov %.2f", target))
            f.written = target
            f.checkAt = st.time + 1.0
        end
        if f.checkAt and st.time >= f.checkAt then
            f.checkAt = nil
            log("field of view (lock): target %s, camera manager now %s", fmt(target), fmt(managerFov()))
        end
        return
    end

    -- component mode
    local cam = f.cam
    if not game.valid(cam) then
        f.mode, f.cam, f.base, f.written = nil, nil, nil, nil -- camera gone (map change): look again
        return
    end
    local okR, cur = pcall(function() return cam.FieldOfView end)
    if not (okR and type(cur) == "number") then return end
    if not (f.written and math.abs(cur - f.written) < 0.01) then f.base = cur end
    local target = f.base + off
    if not f.written or math.abs(target - f.written) > 0.01 then
        if pcall(function() cam:SetFieldOfView(target) end) then
            f.written = target
            if f.checkAt == nil then f.checkAt = st.time + 1.0 end
        end
    end
    if f.checkAt and st.time >= f.checkAt then
        f.checkAt = false
        local seen = managerFov()
        if seen and math.abs(seen - target) > 0.5 then
            log("field of view: camera manager shows %s instead of %s -> switching to the engine fov lock", fmt(seen), fmt(target))
            pcall(function() cam:SetFieldOfView(f.base) end)
            f.mode, f.lockBase, f.written, f.checkAt = "lock", seen, nil, nil
        else
            log("field of view: %s (game %s, offset %+d)", fmt(target), fmt(f.base), off)
        end
    end
end

-- ---------------------------------------------------------------- fog thickness / distance (fog MID parameters)

-- The map's fog MID (MID_PPMI_Depth_Fog_*) has scalar parameters FogOpacity (thickness) and GradientDistance
-- (how far away it builds up). The game sets them when it creates the MID (weather / area change) and does not
-- rewrite them afterwards, so: record each MID's original value once, write original x multiplier, and write the
-- original back for "game". A value that differs from what we wrote last is treated as a new value from the game.
local FOG_PARAMS = {}
for _, d in ipairs(settings.DEFS) do
    if d.kind == "fogparam" then FOG_PARAMS[#FOG_PARAMS + 1] = d end
end
st.fogp = { base = {}, written = {}, logged = {} }

local function applyFogParams()
    local fogOff = settings.effective("landscape.fog") ~= GAME
    local anyActive = false
    for _, d in ipairs(FOG_PARAMS) do
        if settings.effective(d.id) ~= GAME then anyActive = true end
    end
    if not anyActive and next(st.fogp.written) == nil then return end
    local seen = {}
    for _, comp in ipairs(ppComponents()) do
        if game.valid(comp) then
            pcall(function()
                comp.Settings.WeightedBlendables.Array:ForEach(function(_, e)
                    local b = e:get()
                    local o = b.Object
                    local name = objName(o) -- IsValid-checked (never GetFName on a null object)
                    if not (name and isDepthFog(name) and name:find("MID_", 1, true)) then return end
                    local addr = tostring(o:GetAddress())
                    if seen[addr] then return end
                    seen[addr] = true
                    for _, d in ipairs(FOG_PARAMS) do
                        local key = addr .. d.param
                        local okG, cur = pcall(function() return o:K2_GetScalarParameterValue(game.N(d.param)) end)
                        if okG and type(cur) == "number" then
                            local w = st.fogp.written[key]
                            if w == nil or math.abs(cur - w) > 1e-4 then st.fogp.base[key] = cur end
                            local base = st.fogp.base[key]
                            local mult = settings.effective(d.id)
                            if mult == GAME or fogOff then
                                if w ~= nil then
                                    pcall(function() o:SetScalarParameterValue(game.N(d.param), base) end)
                                    st.fogp.written[key] = nil
                                end
                            else
                                local target = base * mult
                                if math.abs(cur - target) > 1e-4 then
                                    pcall(function() o:SetScalarParameterValue(game.N(d.param), target) end)
                                end
                                st.fogp.written[key] = target
                                if not st.fogp.logged[key] then
                                    st.fogp.logged[key] = true
                                    log("%s: %s %s -> %s on %s", d.label, d.param, fmt(base), fmt(target), name)
                                end
                            end
                        end
                    end
                end)
            end)
        end
    end
end

-- ---------------------------------------------------------------- curve edge fix (culling)

-- The curve is a shader effect (world position offset in the field materials): the engine and the foliage system still
-- cull objects by their UNBENT position. With a partial curve, far objects are drawn lower than the engine thinks, so when
-- the top of the screen is near the curved horizon they are culled although their bent version is on screen (they blink
-- out at the top edge). While the curve is partial (between 0% and game) on a map that has a curve, these are switched:
--   foliage.DisableCull 1 + r.CullInstances 0       trees, bushes, grass (foliage CPU cluster culling + GPU instance culling)
--   r.Visibility.FrustumCull.Enabled 0 + r.AllowOcclusionQueries 0   terrain and the remaining meshes (needed together)
-- Tested in game as the minimal set: landscape GPU culling and Nanite culling don't need to change.
st.edge = { applied = false, base = {} }
-- { cvar, value while the fix is on }
local EDGE_CVARS = {
    { "foliage.DisableCull", 1 }, { "r.CullInstances", 0 },
    { "r.Visibility.FrustumCull.Enabled", 0 }, { "r.AllowOcclusionQueries", 0 },
}
local EDGE_TARGET = {}
for _, e in ipairs(EDGE_CVARS) do EDGE_TARGET[e[1]] = e[2] end

local function restoreEdge()
    for cv, b in pairs(st.edge.base) do game.setCvar(cv, b, true) end
    st.edge.base, st.edge.applied = {}, false
end

local function applyEdgeFix(watchdog)
    local s = curveSetting()
    local partial = type(s) == "number" and s > 0 and s < 1 and st.mapKnown and (st.base.curve or 0) > 0
    if partial and settings.effective("curve.edgeFix") == "on" then
        if not st.edge.applied then
            local parts = {}
            for _, e in ipairs(EDGE_CVARS) do
                local cv, want = e[1], e[2]
                local b = game.getCvar(cv, true)
                if type(b) == "number" then
                    st.edge.base[cv] = b
                    if b ~= want then game.setCvar(cv, want, true) end
                    parts[#parts + 1] = cv .. " " .. fmt(b) .. "->" .. want
                end
            end
            st.edge.applied = true
            log("curve edge fix on (curve %d%%): %s", math.floor(s * 100 + 0.5), table.concat(parts, ", "))
        elseif watchdog then
            for cv in pairs(st.edge.base) do
                local want = EDGE_TARGET[cv]
                if game.getCvar(cv, true) ~= want then game.setCvar(cv, want, true) end
            end
        end
    elseif st.edge.applied then
        -- back to exactly what the game had (some are 0 by default, e.g. r.InstanceCulling.OcclusionCull);
        -- bases are only recorded while the fix is not applied, so they never hold our own values
        restoreEdge()
        log("curve edge fix off: culling restored")
    end
end

-- ---------------------------------------------------------------- public

-- Apply everything now (after a settings change).
function M.applyAll()
    if not game.ready() then return end
    applyMpc()
    st.fogLogged = false
    applyWeatherFog()
    applyFog()
    applyFogParams()
    st.dof.logged = false
    applyDof()
    for _, def in ipairs(settings.DEFS) do
        if def.kind == "cvar" then applyCvar(def, false) end
    end
    applyDt(false)
    applyNoCull(false)
    applyLandscapeDetail(false)
    applyEdgeFix(false)
    applyFov()
end

function M.tick()
    st.frame = st.frame + 1
    local dt = game.deltaSeconds()
    if type(dt) == "number" and dt > 0 then st.time = st.time + dt end

    -- Patch DT_FieldMap as early as possible (before the game's startup code reads it), and keep it patched
    -- after garbage-collection reloads. Needs no player controller.
    if st.frame <= 3 or st.frame % 30 == 15 then applyDt(false) end

    if not game.ready() then return end

    if st.frame % 20 == 0 then
        local w = game.worldName()
        if w and w ~= st.world then onWorldChange(w) end
        if st.captureAt and st.time >= st.captureAt then captureBases() end
    end

    applyFog() -- every frame (cheap: cached components, a handful of blendables)
    applyFogParams() -- every frame (only works when a fog option is set; catches fresh fog MIDs within a frame)
    applyFov() -- every frame (one property read; re-offsets when the game changes its own FOV)

    if st.frame % 30 == 0 then
        if checkMarathon() then applyEdgeFix(false) end
        applyMpc()
        applyEdgeFix(true)
        applyWeatherFog()
        applyDof()
    end

    if st.ppLogAt and st.time >= st.ppLogAt then
        st.ppLogAt = nil
        pcall(logPostProcess)
    end

    if st.frame % 60 == 0 then
        for _, def in ipairs(settings.DEFS) do
            if def.kind == "cvar" then applyCvar(def, true) end
        end
    end

    if st.frame % 60 == 30 then applyNoCull(true) end
    if st.frame % 60 == 45 then applyLandscapeDetail(true) end
end

return M
