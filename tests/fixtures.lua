-- Server-shaped test data. It carries the demo's boards, groups and player (data/demo.lua goes away), and every
-- function returns a new table, so a test can edit what it gets.
local Choices = require("data/choices")

local Fixtures = {}

Fixtures.NOW = 29938826
local NOW = Fixtures.NOW

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- "p_" .. the name in lower case without spaces.
local function playerId(name) return "p_" .. string.lower((string.gsub(name, " ", ""))) end
local function ref(name) return { id = playerId(name), name = name } end

local function level(skill, min) return { type = "level", skill = skill, min = min } end
local function kills(min) return { type = "kills", min = min } end
local function points(min) return { type = "points", min = min } end
local function gear(slot, tier) return { type = "gear", slot = slot, tier = tier } end
local function time(max) return { type = "time", max = max } end

-- seats: { "Role", "Member" } or { "Role" } for an open seat. age: minutes since posting.
local NOTICES = {
    { id = "n1", boss = "amascut", mode = "Enrage 1000%", purpose = "experienced", host = "Harrow", world = 84, age = 2,
      autoAccept = true,
      seats = { { "Base tank", "Harrow" }, { "DPS", "Tindra" }, { "DPS", "Mossgiant" }, { "DPS" }, { "Any role" } },
      requirements = { level("Ranged", 99), gear("Weapon", 100), kills(200), time(300) } },
    { id = "n2", boss = "vorago", purpose = "learner", host = "Pellam", world = 52, age = 4,
      seats = { { "Base tank" }, { "Bomb tank", "Pellam" }, { "DPS", "Orrin" }, { "DPS", "Wickett" }, { "DPS" }, { "DPS" }, { "DPS" } },
      requirements = { level("Magic", 90), gear("Weapon", 90) } },
    { id = "n3", boss = "solak", purpose = "experienced", host = "Olaf B", world = 84, age = 6, startAt = 29938830,
      seats = { { "Base tank", "Olaf B" }, { "DPS", "Ferrin" }, { "DPS", "Juno" }, { "DPS" }, { "DPS" } },
      requirements = { level("Prayer", 95), kills(50), gear("Armour", 92) } },
    { id = "n4", boss = "zamorak", purpose = "learner", host = "Marrow", world = 68, age = 9,
      seats = { { "Base tank", "Marrow" }, { "Witcher", "Tansy" }, { "Any role" }, { "Any role" }, { "Any role" } },
      requirements = {} },
    { id = "n5", boss = "aod", purpose = "speed", host = "Vex", world = 52, age = 11,
      seats = { { "Base tank" }, { "Hammer", "Vex" }, { "Umbra", "Corbin" }, { "Glacies", "Ashby" }, { "Cruor", "Lune" },
          { "Fumus", "Rook" }, { "DPS" } },
      requirements = { level("Necromancy", 99), kills(200), points(2000), gear("Weapon", 100) } },
    { id = "n6", boss = "vorago", purpose = "achievements", host = "Brindle", world = 47, age = 14, startAt = 29941620,
      seats = { { "Base tank", "Brindle" }, { "Bomb tank", "Stagshead" }, { "DPS" }, { "DPS" }, { "DPS" } },
      requirements = { level("Necromancy", 99), kills(100), points(2000), gear("Weapon", 95) } },
    { id = "n7", boss = "croesus", purpose = "hunt", host = "Dunmore", world = 58, age = 20,
      seats = { { "Hunter", "Dunmore" }, { "Woodcutting", "Ilsa" }, { "Mining", "Bracken" }, { "Any role" } },
      requirements = { kills(20) } },
    { id = "n8", boss = "sanctum", purpose = "experienced", host = "Calder", world = 84, age = 26,
      seats = { { "DPS", "Calder" }, { "DPS", "Wren" }, { "DPS" }, { "DPS" } },
      requirements = { level("Necromancy", 95), kills(10) } },
}

local function boardNotice(n)
    local seats = {}
    for i, s in ipairs(n.seats) do seats[i] = { role = s[1], taken = s[2] ~= nil } end
    local postedAt = NOW - n.age
    return {
        id = n.id, boss = n.boss, mode = n.mode or "Normal", purpose = n.purpose, host = ref(n.host), seats = seats,
        world = n.world, startAt = n.startAt or postedAt, postedAt = postedAt, loot = "split",
        requirements = copy(n.requirements), autoAccept = n.autoAccept or false, version = 1,
    }
end

local function find(noticeId)
    for _, n in ipairs(NOTICES) do
        if n.id == noticeId then return n end
    end
    error("no fixture notice " .. tostring(noticeId))
end

function Fixtures.board()
    local list = {}
    for i, n in ipairs(NOTICES) do list[i] = boardNotice(n) end
    return { now = NOW, nextPollSeconds = 20, total = #list, notices = list }
end

-- A Party for the notice. parts.seat = N puts the player in seat N; other keys replace fields.
function Fixtures.party(noticeId, role, parts)
    parts = parts or {}
    local n = find(noticeId)
    local b = boardNotice(n)
    local seats = {}
    for i, s in ipairs(n.seats) do
        local member = nil
        if s[2] then member = { id = playerId(s[2]), name = s[2], status = "Not ready", away = false } end
        seats[i] = { role = s[1], member = member }
    end
    if parts.seat then
        seats[parts.seat].member = { id = "p_me", name = "You", status = "Not ready", away = false }
    end
    local party = {
        id = b.id, boss = b.boss, mode = b.mode, purpose = b.purpose, host = b.host, world = b.world, startAt = b.startAt,
        postedAt = b.postedAt, loot = b.loot, requirements = b.requirements, autoAccept = b.autoAccept, role = role,
        state = "open", version = 1, seats = seats, messages = {}, allReady = false,
    }
    for k, v in pairs(parts) do
        if k ~= "seat" then party[k] = copy(v) end
    end
    return party
end

-- at defaults to NOW.
function Fixtures.message(seq, fromName, preset, number, at)
    return { seq = seq, at = at or NOW, from = ref(fromName), preset = preset, number = number }
end

-- The demo group's chat, with the demo's times: two minutes ago, a minute ago, now.
function Fixtures.demoMessages()
    return {
        Fixtures.message(1, "Harrow", "hop", 84, NOW - 2),
        Fixtures.message(2, "Harrow", "fc", nil, NOW - 2),
        Fixtures.message(3, "Tindra", "ready", nil, NOW - 1),
        Fixtures.message(4, "Mossgiant", "need5", nil, NOW - 1),
        Fixtures.message(5, "Harrow", "invite", nil, NOW),
    }
end

function Fixtures.applicant(id, name, role, parts)
    local a = {
        id = id, player = ref(name), role = role, away = false, meetsAll = false, nameShared = false, hasLoadout = false,
        values = { levels = {} },
    }
    for k, v in pairs(parts or {}) do a[k] = copy(v) end
    return a
end

function Fixtures.application(id, noticeId, role, status)
    return { id = id, role = role, status = status, reason = "", needsValues = false, notice = boardNotice(find(noticeId)) }
end

function Fixtures.sync(parts)
    local s = {
        cursor = "b.1", boot = "b", now = NOW, nextPollSeconds = 0, me = { id = "p_me", name = "You" },
        notice = nil, applicants = {}, applications = {}, ended = nil,
    }
    for k, v in pairs(parts or {}) do s[k] = copy(v) end
    return s
end

function Fixtures.me()
    local levels = {}
    for _, skill in ipairs(Choices.SKILLS) do levels[skill] = 1 end
    levels.Necromancy, levels.Prayer, levels.Defence, levels.Magic, levels.Ranged = 99, 99, 99, 99, 120
    return {
        name = "You",
        levels = levels,
        kills = { amascut = 1034, ["amascut:hard"] = 1034, vorago = 140, solak = 12, zamorak = 0, aod = 3, croesus = 40, sanctum = 18 },
        times = { amascut = 292, ["amascut:hard"] = 292 },
        points = 1840,
        gear = { Weapon = 100, Armour = 92, Shield = 90 },
    }
end

-- The demo's gear snapshot: the owner's melee/range Amascut preset, as logged on Beta (2026-12-09).
function Fixtures.loadout()
    local function item(id, count) return { id = id, count = count or 1 } end
    local pack = { item(58328), item(52057), item(49052), item(49079), item(51067), item(51071), item(51065),
        item(53375), item(52543), item(49095), item(28227), item(28227), item(52532), item(52581), item(53434),
        item(52030), item(50467), item(42267), item(42267), item(48680), item(36619), item(53436), item(53384),
        item(51470), item(48951, 100), item(52223), item(59360), item(52220) }
    for i = #pack + 1, 28 do pack[i] = false end
    return {
        at = NOW - 2,
        pack = pack,
        worn = {
            head = item(56130), cape = item(52504), neck = item(51073), weapon = item(53426), body = item(56118),
            legs = item(56136), hands = item(52034), feet = item(56122), ring = item(51468), ammo = item(52586),
            pocket = item(52494),
        },
    }
end

return Fixtures
