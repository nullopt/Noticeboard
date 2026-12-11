local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Window = require("model/session"), require("view/window")
local Fixtures = require("fixtures")
local Marquee = require("view/marquee")
local Http = require("net/http")
Window.Init()
local function lastDialog() for i = #Fake.roots, 1, -1 do local r = Fake.roots[i]; if r.kind == "Dialog" and not r.destroyed then return r end end end
local T = {}
local windowTick = 1000
local Mock = require("mock_api")
function T.post_opens_a_new_notice_or_edits_mine_or_shows_my_party()
    Fixtures.start(); Window.Open()
    Window.Post(); assert(lastDialog().args[1].title == "Post a notice"); lastDialog():Destroy()
    Fixtures.host(); Window.Post(); assert(lastDialog().args[1].title == "Edit your notice"); lastDialog():Destroy()
    Fixtures.start(); Fixtures.member(); Window.Post()
    assert(lastDialog() == nil)
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    assert(Fake.find(w, "Tabs")[1]:GetActiveIndex() == Window.TAB.GROUP)
    Window.Shutdown()
end
-- A kill made while the window was shut shows the next time it opens.
function T.opening_reads_my_kills_again()
    local Mock = require("mock_api"); Fixtures.start(); Fixtures.stop()   -- this test reads the game's variables
    Mock.vars.BSLAY_KILLS_SOLAK = 13; Window.Open()
    local kills = Session.Me().kills.solak; Mock.vars.BSLAY_KILLS_SOLAK = 12; Window.Shutdown()
    assert(kills == 13, tostring(kills))
end
function T.title_bar_names_my_group()
    local Mock = require("mock_api"); Fixtures.start(); Window.Open(); local w
    for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Fixtures.host(); Window.Refresh(); assert(w.title == "Noticeboard - Amascut - Experienced - World 84", w.title)
    Session.TakeDown(); local r = Mock.requests[#Mock.requests]; assert(r.path == "/notices/n_mine/close")
    Mock.answer(r, Fixtures.answer(Fixtures.sync({ cursor = "b.3" }))); Window.Refresh(); assert(w.title == "Noticeboard", w.title)
    Window.Shutdown()
end
local function liveWindow() for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then return r end end end
function T.the_title_says_when_the_connection_is_lost()
    Fixtures.start(); Window.Open(); local w = liveWindow(); local page = Fake.find(w, "Tabs")[1]:GetPage(Window.TAB.GROUP); local first = page.children[1]
    Session.SetOnline(false); assert(w.title == "Noticeboard - No connection, trying again", w.title)
    Session.SetOnline(true); assert(w.title == "Noticeboard", w.title)
    assert(page.children[1] == first and not first.destroyed)   -- the My group tab was not rebuilt
    Window.Shutdown()
end
function T.closing_the_window_closes_its_dialogs()
    local Poll = require("model/poll"); Fixtures.start(); Window.Open(); assert(Window.IsOpen() and Poll.Running())
    Window.Post(); assert(lastDialog()); Window.Close(); assert(lastDialog() == nil and not Window.IsOpen() and not Poll.Running())
    Window.Open(); Fake.click(liveWindow(), "View"); assert(lastDialog()); Window.Close(); assert(lastDialog() == nil)
    Window.Shutdown()
end
function T.a_window_hidden_by_the_world_map_is_not_visible()
    Fixtures.start(); Window.Open(); local w = liveWindow(); assert(Window.Visible() and Window.IsOpen())
    w.root.hidden = true; assert(not Window.Visible() and Window.IsOpen())
    w.root.hidden = nil; w.root.visibleGlobal = false; assert(not Window.Visible())
    w.root.visibleGlobal = nil; Window.Close(); assert(not Window.Visible() and not Window.IsOpen())
    Window.Shutdown()
end
function T.the_active_tab_is_known_and_told_to_the_poll()
    local Poll = require("model/poll"); Fixtures.start(); Window.Open(); assert(Window.ActiveTab() == Window.TAB.BOARD)
    Window.SelectTab(Window.TAB.GROUP); assert(Window.ActiveTab() == Window.TAB.GROUP and Poll.BoardIn() == nil)
    Window.SelectTab(Window.TAB.BOARD); assert(Poll.BoardIn() ~= nil)
    Window.Shutdown(); assert(not Poll.Running())
end
local function nodesUnder(node, into)
    into = into or {}
    for _, child in ipairs(node.children) do
        into[#into + 1] = child
        nodesUnder(child, into)
    end
    return into
end
function T.a_change_on_another_tab_does_not_rebuild_the_board()
    Fixtures.start()
    Window.Open()
    Window.SelectTab(Window.TAB.GROUP)
    local page = Fake.find(liveWindow(), "Tabs")[1]:GetPage(Window.TAB.BOARD)
    local before = nodesUnder(page)
    Fixtures.host()
    local after = nodesUnder(page)
    assert(#after == #before, #after .. " ~= " .. #before)
    for _, node in ipairs(before) do
        assert(not node.destroyed)
    end
    Window.Shutdown()
end
function T.switching_to_an_out_of_date_tab_refreshes_it_once()
    local BoardView = require("view/board")
    Fixtures.start()
    Window.Open()
    Window.SelectTab(Window.TAB.GROUP)
    local refresh, count = BoardView.Refresh, 0
    BoardView.Refresh = function()
        count = count + 1
        refresh()
    end
    Fixtures.host()
    Fixtures.member()
    Fixtures.host()
    assert(count == 0, count)
    Window.SelectTab(Window.TAB.BOARD)
    BoardView.Refresh = refresh
    assert(count == 1, count)
    Window.Shutdown()
end
local function friendsChatBox()
    local page = Fake.find(liveWindow(), "Tabs")[1]:GetPage(Window.TAB.GROUP)
    return Fake.find(page, "CheckboxButton")[1]
end
-- A tick belongs to the group it was made in: another group's checklist starts unticked even when My group was
-- hidden while the first group ended and the second began.
function T.a_tick_does_not_carry_to_the_next_group()
    Fixtures.start()
    Window.Open()
    Fixtures.member()
    Window.SelectTab(Window.TAB.GROUP)
    local box = friendsChatBox()
    box.args[2].onChange(box, { "fc" })
    Window.SelectTab(Window.TAB.BOARD)
    Session.TakeSync(Fixtures.sync({ cursor = "b.3" }))
    local second = Fixtures.party("n2", "member", { seat = 1, messages = { Fixtures.message(1, "Pellam", "fc") } })
    Session.TakeSync(Fixtures.sync({ cursor = "b.4", notice = second }))
    Window.SelectTab(Window.TAB.GROUP)
    local choices = friendsChatBox().args[1]
    assert(#choices == 1 and choices[1].text == "Join the friends chat of Pellam", #choices)
    assert(choices[1].selected == false)
    Window.Shutdown()
end
-- A tab whose refresh fails stays out of date, so showing it again tries again.
function T.a_failed_refresh_is_tried_again_when_the_tab_is_shown()
    local BoardView = require("view/board")
    Fixtures.start()
    Window.Open()
    Window.SelectTab(Window.TAB.GROUP)
    local refresh, count = BoardView.Refresh, 0
    BoardView.Refresh = function()
        count = count + 1
        error("draw failed")
    end
    Fixtures.host()
    Window.SelectTab(Window.TAB.BOARD)
    Window.SelectTab(Window.TAB.GROUP)
    Window.SelectTab(Window.TAB.BOARD)
    BoardView.Refresh = refresh
    assert(count == 2, count)
    Window.Shutdown()
end
-- A change made before the window is first built is drawn by the build, so the first visit to a tab draws nothing more.
function T.a_tab_built_after_a_change_is_not_refreshed_on_its_first_visit()
    local GroupView = require("view/group")
    Fixtures.start()
    Window.Open()
    Window.Close()
    Window.Shutdown()
    Fixtures.host()
    Window.Open()
    local refresh, count = GroupView.Refresh, 0
    GroupView.Refresh = function()
        count = count + 1
        refresh()
    end
    Window.SelectTab(Window.TAB.GROUP)
    GroupView.Refresh = refresh
    assert(count == 0, count)
    Window.Shutdown()
end
function T.a_change_while_closed_refreshes_the_shown_tab_when_it_opens()
    local BoardView = require("view/board")
    Fixtures.start()
    Window.Open()
    Window.Close()
    local refresh, count = BoardView.Refresh, 0
    BoardView.Refresh = function()
        count = count + 1
        refresh()
    end
    Fixtures.host()
    assert(count == 0, count)
    Window.Open()
    BoardView.Refresh = refresh
    assert(count == 1, count)
    Window.Shutdown()
end
-- A character switch noticed by the poll resets the session before the window closes, so no
-- tab shows the last character's group to the newcomer.
function T.a_character_switch_closes_the_window_and_forgets_the_group()
    local Mock, Poll = require("mock_api"), require("model/poll"); Fixtures.start(); Window.Open(); Fixtures.member()
    local shown; Poll.OnLost(function() shown = Session.Role(); Window.Close() end)
    Mock.player = { name = "Other", levels = {} }; Mock.fire("Logic", { logicTick = 100000 })
    assert(shown == "none" and not Window.IsOpen() and not Poll.Running() and Session.Me().name == "Other")
    assert(Fake.has(Fake.find(liveWindow(), "Tabs")[1]:GetPage(Window.TAB.GROUP), "You are not in a group."))
    Poll.OnLost(nil); Window.Shutdown()
end
local function runTicks(n)
    for _ = 1, n do
        windowTick = windowTick + 1
        Mock.fire("Logic", { logicTick = windowTick })
    end
end
local function hostWithOneWaiting()
    Fixtures.start()
    Fixtures.host()
    local sync = Fixtures.hostSync()
    sync.applicants = require("net/json").Array({ Fixtures.meets("a_1", "Mossgiant") })
    return sync
end
function T.closing_sends_nothing_more()
    Fixtures.start()
    Window.Open()
    local before = #Mock.requests
    Session.Withdraw("a1")
    local heard = {}
    Session.Pin({ boss = "amascut", mode = "Normal", purpose = "experienced", world = 84, loot = "split",
        autoAccept = false, requirements = {}, seats = { { role = "DPS", member = "You" }, { role = "DPS" } } }, 15,
        function(ok) heard[#heard + 1] = ok end)
    assert(#Mock.requests == before + 1)
    Window.Close()
    Mock.answer(Mock.requests[before + 1], { status = 204 })
    runTicks(3000)
    assert(#Mock.requests == before + 1, #Mock.requests - before)
    assert(#heard == 1 and heard[1] == false)
    Window.Shutdown()
end
function T.closing_with_a_follow_up_in_flight_does_not_block_later_follow_ups()
    local sync = hostWithOneWaiting()
    sync.notice.autoAccept = true
    Window.Open()
    runTicks(30)
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = require("net/json").Encode(sync) })
    assert(Mock.requests[#Mock.requests].path == "/applications/a_1/accept")
    local before = #Mock.requests
    Window.Close()
    Window.Open()
    runTicks(30)
    assert(Mock.requests[#Mock.requests].path:find("^/sync"), Mock.requests[#Mock.requests].path)
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = require("net/json").Encode(sync) })
    assert(#Mock.requests > before)
    assert(Mock.requests[#Mock.requests].path == "/applications/a_1/accept", Mock.requests[#Mock.requests].path)
    Window.Shutdown()
end
function T.closing_and_opening_quickly_sends_one_sync()
    Fixtures.start()
    Window.Open()
    runTicks(30)
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = require("net/json").Encode(Fixtures.sync()) })
    runTicks(30)
    assert(Mock.requests[#Mock.requests].path == "/board", Mock.requests[#Mock.requests].path)
    local before = #Mock.requests
    Window.Close()
    Window.Open()
    runTicks(30)
    assert(#Mock.requests == before + 1, #Mock.requests - before)
    assert(Mock.requests[#Mock.requests].path:find("^/sync"), Mock.requests[#Mock.requests].path)
    Window.Shutdown()
end
function T.closing_leaves_no_tick_running()
    Window.Shutdown()
    Marquee.Shutdown()
    Fixtures.start()
    Window.Open()
    Window.Refresh()
    runTicks(30)
    assert(Http.Busy(), "a request is in flight")
    assert(Mock.subscribers.Logic["noticeboard-marquee"], "the board's long titles start the marquee")
    assert(Mock.subscribers.Logic["noticeboard-poll"])
    Window.Close()
    assert(Mock.subscribers.Logic["noticeboard-marquee"] == nil)
    assert(Mock.subscribers.Logic["noticeboard-poll"] == nil)
    for key in pairs(Mock.subscribers.Logic or {}) do
        assert(not key:find("^noticeboard"), key)
    end
    Window.Shutdown()
end
function T.opening_again_starts_the_marquee()
    Window.Shutdown()
    Marquee.Shutdown()
    Fixtures.start()
    Window.Open()
    Window.Refresh()
    Window.Close()
    Window.Open()
    assert(Mock.subscribers.Logic["noticeboard-marquee"])
    Window.Shutdown()
end
-- A step that fails is logged; the steps after it still run.
function T.one_failing_close_step_does_not_stop_the_others()
    local Poll = require("model/poll")
    local NoticeView, PostView, GearView = require("view/notice"), require("view/post"), require("view/gear")
    local close, dropped, gearClosed = NoticeView.Close, 0, false
    local drop, gear = Session.DropRequests, GearView.Close
    Fixtures.start()
    Window.Open()
    Window.Post()
    assert(lastDialog())
    NoticeView.Close = function() error("notice failed") end
    Session.DropRequests = function() dropped = dropped + 1 end
    GearView.Close = function() gearClosed = true end
    local ok = pcall(Window.Close)
    NoticeView.Close, Session.DropRequests, GearView.Close = close, drop, gear
    assert(ok)
    assert(lastDialog() == nil)
    assert(gearClosed)
    assert(not Poll.Running())
    assert(dropped == 1)
    Window.Shutdown()
end
return T
