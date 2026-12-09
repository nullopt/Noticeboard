-- Requirement labels, checks against a player's values, and the verdict lines built from them.
-- A value the player has not shared, or the plugin cannot read, is "unchecked": never met, never missed.
local Format = require("model/format")
local Bosses = require("data/bosses")

local Check = {}

function Check.Label(req)
    if req.type == "level" then return req.min .. " " .. req.skill end
    if req.type == "kills" then return Format.Number(req.min) .. "+ kills" end
    if req.type == "time" then return "Under " .. Format.Duration(req.max) end
    if req.type == "points" then return Format.Number(req.min) .. "+ achievement points" end
    if req.type == "gear" then return "Tier " .. req.tier .. " " .. string.lower(req.slot) end
    return tostring(req.type)
end

local function field(values, name, key)
    local t = values[name]
    if type(t) ~= "table" then return nil end
    return t[key]
end

-- statKey: the name the group's kill count and best time go under (Bosses.StatKey).
local function haveFor(req, values, statKey)
    if req.type == "level" then return field(values, "levels", req.skill) end
    if req.type == "kills" then return field(values, "kills", statKey) end
    if req.type == "time" then return field(values, "times", statKey) end
    if req.type == "points" then return values.points end
    if req.type == "gear" then return field(values, "gear", req.slot) end
    return nil
end

local function isMet(req, have)
    if req.type == "time" then return have < req.max end
    if req.type == "gear" then return have >= req.tier end
    return have >= req.min
end

function Check.One(req, values, statKey)
    local have = haveFor(req, values, statKey)
    if have == nil then return { req = req, state = "unchecked" } end
    return { req = req, state = isMet(req, have) and "met" or "missed", have = have }
end

function Check.All(notice, values)
    local summary = { results = {}, met = 0, missed = 0, unchecked = 0, total = 0 }
    local statKey = Bosses.StatKey(notice.boss, notice.mode)
    for i, req in ipairs(notice.requirements or {}) do
        local result = Check.One(req, values, statKey)
        summary.results[i] = result
        summary[result.state] = summary[result.state] + 1
        summary.total = summary.total + 1
    end
    return summary
end

function Check.Verdict(summary)
    if summary.total == 0 then return "No requirements", "good" end
    if summary.missed > 0 then
        local tone = summary.missed == 1 and "warn" or "bad"
        return "Missing " .. summary.missed .. " of " .. summary.total, tone
    end
    if summary.unchecked > 0 then
        return summary.met .. " met, " .. summary.unchecked .. " not checked", "warn"
    end
    return "You qualify", "good"
end

function Check.HaveText(result)
    if result.state == "unchecked" then return "not checked" end
    local req = result.req
    if req.type == "time" then return Format.Duration(result.have) end
    if req.type == "gear" then return "Tier " .. result.have end
    return Format.Number(result.have)
end

function Check.HostLine(summary)
    if summary.total == 0 then return "No requirements", "good" end
    local gaps = {}
    for _, result in ipairs(summary.results) do
        if result.state == "missed" then
            gaps[#gaps + 1] = Check.Label(result.req) .. " (has " .. Check.HaveText(result) .. ")"
        elseif result.state == "unchecked" then
            gaps[#gaps + 1] = Check.Label(result.req) .. " (not checked)"
        end
    end
    if #gaps == 0 then return "Meets all " .. summary.total, "good" end
    return "Missing: " .. table.concat(gaps, ", "), "warn"
end

return Check
