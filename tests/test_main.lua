local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
Fixtures.start()
require("main")
Fixtures.answers()
local Window = require("view/window")
local T = {}
-- Runs after the open_* tests and before shutdown (tests run in name order).
function T.popup_on_auto_accept()
    local Session = require("model/session")
    Session.TakeSync(Fixtures.sync({ cursor = "b.8" }))   -- from no group
    local function popups() local n = 0; for _, r in ipairs(Fake.roots) do if r.kind == "AchievementPopup" then n = n + 1 end end; return n end
    local before = popups()
    Fixtures.member()
    assert(popups() == before + 1)
end
function T.launcher_opens_the_window()
    Mock.fire("ContentLayerReady", { component = { width = 229, height = 243 } })
    Fake.click(Fake.roots[1], "Open the board")
    local windows = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then windows = windows + 1 end end
    assert(windows == 1)
end
function T.open_twice_makes_one_window()
    Window.Open(); Window.Open()
    local windows = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then windows = windows + 1 end end
    assert(windows == 1)
end
function T.window_has_three_tabs() local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" then w = r end end; assert(#Fake.find(w, "Tabs")[1].args[1] == 3) end
function T.open_applications_tab()
    Window.Open(); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    local page = Fake.find(w, "Tabs")[1]:GetPage(3); assert(#Fake.find(page, "Table") == 1)
end
function T.open_group_tab()
    Window.Open(); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    assert(Fake.has(Fake.find(w, "Tabs")[1]:GetPage(2), "You are not in a group."))
end
function T.open_post_dialog()
    Window.Open(); local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Fake.click(Fake.find(w, "Tabs")[1]:GetPage(1), "Post a notice")
    local d; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then d = r end end
    assert(d and Fake.has(d, "How it will look")); Fake.click(d, "Cancel"); assert(d.destroyed)
end
function T.open_settings_layer()
    Mock.fire("SettingsLayerReady", { component = { width = 572, height = 300 } })
    local last = Fake.roots[#Fake.roots]; assert(last.kind == "SimpleView" and #Fake.find(last, "Tabs") == 1)
end
-- Runs after open_twice_makes_one_window (tests run in name order) and before shutdown.
function T.open_view_dialog()
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Fake.click(w, "View")   -- the first card's View button
    local dialogs = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then dialogs = dialogs + 1 end end
    assert(dialogs == 1)
end
function T.shutdown_destroys_everything()
    PluginShutdown(); for _, r in ipairs(Fake.roots) do assert(r.destroyed, r.kind) end
end
return T
