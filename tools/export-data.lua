-- Writes the plugin's fixed lists (bosses, worlds, skills, purposes, loot rules, presets) as JSON for the server.
-- Usage (from repo root): lua tools/export-data.lua > ../noticeboard-server/internal/gamedata/data.json
package.path = "src/?.lua;" .. package.path

local Bosses = require("data/bosses")
local Worlds = require("data/worlds")
local Choices = require("data/choices")
local Presets = require("data/presets")

local Export = {}

local function ids(list)
    local out = {}
    for i, entry in ipairs(list) do out[i] = entry.id end
    return out
end

function Export.Build()
    local bosses, worlds, presets = {}, {}, {}
    for i, b in ipairs(Bosses.list) do
        bosses[i] = { id = b.id, name = b.name, modes = b.modes, maxSize = b.maxSize, roles = b.roles }
    end
    for i, w in ipairs(Worlds) do worlds[i] = w.world end
    for i, p in ipairs(Presets.list) do
        presets[i] = { id = p.id, hostOnly = p.hostOnly == true, takesNumber = p.takesNumber == true, status = p.status or "" }
    end
    return {
        anyRole = Bosses.ANY_ROLE,
        bosses = bosses,
        worlds = worlds,
        skills = Choices.SKILLS,
        purposes = ids(Choices.PURPOSES),
        loot = ids(Choices.LOOT),
        presets = presets,
    }
end

local function str(s)
    return '"' .. s:gsub('[%c"\\]', function(c)
        if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
        return string.format("\\u%04x", c:byte())
    end) .. '"'
end

local function strings(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = str(s) end
    return "[" .. table.concat(out, ",") .. "]"
end

local function lines(list, encode)
    local out = {}
    for i, entry in ipairs(list) do out[i] = encode(entry) end
    return "[\n" .. table.concat(out, ",\n") .. "\n]"
end

function Export.Json()
    local d = Export.Build()
    return table.concat({
        "{",
        '"anyRole":' .. str(d.anyRole) .. ",",
        '"bosses":' .. lines(d.bosses, function(b)
            return string.format('{"id":%s,"name":%s,"modes":%s,"maxSize":%d,"roles":%s}',
                str(b.id), str(b.name), strings(b.modes), b.maxSize, strings(b.roles))
        end) .. ",",
        '"worlds":' .. lines(d.worlds, function(n) return string.format("%d", n) end) .. ",",
        '"skills":' .. lines(d.skills, str) .. ",",
        '"purposes":' .. lines(d.purposes, str) .. ",",
        '"loot":' .. lines(d.loot, str) .. ",",
        '"presets":' .. lines(d.presets, function(p)
            return string.format('{"id":%s,"hostOnly":%s,"takesNumber":%s,"status":%s}',
                str(p.id), tostring(p.hostOnly), tostring(p.takesNumber), str(p.status))
        end),
        "}",
        "",
    }, "\n")
end

if arg and arg[0] and arg[0]:find("export%-data") then io.write(Export.Json()) end

return Export
