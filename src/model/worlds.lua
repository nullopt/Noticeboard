-- World lookup, labels and regions, from the world list in data/worlds.
local List = require("data/worlds")

local Worlds = {}

Worlds.REGIONS = { "North America", "Europe", "Oceania", "Portuguese", "French", "German" }

local byNumber = {}
for _, w in ipairs(List) do byNumber[w.world] = w end

-- Locations shown shorter, or in plain ASCII words, on cards and in the drop-down.
local SHORT = {
    ["United States (East Coast 1)"] = "US East",
    ["United States (West Coast)"] = "US West",
    ["Portugu\195\170s"] = "Portuguese",
    ["Fran\195\167ais"] = "French",
    ["Deutsch"] = "German",
}

local REGION = {
    ["United States (East Coast 1)"] = "North America",
    ["United States (West Coast)"] = "North America",
    ["Canada"] = "North America",
    ["Mexico"] = "North America",
    ["Australia"] = "Oceania",
    ["New Zealand"] = "Oceania",
    ["Portugu\195\170s"] = "Portuguese",
    ["Fran\195\167ais"] = "French",
    ["Deutsch"] = "German",
}

function Worlds.Get(number)
    return byNumber[number]
end

function Worlds.ShortLocation(world)
    return SHORT[world.location] or world.location
end

function Worlds.Region(world)
    return REGION[world.location] or "Europe"
end

function Worlds.CardLabel(number)
    local world = byNumber[number]
    if not world then return "World " .. tostring(number) end
    return "World " .. number .. " - " .. Worlds.ShortLocation(world)
end

-- "84 - UK", the bare number when the world is not in the list, or "?" for no world (a draft's preview).
function Worlds.ShortLabel(number)
    if number == nil then return "?" end
    local world = byNumber[number]
    if not world then return tostring(number) end
    return number .. " - " .. Worlds.ShortLocation(world)
end

function Worlds.Label(world)
    local label = world.world .. " - " .. Worlds.ShortLocation(world)
    if world.activity then label = label .. " - " .. world.activity end
    if not world.members then label = label .. " (free)" end
    return label
end

function Worlds.Entries()
    local entries = {}
    for i, w in ipairs(List) do
        entries[i] = { label = Worlds.Label(w), id = w.world, order = w.world }
    end
    return entries
end

return Worlds
