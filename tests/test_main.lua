local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
Fixtures.start()
require("main")
Fixtures.answers()
local Window = require("view/window")
local T = {}
local steps = {}
function steps.a_no_request_before_the_window_opens() Mock.fire("Logic", { logicTick = 10 }); assert(#Mock.requests == 0) end
-- The promise to Jagex: a window nobody can see sends nothing, through the real wiring (PrettyUI hides
-- every window while the world map has focus, without closing it). Ticks the poll loop and answers each request it
-- sends; returns the last tick.
local Json = require("net/json")
local function ticks(from, n)
    local tick = from
    for _ = 1, n do
        tick = tick + 1; Mock.fire("Logic", { logicTick = tick })
        for _, r in ipairs(Mock.requests) do
            if r.active and r.path:find("^/sync") then
                Mock.answer(r, { status = 200, data = Json.Encode(Fixtures.sync({ cursor = "b.h", nextPollSeconds = 3 })) })
            elseif r.active and r.path == "/board" then
                Mock.answer(r, { status = 200, data = Json.Encode(Fixtures.board()) })
            end
        end
    end
    return tick
end
function steps.hidden_window_sends_nothing()
    require("model/poll").Stop()   -- a loop an earlier test file left running starts afresh
    Window.Open(); local tick = ticks(20000, 100); assert(#Mock.requests >= 2)
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    w.root.hidden = true; local before = #Mock.requests
    tick = ticks(tick, 1500); assert(#Mock.requests == before, "30 seconds hidden: a sync was due ten times, the board once")
    w.root.hidden = false; ticks(tick, 200); assert(#Mock.requests > before, "seen again, it polls")
    Window.Close()
end
function steps.open_starts_polling_and_close_stops_it()
    Window.Open(); Mock.fire("Logic", { logicTick = 50 }); assert(#Mock.requests >= 1)
    Window.Close(); assert(Mock.subscribers.Logic["noticeboard-poll"] == nil)
end
-- Each of the next two ends with a sync that leaves the group, so the steps after them still find no group.
function steps.message_alerts_are_silent_on_the_group_tab()
    local Session = require("model/session"); Window.Open(); Fixtures.member()
    local function popupsAfter(seq, tab)
        Window.SelectTab(tab); local before = #Fake.roots
        local party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(seq, "Harrow", "starting") } })
        Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b." .. seq, nextPollSeconds = 3 }))
        local n = 0; for i = before + 1, #Fake.roots do if Fake.roots[i].kind == "AchievementPopup" then n = n + 1 end end
        return n
    end
    assert(popupsAfter(9, Window.TAB.GROUP) == 0 and popupsAfter(10, Window.TAB.BOARD) == 1)
    Session.TakeSync(Fixtures.sync({ cursor = "b.left10" })); assert(Session.Role() == "none")
end
function steps.only_errors_show_while_the_window_is_closed()
    local Session = require("model/session"); Window.Open(); Fixtures.member(); Window.Close(); local before = #Fake.roots
    local party = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(20, "Harrow", "starting") } })
    Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b.20", nextPollSeconds = 3 })); assert(#Fake.roots == before)
    Session.RaiseError({ error = "notice_full" }); assert(Fake.roots[#Fake.roots].kind == "AchievementPopup")
    Session.TakeSync(Fixtures.sync({ cursor = "b.left20" })); assert(Session.Role() == "none")
end
function steps.popup_on_auto_accept()
    local Session = require("model/session")
    Session.TakeSync(Fixtures.sync({ cursor = "b.8" }))   -- from no group
    local function popups() local n = 0; for _, r in ipairs(Fake.roots) do if r.kind == "AchievementPopup" then n = n + 1 end end; return n end
    local before = popups()
    Fixtures.member()
    assert(popups() == before + 1)
end
function steps.launcher_opens_the_window()
    Mock.fire("ContentLayerReady", { component = { width = 229, height = 243 } })
    Fake.click(Fake.roots[#Fake.roots], "Open the board")   -- the launcher, just made
    local windows = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then windows = windows + 1 end end
    assert(windows == 1)
end
function steps.open_twice_makes_one_window()
    Window.Open(); Window.Open()
    local windows = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then windows = windows + 1 end end
    assert(windows == 1)
end
function steps.window_has_three_tabs() local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" then w = r end end; assert(#Fake.find(w, "Tabs")[1].args[1] == 3) end
function steps.open_applications_tab()
    Window.Open(); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    local page = Fake.find(w, "Tabs")[1]:GetPage(Window.TAB.APPLICATIONS); assert(#Fake.find(page, "Table") == 1)
end
function steps.open_group_tab()
    Window.Open(); Window.SelectTab(Window.TAB.GROUP); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    assert(Fake.has(Fake.find(w, "Tabs")[1]:GetPage(Window.TAB.GROUP), "You are not in a group."))
end
function steps.open_post_dialog()
    Window.Open(); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Fake.click(Fake.find(w, "Tabs")[1]:GetPage(Window.TAB.BOARD), "Post a notice")
    local d; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then d = r end end
    assert(d and Fake.has(d, "How it will look")); Fake.click(d, "Cancel"); assert(d.destroyed)
end
function steps.open_settings_layer()
    Mock.fire("SettingsLayerReady", { component = { width = 572, height = 300 } })
    local last = Fake.roots[#Fake.roots]; assert(last.kind == "SimpleView" and #Fake.find(last, "Tabs") == 1)
end
function steps.open_view_dialog()
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Fake.click(w, "View")   -- the first card's View button
    local dialogs = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then dialogs = dialogs + 1 end end
    assert(dialogs == 1)
end
function steps.shutdown_leaves_no_request_and_no_tick()
    local Http = require("net/http")
    Window.Open()
    Http.Send("GET", "/board", nil, nil, function() end)
    Http.Send("GET", "/sync", nil, nil, function() end)
    assert(Http.Busy() and Mock.subscribers.Logic["noticeboard-http"] ~= nil)
    PluginShutdown()
    assert(not Http.Busy())
    for key in pairs(Mock.subscribers.Logic or {}) do
        assert(not key:find("^noticeboard"), key)
    end
end
function steps.shutdown_destroys_everything()
    PluginShutdown(); for _, r in ipairs(Fake.roots) do assert(r.destroyed, r.kind) end
end
-- One test: the steps share one running plugin and depend on the order they run in.
local ORDER = {
    "a_no_request_before_the_window_opens",
    "hidden_window_sends_nothing",
    "open_starts_polling_and_close_stops_it",
    "message_alerts_are_silent_on_the_group_tab",
    "only_errors_show_while_the_window_is_closed",
    "launcher_opens_the_window",
    "open_twice_makes_one_window",
    "window_has_three_tabs",
    "open_applications_tab",
    "open_group_tab",
    "open_post_dialog",
    "open_settings_layer",
    "open_view_dialog",
    "popup_on_auto_accept",
    "shutdown_leaves_no_request_and_no_tick",
    "shutdown_destroys_everything",
}
function T.the_plugin_from_load_to_shutdown()
    for _, name in ipairs(ORDER) do
        local ok, err = pcall(steps[name])
        if not ok then error(name .. ": " .. tostring(err), 0) end
    end
end
return T
