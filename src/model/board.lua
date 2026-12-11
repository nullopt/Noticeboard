-- The board's filters and its order: best matches first.
local Check = require("model/check")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")

local Board = {}

local function hasOpenRole(notice, role)
    for _, open in ipairs(Notice.OpenRoles(notice)) do
        if open == role or open == Bosses.ANY_ROLE then return true end
    end
    return false
end

local function inRegion(notice, region)
    local world = Worlds.Get(notice.world)
    return world ~= nil and Worlds.Region(world) == region
end

local function matches(notice, filters, values)
    if filters.boss and notice.boss ~= filters.boss then return false end
    if filters.purpose and notice.purpose ~= filters.purpose then return false end
    if filters.role and not hasOpenRole(notice, filters.role) then return false end
    if filters.region and not inRegion(notice, filters.region) then return false end
    if filters.qualifyOnly then
        local _, tone = Check.Verdict(Check.All(notice, values))
        if tone ~= "good" then return false end
    end
    return true
end

function Board.Filter(notices, filters, values)
    local out = {}
    for _, notice in ipairs(notices) do
        if matches(notice, filters, values) then out[#out + 1] = notice end
    end
    return out
end

-- firstId: the notice I host or the group I am in, which goes first whatever its match.
function Board.Sort(notices, values, firstId)
    local keyed = {}
    for i, notice in ipairs(notices) do
        local summary = Check.All(notice, values)
        local _, tone = Check.Verdict(summary)
        keyed[i] = { notice = notice, first = firstId ~= nil and notice.id == firstId, good = tone == "good",
                     missed = summary.missed, index = i,
                     free = #notice.seats - Notice.Filled(notice) }
    end
    -- Within a match level, the groups nearest full and then the oldest come first, so they fill first.
    table.sort(keyed, function(a, b)
        if a.first ~= b.first then return a.first end
        if a.good ~= b.good then return a.good end
        if a.missed ~= b.missed then return a.missed < b.missed end
        if a.free ~= b.free then return a.free < b.free end
        if a.notice.postedAt ~= b.notice.postedAt then return a.notice.postedAt < b.notice.postedAt end
        return a.index < b.index
    end)
    local out = {}
    for i, k in ipairs(keyed) do out[i] = k.notice end
    return out
end

return Board
