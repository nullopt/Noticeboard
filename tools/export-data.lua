-- Writes the plugin's fixed lists (bosses with their mass sizes and combat tasks, worlds, skills, purposes, loot rules, presets) as JSON for the server.
-- Usage (from repo root): lua tools/export-data.lua > ../noticeboard-server/internal/gamedata/data.json
package.path = "src/?.lua;" .. package.path

-- The boss list reads id.Obj.* for icons when it loads; the export needs no icons, so every lookup gives 0.
id = { Obj = setmetatable({}, { __index = function() return 0 end }) }

local Bosses = require("data/bosses")
local Worlds = require("data/worlds")
local Choices = require("data/choices")
local Presets = require("data/presets")
local Achievements = require("data/achievements")

local Export = {}

local function ids(list)
    local out = {}
    for i, entry in ipairs(list) do out[i] = entry.id end
    return out
end

function Export.Build()
    local bosses, worlds, presets = {}, {}, {}
    for i, b in ipairs(Bosses.list) do
        local tasks = {}
        for j, a in ipairs(Achievements.ForBoss(b.id)) do tasks[j] = a.id end
        bosses[i] = { id = b.id, name = b.name, modes = b.modes, maxSize = b.maxSize, massSize = b.massSize, roles = b.roles,
                      achievements = tasks }
    end
    for i, w in ipairs(Worlds) do worlds[i] = w.world end
    for i, p in ipairs(Presets.list) do
        presets[i] = { id = p.id, hostOnly = p.hostOnly == true, takesNumber = p.takesNumber == true, status = p.status or "" }
    end
    return {
        anyRole = Bosses.ANY_ROLE,
        massKeySeats = Bosses.MASS_KEY_SEATS,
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
        '"massKeySeats":' .. string.format("%d", d.massKeySeats) .. ",",
        '"bosses":' .. lines(d.bosses, function(b)
            local ids = {}
            for j, n in ipairs(b.achievements) do ids[j] = string.format("%d", n) end
            return string.format('{"id":%s,"name":%s,"modes":%s,"maxSize":%d,"massSize":%d,"roles":%s,"achievements":[%s]}',
                str(b.id), str(b.name), strings(b.modes), b.maxSize, b.massSize, strings(b.roles), table.concat(ids, ","))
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
