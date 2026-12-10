-- What the server said last, and who is playing. Views read and act only through here.
-- Reading side: the board, my group, my applicants and applications, and the poll loop's timing.
-- Acting side: each action (Apply, Pin and the rest) sends one request and takes the sync in its answer.
local Account = require("model/account")
local Me = require("model/me")
local Errors = require("model/errors")
local Loadout = require("model/loadout")
local News = require("model/news")
local Wire = require("net/wire")
local Api = require("net/api")
local Http = require("net/http")
local Json = require("net/json")
local Bosses = require("data/bosses")
local Presets = require("data/presets")
local UiLog = require("view/uilog")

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

-- Listeners get what changed: "board" when only the board did, "online" when only the connection did, "reset" when
-- the session started afresh (another character, or a delete), else nil.
local function changed(what)
    for _, fn in ipairs(changeListeners) do fn(what) end
end

local function alert(kind, data)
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
        sent = {},   -- per application ID: { version, loadout } its values were built from and sent with (by Apply,
                     -- or the version alone on first sight)
        inFlight = {},   -- the actions waiting for an answer, by function and ID ("Apply n2"): each one's done, or true
        news = nil,      -- the last sync as News compares it (nil before the first)
        followBusy = false,   -- a follow-up request is waiting for its answer
        tried = {},      -- applicant IDs auto-accept has already tried, whatever the answer
        valuesSent = {}, -- "<application ID>@<version>" -> true, once a values send for that pair succeeded
        valuesFailed = {},   -- the same key -> { count, tick } of failed sends
        online = true, wantsSync = false,
    }
end

state = fresh(nil)

local function saveRecord()
    if state.name then Account.Save(state.name, state.record) end
end

-- Cancels the request in flight and empties the queue, so nothing queued goes out under another character's key.
-- Returns the actions that were waiting for an answer, each one's done, or true.
local function cancelRequests()
    Http.Reset()
    state.followBusy = false
    local waiting = state.inFlight
    state.inFlight = {}
    return waiting
end

-- Http.Reset dropped their answers, which will never come: a form waiting on one hears false, so nobody keeps
-- waiting.
local function tellNo(waiting)
    for _, done in pairs(waiting) do
        if type(done) == "function" then UiLog.Safely(done, false) end
    end
end

-- Drops every request without forgetting anything else: the window is closed and nothing may go out or come back.
function Session.DropRequests()
    tellNo(cancelRequests())
end

function Session.Reset()
    local waiting = cancelRequests()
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
    tellNo(waiting)
    changed("reset")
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

-- The name of the character the session belongs to, or nil when it has none (the client started at the lobby).
function Session.Name() return state.name end

-- The settings of whoever is playing now: another character starts afresh first, as RefreshMe does, since nothing
-- may have asked who is playing since they logged in (the board window shut).
function Session.Settings()
    if not Session.SameIdentity() then Session.Reset() end
    return state.record.settings
end

-- Saves the settings. Changes made before another character logged in were the last one's: they are dropped.
function Session.SaveSettings()
    if not Session.SameIdentity() then Session.Reset(); return end
    saveRecord()
end

function Session.Me() return state.me end

-- Reads my name, levels, kill counts, best times and combat achievement points from the game again. Another
-- character starts afresh, so their stats never sit beside the last character's group. Returns false then: what
-- the caller was about to send belonged to the last character.
function Session.RefreshMe()
    if not Session.SameIdentity() then Session.Reset(); return false end
    state.me = Me.Read() or noStats()
    return true
end

local function anotherCharacter() return { ok = false, status = 0, error = "consent" } end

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

-- The open group is the one News compares; a completed one stays in the answer for 15 minutes.
local function newsState(boot, party, applicants, ended)
    if party and party.notice.state == "completed" then party = nil end
    return { boot = boot, party = party, applicants = applicants, ended = ended }
end

-- Takes the answer whole or not at all: everything that can raise is built before anything is assigned.
function Session.TakeSync(sync)
    if type(sync.cursor) ~= "string" then error("a sync without a cursor") end
    local myId = sync.me and sync.me.id
    local notice = sync.notice
    local party = notice and Wire.Party(notice, myId) or nil
    local applicants = {}
    if notice then
        local statKey = Bosses.StatKey(notice.boss, notice.mode)
        for i, a in ipairs(sync.applicants or {}) do applicants[i] = Wire.Applicant(a, statKey) end
    end
    local applications = {}
    for i, a in ipairs(sync.applications or {}) do applications[i] = Wire.Application(a) end
    local ended = sync.ended
    local now = newsState(sync.boot, party, applicants, ended)
    local news = News.Between(state.news, now)
    state.cursor = sync.cursor
    state.boot = sync.boot
    takeNow(sync.now)
    if type(sync.nextPollSeconds) == "number" then state.nextSyncSeconds = sync.nextPollSeconds end
    state.syncTick = currentTick
    if type(myId) == "string" then state.myId = myId end
    state.party = party
    state.applicants = applicants
    state.applications = applications
    for _, app in ipairs(applications) do
        if not state.sent[app.id] then state.sent[app.id] = { version = app.notice and app.notice.version } end
    end
    state.ended = ended
    state.wantsSync = false
    state.news = now
    local mine = state
    local sig = signature(sync)
    if sig == nil or sig ~= state.syncSignature then
        state.syncSignature = sig
        changed()
    end
    for _, item in ipairs(news) do
        if state ~= mine then return end   -- a listener reset the session
        alert(item.kind, item.data)
    end
end

function Session.SyncUnchanged()
    state.syncTick = currentTick
    state.wantsSync = false
end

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

-- The board's list as the board draws it: /board is cached for up to 10 s, so my own notice, from the sync, is
-- put right. It is added when /board lacks it, replaces /board's copy when it is newer (an edit), and a /board
-- entry of mine (by host ID) that is not my notice now (taken down) is left out. Returns a new list.
function Session.BoardNotices()
    local mine, myId = Session.MyNotice(), state.myId
    local out, found = {}, false
    for _, n in ipairs(state.notices) do
        if mine and n.id == mine.id then
            found = true
            local newer = type(mine.version) == "number" and (type(n.version) ~= "number" or mine.version > n.version)
            out[#out + 1] = newer and mine or n
        elseif myId and n.hostId == myId then
            -- mine, but not the notice I host now: a cached /board still lists what I took down
        else
            out[#out + 1] = n
        end
    end
    if mine and not found then out[#out + 1] = mine end
    return out
end

-- The notice of the group I am in, whether I host it or joined it; nil when I am in none.
function Session.MyGroup()
    if Session.Role() == "none" then return nil end
    return state.party.notice
end

function Session.InMyGroup(notice)
    local mine = Session.MyGroup()
    return mine ~= nil and notice ~= nil and notice.id == mine.id
end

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

-- The actions. Each sends one request; the sync in its answer is taken at once, and a refusal raises the error alert.

-- Refusals that mean what I see is out of date: the poll loop asks for a sync straight away.
local STALE = { not_found = true, ended = true, not_waiting = true, in_a_group = true, not_yours = true }

function Session.RaiseError(result)
    alert("error", { text = Errors.Text(result.error, result.field) })
end

-- Sends one request, unless the same one (key: the function and its ID) is still waiting for its answer.
-- request(onDone) makes it. on.ok(body) runs before the answer's sync is taken, on.fail(result) after the error
-- alert, on.done(ok) last. A reset ends the wait with on.done(false); an answer that arrives after it is dropped.
local function send(key, request, on)
    on = on or {}
    if state.inFlight[key] then
        if on.done then on.done(false) end   -- the same action is still waiting: a form waiting on this one must not hang
        return
    end
    local mine = state
    mine.inFlight[key] = on.done or true
    local ok, err = pcall(request, function(result)
        if state ~= mine then
            -- A reset dropped the answer. It changes nothing; Reset has already told on.done unless the key is still
            -- here, and then it is told now, so nobody keeps waiting and nobody hears twice.
            local waiting = mine.inFlight[key]
            mine.inFlight[key] = nil
            if waiting and on.done then on.done(false) end
            return
        end
        mine.inFlight[key] = nil
        local handled = true
        if result.ok then
            local body = type(result.body) == "table" and result.body or {}
            -- A malformed answer must not leave on.done unheard: a form waiting on it would hang.
            handled = UiLog.Safely(function()
                if on.ok then on.ok(body) end
                if state == mine and type(body.sync) == "table" then Session.TakeSync(body.sync) end
            end)
            if not handled then Session.RaiseError({ error = "bad_answer" }) end
        else
            Session.RaiseError(result)
            if STALE[result.error] then mine.wantsSync = true end
            if on.fail then on.fail(result) end
        end
        if on.done then on.done(result.ok == true and handled) end
    end)
    if not ok then
        mine.inFlight[key] = nil   -- a request that could not be built does not leave the action stuck
        error(err, 0)
    end
end

-- My gear now, or nil when the game has not loaded it. A read that fails is logged; the application goes without.
local function captureGear()
    local ok, loadout = pcall(Loadout.Capture, Session.Now())
    if ok then return loadout end
    UiLog.Write("gear not read: " .. tostring(loadout))
    return nil
end

-- Takes a notice off my board at once, without asking the server.
local function dropNotice(id)
    local kept, dropped = {}, false
    for _, n in ipairs(state.notices) do
        if n.id == id then dropped = true else kept[#kept + 1] = n end
    end
    if not dropped then return end
    state.notices = kept
    changed("board")
end

-- Ruling F8: a notice I cannot see has nothing to build the values from, so nothing is sent.
function Session.Apply(noticeId, role)
    local notice = Session.FindNotice(noticeId)
    if not notice then return end
    local loadout
    send("Apply " .. noticeId, function(onDone)
        if not Session.RefreshMe() then onDone(anotherCharacter()); return end   -- dropped: the session was reset
        local settings = Session.Settings()
        if settings.shareGear then loadout = captureGear() end
        Api.Apply(noticeId, role, Wire.Values(notice, state.me, loadout, settings), onDone)
    end, {
        ok = function(answer)
            if type(answer.id) == "string" then state.sent[answer.id] = { version = notice.version, loadout = loadout, applied = true } end
        end,
        -- the card I applied from is out of date: it goes now, not at the next board poll
        fail = function(result)
            if result.error == "notice_full" or result.error == "not_found" then dropNotice(noticeId) end
        end,
    })
end

function Session.Withdraw(appId)
    send("Withdraw " .. tostring(appId), function(onDone) Api.Withdraw(appId, onDone) end)
end

-- onDone(ok), when given, hears whether the server took the notice.
function Session.Pin(draft, startIn, onDone)
    send("Post", function(cb) Api.Post(Wire.NoticeInput(draft, startIn), cb) end, { done = onDone })
end

-- startIn nil keeps the notice's start. With no notice of mine there is nothing to edit: onDone(false).
function Session.Edit(draft, startIn, onDone)
    local mine = Session.MyNotice()
    if not mine then
        if onDone then onDone(false) end
        return
    end
    send("Edit " .. mine.id, function(cb) Api.Edit(mine.id, Wire.NoticeInput(draft, startIn), cb) end, { done = onDone })
end

local function close(noticeId)
    send("Close " .. noticeId, function(cb) Api.Close(noticeId, cb) end)
end

function Session.TakeDown()
    local mine = Session.MyNotice()
    if mine then close(mine.id) end
end

-- A host leaving takes the notice down; a member gives up their seat.
function Session.Leave()
    local role = Session.Role()
    if role == "host" then
        close(Session.MyNotice().id)
    elseif role == "member" then
        local id = state.party.notice.id
        send("Leave " .. id, function(cb) Api.Leave(id, cb) end)
    end
end

function Session.Accept(applicantId)
    send("Accept " .. tostring(applicantId), function(cb) Api.Accept(applicantId, cb) end)
end

function Session.Decline(applicantId)
    send("Decline " .. tostring(applicantId), function(cb) Api.Decline(applicantId, cb) end)
end

function Session.Remove(playerId)
    local mine = Session.MyNotice()
    if not mine then return end
    send("Remove " .. tostring(playerId), function(cb) Api.Remove(mine.id, playerId, cb) end)
end

function Session.Complete()
    local mine = Session.MyNotice()
    if mine then send("Complete " .. mine.id, function(cb) Api.Complete(mine.id, cb) end) end
end

-- Nothing when I am in no open group, the preset is unknown, or it is the host's and I am a member.
function Session.Send(presetId, number)
    local party, preset = Session.Party(), Presets.Get(presetId)
    if not party or not preset then return end
    if preset.hostOnly and Session.Role() ~= "host" then return end
    local id = party.notice.id
    send("Message " .. presetId, function(cb) Api.Message(id, presetId, number, cb) end)
end

-- An applicant who shared no gear is shown as the sync gave them; one who did is fetched first, for the gear.
function Session.ShowCard(applicantId, onCard)
    local applicant
    for _, a in ipairs(state.applicants) do
        if a.id == applicantId then applicant = a end
    end
    if not applicant then return end
    if not applicant.hasLoadout then onCard(applicant); return end
    local mine = Session.MyNotice()
    if not mine then return end
    local statKey = Bosses.StatKey(mine.boss, mine.mode)
    send("Card " .. applicantId, function(cb) Api.Card(applicantId, cb) end, {
        ok = function(answer) onCard(Wire.Applicant(answer, statKey)) end,
    })
end

-- Forgets the account and the plugin's log on this computer and starts afresh: at once when nothing may be sent (no key yet, or the
-- sharing screen not accepted), else only once the server has deleted it, or says it knows no account for the key
-- (no_key: nothing is left there to delete). The reset also drops every queued request.
function Session.DeleteEverything(onDone)
    local ready = Session.Ready()   -- first: it resets for another character
    local name, key = state.name, state.record.key
    local function forget()
        if name then Account.Forget(name) end
        Session.Reset()
        UiLog.Clear()   -- after the reset, whose listeners (an open board) write to the log
        if onDone then onDone() end
    end
    if ready ~= "ok" or type(key) ~= "string" or key == "" then forget(); return end
    send("Delete", function(cb)
        Api.Delete(function(result)
            if result.error == "no_key" then result = { ok = true, status = result.status } end
            cb(result)
        end)
    end, { ok = forget })
end

-- The requests the plugin makes by itself. Only the poll loop calls this, once after each sync answer. A follow-up
-- that fails raises no alert.
local VALUES_RETRY_TICKS = 1500   -- 30 seconds

-- Sends one request (request(onDone)) as the one follow-up in flight; takes the sync in its answer. done(ok) first.
local function followRequest(request, done)
    local mine = state
    mine.followBusy = true
    local ok, err = pcall(request, function(result)
        if state ~= mine then return end
        mine.followBusy = false
        if done then done(result.ok == true) end
        local body = result.ok and type(result.body) == "table" and result.body or {}
        if state == mine and type(body.sync) == "table" then Session.TakeSync(body.sync) end
    end)
    if not ok then
        mine.followBusy = false
        error(err, 0)
    end
end

local function autoAccept()
    local notice = Session.MyNotice()
    if not notice or not notice.autoAccept then return false end
    for _, a in ipairs(state.applicants) do
        if a.meetsAll and not state.tried[a.id] then
            followRequest(function(cb) Api.Accept(a.id, cb) end, function() state.tried[a.id] = true end)
            return true
        end
    end
    return false
end

local function needsValues(app)
    if app.status ~= "waiting" or not app.notice then return nil end
    local version = app.notice.version
    local key = app.id .. "@" .. tostring(version)
    if state.valuesSent[key] then return nil end
    local failed = state.valuesFailed[key]
    if failed and (failed.count >= 2 or currentTick - failed.tick < VALUES_RETRY_TICKS) then return nil end
    local built = state.sent[app.id] and state.sent[app.id].version
    local newer = type(version) == "number" and (built == nil or version > built)
    if app.needsValues or newer then return key end
    return nil
end

local function sendValues(app, key)
    local version = app.notice.version
    local record = state.sent[app.id] or {}
    followRequest(function(cb)
        if not Session.RefreshMe() then cb(anotherCharacter()); return end   -- dropped: the session was reset
        local settings = Session.Settings()
        local loadout
        if settings.shareGear then
            if record.applied then loadout = record.loadout else loadout = captureGear() end
        end
        Api.Values(app.id, Wire.Values(app.notice, state.me, loadout, settings), cb)
    end, function(ok)
        if ok then
            state.valuesSent[key] = true
            state.sent[app.id] = { version = version, loadout = record.loadout, applied = record.applied }
        else
            local failed = state.valuesFailed[key] or { count = 0 }
            failed.count, failed.tick = failed.count + 1, currentTick
            state.valuesFailed[key] = failed
        end
    end)
end

function Session.FollowUp()
    if state.followBusy then return end
    if autoAccept() then return end
    for _, app in ipairs(state.applications) do
        local key = needsValues(app)
        if key then sendValues(app, key); return end
    end
end

return Session
