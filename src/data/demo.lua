-- Demo state: the board, the player and the groups shown before there is a server.
-- Only model/session reads this file.
local Demo = {}

Demo.now = 29938826 -- Thursday 20:26 game time

-- A snapshot of gear when applying (model/loadout shape): the owner's melee/range Amascut preset, as logged on
-- Beta (2026-12-09). Worn: Vorkath T92 head, body, legs and boots, flawless cape, ornate hydrix amulet,
-- augmented shadow Zamorak bow (two-handed, so no off-hand), enhanced gloves, Rex king's archer ring, black
-- Pernix quiver, a book in the pocket. Pack: melee switch (keris, Leng, Ful sword, havoc set, ring, gloves),
-- hydrix amulets, Pernix quivers, potions, brews, jellyfish, vulnerability bombs, rune pouches, nexus.
local function loadout()
    local function item(id, count) return { id = id, count = count or 1 } end
    local pack = { item(58328), item(52057), item(49052), item(49079), item(51067), item(51071), item(51065),
        item(53375), item(52543), item(49095), item(28227), item(28227), item(52532), item(52581), item(53434),
        item(52030), item(50467), item(42267), item(42267), item(48680), item(36619), item(53436), item(53384),
        item(51470), item(48951, 100), item(52223), item(59360), item(52220) }
    for i = #pack + 1, 28 do pack[i] = false end
    return {
        at = Demo.now - 2,
        pack = pack,
        worn = {
            head = item(56130),
            cape = item(52504),
            neck = item(51073),
            weapon = item(53426),
            body = item(56118),
            legs = item(56136),
            hands = item(52034),
            feet = item(56122),
            ring = item(51468),
            ammo = item(52586),
            pocket = item(52494)
        }
    }
end

Demo.me = {
    name = "You",
    levels = { Necromancy = 99, Prayer = 99, Defence = 99, Magic = 99, Ranged = 120 },
    -- Kill counts and best times go under Bosses.StatKey names: "<boss>:hard" is what a Hard or enrage group asks for.
    -- The session replaces the levels and these three with what the game says.
    kills = { amascut = 1034, ["amascut:hard"] = 1034, vorago = 140, solak = 12, zamorak = 0, aod = 3, croesus = 40, sanctum = 18 },
    times = { amascut = 292, ["amascut:hard"] = 292 },
    points = 1840,
    gear = { Weapon = 100, Armour = 92, Shield = 90 },
    loadout = loadout(),
}

local function level(skill, min) return { type = "level", skill = skill, min = min } end
local function kills(min) return { type = "kills", min = min } end
local function points(min) return { type = "points", min = min } end
local function gear(slot, tier) return { type = "gear", slot = slot, tier = tier } end
local function time(max) return { type = "time", max = max } end -- best time, in seconds

-- seats: { "Role", "Member" } or { "Role" } for an open seat.
local function notice(n)
    local seats = {}
    for i, s in ipairs(n.seats) do seats[i] = { role = s[1], member = s[2] } end
    return {
        id = n.id,
        boss = n.boss,
        mode = n.mode or "Normal",
        purpose = n.purpose,
        host = n.host,
        seats = seats,
        world = n.world,
        startAt = n.startAt,
        loot = "split",
        requirements = n.requirements,
        autoAccept = n.autoAccept or false,
        postedAt = Demo.now - n.age,
    }
end

Demo.notices = {
    notice({
        id = "n1",
        boss = "amascut",
        mode = "Enrage 1000%",
        purpose = "experienced",
        host = "Harrow",
        world = 84,
        age = 2,
        autoAccept = true,
        seats = { { "Base tank", "Harrow" }, { "DPS", "Tindra" }, { "DPS", "Mossgiant" }, { "DPS" }, { "Any role" } },
        requirements = { level("Ranged", 99), gear("Weapon", 100), kills(200), time(300) }
    }),
    notice({
        id = "n2",
        boss = "vorago",
        purpose = "learner",
        host = "Pellam",
        world = 52,
        age = 4,
        seats = { { "Base tank" }, { "Bomb tank", "Pellam" }, { "DPS", "Orrin" }, { "DPS", "Wickett" }, { "DPS" }, { "DPS" }, { "DPS" } },
        requirements = { level("Magic", 90), gear("Weapon", 90) }
    }),
    notice({
        id = "n3",
        boss = "solak",
        purpose = "experienced",
        host = "Olaf B",
        world = 84,
        age = 6,
        startAt = 29938830,
        seats = { { "Base tank", "Olaf B" }, { "DPS", "Ferrin" }, { "DPS", "Juno" }, { "DPS" }, { "DPS" } },
        requirements = { level("Prayer", 95), kills(50), gear("Armour", 92) }
    }),
    notice({
        id = "n4",
        boss = "zamorak",
        purpose = "learner",
        host = "Marrow",
        world = 68,
        age = 9,
        seats = { { "Base tank", "Marrow" }, { "Witcher", "Tansy" }, { "Any role" }, { "Any role" }, { "Any role" } },
        requirements = {}
    }),
    notice({
        id = "n5",
        boss = "aod",
        purpose = "speed",
        host = "Vex",
        world = 52,
        age = 11,
        seats = { { "Base tank" }, { "Hammer", "Vex" }, { "Umbra", "Corbin" }, { "Glacies", "Ashby" }, { "Cruor", "Lune" },
            { "Fumus",    "Rook" }, { "DPS" } },
        requirements = { level("Necromancy", 99), kills(200), points(2000), gear("Weapon", 100) }
    }),
    notice({
        id = "n6",
        boss = "vorago",
        purpose = "achievements",
        host = "Brindle",
        world = 47,
        age = 14,
        startAt = 29941620,
        seats = { { "Base tank", "Brindle" }, { "Bomb tank", "Stagshead" }, { "DPS" }, { "DPS" }, { "DPS" } },
        requirements = { level("Necromancy", 99), kills(100), points(2000), gear("Weapon", 95) }
    }),
    notice({
        id = "n7",
        boss = "croesus",
        purpose = "hunt",
        host = "Dunmore",
        world = 58,
        age = 20,
        seats = { { "Hunter", "Dunmore" }, { "Woodcutting", "Ilsa" }, { "Mining", "Bracken" }, { "Any role" } },
        requirements = { kills(20) }
    }),
    notice({
        id = "n8",
        boss = "sanctum",
        purpose = "experienced",
        host = "Calder",
        world = 84,
        age = 26,
        seats = { { "DPS", "Calder" }, { "DPS", "Wren" }, { "DPS" }, { "DPS" } },
        requirements = { level("Necromancy", 95), kills(10) }
    }),
}

Demo.applications = {
    { id = "a1", noticeId = "n3", role = "DPS", status = "waiting" },
    { id = "a2", noticeId = "n6", role = "DPS", status = "declined" },
}

-- Players who apply to my notice once I pin one.
-- shares: false for an applicant who turned gear sharing off.
local function applicant(id, name, role, amascutKills, shares)
    local levels, kills = {}, {}
    for _, skill in ipairs(require("data/choices").SKILLS) do levels[skill] = 99 end
    local Bosses = require("data/bosses")
    for _, boss in ipairs(Bosses.list) do kills[boss.id], kills[Bosses.StatKey(boss.id, "Hard")] = 61, 61 end
    kills.amascut, kills[Bosses.StatKey("amascut", "Hard")] = amascutKills, amascutKills
    return {
        id = id,
        role = role,
        values = {
            name = name,
            levels = levels,
            kills = kills,
            times = { amascut = 292, ["amascut:hard"] = 292 },
            points = 1840,
            gear = { Weapon = 100, Armour = 92, Shield = 90 },
            loadout = shares ~= false and loadout() or nil,
        }
    }
end

Demo.applicants = {
    applicant("p1", "Mossgiant", "DPS", 412),
    applicant("p2", "Quillon", "DPS", 4),
    applicant("p3", "Sedge", "Any role", 230, false),
}

-- The party I join when I open the n1 party. Message times are minutes relative to Demo.now.
Demo.party = {
    noticeId = "n1",
    statuses = { Harrow = "Ready", Tindra = "Ready", Mossgiant = "5 minutes", You = "Not ready" },
    messages = {
        { at = -2, from = "Harrow",    preset = "hop",   number = 84 },
        { at = -2, from = "Harrow",    preset = "fc" },
        { at = -1, from = "Tindra",    preset = "ready" },
        { at = -1, from = "Mossgiant", preset = "need5" },
        { at = 0,  from = "Harrow",    preset = "invite" },
    },
}

return Demo
