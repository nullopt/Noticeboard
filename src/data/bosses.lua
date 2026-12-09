-- Demo values. Roles for Zamorak and Angel of Death come from the owner; the rest are placeholders until the owner supplies the real list.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- A card shows the boss's picture, resources/boss_<id>.png (made by tools/make-boss-icons.py), before its name.
-- icon: fallback when the client has not loaded the picture, the boss's house trophy item (Obj.csv ..._TROPHY_BOSS_*),
--   or for the Sanctum, Roar of Awakening, Nakatra's wand (MAGIC_DEVOURER_WAND_T95).
Bosses.list = {
    { id = "amascut", name = "Amascut", icon = 63084, maxSize = 5, roles = { "Base tank", "DPS" },
      modes = { "Normal", "Enrage 100%", "Enrage 500%", "Enrage 750%", "Enrage 1000%", "Enrage 2000%", "Enrage 4000%" } },
    { id = "vorago", name = "Vorago", icon = 63101, modes = { "Normal", "Hard" }, maxSize = 7, roles = { "Base tank", "Bomb tank", "DPS" } },
    { id = "solak", name = "Solak", icon = 63095, modes = { "Normal" }, maxSize = 7, roles = { "Base tank", "DPS" } },
    { id = "zamorak", name = "Zamorak", icon = 63081, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "Witcher", "DPS" } },
    { id = "aod", name = "Angel of Death", icon = 63088, modes = { "Normal" }, maxSize = 7,
      roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" } },
    { id = "croesus", name = "Croesus", icon = 63047, modes = { "Normal" }, maxSize = 4, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" } },
    { id = "sanctum", name = "Sanctum of Rebirth", icon = 57162, modes = { "Normal", "Hard" }, maxSize = 4, roles = { "DPS" } },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

return Bosses
