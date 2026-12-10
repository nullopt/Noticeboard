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

-- What a seat can say about itself: the statuses the presets set, and the one before any of them is chosen.
local NOT_READY = "Not ready"
local MEMBER_STATUSES = { [NOT_READY] = true }
for _, preset in ipairs(Presets.list) do
    if preset.status then MEMBER_STATUSES[preset.status] = true end
end

-- The number each requirement type needs, and the field it is in.
local REQUIREMENT_FIELD = { level = "min", kills = "min", points = "min", time = "max" }

-- Whether value is in list; with a field, whether it is the field of one of the list's entries.
local function contains(list, value, field)
    for _, entry in ipairs(list) do
        if (field and entry[field] or entry) == value then return true end
    end
    return false
end

local function validRequirement(r)
    local field = type(r) == "table" and REQUIREMENT_FIELD[r.type]
    if not field or type(r[field]) ~= "number" then return false end
    return r.type ~= "level" or contains(Choices.SKILLS, r.skill)
end

local function knownRole(boss, role)
    return role == Bosses.ANY_ROLE or contains(boss.roles, role)
end

-- The fields of a notice the board and a party share, or nil when the server's notice is not one the plugin can
-- draw. The seats are checked by the caller.
local function noticeFields(src)
    if type(src) ~= "table" then return nil end
    local boss = type(src.boss) == "string" and Bosses.Get(src.boss)
    if not boss or type(src.id) ~= "string" or not contains(boss.modes, src.mode) or type(src.postedAt) ~= "number"
        or type(src.world) ~= "number" or (src.startAt ~= nil and type(src.startAt) ~= "number")
        or not contains(Choices.PURPOSES, src.purpose, "id") or not contains(Choices.LOOT, src.loot, "id")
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

-- The preset of a message the plugin can show: a known preset, a numeric seq and time, a sender with a name, a
-- number when there is one and whenever the preset takes one.
local function messagePreset(m)
    if type(m) ~= "table" or type(m.seq) ~= "number" or type(m.at) ~= "number" then return nil end
    if type(m.from) ~= "table" or not cleanName(m.from.name) then return nil end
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
                members[#members + 1] = { role = s.role, name = cleanName(m.name), id = m.id,
                                          status = MEMBER_STATUSES[m.status] and m.status or NOT_READY,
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
            local from = m.from
            messages[#messages + 1] = { seq = m.seq, at = m.at, from = cleanName(from.name), fromId = from.id,
                                        preset = m.preset, number = m.number, text = Presets.Text(preset, m.number) }
        end
    end
    return { notice = n, members = members, messages = messages }
end

-- The entries of t whose key is a string and whose value has the given type; nil when t is not a table.
local function entries(t, valueType)
    if type(t) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == valueType then out[k] = v end
    end
    return out
end

-- An item in a backpack or worn slot: { id, count }, or nil.
local function item(v)
    if type(v) == "table" and type(v.id) == "number" and type(v.count) == "number" then
        return { id = v.id, count = v.count }
    end
    return nil
end

-- The gear an applicant shared, or nil unless every part of it is one the gear view can draw.
local function gearOf(l)
    if type(l) ~= "table" or type(l.at) ~= "number" or type(l.pack) ~= "table" or type(l.worn) ~= "table" then
        return nil
    end
    local out = { at = l.at, pack = {}, worn = {} }
    for i = 1, Loadout.PACK_SLOTS do
        local slot = l.pack[i]
        out.pack[i] = item(slot) or false
        if slot and not out.pack[i] then return nil end
    end
    for key in pairs(Loadout.WORN_INDEX) do
        local slot = l.worn[key]
        out.worn[key] = item(slot)
        if slot and not out.worn[key] then return nil end
    end
    return out
end

-- boss and mode: those of the notice the applicant applied to; the server holds one kill count and one time per
-- application, and the check looks them up under that notice's stat key. A value that is not a number is left out,
-- so the check counts it as not checked. Nil for an applicant without an id or with a role the boss does not have.
function Wire.Applicant(a, boss, mode)
    local bossData = type(boss) == "string" and Bosses.Get(boss)
    if type(a) ~= "table" or type(a.id) ~= "string" or not bossData or not knownRole(bossData, a.role) then
        return nil
    end
    local statKey = Bosses.StatKey(boss, mode)
    local v = type(a.values) == "table" and a.values or {}
    local player = type(a.player) == "table" and a.player or {}
    local values = { name = cleanName(player.name), levels = entries(v.levels, "number") or {},
                     levelSources = entries(v.levelSources, "string"),
                     points = type(v.points) == "number" and v.points or nil, loadout = gearOf(v.loadout) }
    if type(v.kills) == "number" then values.kills = { [statKey] = v.kills } end
    if type(v.time) == "number" then values.times = { [statKey] = v.time } end
    return { id = a.id, role = a.role, away = a.away, meetsAll = a.meetsAll, nameShared = a.nameShared,
             hasLoadout = a.hasLoadout, playerId = player.id, values = values }
end

-- Why my group ended: nil unless it names a boss the plugin knows and a reason.
function Wire.Ended(e)
    if type(e) ~= "table" or type(e.boss) ~= "string" or not Bosses.Get(e.boss) or type(e.reason) ~= "string" then
        return nil
    end
    return { noticeId = type(e.noticeId) == "string" and e.noticeId or nil, boss = e.boss, reason = e.reason,
             at = type(e.at) == "number" and e.at or nil }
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
