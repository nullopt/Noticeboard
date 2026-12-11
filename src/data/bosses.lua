-- The bosses a group can be formed for: team sizes, modes, roles, picture and the player variables read for them.
local Bosses = {}

Bosses.ANY_ROLE = "Any role"

-- A mass names roles for its first MASS_KEY_SEATS seats at most; every later seat is "Any role".
Bosses.MASS_KEY_SEATS = 6

-- A card shows the boss's picture, resources/boss_<id>.png, before its name.
-- icon: fallback when the client has not loaded the picture, the boss's house trophy item, or for
--   the Sanctum, Roar of Awakening, Nakatra's wand.
-- maxSize: the usual team size, the limit for every purpose but Mass. massSize: the limit for a Mass, the game's
--   instance limit capped at 50.
-- stats: the player variables (var.VarPlayer) holding the player's kill count and best time in game ticks, and
--   the hard-mode pair where the boss has one. Read on Beta on 2026-12-09. The Sanctum's are its last boss's.
Bosses.list = {
    {
        id = "amascut", name = "Amascut", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_AMASCUT,
        maxSize = 5, massSize = 5, roles = { "Base tank", "DPS" },
        modes = {
            "Normal", "Enrage 100%", "Enrage 500%", "Enrage 750%", "Enrage 1000%", "Enrage 2000%", "Enrage 4000%",
        },
        stats = {
            kills = "BSLAY_KILLS_AMASCUT_BOSS", hardKills = "BSLAY_KILLS_AMASCUT_BOSS_HARDMODE",
            time = "BOSS_INSTANCE_SCORES_AMASCUT_BOSS", hardTime = "BOSS_INSTANCE_SCORES_AMASCUT_BOSS_HARD",
        },
    },
    {
        id = "vorago", name = "Vorago", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_VORAGO,
        modes = { "Normal", "Hard" }, maxSize = 7, massSize = 50, roles = { "Base tank", "Bomb tank", "DPS" },
        stats = {
            kills = "BSLAY_KILLS_VORAGO", hardKills = "BSLAY_KILLS_VORAGO_HARDMODE",
            time = "BOSS_INSTANCE_SCORES_VORAGO", hardTime = "BOSS_INSTANCE_SCORES_VORAGO_HARD",
        },
    },
    {
        id = "solak", name = "Solak", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_SOLAK,
        modes = { "Normal" }, maxSize = 7, massSize = 7, roles = { "Base tank", "DPS" },
        stats = { kills = "BSLAY_KILLS_SOLAK", time = "BOSS_INSTANCE_SCORES_SOLAK" },
    },
    {
        id = "zamorak", name = "Zamorak", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_ZAMORAK,
        modes = { "Normal" }, maxSize = 5, massSize = 5, roles = { "Base tank", "Witcher", "DPS" },
        stats = { kills = "BSLAY_KILLS_EGWD_ZAMORAK_BOSS", time = "BOSS_INSTANCE_SCORES_EGWD_ZAMORAK_BOSS" },
    },
    {
        id = "aod", name = "Angel of Death", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_NEX_V2,
        modes = { "Normal" }, maxSize = 7, massSize = 50,
        roles = { "Base tank", "Hammer", "Umbra", "Glacies", "Cruor", "Fumus", "DPS" },
        stats = { kills = "BSLAY_KILLS_NEX2", time = "BOSS_INSTANCE_SCORES_NEX2" },
    },
    {
        id = "croesus", name = "Croesus", icon = id.Obj.CONSTRUCTION_HOUSE_FURNITURE_TROPHY_BOSS_CROESUS,
        modes = { "Normal" }, maxSize = 4, massSize = 50, roles = { "Hunter", "Woodcutting", "Mining", "Fishing" },
        stats = { kills = "BSLAY_KILLS_EGWD_BIK_BOSS", time = "BOSS_INSTANCE_SCORES_EGWD_BIK_BOSS" },
    },
    {
        id = "sanctum", name = "Sanctum of Rebirth", icon = id.Obj.MAGIC_DEVOURER_WAND_T95,
        modes = { "Normal", "Hard" }, maxSize = 4, massSize = 4, roles = { "DPS" },
        stats = {
            kills = "BSLAY_KILLS_RAID_REBIRTH1_SLAYER_MASTER_BOSS",
            hardKills = "BSLAY_KILLS_RAID_REBIRTH1_SLAYER_MASTER_BOSS_HARDMODE",
            time = "BOSS_INSTANCE_SCORES_RAID_REBIRTH1_SLAYER_MASTER_BOSS",
            hardTime = "BOSS_INSTANCE_SCORES_RAID_REBIRTH1_SLAYER_MASTER_BOSS_HARD",
        },
    },
}

local byId = {}
for _, boss in ipairs(Bosses.list) do byId[boss.id] = boss end

function Bosses.Get(id)
    return byId[id]
end

-- The boss's name; an ID the table does not know is returned as it is.
function Bosses.Name(id)
    local boss = byId[id]
    return boss and boss.name or tostring(id)
end

-- The most seats a group for this purpose may have.
function Bosses.SizeLimit(boss, purpose)
    if purpose == "mass" then return boss.massSize end
    return boss.maxSize
end

-- The name a player's kill count and best time for a group go under: the boss for a Normal group, and
-- "<boss>:hard" for a Hard or enrage one, which asks for the hard-mode values.
function Bosses.StatKey(id, mode)
    if type(id) ~= "string" then return nil end   -- a notice without a boss (malformed) has nothing to look up
    if mode == nil or mode == "Normal" then return id end
    return id .. ":hard"
end

return Bosses
