-- The poll loop. While the main window is open and can be seen, it asks the server for my sync and for the board,
-- at the pace the server sets (nextPollSeconds; 0 means no schedule), raised to at least 20 seconds for the board and
-- 5 seconds for the sync (3 seconds while in a group of two or more). Opening the window fetches the board and sends
-- a sync at once, and the Refresh button fetches the board, at most once in 5 seconds. It looks every 25 logic ticks
-- (half a second; 50 ticks are one second) and never sends while a request is in flight. It knows no view: the
-- window's visibility comes in through VisibleWhen, and it uses view/uilog only to log a failing callback.
local Session = require("model/session")
local Me = require("model/me")
local Notice = require("model/notice")
local MyWorld = require("model/myworld")
local Api = require("net/api")
local Http = require("net/http")
local UiLog = require("view/uilog")

local Poll = {}

local ABSENT_LIMIT = 3000   -- ticks (60 seconds) the game may report no player before the loop gives the player up

local KEY = "noticeboard-poll"
local TICKS_PER_SECOND = 50
local CHECK_TICKS = 25
local REFRESH_TICKS = 250   -- the board is fetched at most once in 5 seconds when asked for
local IN_GROUP_BOARD_FACTOR = 3   -- a player in a group is not looking for one: the board is fetched this much less
local MAX_WAIT = 120        -- seconds: the longest wait after failures
local MAX_RETRY_AFTER = 600 -- seconds: the longest the server's Retry-After is obeyed
local FALLBACK_SECONDS = 5  -- the interval a failure doubles when the server gave 0
local MIN_BOARD_SECONDS = 20         -- the server's board pace is raised to at least this
local MIN_SYNC_SECONDS = 5           -- the server's sync pace is raised to at least this
local MIN_SYNC_SECONDS_IN_GROUP = 3  -- ... or this, while in a group
-- Refusals that cannot get better by trying again: the loop stops until the window opens again.
local FINAL = { banned = true, invalid = true, consent = true }

local running = false
local generation = 0         -- bumped by every fresh start and by Stop: an answer from an older run only takes state
local now                    -- the last logic tick seen
local lastCheck              -- the tick of the last check; nil: the next tick is a check
local startName              -- who was playing when the loop started
local absentSince            -- the first check at which the game reported no player, in a row
local boardShowing = true
local syncForced, boardForced, refreshAsked = false, false, false
local boardInFlight = false
-- holdUntil: the tick before which that poll waits
local holds = { sync = { failures = 0 }, board = { failures = 0 } }
local onLost, visibleWhen, onCountdown
local told                   -- the countdown value last given to onCountdown

-- A group is a party with at least two members seated; a host on their own is not in one. Only the sync pace asks.
local function inGroup()
    local party = Session.Party()
    return party ~= nil and Notice.Filled(party.notice) >= 2
end

-- The sync interval in use: the server's pace, held to the minimum; 0 means no schedule.
local function syncSeconds()
    local seconds = Session.NextSyncSeconds() or 0
    if seconds <= 0 then return 0 end
    return math.max(seconds, inGroup() and MIN_SYNC_SECONDS_IN_GROUP or MIN_SYNC_SECONDS)
end

local function boardSeconds()
    local seconds = Session.NextBoardSeconds() or 0
    if seconds > 0 then seconds = math.max(seconds, MIN_BOARD_SECONDS) end
    if Session.Role() ~= "none" then seconds = seconds * IN_GROUP_BOARD_FACTOR end
    return seconds
end

local function held(which)
    local holdUntil = holds[which].holdUntil
    return holdUntil ~= nil and now ~= nil and now < holdUntil
end

local function tell(value)
    if value == told then return end
    told = value
    if onCountdown then UiLog.Safely(onCountdown, value) end
end

-- Whole seconds, rounded up, until the board is next due; 0 while a fetch is due or in flight; nil when the loop
-- is stopped, the Board tab is not showing, or nothing is scheduled.
function Poll.BoardIn()
    if not running or not boardShowing then return nil end
    if now == nil or (boardInFlight and Http.Busy()) then return 0 end
    local due
    local boardTick = Session.BoardTick()
    if boardForced or boardTick == nil then
        due = now
    else
        local seconds = boardSeconds()
        if seconds > 0 then due = boardTick + TICKS_PER_SECOND * seconds end
    end
    local holdUntil = holds.board.holdUntil
    if holdUntil ~= nil and now < holdUntil then due = math.max(due or holdUntil, holdUntil) end
    if due == nil then return nil end
    local ticks = due - now
    if ticks <= 0 then return 0 end
    return math.ceil(ticks / TICKS_PER_SECOND)
end

local function recordSuccess(which)
    holds[which].failures, holds[which].holdUntil = 0, nil
    Session.SetOnline(true)
end

-- Holds the poll back for the longer of: its interval doubled for each failure in a row (at most two minutes), and
-- the server's Retry-After (at most ten minutes).
local function recordFailure(which, result, interval)
    local hold = holds[which]
    hold.failures = hold.failures + 1
    if interval <= 0 then interval = FALLBACK_SECONDS end
    local wait = math.min(MAX_WAIT, interval * 2 ^ hold.failures)
    if type(result.retryAfter) == "number" then
        wait = math.max(wait, math.min(MAX_RETRY_AFTER, result.retryAfter))
    end
    hold.holdUntil = (now or 0) + TICKS_PER_SECOND * wait
    Session.SetOnline(false)
end

-- An answer that cannot get better stops the loop and says why, once. Returns whether it was one.
local function stopIfFinal(result)
    if not FINAL[result.error] then return false end
    Poll.Stop()
    Session.RaiseError(result)
    return true
end

local function sendSync()
    local run = generation
    -- The world goes only while I am in a group, as the sharing screen says; 0 when the friends list cannot be read,
    -- so the group sees it as unknown rather than the last world I sent.
    local world = Session.Party() and (MyWorld.Read() or 0) or nil
    Api.Sync(Session.Cursor(), world, function(result)
        if result.ok and result.status == 200 and type(result.body) == "table" then
            if not UiLog.Safely(Session.TakeSync, result.body) then
                result = { ok = false, status = result.status, error = "bad_answer" }
            end
        elseif result.ok and result.status == 204 then
            Session.SyncUnchanged()
        elseif result.ok then
            result = { ok = false, status = result.status, error = "bad_answer" }
        end
        if run ~= generation then return end   -- an answer from before a stop: its state is taken, nothing follows
        if result.ok then
            syncForced = false
            recordSuccess("sync")
            -- an answer that arrives once the window is hidden is taken, but sends nothing more
            if not visibleWhen or visibleWhen() then Session.FollowUp() end
        elseif not stopIfFinal(result) then
            recordFailure("sync", result, syncSeconds())
        end
    end)
end

local function sendBoard()
    local run = generation
    boardForced, boardInFlight = false, true
    Api.Board(function(result)
        if run == generation then boardInFlight = false end
        if result.ok and type(result.body) == "table" then
            if not UiLog.Safely(Session.TakeBoard, result.body) then
                result = { ok = false, status = result.status, error = "bad_answer" }
            end
        elseif result.ok then
            result = { ok = false, status = result.status, error = "bad_answer" }
        end
        if run ~= generation then return end
        if result.ok then
            recordSuccess("board")
        elseif not stopIfFinal(result) then
            recordFailure("board", result, boardSeconds())
        end
    end)
end

local function syncDue(t)
    if syncForced or Session.WantsSync() then return true end
    local seconds, last = syncSeconds(), Session.SyncTick()
    if seconds <= 0 then return false end
    return last == nil or t >= last + TICKS_PER_SECOND * seconds
end

local function boardDue(t)
    if not boardShowing then return false end
    local last = Session.BoardTick()
    if boardForced or last == nil then return true end
    local seconds = boardSeconds()
    return seconds > 0 and t >= last + TICKS_PER_SECOND * seconds   -- 0 from the server means no schedule
end

local function lose()
    Poll.Stop()
    Session.Reset()
    if onLost then UiLog.Safely(onLost) end
end

-- One check. Returns false when the loop gave the player up.
local function check(t)
    if Http.Busy() then return true end
    if visibleWhen and not visibleWhen() then return true end
    -- Who is playing. No name: logged out, or between worlds during a hop; the state is kept for a while.
    local name = Me.Name()
    if name == nil then
        absentSince = absentSince or t
        if t - absentSince >= ABSENT_LIMIT then
            lose()
            return false
        end
        return true
    end
    absentSince = nil
    if startName == nil then startName = name end
    if name ~= startName or not Session.CheckIdentity() or Session.Ready() ~= "ok" then
        lose()
        return false
    end
    if refreshAsked then
        refreshAsked = false
        local last = Session.BoardTick()
        if last == nil or t - last >= REFRESH_TICKS or t < last then boardForced = true end
    end
    if syncDue(t) and not held("sync") then
        sendSync()
        return true
    end
    if boardDue(t) and not held("board") then sendBoard() end
    return true
end

local function onTick(t)
    now = t
    Session.Tick(t)
    if not running then return end   -- a callback above stopped the loop
    if lastCheck ~= nil and t - lastCheck < CHECK_TICKS and t >= lastCheck then return end
    lastCheck = t
    if check(t) and running then tell(Poll.BoardIn()) end
end

local function subscribe()
    Event.Logic.Subscribe(KEY, function(event)
        UiLog.Safely(onTick, event and event.logicTick or 0)
    end)
end

function Poll.Start()
    -- The loop goes on as it was: opening twice costs no request.
    if running then
        subscribe()
        return
    end
    running = true
    generation = generation + 1
    holds = { sync = { failures = 0 }, board = { failures = 0 } }
    now, lastCheck, absentSince = nil, nil, nil   -- the clock stood still while the window was shut
    startName = Me.Name()
    syncForced, boardForced, refreshAsked, boardInFlight = true, false, true, false
    subscribe()
end

function Poll.Stop()
    Event.Logic.Unsubscribe(KEY)
    if not running then return end
    running = false
    generation = generation + 1
    tell(nil)
end

-- for tests
function Poll.Running() return running end

function Poll.SetBoardShowing(showing)
    boardShowing = showing
    if not showing then tell(nil) end
end

function Poll.RefreshBoard() refreshAsked = true end

function Poll.OnLost(fn) onLost = fn end
function Poll.VisibleWhen(fn) visibleWhen = fn end
function Poll.OnCountdown(fn)
    onCountdown = fn
    told = nil
end

return Poll
