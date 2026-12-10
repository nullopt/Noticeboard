-- What the server said last, and who is playing. Views read and act only through here.
-- Reading side: the board, my group, my applicants and applications, and the poll loop's timing.
-- The actions (Apply, Pin and the rest) send nothing yet.
local Account = require("model/account")
local Me = require("model/me")
local Wire = require("net/wire")
local Api = require("net/api")
local Http = require("net/http")
local Json = require("net/json")
local Bosses = require("data/bosses")

local Session = {}

local TICKS_PER_MINUTE = 3000   -- 50 logic ticks a second
local FIRST_BOARD_SECONDS = 20

local state
local currentTick = 0   -- the game's logic tick: a clock, so a reset does not touch it
local changeListeners, alertListeners = {}, {}

local STEP_TEXT = {
    hop = function(m) return "Hop to world " .. tostring(m.number) end,
    fc = function(m) return "Join the friends chat of " .. m.from end,
    invite = function(m) return "Wait for " .. m.from .. "'s group invite in game" end,
    instance = function(m) return "Join " .. m.from .. "'s instance" end,
}

-- Listeners get what changed: "board" when only the board did, "online" when only the connection did, else nil.
local function changed(what)
    for _, fn in ipairs(changeListeners) do fn(what) end
end

-- Nothing raises an alert until the actions send requests (Task 8).
local function alert(kind, data)   -- luacheck: ignore
    for _, fn in ipairs(alertListeners) do fn(kind, data) end
end

local function plainSettings()
    return { shareKills = true, sharePoints = true, shareGear = true, alerts = true, alertSound = true, hidden = {} }
end

local function noStats() return { levels = {}, kills = {}, times = {} } end

-- Everything the session holds, as it is before any answer. me: what Me.Read() returned, or nil.
local function fresh(me)
    return {
        name = me and me.name,
        record = me and Account.Load(me.name) or { consent = false, settings = plainSettings() },
        me = me or noStats(),
        notices = {}, boardLoaded = false,
        serverNow = nil, nowTick = nil,
        cursor = "", boot = nil, syncSignature = nil,
        nextSyncSeconds = 0, nextBoardSeconds = FIRST_BOARD_SECONDS, syncTick = nil, boardTick = nil,
        party = nil, applicants = {}, applications = {}, ended = nil,
        sent = {},   -- per application ID: { version } its values were last built from (recorded on first sight)
        online = true, wantsSync = false,
    }
end

state = fresh(nil)

local function saveRecord()
    if state.name then Account.Save(state.name, state.record) end
end

function Session.Reset()
    Http.Reset()   -- nothing queued goes out under another character's key
    state = fresh(Me.Read())
    local name, record = state.name, state.record
    Api.Use({
        -- Ready() resets for a new character, which installs that character's config; this one then says no,
        -- so a registration sent for me never saves its key into the newcomer's record.
        allowed = function() return Session.Ready() == "ok" and state.name == name end,
        name = function() return name or "" end,
        key = function() return record.key end,
        saveKey = function(key, playerId)
            record.key, record.playerId = key, playerId
            if name then Account.Save(name, record) end
        end,
    })
    changed()
end

function Session.SameIdentity()
    local name = Me.Name()
    return name == nil or name == state.name
end

function Session.Ready()
    if not Session.SameIdentity() then Session.Reset() end
    if not Me.Available() then return "logged_out" end
    if state.record.consent ~= Account.SHARING_VERSION then return "consent" end
    return "ok"
end

function Session.AcceptSharing()
    state.record.consent = Account.SHARING_VERSION
    saveRecord()
end

function Session.Settings() return state.record.settings end
function Session.SaveSettings() saveRecord() end

function Session.Me() return state.me end

-- Reads my name, levels, kill counts, best times and combat achievement points from the game again.
function Session.RefreshMe()
    state.me = Me.Read() or noStats()
end

function Session.OnChange(fn) changeListeners[#changeListeners + 1] = fn end
function Session.OnAlert(fn) alertListeners[#alertListeners + 1] = fn end

function Session.Tick(logicTick) currentTick = logicTick end

-- Whole minutes: the server's last now, plus one for every 3,000 ticks since it arrived.
function Session.Now()
    if state.serverNow == nil then return 0 end
    local since = currentTick - state.nowTick
    if since < 0 then since = 0 end
    return state.serverNow + math.floor(since / TICKS_PER_MINUTE)
end

local function takeNow(now)
    if type(now) == "number" then state.serverNow, state.nowTick = now, currentTick end
end

function Session.TakeBoard(answer)
    local notices = {}
    for i, n in ipairs(answer.notices or {}) do notices[i] = Wire.Notice(n) end
    state.notices, state.boardLoaded = notices, true
    takeNow(answer.now)
    if type(answer.nextPollSeconds) == "number" then state.nextBoardSeconds = answer.nextPollSeconds end
    state.boardTick = currentTick
    changed("board")
end

function Session.BoardLoaded() return state.boardLoaded end
function Session.Notices() return state.notices end

-- The sync without what changes on every answer, so two answers that show the same compare equal.
local function signature(sync)
    local rest = {}
    for k, v in pairs(sync) do
        if k ~= "cursor" and k ~= "now" and k ~= "nextPollSeconds" then rest[k] = v end
    end
    local ok, text = pcall(Json.Encode, rest)
    return ok and text or nil
end

function Session.TakeSync(sync)
    if type(sync.cursor) == "string" then state.cursor = sync.cursor end
    state.boot = sync.boot
    takeNow(sync.now)
    if type(sync.nextPollSeconds) == "number" then state.nextSyncSeconds = sync.nextPollSeconds end
    state.syncTick = currentTick
    local myId = sync.me and sync.me.id
    local notice = sync.notice
    state.party = notice and Wire.Party(notice, myId) or nil
    state.applicants = {}
    if notice then
        local statKey = Bosses.StatKey(notice.boss, notice.mode)
        for i, a in ipairs(sync.applicants or {}) do state.applicants[i] = Wire.Applicant(a, statKey) end
    end
    state.applications = {}
    for i, a in ipairs(sync.applications or {}) do
        local app = Wire.Application(a)
        state.applications[i] = app
        if not state.sent[app.id] then state.sent[app.id] = { version = app.notice and app.notice.version } end
    end
    state.ended = sync.ended
    local sig = signature(sync)
    if sig == nil or sig ~= state.syncSignature then
        state.syncSignature = sig
        changed()
    end
end

function Session.SyncUnchanged() state.syncTick = currentTick end

local function partyState()
    return state.party and state.party.notice.state
end

function Session.Role()
    if not state.party or partyState() == "completed" then return "none" end
    local role = state.party.notice.role
    if role == "host" or role == "member" then return role end
    return "none"
end

function Session.Party()
    if state.party and partyState() ~= "completed" then return state.party end
    return nil
end

function Session.Finished()
    if state.party and partyState() == "completed" then return state.party end
    return nil
end

function Session.MyNotice()
    if Session.Role() ~= "host" then return nil end
    return state.party.notice
end

function Session.Ended() return state.ended end

function Session.IsMine(notice)
    local mine = Session.MyNotice()
    return mine ~= nil and notice ~= nil and notice.id == mine.id
end

function Session.Applicants() return state.applicants end
function Session.Applications() return state.applications end

function Session.FindNotice(id)
    for _, n in ipairs(state.notices) do
        if n.id == id then return n end
    end
    if state.party and state.party.notice.id == id then return state.party.notice end
    for _, app in ipairs(state.applications) do
        if app.notice and app.notice.id == id then return app.notice end
    end
    return nil
end

-- The host's directions, once each, from my party's messages.
function Session.Steps()
    local party = Session.Party()
    if not party then return {} end
    local steps, seen = {}, {}
    for _, m in ipairs(party.messages) do
        local text = STEP_TEXT[m.preset]
        if m.fromId == party.notice.hostId and text and not seen[m.preset] then
            seen[m.preset] = true
            steps[#steps + 1] = { id = m.preset, text = text(m) }
        end
    end
    return steps
end

-- For the poll loop.
function Session.Cursor() return state.cursor end
function Session.NextSyncSeconds() return state.nextSyncSeconds end
function Session.NextBoardSeconds() return state.nextBoardSeconds end
function Session.SyncTick() return state.syncTick end
function Session.BoardTick() return state.boardTick end
function Session.WantsSync() return state.wantsSync end
function Session.Online() return state.online end

function Session.SetOnline(online)
    online = online and true or false
    if state.online == online then return end
    state.online = online
    changed("online")
end

-- The actions. Task 8 sends their requests.
function Session.Apply(noticeId, role) end
function Session.Withdraw(appId) end
function Session.Pin(draft) end
function Session.Edit(draft) end
function Session.TakeDown() end
function Session.Accept(applicantId) end
function Session.Decline(applicantId) end
function Session.Send(presetId, number) end
function Session.Leave() end

return Session
