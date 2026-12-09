-- Demo state and the actions on it. This is the seam the server replaces:
-- views read and change state only through here, never through data/demo.
local Demo = require("data/demo")
local Check = require("model/check")
local Loadout = require("model/loadout")
local Stats = require("model/stats")
local UiLog = require("view/uilog")
local Presets = require("data/presets")
local Bosses = require("data/bosses")

local Session = {}

local state
local changeListeners, alertListeners = {}, {}

local STEP_TEXT = {
    hop = function(m) return "Hop to world " .. tostring(m.number) end,
    fc = function(m) return "Join the friends chat of " .. m.from end,
    invite = function(m) return "Wait for " .. m.from .. "'s group invite in game" end,
    instance = function(m) return "Join " .. m.from .. "'s instance" end,
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

-- Listeners get what changed: "chat" when only my party's messages and statuses did, else nil (anything).
local function changed(what)
    for _, fn in ipairs(changeListeners) do fn(what) end
end

local function alert(kind, data)
    for _, fn in ipairs(alertListeners) do fn(kind, data) end
end

local function indexOf(list, id)
    for i, item in ipairs(list) do
        if item.id == id then return i end
    end
    return nil
end

-- First open seat for the role, else the first open "Any role" seat.
local function seat(notice, role, name)
    for _, wanted in ipairs({ role, Bosses.ANY_ROLE }) do
        for _, s in ipairs(notice.seats) do
            if not s.member and s.role == wanted then
                s.member = name
                return true
            end
        end
    end
    return false
end

local function defaultSettings()
    return { shareKills = true, sharePoints = true, shareGear = true, alerts = true, alertSound = true,
             alertBeforeStart = true, hidden = { "Brindle", "Stagshead" } }
end

-- Reads my levels, kill counts, best times and combat achievement points from the game again.
function Session.RefreshMe()
    local stats = Stats.Read()
    state.me.levels, state.me.kills, state.me.times, state.me.points = stats.levels, stats.kills, stats.times, stats.points
end

function Session.Reset()
    state = {
        now = Demo.now, me = copy(Demo.me), notices = copy(Demo.notices), applications = copy(Demo.applications),
        applicants = {}, role = "none", partyId = nil, statuses = {}, messages = {}, settings = defaultSettings(),
        nextId = #Demo.applications + 1,
    }
    Session.RefreshMe()
    changed()
end

function Session.OnChange(fn) changeListeners[#changeListeners + 1] = fn end
function Session.OnAlert(fn) alertListeners[#alertListeners + 1] = fn end

function Session.Now() return state.now end
function Session.Me() return state.me end
function Session.Notices() return state.notices end
function Session.Role() return state.role end
function Session.Settings() return state.settings end
function Session.Applications() return state.applications end
function Session.Applicants() return state.applicants end

function Session.FindNotice(id)
    local i = indexOf(state.notices, id)
    return i and state.notices[i] or nil
end

function Session.MyNotice()
    if state.role ~= "host" then return nil end
    return Session.FindNotice("mine")
end

local join   -- seats me for an accepted application; defined below, with the party helpers

-- Being accepted is joining: an application accepted at once seats me straight away, if I am in no group.
function Session.Apply(noticeId, role)
    for _, app in ipairs(state.applications) do
        if app.noticeId == noticeId then return app end
    end
    local notice = Session.FindNotice(noticeId)
    Session.RefreshMe()
    -- The host sees my gear as it is now, if I share it. The snapshot is optional: a failing game call is
    -- logged and the application goes ahead without it.
    state.me.loadout = nil
    if state.settings.shareGear then
        local ok, loadout = pcall(Loadout.Capture, state.now)
        if ok then state.me.loadout = loadout else UiLog.Write("gear snapshot failed: " .. tostring(loadout)) end
    end
    local status = "waiting"
    if notice and notice.autoAccept then
        local _, tone = Check.Verdict(Check.All(notice, state.me))
        if tone == "good" then status = "accepted" end
    end
    local app = { id = "a" .. state.nextId, noticeId = noticeId, role = role, status = status }
    state.nextId = state.nextId + 1
    state.applications[#state.applications + 1] = app
    if status == "accepted" and state.role == "none" then join(app) end
    changed()
    if status == "accepted" then alert("accepted", { notice = notice, role = role }) end
    return app
end

function Session.Withdraw(appId)
    local i = indexOf(state.applications, appId)
    if not i then return end
    table.remove(state.applications, i)
    changed()
end

local function startsSoon(notice)
    return notice.startAt == nil or notice.startAt <= state.now + 30
end

local function withdrawLiveExcept(keepId)
    for i = #state.applications, 1, -1 do
        local app = state.applications[i]
        local notice = Session.FindNotice(app.noticeId)
        if app.id ~= keepId and notice and startsSoon(notice) then table.remove(state.applications, i) end
    end
end

local function loadPartyLog(notice)
    state.statuses, state.messages = {}, {}
    if Demo.party.noticeId ~= notice.id then return end
    state.statuses = copy(Demo.party.statuses)
    for i, m in ipairs(Demo.party.messages) do
        local preset = Presets.Get(m.preset)
        state.messages[i] = { at = state.now + m.at, from = m.from, preset = m.preset, number = m.number,
                              text = Presets.Text(preset, m.number) }
    end
end

join = function(app)
    local notice = Session.FindNotice(app.noticeId)
    if not notice or not seat(notice, app.role, state.me.name) then return false end
    state.role, state.partyId = "member", notice.id
    loadPartyLog(notice)
    withdrawLiveExcept(app.id)
    return true
end

-- Joins the party of an accepted application. True when I am in it afterwards, including when I already was.
function Session.OpenParty(appId)
    local i = indexOf(state.applications, appId)
    local app = i and state.applications[i]
    if not app or app.status ~= "accepted" then return false end
    if state.role == "member" and state.partyId == app.noticeId then return true end
    if state.role ~= "none" or not join(app) then return false end
    changed()
    return true
end

-- Returns whether the notice was pinned: only while I am in no group.
function Session.Pin(notice)
    if state.role ~= "none" then return false end
    local mine = copy(notice)
    for _, s in ipairs(mine.seats) do s.member = nil end
    mine.seats[1].member = state.me.name
    mine.id, mine.host, mine.postedAt = "mine", state.me.name, state.now
    state.notices[#state.notices + 1] = mine
    state.role, state.partyId = "host", "mine"
    state.applicants = copy(Demo.applicants)
    state.statuses, state.messages = {}, {}
    changed()
    local first = state.applicants[1]
    if first then
        alert("applicant", { name = first.values.name, role = first.role,
                             line = (Check.HostLine(Check.All(mine, first.values))) })
    end
    return true
end

-- Replaces my notice's fields with the draft's, keeping its id, host and posting time.
function Session.Edit(draft)
    local mine = Session.MyNotice()
    if not mine then return end
    local keep = { id = mine.id, host = mine.host, postedAt = mine.postedAt }
    for k in pairs(mine) do mine[k] = nil end
    for k, v in pairs(copy(draft)) do mine[k] = v end
    for k, v in pairs(keep) do mine[k] = v end
    changed()
end

function Session.TakeDown()
    if state.role ~= "host" then return end
    local i = indexOf(state.notices, "mine")
    if i then table.remove(state.notices, i) end
    state.role, state.partyId, state.applicants = "none", nil, {}
    changed()
end

-- Returns whether the applicant got a seat: one for their role, else an open "Any role" seat.
function Session.Accept(applicantId)
    local i = indexOf(state.applicants, applicantId)
    local notice = Session.MyNotice()
    if not i or not notice then return false end
    local applicant = state.applicants[i]
    if not seat(notice, applicant.role, applicant.values.name) then return false end
    table.remove(state.applicants, i)
    changed()
    return true
end

function Session.Decline(applicantId)
    local i = indexOf(state.applicants, applicantId)
    if not i then return end
    table.remove(state.applicants, i)
    changed()
end

function Session.Party()
    if state.role == "none" then return nil end
    local notice = Session.FindNotice(state.partyId)
    if not notice then return nil end
    local members = {}
    for i, s in ipairs(notice.seats) do
        local status = nil
        if s.member then status = state.statuses[s.member] or "Not ready" end
        members[i] = { role = s.role, name = s.member, status = status,
                       host = s.member ~= nil and s.member == notice.host, me = s.member == state.me.name }
    end
    return { notice = notice, members = members, messages = state.messages }
end

function Session.Send(presetId, number)
    local preset = Presets.Get(presetId)
    if not preset or state.role == "none" then return end
    if preset.hostOnly and state.role ~= "host" then return end
    state.messages[#state.messages + 1] = { at = state.now, from = state.me.name, preset = presetId, number = number,
                                            text = Presets.Text(preset, number) }
    if preset.status then state.statuses[state.me.name] = preset.status end
    changed("chat")
end

function Session.Steps()
    local party = Session.Party()
    if not party then return {} end
    local steps, seen = {}, {}
    for _, m in ipairs(party.messages) do
        local text = STEP_TEXT[m.preset]
        if m.from == party.notice.host and text and not seen[m.preset] then
            seen[m.preset] = true
            steps[#steps + 1] = { id = m.preset, text = text(m) }
        end
    end
    return steps
end

function Session.Leave()
    if state.role == "host" then return Session.TakeDown() end
    if state.role ~= "member" then return end
    local notice = Session.FindNotice(state.partyId)
    if notice then
        for _, s in ipairs(notice.seats) do
            if s.member == state.me.name then s.member = nil end
        end
    end
    state.role, state.partyId, state.statuses, state.messages = "none", nil, {}, {}
    changed()
end

return Session
