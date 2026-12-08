-- Demo values. Roles for Zamorak and Angel of Death come from the owner; the rest are placeholders until the owner supplies the real list.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- icon: the boss's house trophy item (Obj.csv CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_*), the one set that
-- covers every boss here. Drawn as a small item sprite before the boss's name on a card.
Bosses.list = {
    { id = "amascut", name = "Amascut", icon = 63084, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "DPS" } },
    { id = "vorago", name = "Vorago", icon = 63101, modes = { "Normal", "Hard" }, maxSize = 7, roles = { "Base tank", "Bomb tank", "DPS" } },
    { id = "solak", name = "Solak", icon = 63095, modes = { "Normal" }, maxSize = 7, roles = { "Base tank", "DPS" } },
    { id = "zamorak", name = "Zamorak", icon = 63081, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "Witcher", "DPS" } },
    { id = "aod", name = "Angel of Death", icon = 63088, modes = { "Normal" }, maxSize = 7,
      roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" } },
    { id = "croesus", name = "Croesus", icon = 63047, modes = { "Normal" }, maxSize = 4, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" } },
    { id = "sanctum", name = "Sanctum of Rebirth", icon = 63791, modes = { "Normal", "Hard" }, maxSize = 4, roles = { "DPS" } },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

return Bosses
