local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Json = require("net/json")
local Session = require("model/session")
local Poll = require("model/poll")
local T = {}
local tick
local alerts = {}
Session.OnAlert(function(kind, data) alerts[#alerts + 1] = { kind = kind, data = data } end)
local function start(opts)
    Poll.Stop(); Poll.VisibleWhen(nil); Poll.OnCountdown(nil); Poll.OnLost(nil)
    Fixtures.start(opts); Session.Reset(); tick = 1000; alerts = {}; Poll.SetBoardShowing(true)
end
local function run(n) for _ = 1, n do tick = tick + 1; Mock.fire("Logic", { logicTick = tick }) end end
local function count() return #Mock.requests end
local function last() return Mock.requests[#Mock.requests] end
local function answerSync(parts) Mock.answer(last(), { status = 200, data = Json.Encode(Fixtures.sync(parts)) }) end
local function answerBoard() Mock.answer(last(), { status = 200, data = Json.Encode(Fixtures.board()) }) end
-- Answers whatever is in flight, so Http.Busy() never holds a request back and only the pace counts.
local function answerPending(boardPace)
    local r = last()
    if r and r.active then
        if r.path == "/board" then
            local board = Fixtures.board()
            board.nextPollSeconds = boardPace or board.nextPollSeconds
            Mock.answer(r, { status = 200, data = Json.Encode(board) })
        else
            Mock.answer(r, { status = 204 })
        end
    end
end

local function runAnswering(ticks, boardPace)
    for _ = 1, ticks / 25 do
        run(25)
        answerPending(boardPace)
    end
end

-- The answer in which I host a notice: alone, or with a second member in seat 2.
local function answerHostSync(nextPollSeconds, withMember)
    local sync = Fixtures.hostSync()
    sync.cursor, sync.nextPollSeconds = "b.4", nextPollSeconds
    if withMember then
        sync.notice.seats[2].member = { id = "p_2", name = "Quillon", status = "Not ready", away = false }
    end
    Mock.answer(last(), { status = 200, data = Json.Encode(sync) })
end

function T.a_fast_server_pace_is_held_to_five_seconds()
    start()
    Poll.Start()
    run(30)
    answerSync({ cursor = "b.4", nextPollSeconds = 0.1 })
    Poll.SetBoardShowing(false)
    local at = count()
    runAnswering(3000)
    assert(count() - at >= 8 and count() - at <= 12, count() - at)
end

function T.a_host_on_their_own_is_held_to_five_seconds()
    start()
    Poll.Start()
    run(30)
    answerHostSync(0.1)
    Poll.SetBoardShowing(false)
    local at = count()
    runAnswering(3000)
    assert(count() - at >= 8 and count() - at <= 12, count() - at)
end

function T.a_fast_server_pace_in_a_group_is_held_to_three_seconds()
    start()
    Poll.Start()
    run(30)
    answerHostSync(0.1, true)
    Poll.SetBoardShowing(false)
    local at = count()
    runAnswering(3000)
    assert(count() - at >= 15 and count() - at <= 20, count() - at)
end

function T.a_fast_board_pace_is_held_to_twenty_seconds()
    start()
    Poll.Start()
    run(30)
    answerSync({ cursor = "b.4", nextPollSeconds = 0 })
    run(30)
    local board = Fixtures.board()
    board.nextPollSeconds = 0.1
    Mock.answer(last(), { status = 200, data = Json.Encode(board) })
    local at = count()
    runAnswering(3000, 0.1)
    assert(count() - at >= 2 and count() - at <= 3, count() - at)
end

-- A server pace of 0.1 is held to 20 seconds, then tripled for a host: one board in 60 seconds, not one in 20.
function T.a_fast_board_pace_for_a_host_is_held_to_sixty_seconds()
    start()
    Poll.Start()
    run(30)
    answerHostSync(0)
    run(30)
    local board = Fixtures.board()
    board.nextPollSeconds = 0.1
    Mock.answer(last(), { status = 200, data = Json.Encode(board) })
    local boards = 0
    for _ = 1, 3100 / 25 do
        run(25)
        local r = last()
        if r.active and r.path == "/board" then boards = boards + 1 end
        answerPending(0.1)
    end
    assert(boards == 1, boards)
end

function T.nothing_is_sent_before_start() start(); run(3000); assert(count() == 0) end
function T.start_syncs_then_fetches_the_board()
    start(); Poll.Start(); run(30); assert(count() == 1 and last().path == "/sync?cursor=")
    answerSync({ cursor = "b.4" }); run(30); assert(count() == 2 and last().path == "/board"); answerBoard(); assert(#Session.Notices() == 8)
end
function T.the_board_comes_every_20_seconds_on_the_board_tab_only()
    start(); Poll.Start(); run(30); answerSync(); run(30); answerBoard(); local at = count()
    run(940); assert(count() == at); run(120); assert(count() == at + 1 and last().path == "/board"); answerBoard()
    Poll.SetBoardShowing(false); run(3000); assert(count() == at + 1)
    Poll.SetBoardShowing(true); run(30); assert(count() == at + 2)
end
function T.sync_follows_the_servers_pace()
    start(); Poll.Start(); run(30); answerSync({ cursor = "b.4", nextPollSeconds = 5 }); Poll.SetBoardShowing(false); local at = count()
    run(200); assert(count() == at); run(100); assert(count() == at + 1 and last().path == "/sync?cursor=b.4")
    Mock.answer(last(), { status = 204 }); run(200); assert(count() == at + 1); run(100); assert(count() == at + 2 and last().path == "/sync?cursor=b.4")
    answerSync({ cursor = "b.5", nextPollSeconds = 0 }); run(3000); assert(count() == at + 2)
end
function T.no_poll_while_a_request_is_in_flight()
    start(); Poll.Start(); run(30); answerSync({ nextPollSeconds = 5 }); Poll.SetBoardShowing(false); run(300); local at = count(); run(1000); assert(count() == at)
end
function T.an_action_answer_restarts_the_sync_clock()
    start(); Poll.Start(); run(30); answerSync(); run(30); answerBoard(); Poll.SetBoardShowing(false); Session.Apply("n2", "DPS"); local at = count()
    Mock.answer(last(), { status = 201, data = Json.Encode({ id = "a_9", sync = Fixtures.sync({ cursor = "b.6", nextPollSeconds = 5 }) }) })
    run(200); assert(count() == at); run(100); assert(count() == at + 1 and last().path == "/sync?cursor=b.6")
end
function T.stop_stops()
    start(); Poll.Start(); run(30); Poll.Stop(); assert(Mock.subscribers.Logic == nil or Mock.subscribers.Logic["noticeboard-poll"] == nil)
    answerSync({ cursor = "b.4", nextPollSeconds = 3 }); assert(Session.Cursor() == "b.4"); run(3000); assert(count() == 1)
end
function T.a_failed_poll_backs_off_and_says_offline()
    start(); Poll.Start(); run(30); answerSync({ nextPollSeconds = 5 }); Poll.SetBoardShowing(false); run(300); local at = count()
    Mock.fail(last(), { timedOut = true }); assert(not Session.Online())
    run(440); assert(count() == at); run(120); assert(count() == at + 1)          -- held back 10 seconds
    Mock.fail(last(), { timedOut = true }); run(940); assert(count() == at + 1); run(120); assert(count() == at + 2)   -- then 20
    answerSync({ nextPollSeconds = 5 }); assert(Session.Online()); run(300); assert(count() == at + 3)
end
function T.the_wait_after_failures_stops_at_two_minutes()
    start(); Poll.Start(); run(30); answerSync({ nextPollSeconds = 5 }); Poll.SetBoardShowing(false); run(300)
    for _, wait in ipairs({ 500, 1000, 2000, 4000, 6000, 6000, 6000 }) do   -- 10, 20, 40, 80, then 120 seconds
        Mock.fail(last(), { timedOut = true }); local at = count(); run(wait - 60); assert(count() == at, wait); run(120); assert(count() == at + 1, wait)
    end
end
function T.slow_down_waits_as_long_as_told()
    start(); Poll.Start(); run(30); local at = count()
    Mock.answer(last(), { status = 429, data = '{"error":"slow_down"}', header = "Retry-After: 30" }); Poll.SetBoardShowing(false)
    run(1440); assert(count() == at); run(120); assert(count() == at + 1)
end
-- A 429 whose body is not the server's JSON (a proxy's page) still waits as long as told.
function T.slow_down_from_a_page_that_is_not_json_waits_as_long_as_told()
    start(); Poll.Start(); run(30); local at = count()
    Mock.answer(last(), { status = 429, data = "<html>Too many requests</html>", header = "Retry-After: 30" }); Poll.SetBoardShowing(false)
    run(1440); assert(count() == at); run(120); assert(count() == at + 1)
end
function T.the_refresh_button_is_held_to_once_in_five_seconds()
    start(); Poll.Start(); run(30); answerSync(); run(30); answerBoard(); local at = count()
    Poll.RefreshBoard(); run(60); assert(count() == at); run(250); Poll.RefreshBoard(); run(30); assert(count() == at + 1)
end
-- A board pace of 0 schedules nothing; the board comes only when asked for.
function T.a_board_pace_of_0_fetches_the_board_only_when_asked()
    start(); Poll.Start(); run(30); answerSync(); run(30)
    local board = Fixtures.board(); board.nextPollSeconds = 0
    Mock.answer(last(), { status = 200, data = Json.Encode(board) }); local at = count()
    run(3000); assert(count() == at)
    Poll.RefreshBoard(); run(30); assert(count() == at + 1 and last().path == "/board")
end
function T.a_stale_error_brings_a_sync()
    start(); Poll.Start(); run(30); answerSync(); Poll.SetBoardShowing(false); Session.Withdraw("a1"); Mock.answer(last(), { status = 404, data = '{"error":"not_found"}' })
    local at = count(); run(30); assert(count() == at + 1 and last().path:find("^/sync"))
end
function T.a_204_after_a_stale_refusal_ends_the_wanted_sync()
    start()
    Poll.Start()
    run(30)
    answerSync({ cursor = "b.4", nextPollSeconds = 0 })
    Poll.SetBoardShowing(false)
    Session.Withdraw("a1")
    Mock.answer(last(), { status = 404, data = '{"error":"not_found"}' })
    run(30)
    assert(last().path:find("^/sync"))
    Mock.answer(last(), { status = 204 })
    local at = count()
    run(3000)
    assert(count() == at, count() - at)
end

function T.a_board_the_session_cannot_take_is_held_back()
    start()
    Poll.Start()
    run(30)
    answerSync({ cursor = "b.4", nextPollSeconds = 0 })
    run(30)
    local board = Fixtures.board()
    board.notices[2] = 7
    Mock.answer(last(), { status = 200, data = Json.Encode(board) })
    local at = count()
    for _ = 1, 120 do
        run(25)
        if last().path == "/board" and last().active then
            Mock.answer(last(), { status = 200, data = Json.Encode(board) })
        end
    end
    assert(count() - at <= 3, count() - at)
end

function T.a_first_sync_the_session_cannot_take_is_held_back()
    start()
    Poll.Start()
    run(30)
    local sync = Fixtures.memberSync()
    sync.notice.boss = "newboss"
    Mock.answer(last(), { status = 200, data = Json.Encode(sync) })
    Poll.SetBoardShowing(false)
    local at = count()
    for _ = 1, 120 do
        run(25)
        if last().path:find("^/sync") and last().active then
            Mock.answer(last(), { status = 200, data = Json.Encode(sync) })
        end
    end
    assert(count() - at <= 3, count() - at)
end

-- A sync answer in which I host n1 (which accepts by itself) with these applicants waiting.
local function hosting(applicants)
    return { notice = Fixtures.party("n1", "host", { seat = 1, id = "n_mine" }), nextPollSeconds = 5, applicants = Json.Array(applicants) }
end
local function meets(id, name) return Fixtures.applicant(id, name, "DPS", { meetsAll = true }) end
function T.a_follow_up_goes_after_each_sync_answer()
    start(); Poll.Start(); run(30); answerSync(hosting({ meets("a_1", "Mossgiant"), meets("a_2", "Quillon") })); Poll.SetBoardShowing(false)
    assert(last().path == "/applications/a_1/accept")
    Mock.answer(last(), { status = 200, data = Json.Encode({ sync = Fixtures.sync(hosting({ meets("a_2", "Quillon") })) }) }); local at = count()
    run(300); assert(count() == at + 1 and last().path:find("^/sync")); Mock.answer(last(), { status = 204 })   -- an unchanged answer counts too
    assert(count() == at + 2 and last().path == "/applications/a_2/accept")
end
function T.nothing_follows_a_late_answer()
    start(); Poll.Start(); run(30); answerSync(hosting({ meets("a_1", "Mossgiant"), meets("a_2", "Quillon") }))
    assert(last().path == "/applications/a_1/accept"); Poll.Stop(); local at = count()
    Mock.answer(last(), { status = 200, data = Json.Encode({ sync = Fixtures.sync(hosting({ meets("a_2", "Quillon") })) }) })
    assert(count() == at and #Session.Applicants() == 1); run(600); assert(count() == at)   -- the state is taken, and nothing is sent
end
-- A poll answered no_key after the window closed registers and repeats once, as the same call;
-- its answer starts nothing more.
function T.a_late_no_key_repeats_once_and_starts_nothing_more()
    start(); Poll.Start(); run(30); Poll.Stop()
    Mock.answer(last(), { status = 401, data = '{"error":"no_key"}' }); assert(count() == 2 and last().path == "/register")
    Mock.answer(last(), { status = 200, data = '{"key":"k2","playerId":"p_me"}' }); assert(count() == 3 and last().path == "/sync?cursor=")
    answerSync(hosting({ meets("a_1", "Mossgiant") })); assert(count() == 3); run(3000); assert(count() == 3)
end
function T.a_hidden_window_does_not_poll()
    start(); local visible = false; Poll.VisibleWhen(function() return visible end); Poll.Start(); run(600); assert(count() == 0)
    visible = true; run(30); assert(count() == 1)
end
-- A sync answer that arrives after the window was hidden starts no follow-up (an auto-accept or
-- values); the next answer once it is seen again does.
function T.a_sync_answered_while_hidden_starts_no_follow_up()
    start(); local visible = true; Poll.VisibleWhen(function() return visible end); Poll.Start(); run(30); assert(count() == 1)
    visible = false; answerSync(hosting({ meets("a_1", "Mossgiant") })); assert(count() == 1 and #Session.Applicants() == 1)
    run(600); assert(count() == 1)
    visible = true; run(300); assert(count() == 2 and last().path:find("^/sync")); Mock.answer(last(), { status = 204 })
    assert(count() == 3 and last().path == "/applications/a_1/accept")
end
-- A Retry-After longer than ten minutes waits ten minutes.
function T.a_long_retry_after_waits_ten_minutes_at_most()
    start(); Poll.Start(); run(30); local at = count()
    Mock.answer(last(), { status = 429, data = '{"error":"slow_down"}', header = "Retry-After: 86400" }); Poll.SetBoardShowing(false)
    run(30000 - 60); assert(count() == at); run(120); assert(count() == at + 1)
end
-- A Retry-After of 0 cannot shorten the backoff: the sync pace of 5 seconds doubles for each failure in a row.
function T.a_retry_after_of_zero_still_backs_off()
    start()
    Poll.Start()
    run(30)
    answerSync({ nextPollSeconds = 5 })
    Poll.SetBoardShowing(false)
    local at = count()
    for _ = 1, 3000 / 25 do
        run(25)
        local r = last()
        if r.active then Mock.answer(r, { status = 429, data = "", header = "Retry-After: 0" }) end
    end
    assert(count() - at >= 2 and count() - at <= 4, count() - at)
end
function T.a_refusal_that_cannot_get_better_stops_the_loop()
    start(); Poll.Start(); run(30); Mock.answer(last(), { status = 403, data = '{"error":"banned"}' }); local at = count()
    assert(alerts[#alerts].kind == "error" and alerts[#alerts].data.text == "This account or connection is blocked from Noticeboard.")
    assert(not Poll.Running() and Session.Online()); run(6000); assert(count() == at and #alerts == 1)
end
function T.the_board_comes_a_third_as_often_in_a_group()
    start(); Poll.Start(); run(30); answerSync({ notice = Fixtures.party("n1", "member", { seat = 4 }) }); run(30); answerBoard(); local at = count()
    run(2900); assert(count() == at); run(200); assert(count() == at + 1 and last().path == "/board")
end
function T.the_countdown_counts_to_the_next_board()
    start(); local seen = {}; Poll.OnCountdown(function(s) seen[#seen + 1] = s == nil and "-" or s end)
    Poll.Start(); run(30); answerSync(); run(30); answerBoard(); run(100)
    assert(Poll.BoardIn() == 18 and (seen[#seen] == 18 or seen[#seen] == 19), tostring(seen[#seen]))   -- fetched at tick 1060, now 1160
    for i = 2, #seen do assert(seen[i] ~= seen[i - 1]) end                                         -- only changes are told
    Poll.SetBoardShowing(false); assert(Poll.BoardIn() == nil and seen[#seen] == "-")
    Poll.SetBoardShowing(true); Poll.Stop(); assert(Poll.BoardIn() == nil)
end
function T.the_countdown_counts_to_a_retry()
    start(); Poll.Start(); run(30); answerSync(); run(30); assert(last().path == "/board" and Poll.BoardIn() == 0)   -- in flight
    Mock.fail(last(), { timedOut = true }); run(30)                                     -- failed at tick 1060: held 40 seconds
    assert(Poll.BoardIn() == 40, tostring(Poll.BoardIn()))                              -- now 1090, retry at 3060
end
function T.opening_again_costs_no_request()
    start(); Poll.Start(); run(30); answerSync(); run(30); answerBoard(); local at = count()
    Poll.Start(); run(60); assert(count() == at)                                                       -- already running
    Poll.Stop(); Poll.Start(); run(60); assert(count() == at + 1 and last().path:find("^/sync")); answerSync(); run(60)
    assert(count() == at + 1)                                                                          -- the board was fetched under 5 seconds ago
end
-- The check-in carries the world only while I am in a group (the sharing screen says so): the friends list's
-- world, or 0 when it cannot be read, so the group sees it as unknown rather than a stale world.
function T.sync_carries_the_world_only_in_a_group()
    start(); Mock.friendsWorld = "World 205"; Poll.Start(); run(30); assert(last().path == "/sync?cursor=", last().path)
    answerSync({ cursor = "b.4", nextPollSeconds = 3, notice = Fixtures.party("n1", "member", { seat = 4 }) }); Poll.SetBoardShowing(false); run(200)
    assert(last().path == "/sync?cursor=b.4&world=205", last().path)
    Mock.answer(last(), { status = 204 }); Mock.friendsWorld = nil; run(200)
    assert(last().path == "/sync?cursor=b.4&world=0", last().path)
end
function T.a_world_hop_only_pauses()
    start(); local lost = 0; Poll.OnLost(function() lost = lost + 1 end); Poll.Start(); run(30); answerSync({ cursor = "b.4", nextPollSeconds = 3 }); Poll.SetBoardShowing(false)
    local at, player = count(), Mock.player; Mock.player = nil; run(500); assert(count() == at and lost == 0 and Poll.Running())
    Mock.player = player; run(60); assert(count() == at + 1 and last().path == "/sync?cursor=b.4" and lost == 0)
end
function T.switching_character_resets()
    start(); local lost = 0; Poll.OnLost(function() lost = lost + 1 end); Poll.Start(); run(30); answerSync({ nextPollSeconds = 3 }); local at = count()
    Mock.player = { name = "Other", levels = {} }; run(300)
    assert(count() == at and lost == 1 and Session.Me().name == "Other" and Session.Ready() == "consent" and Mock.subscribers.Logic["noticeboard-poll"] == nil)
end
-- The newcomer never sees the last character's group; the reset comes before OnLost.
function T.switching_character_forgets_the_group_before_anyone_is_told()
    start(); local role; Poll.OnLost(function() role = Session.Role() end); Poll.Start(); run(30)
    answerSync({ notice = Fixtures.party("n1", "member", { seat = 4 }), nextPollSeconds = 3 }); assert(Session.Role() == "member")
    Mock.player = { name = "Other", levels = {} }; run(30); assert(role == "none" and Session.Party() == nil)
end
function T.staying_logged_out_stops()
    start(); local lost = 0; Poll.OnLost(function() lost = lost + 1 end); Poll.Start(); run(30); answerSync({ nextPollSeconds = 3 }); local at = count()
    Mock.player = nil; run(2900); assert(count() == at and lost == 0)
    run(200); assert(count() == at and lost == 1 and Session.Ready() == "logged_out" and not Poll.Running())
end
return T
