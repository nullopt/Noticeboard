-- Demo values. Roles for Zamorak and Angel of Death come from the owner; the rest are placeholders until the owner supplies the real list.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- head: an NPC whose chat head shows the boss (NPC.csv), drawn before the boss's name on a card:
--   AMASCUT_BOSS_DEFEATED (owner wanted a different Amascut than AMASCUT_BOSS 18879), QUEST_ENDGAME_VORAGO, NATURE_BOSS_SOLAK_FIGHT_END, EGWD_ZAMORAK_BOSS_START, NEX2,
--   BPETS_CROESUS. Sanctum of Rebirth has none: JMOD_NAKATRA and RAID_REBIRTH1_SLAYER_MASTER_BOSS drew no head on
--   Beta, so it shows its trophy.
-- headDistance: optional camera distance for a head that is smaller or larger than most (view/theme default).
-- headAnim: optional idle animation for the head (view/theme default); false keeps the NPC's own idle.
-- icon: fallback when there is no head, the boss's house trophy item (Obj.csv ..._TROPHY_BOSS_*).
Bosses.list = {
    { id = "amascut", name = "Amascut", head = 17207, headDistance = 4500, headAnim = false, icon = 63084, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "DPS" } },
    { id = "vorago", name = "Vorago", head = 23864, icon = 63101, modes = { "Normal", "Hard" }, maxSize = 7, roles = { "Base tank", "Bomb tank", "DPS" } },
    { id = "solak", name = "Solak", head = 25511, headDistance = 4000, icon = 63095, modes = { "Normal" }, maxSize = 7, roles = { "Base tank", "DPS" } },
    { id = "zamorak", name = "Zamorak", head = 23164, icon = 63081, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "Witcher", "DPS" } },
    { id = "aod", name = "Angel of Death", head = 24004, icon = 63088, modes = { "Normal" }, maxSize = 7,
      roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" } },
    { id = "croesus", name = "Croesus", head = 28463, icon = 63047, modes = { "Normal" }, maxSize = 4, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" } },
    { id = "sanctum", name = "Sanctum of Rebirth", icon = 63791, modes = { "Normal", "Hard" }, maxSize = 4, roles = { "DPS" } },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

return Bosses
