-- Converts between the server's JSON shapes and the shapes the views draw. Every function returns new tables and
-- changes nothing it was given.
local Json = require("net/json")
local Bosses = require("data/bosses")
local Presets = require("data/presets")
local Choices = require("data/choices")
local Loadout = require("model/loadout")

local Wire = {}

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end

-- A name from the server: a string without < and >, at most 12 characters; nil for anything else.
local function cleanName(name)
    if type(name) ~= "string" then return nil end
    return (name:gsub("[<>]", ""):sub(1, 12))
end

local STATUSES = { accepted = true, waiting = true, declined = true, closed = true }

-- The number each requirement type needs, and the field it is in.
local REQUIREMENT_FIELD = { level = "min", kills = "min", points = "min", time = "max" }

local function validRequirement(r)
    local field = type(r) == "table" and REQUIREMENT_FIELD[r.type]
    if not field or type(r[field]) ~= "number" then return false end
    return r.type ~= "level" or type(r.skill) == "string"
end

local function inList(list, id)
    for _, entry in ipairs(list) do
        if entry.id == id then return true end
    end
    return false
end

local function knownRole(boss, role)
    if role == Bosses.ANY_ROLE then return true end
    for _, r in ipairs(boss.roles) do
        if r == role then return true end
    end
    return false
end

local function knownMode(boss, mode)
    for _, m in ipairs(boss.modes) do
        if m == mode then return true end
    end
    return false
end

-- The fields of a notice the board and a party share, or nil when the server's notice is not one the plugin can
-- draw. The seats are checked by the caller.
local function noticeFields(src)
    if type(src) ~= "table" then return nil end
    local boss = type(src.boss) == "string" and Bosses.Get(src.boss)
    if not boss or type(src.id) ~= "string" or not knownMode(boss, src.mode) or type(src.postedAt) ~= "number"
        or not inList(Choices.PURPOSES, src.purpose) or not inList(Choices.LOOT, src.loot)
        or type(src.requirements or {}) ~= "table" then
        return nil
    end
    for _, r in ipairs(src.requirements or {}) do
        if not validRequirement(r) then return nil end
    end
    local host = type(src.host) == "table" and src.host or {}
    return {
        id = src.id, boss = src.boss, mode = src.mode, purpose = src.purpose, achievement = src.achievement,
        host = cleanName(host.name),
        hostId = host.id, world = src.world, startAt = src.startAt, postedAt = src.postedAt,
        loot = src.loot, requirements = copy(src.requirements or {}), autoAccept = src.autoAccept,
        version = src.version,
    }, boss
end

-- seats: { { role, member = true or nil } }; nil for a notice that fails validation.
function Wire.Notice(board)
    local n, boss = noticeFields(board)
    if not n or type(board.seats) ~= "table" then return nil end
    n.seats = {}
    for i, s in ipairs(board.seats) do
        if type(s) ~= "table" or not knownRole(boss, s.role) then return nil end
        n.seats[i] = { role = s.role, member = s.taken and true or nil }
    end
    return n
end

-- The preset of a message the plugin can show: a known preset, a numeric seq, a number when there is one and
-- whenever the preset takes one.
local function messagePreset(m)
    if type(m) ~= "table" or type(m.seq) ~= "number" then return nil end
    local preset = Presets.Get(m.preset)
    if not preset then return nil end
    if m.number ~= nil and type(m.number) ~= "number" then return nil end
    if preset.takesNumber and m.number == nil then return nil end
    return preset
end

-- A party the plugin cannot draw raises. Messages and seats it does not know are left out.
function Wire.Party(party, myId)
    local n, boss = noticeFields(party)
    if not n then error("a party the plugin cannot draw") end
    n.role, n.state, n.allReady = party.role, party.state, party.allReady
    n.seats = {}
    local members = {}
    local hostId = type(party.host) == "table" and party.host.id or nil
    for _, s in ipairs(party.seats or {}) do
        if type(s) == "table" and knownRole(boss, s.role) and (s.member == nil or type(s.member) == "table") then
            local m = s.member
            n.seats[#n.seats + 1] = { role = s.role, member = m and cleanName(m.name) or nil }
            if m then
                members[#members + 1] = { role = s.role, name = cleanName(m.name), id = m.id, status = m.status,
                                          away = m.away or false, world = type(m.world) == "number" and m.world or nil,
                                          host = m.id == hostId, me = m.id == myId }
            else
                members[#members + 1] = { role = s.role, away = false, host = false, me = false }
            end
        end
    end
    local messages = {}
    for _, m in ipairs(party.messages or {}) do
        local preset = messagePreset(m)
        if preset then
            local from = type(m.from) == "table" and m.from or {}
            messages[#messages + 1] = { seq = m.seq, at = m.at, from = cleanName(from.name), fromId = from.id,
                                        preset = m.preset, number = m.number, text = Presets.Text(preset, m.number) }
        end
    end
    return { notice = n, members = members, messages = messages }
end

-- statKey: Bosses.StatKey of the notice the applicant applied to; the server holds one kill count and one time
-- per application, and the check looks them up under that name. Nil for an applicant without an id or with a role
-- the notice's boss does not have.
function Wire.Applicant(a, statKey)
    local boss = statKey and Bosses.Get((statKey:gsub(":hard$", "")))
    if type(a) ~= "table" or type(a.id) ~= "string" or not boss or not knownRole(boss, a.role) then return nil end
    local v = type(a.values) == "table" and a.values or {}
    local player = type(a.player) == "table" and a.player or {}
    local values = { name = cleanName(player.name), levels = copy(v.levels or {}), levelSources = copy(v.levelSources),
                     points = v.points, loadout = copy(v.loadout) }
    if v.kills ~= nil then values.kills = { [statKey] = v.kills } end
    if v.time ~= nil then values.times = { [statKey] = v.time } end
    return { id = a.id, role = a.role, away = a.away, meetsAll = a.meetsAll, nameShared = a.nameShared,
             hasLoadout = a.hasLoadout, playerId = player.id, values = values }
end

-- Nil for an application without an id, with a status the plugin does not know, or whose notice fails validation.
function Wire.Application(a)
    if type(a) ~= "table" then return nil end
    local notice = type(a.notice) == "table" and Wire.Notice(a.notice)
    if type(a.id) ~= "string" or not STATUSES[a.status] or not notice then return nil end
    return { id = a.id, role = a.role, status = a.status, reason = a.reason, noticeId = notice.id, notice = notice }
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
