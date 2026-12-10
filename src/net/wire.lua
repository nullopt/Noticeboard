-- Converts between the server's JSON shapes and the shapes the views draw. Every function returns new tables and
-- changes nothing it was given.
local Json = require("net/json")
local Bosses = require("data/bosses")
local Presets = require("data/presets")
local Loadout = require("model/loadout")

local Wire = {}

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- The fields of a notice the board and a party share.
local function noticeFields(src)
    return {
        id = src.id, boss = src.boss, mode = src.mode, purpose = src.purpose, achievement = src.achievement,
        host = src.host and src.host.name,
        hostId = src.host and src.host.id, world = src.world, startAt = src.startAt, postedAt = src.postedAt,
        loot = src.loot, requirements = copy(src.requirements or {}), autoAccept = src.autoAccept, version = src.version,
    }
end

-- seats: { { role, member = true or nil } }
function Wire.Notice(board)
    local n = noticeFields(board)
    n.seats = {}
    for i, s in ipairs(board.seats or {}) do n.seats[i] = { role = s.role, member = s.taken and true or nil } end
    return n
end

local function messageText(m)
    local preset = Presets.Get(m.preset)
    if preset == nil then return m.preset end
    return Presets.Text(preset, m.number)
end

function Wire.Party(party, myId)
    local n = noticeFields(party)
    n.role, n.state, n.allReady = party.role, party.state, party.allReady
    n.seats = {}
    local members = {}
    local hostId = party.host and party.host.id
    for i, s in ipairs(party.seats or {}) do
        local m = s.member
        n.seats[i] = { role = s.role, member = m and m.name or nil }
        if m then
            members[i] = { role = s.role, name = m.name, id = m.id, status = m.status, away = m.away or false,
                           world = type(m.world) == "number" and m.world or nil, host = m.id == hostId, me = m.id == myId }
        else
            members[i] = { role = s.role, away = false, host = false, me = false }
        end
    end
    local messages = {}
    for i, m in ipairs(party.messages or {}) do
        messages[i] = { seq = m.seq, at = m.at, from = m.from and m.from.name, fromId = m.from and m.from.id,
                        preset = m.preset, number = m.number, text = messageText(m) }
    end
    return { notice = n, members = members, messages = messages }
end

-- statKey: Bosses.StatKey of the notice the applicant applied to; the server holds one kill count and one time
-- per application, and the check looks them up under that name.
function Wire.Applicant(a, statKey)
    local v = a.values or {}
    local values = { name = a.player and a.player.name, levels = copy(v.levels or {}), levelSources = copy(v.levelSources),
                     points = v.points, loadout = copy(v.loadout) }
    if statKey ~= nil then   -- nil: the notice names no boss, so there is nothing to file them under
        if v.kills ~= nil then values.kills = { [statKey] = v.kills } end
        if v.time ~= nil then values.times = { [statKey] = v.time } end
    end
    return { id = a.id, role = a.role, away = a.away, meetsAll = a.meetsAll, nameShared = a.nameShared,
             hasLoadout = a.hasLoadout, playerId = a.player and a.player.id, values = values }
end

function Wire.Application(a)
    return { id = a.id, role = a.role, status = a.status, reason = a.reason, needsValues = a.needsValues,
             noticeId = a.notice and a.notice.id, notice = a.notice and Wire.Notice(a.notice) }
end

-- The fields of a requirement the server accepts for its type.
local function requirementInput(r)
    if r.type == "level" then return { type = "level", skill = r.skill, min = r.min } end
    if r.type == "time" then return { type = "time", max = r.max } end
    return { type = r.type, min = r.min }
end

function Wire.NoticeInput(draft, startIn)
    local seats, reqs = {}, {}
    for i, s in ipairs(draft.seats) do seats[i] = s.role end
    for i, r in ipairs(draft.requirements or {}) do reqs[i] = requirementInput(r) end
    return { boss = draft.boss, mode = draft.mode, purpose = draft.purpose, seats = Json.Array(seats), hostSeat = 1,
             world = draft.world, startIn = startIn, loot = draft.loot, requirements = Json.Array(reqs),
             autoAccept = draft.autoAccept,
             achievement = draft.purpose == "achievements" and draft.achievement or nil }
end

-- What the server accepts: kills 0..1,000,000, time 1..86,400, points 0..100,000. Anything else is left out.
local function within(value, low, high)
    if type(value) ~= "number" or value ~= value then return nil end
    value = math.floor(value)
    if value < low or value > high then return nil end
    return value
end

local function wants(notice, kind)
    for _, r in ipairs(notice.requirements or {}) do
        if r.type == kind then return true end
    end
    return false
end

function Wire.Values(notice, me, loadout, settings)
    local out = {}
    local levels
    for _, r in ipairs(notice.requirements or {}) do
        if r.type == "level" and me.levels and me.levels[r.skill] ~= nil then
            levels = levels or {}
            levels[r.skill] = me.levels[r.skill]
        end
    end
    out.levels = levels
    if settings then
        local statKey = Bosses.StatKey(notice.boss, notice.mode)
        if settings.shareKills then
            if wants(notice, "kills") then out.kills = within(me.kills and me.kills[statKey], 0, 1000000) end
            if wants(notice, "time") then out.time = within(me.times and me.times[statKey], 1, 86400) end
        end
        if settings.sharePoints and wants(notice, "points") then out.points = within(me.points, 0, 100000) end
    end
    if loadout then
        local pack = {}
        for i = 1, Loadout.PACK_SLOTS do pack[i] = loadout.pack[i] or Json.null end
        out.loadout = { at = loadout.at, pack = Json.Array(pack), worn = copy(loadout.worn) }
    end
    return out
end

return Wire
