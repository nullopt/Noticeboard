local Worlds = require("model/worlds")
local T = {}
function T.known_world() assert(Worlds.Get(84).location == "UK") end
function T.unknown_world() assert(Worlds.Get(999) == nil); assert(Worlds.CardLabel(999) == "World 999") end
function T.card_label() assert(Worlds.CardLabel(84) == "World 84 - UK"); assert(Worlds.CardLabel(1) == "World 1 - US East") end
function T.dropdown_label()
    assert(Worlds.Label(Worlds.Get(68)) == "68 - UK - Group Bossing")
    assert(Worlds.Label(Worlds.Get(4)) == "4 - Canada")
    assert(Worlds.Label(Worlds.Get(3)) == "3 - US West - Trade - Free (free)")
end
function T.regions()
    assert(Worlds.Region(Worlds.Get(78)) == "North America")   -- Mexico
    assert(Worlds.Region(Worlds.Get(12)) == "Oceania")         -- New Zealand
    assert(Worlds.Region(Worlds.Get(47)) == "Portuguese")
    assert(Worlds.Region(Worlds.Get(28)) == "Europe")          -- Poland
end
function T.labels_are_ascii()
    for _, e in ipairs(Worlds.Entries()) do assert(not e.label:find("[\128-\255]"), e.label) end
end
function T.entries_cover_every_world() assert(#Worlds.Entries() == 140) end
function T.beta_worlds() assert(Worlds.Label(Worlds.Get(205)) == "205 - UK - Beta" and Worlds.Label(Worlds.Get(203)) == "203 - Germany - Beta (free)") end
function T.short_label() assert(Worlds.ShortLabel(84) == "84 - UK" and Worlds.ShortLabel(999) == "999" and Worlds.ShortLabel(nil) == "?") end
return T
