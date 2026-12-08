local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Window = require("model/session"), require("view/window")
local function lastDialog() for i = #Fake.roots, 1, -1 do local r = Fake.roots[i]; if r.kind == "Dialog" and not r.destroyed then return r end end end
local T = {}
function T.post_opens_a_new_notice_or_edits_mine_or_shows_my_party()
    Session.Reset(); Window.Open()
    Window.Post(); assert(lastDialog().args[1].title == "Post a notice"); lastDialog():Destroy()
    Session.Pin(Session.FindNotice("n1")); Window.Post(); assert(lastDialog().args[1].title == "Edit your notice"); lastDialog():Destroy()
    Session.Reset(); Session.OpenParty(Session.Apply("n1", "DPS").id); Window.Post()
    assert(lastDialog() == nil)
    local w; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    assert(Fake.find(w, "Tabs")[1]:GetActiveIndex() == 2)
    Window.Shutdown()
end
function T.title_bar_names_my_group()
    Session.Reset(); Window.Open(); local w
    for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Session.Pin(Session.FindNotice("n1")); Window.Refresh(); assert(w.title == "Noticeboard - Amascut - Experienced - World 84", w.title)
    Session.TakeDown(); Window.Refresh(); assert(w.title == "Noticeboard", w.title)
    Window.Shutdown()
end
return T
