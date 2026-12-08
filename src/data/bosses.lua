-- Demo values. Roles for Zamorak and Angel of Death come from the owner; the rest are placeholders until the owner supplies the real list.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- head: an NPC whose chat head shows the boss (NPC.csv), drawn before the boss's name on a card:
--   QUEST_AMASCUT_AVATAR (AMASCUT_BOSS was not wanted; AMASCUT_BOSS_DEFEATED's head animates), QUEST_ENDGAME_VORAGO, NATURE_BOSS_SOLAK_FIGHT_END, EGWD_ZAMORAK_BOSS_START, NEX2,
--   BPETS_CROESUS.
-- headDistance: optional camera distance for a head that is smaller or larger than most (view/theme default).
-- iconScale: optional size for the icon relative to its box (1 = fills it), centred.
-- icon: fallback when there is no head, the boss's house trophy item (Obj.csv ..._TROPHY_BOSS_*).
Bosses.list = {
    { id = "amascut", name = "Amascut", head = 25317, headDistance = 3200, icon = 63084, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "DPS" } },
    { id = "vorago", name = "Vorago", head = 23864, icon = 63101, modes = { "Normal", "Hard" }, maxSize = 7, roles = { "Base tank", "Bomb tank", "DPS" } },
    { id = "solak", name = "Solak", head = 25511, headDistance = 3400, icon = 63095, modes = { "Normal" }, maxSize = 7, roles = { "Base tank", "DPS" } },
    { id = "zamorak", name = "Zamorak", head = 23164, icon = 63081, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "Witcher", "DPS" } },
    { id = "aod", name = "Angel of Death", head = 24004, icon = 63088, modes = { "Normal" }, maxSize = 7,
      roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" } },
    { id = "croesus", name = "Croesus", head = 28463, icon = 63047, modes = { "Normal" }, maxSize = 4, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" } },
    -- Sanctum of Rebirth: none of its NPCs drew a chat head or body on Beta (Nakatra, Vermyx, its pet), so it shows
    -- Roar of Awakening, Nakatra's wand (MAGIC_DEVOURER_WAND_T95).
    { id = "sanctum", name = "Sanctum of Rebirth", icon = 57162, iconScale = 1.2, modes = { "Normal", "Hard" }, maxSize = 4, roles = { "DPS" } },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

return Bosses
