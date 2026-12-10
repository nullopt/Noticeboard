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
return T
