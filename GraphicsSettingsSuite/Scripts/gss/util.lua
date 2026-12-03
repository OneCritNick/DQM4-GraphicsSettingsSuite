-- Graphics Settings Suite: small shared helpers (logging, formatting, files, serialization).
local M = {}

M.GAME = "game" -- sentinel value: "leave this to the game"

function M.log(fmt, ...)
    print(string.format("[GSS] " .. fmt .. "\n", ...))
end

function M.fmt(v)
    if v == nil then return "nil" end
    if type(v) == "number" then
        if math.type(v) == "integer" then return tostring(v) end
        return string.format("%.6g", v)
    end
    return tostring(v)
end

function M.readFile(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("a")
    f:close()
    return s
end

function M.writeFile(path, content)
    local f, err = io.open(path, "w")
    if not f then return false, err end
    f:write(content)
    f:close()
    return true
end

-- Load a Lua data file ("return { ... }") in an empty sandbox.
function M.loadData(path)
    local chunk, err = loadfile(path, "t", {})
    if not chunk then return nil, err end
    local ok, res = pcall(chunk)
    if not ok then return nil, res end
    if type(res) ~= "table" then return nil, "file did not return a table" end
    return res
end

local function isIdent(k) return type(k) == "string" and k:match("^[%a_][%w_]*$") ~= nil end

local function serialize(v, indent)
    indent = indent or ""
    local t = type(v)
    if t == "string" then return string.format("%q", v) end
    if t == "number" then return M.fmt(v) end
    if t == "boolean" or t == "nil" then return tostring(v) end
    if t ~= "table" then return "nil" end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) == type(b) then return a < b end
        return type(a) == "number"
    end)
    if #keys == 0 then return "{}" end
    local inner = indent .. "    "
    local parts = {}
    for _, k in ipairs(keys) do
        local key = isIdent(k) and k or ("[" .. serialize(k) .. "]")
        parts[#parts + 1] = inner .. key .. " = " .. serialize(v[k], inner) .. ","
    end
    return "{\n" .. table.concat(parts, "\n") .. "\n" .. indent .. "}"
end
M.serialize = serialize

-- Directory of this mod (with trailing slash). The process working directory is Binaries/Win64,
-- so the usual location is "ue4ss/Mods/GraphicsSettingsSuite/".
function M.findModDir()
    local candidates = { "ue4ss/Mods/GraphicsSettingsSuite/", "Mods/GraphicsSettingsSuite/", "../Mods/GraphicsSettingsSuite/", "./" }
    for _, dir in ipairs(candidates) do
        local f = io.open(dir .. "presets.lua", "r")
        if f then
            f:close()
            return dir
        end
    end
    return candidates[1]
end

function M.clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end

return M
