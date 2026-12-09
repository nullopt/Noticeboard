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
-- A kill made while the window was shut shows the next time it opens.
function T.opening_reads_my_kills_again()
    local Mock = require("mock_api"); Session.Reset(); Mock.vars.BSLAY_KILLS_SOLAK = 13; Window.Open()
    local kills = Session.Me().kills.solak; Mock.vars.BSLAY_KILLS_SOLAK = 12; Window.Shutdown()
    assert(kills == 13, tostring(kills))
end
function T.title_bar_names_my_group()
    Session.Reset(); Window.Open(); local w
    for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    Session.Pin(Session.FindNotice("n1")); Window.Refresh(); assert(w.title == "Noticeboard - Amascut - Experienced - World 84", w.title)
    Session.TakeDown(); Window.Refresh(); assert(w.title == "Noticeboard", w.title)
    Window.Shutdown()
end
-- A chat button changes only the My group tab: the board and my applications keep what they built.
function T.a_chat_change_leaves_the_other_tabs_alone()
    Session.Reset(); Window.Open(); Session.OpenParty(Session.Apply("n1", "DPS").id); Window.Refresh(); local w
    for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then w = r end end
    local tabs = Fake.find(w, "Tabs")[1]; local kept = {}
    for _, i in ipairs({ 1, 3 }) do for _, c in ipairs(Fake.find(tabs:GetPage(i), "Container")) do kept[#kept + 1] = c end end
    Session.Send("ready"); Window.Refresh("chat")
    for _, c in ipairs(kept) do assert(not c.destroyed, c.kind) end
    Window.Shutdown()
end
return T
