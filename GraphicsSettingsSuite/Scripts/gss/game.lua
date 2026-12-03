-- Graphics Settings Suite: access to game / engine objects through UE4SS.
local util = require("gss.util")
local UEHelpers = require("UEHelpers")

local M = {}

M.MPC_PATH = "/Game/3D/MasterMaterial/ParameterCollection/MPC_Field_Curve.MPC_Field_Curve"
M.FIELDMAP_DT = "/Game/DataTable/Parameter/Field/FieldMap/DT_FieldMap.DT_FieldMap"

local function valid(o) return o ~= nil and o:IsValid() end
M.valid = valid

local cache = {}
function M.obj(path, load)
    if not valid(cache[path]) then
        local o = StaticFindObject(path)
        if not valid(o) and load then
            local ok, l = pcall(LoadAsset, path)
            if ok then o = l end
        end
        cache[path] = valid(o) and o or nil
    end
    return cache[path]
end

local function matLib() return M.obj("/Script/Engine.Default__KismetMaterialLibrary") end
local function sysLib() return M.obj("/Script/Engine.Default__KismetSystemLibrary") end
local function gameplay() return M.obj("/Script/Engine.Default__GameplayStatics") end

local pc
function M.playerController()
    if not valid(pc) then
        pc = UEHelpers.GetPlayerController()
        if not valid(pc) then pc = nil end
    end
    return pc
end

function M.mpc() return M.obj(M.MPC_PATH) end

-- true when the field MPC and a player controller exist (i.e. we are in a playable world)
function M.ready()
    return M.mpc() ~= nil and M.playerController() ~= nil
end

local names = {}
local function N(s)
    if not names[s] then names[s] = FName(s) end
    return names[s]
end

function M.getParam(name)
    local m, l, c = M.mpc(), matLib(), M.playerController()
    if not (m and l and c) then return nil end
    return l:GetScalarParameterValue(c, m, N(name))
end

function M.setParam(name, v)
    local m, l, c = M.mpc(), matLib(), M.playerController()
    if not (m and l and c) then return false end
    l:SetScalarParameterValue(c, m, N(name), v)
    return true
end

-- Scalar access on any MaterialParameterCollection by path (the curve MPC uses getParam/setParam above).
function M.getParamOf(path, name)
    local m, l, c = M.obj(path), matLib(), M.playerController()
    if not (m and l and c) then return nil end
    return l:GetScalarParameterValue(c, m, N(name))
end

function M.setParamOf(path, name, v)
    local m, l, c = M.obj(path), matLib(), M.playerController()
    if not (m and l and c) then return false end
    l:SetScalarParameterValue(c, m, N(name), v)
    return true
end

-- New MaterialInstanceDynamic from a parent material (or nil).
function M.createMID(parent)
    local l, c = matLib(), M.playerController()
    if not (l and c and valid(parent)) then return nil end
    local ok, mid = pcall(function() return l:CreateDynamicMaterialInstance(c, parent, N("None"), 0) end)
    if ok and valid(mid) then return mid end
    return nil
end

M.N = N

function M.getCvar(name, isInt)
    local s = sysLib()
    if not s then return nil end
    if isInt then return s:GetConsoleVariableIntValue(name) end
    return s:GetConsoleVariableFloatValue(name)
end

function M.setCvar(name, v, isInt)
    local s, c = sysLib(), M.playerController()
    if not (s and c) then return false end
    local cmd = isInt and string.format("%s %d", name, math.floor(v)) or string.format("%s %.6g", name, v)
    s:ExecuteConsoleCommand(c, cmd, c)
    return true
end

-- Run any console command (e.g. "fov 80").
function M.exec(cmd)
    local s, c = sysLib(), M.playerController()
    if not (s and c) then return false end
    s:ExecuteConsoleCommand(c, cmd, c)
    return true
end

function M.deltaSeconds()
    local g, c = gameplay(), M.playerController()
    if not (g and c) then return nil end
    return g:GetWorldDeltaSeconds(c)
end

function M.worldName()
    local c = M.playerController()
    if not c then return nil end
    -- NOTE: never call GetFName()/GetFullName() on an object without IsValid() first. On a null object
    -- UE4SS dereferences the pointer natively (crash, not a Lua error), and pcall cannot catch that.
    local okW, w = pcall(function() return c:GetWorld() end)
    if not (okW and valid(w)) then return nil end
    local ok, n = pcall(function() return w:GetFName():ToString() end)
    return ok and n or nil
end

function M.fieldMapDT() return M.obj(M.FIELDMAP_DT, true) end

-- Reads a DataTable row field; FString/FName values are returned as Lua strings.
function M.rowValue(row, field)
    local ok, v = pcall(function() return row[field] end)
    if not ok then return nil end
    if type(v) == "userdata" then
        local okS, s = pcall(function() return v:ToString() end)
        return okS and s or nil
    end
    return v
end

-- Name of a DataTable's row struct (e.g. "WeatherInfo"), or nil.
function M.rowStructName(dt)
    if not valid(dt) then return nil end
    local ok, n = pcall(function() return dt:GetRowStruct():GetFName():ToString() end)
    return ok and n or nil
end

-- Reflected properties of a row struct: list of { name = "...", type = "ObjectProperty" | ... }.
-- dt:GetRowStruct() only gives an instance wrapper, so the reflection object is looked up by name.
local structCache = {}
function M.structFields(structName)
    if not structName then return {} end
    if structCache[structName] then return structCache[structName] end
    local fields = {}
    for _, pkg in ipairs({ "/Script/Blossom.", "/Script/Engine." }) do
        local st = StaticFindObject(pkg .. structName)
        if valid(st) then
            pcall(function()
                st:ForEachProperty(function(p)
                    local okN, n = pcall(function() return p:GetFName():ToString() end)
                    local okT, t = pcall(function() return p:GetClass():GetFName():ToString() end)
                    if okN then fields[#fields + 1] = { name = n, type = okT and t or "?" } end
                end)
            end)
            break
        end
    end
    structCache[structName] = fields
    return fields
end

-- The DT_FieldMap row whose asset_identifier matches the world name (e.g. PL_wm001_Field_00 -> wm001_Field_00).
function M.fieldMapRowFor(worldName)
    local dt = M.fieldMapDT()
    if not (dt and worldName) then return nil end
    local found
    pcall(function()
        dt:ForEachRow(function(_, row)
            local id = M.rowValue(row, "asset_identifier")
            if type(id) == "string" and id ~= "" and worldName:find(id, 1, true) then
                found = {
                    curved = M.rowValue(row, "is_use_vertex_offset") == true,
                    rim = M.rowValue(row, "landscape_rim_strength"),
                    id = id,
                }
                return true
            end
        end)
    end)
    return found
end

return M
