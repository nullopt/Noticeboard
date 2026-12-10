local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Window = require("model/session"), require("view/window")
local Fixtures = require("fixtures")
local function lastDialog() for i = #Fake.roots, 1, -1 do local r = Fake.roots[i]; if r.kind == "Dialog" and not r.destroyed then return r end end end
local T = {}
function T.post_opens_a_new_notice_or_edits_mine_or_shows_my_party()
    Fixtures.start(); Window.Open()
    Window.Post(); assert(lastDialog().args[1].title == "Post a notice"); lastDialog():Destroy()
    Fixtures.host(); Window.Post(); assert(lastDialog().args[1].title == "Edit your notice"); lastDialog():Destroy()
    Fixtures.start(); Fixtures.member(); Window.Post()
    assert(lastDialog() == nil)
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    assert(Fake.find(w, "Tabs")[1]:GetActiveIndex() == 2)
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
    Fixtures.start(); Window.Open(); local w = liveWindow(); local page = Fake.find(w, "Tabs")[1]:GetPage(2); local first = page.children[1]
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
    local Poll = require("model/poll"); Fixtures.start(); Window.Open(); assert(Window.ActiveTab() == 1)
    Window.SelectTab(2); assert(Window.ActiveTab() == 2 and Poll.BoardIn() == nil)
    Window.SelectTab(1); assert(Poll.BoardIn() ~= nil)
    Window.Shutdown(); assert(not Poll.Running())
end
-- Carried from Task 7: a character switch noticed by the poll resets the session before the window closes, so no
-- tab shows the last character's group to the newcomer.
function T.a_character_switch_closes_the_window_and_forgets_the_group()
    local Mock, Poll = require("mock_api"), require("model/poll"); Fixtures.start(); Window.Open(); Fixtures.member()
    local shown; Poll.OnLost(function() shown = Session.Role(); Window.Close() end)
    Mock.player = { name = "Other", levels = {} }; Mock.fire("Logic", { logicTick = 100000 })
    assert(shown == "none" and not Window.IsOpen() and not Poll.Running() and Session.Me().name == "Other")
    assert(Fake.has(Fake.find(liveWindow(), "Tabs")[1]:GetPage(2), "You are not in a group."))
    Poll.OnLost(nil); Window.Shutdown()
end
return T
