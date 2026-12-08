-- Demo values. Roles for Zamorak and Angel of Death come from the owner; the rest are placeholders until the owner supplies the real list.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- head: an NPC whose chat head shows the boss (NPC.csv), drawn before the boss's name on a card:
--   QUEST_AMASCUT_AVATAR (AMASCUT_BOSS was not wanted; AMASCUT_BOSS_DEFEATED's head animates), QUEST_ENDGAME_VORAGO, NATURE_BOSS_SOLAK_FIGHT_END, EGWD_ZAMORAK_BOSS_START, NEX2,
--   BPETS_CROESUS, BPETS_RAID_REBIRTH1 (Sanctum's pet; JMOD_NAKATRA and RAID_REBIRTH1_SLAYER_MASTER_BOSS drew no head).
-- body: an NPC drawn whole, with the camera raised by bodyOffset (world units) to its head, when no NPC of the
--   boss has a chat head. headDistance sets its camera distance too.
-- headDistance: optional camera distance for a head that is smaller or larger than most (view/theme default).
-- icon: fallback when there is no head, the boss's house trophy item (Obj.csv ..._TROPHY_BOSS_*).
Bosses.list = {
    { id = "amascut", name = "Amascut", head = 25317, headDistance = 3200, icon = 63084, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "DPS" } },
    -- TEMP comparison (2026-12-08): Vorago shows Nakatra's trophy (option 3). Real: head = 23864, icon = 63101.
    { id = "vorago", name = "Vorago", icon = 63793, modes = { "Normal", "Hard" }, maxSize = 7, roles = { "Base tank", "Bomb tank", "DPS" } },
    -- TEMP comparison (2026-12-08): Solak shows Vermyx's head, RAID_REBIRTH1_WYRM_BOSS (option 2). Real: head = 25511.
    { id = "solak", name = "Solak", head = 31098, headDistance = 1500, icon = 63095, modes = { "Normal" }, maxSize = 7, roles = { "Base tank", "DPS" } },
    { id = "zamorak", name = "Zamorak", head = 23164, icon = 63081, modes = { "Normal" }, maxSize = 5, roles = { "Base tank", "Witcher", "DPS" } },
    { id = "aod", name = "Angel of Death", head = 24004, icon = 63088, modes = { "Normal" }, maxSize = 7,
      roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" } },
    { id = "croesus", name = "Croesus", head = 28463, icon = 63047, modes = { "Normal" }, maxSize = 4, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" } },
    -- Sanctum of Rebirth (option 1): Nakatra, RAID_REBIRTH1_SLAYER_MASTER_BOSS, drawn whole and framed on her head.
    { id = "sanctum", name = "Sanctum of Rebirth", body = 31103, bodyOffset = -200, headDistance = 1000, icon = 63793, modes = { "Normal", "Hard" }, maxSize = 4, roles = { "DPS" } },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

return Bosses
