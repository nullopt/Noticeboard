local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, View = require("model/session"), require("view/applications")
local function build()
    Session.Reset(); local page, opened = prettyui.SimpleView.new({}, { categoryID = "auto" }), {}
    View.Build(page, { openParty = function() opened.yes = true end }); return page, opened
end
local T = {}
function T.rows()
    build(); local r = View.Rows()
    assert(#r == 2 and r[1].boss == "Solak" and r[1].purpose == "Experienced" and r[1].host == "Olaf B" and r[1].role == "DPS" and r[1].starts == "20:30" and r[1].status == "Waiting for the host")
    assert(r[2].starts == "Sat 19:00" and r[2].status == "Not this time")
end
-- Accepted is joined: the Solak application (starting within 30 minutes) is withdrawn, so find the row by notice.
function T.accepted_row_after_applying()
    build(); Session.Apply("n1", "DPS"); View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.noticeId == "n1" then row = r end end
    assert(row and row.status == "Accepted" and row.action == "open")
end
function T.removed_notice()
    build(); local n = Session.Notices(); for i = #n, 1, -1 do if n[i].id == "n3" then table.remove(n, i) end end
    View.Refresh(); assert(View.Rows()[1].boss == "Removed")
end
function T.empty() build(); Session.Withdraw("a1"); Session.Withdraw("a2"); View.Refresh(); assert(#View.Rows() == 0) end
function T.open_party_again_just_shows_it()
    local _, opened = build(); local app = Session.Apply("n1", "DPS"); Session.OpenParty(app.id); View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.id == app.id then row = r end end
    assert(row.action == "open"); View.Act(row); assert(opened.yes)
end
function T.no_open_button_while_in_another_group()
    build(); Session.Pin(Session.FindNotice("n4")); local app = Session.Apply("n1", "DPS"); View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.id == app.id then row = r end end
    assert(row.status == "Accepted" and row.action == nil)
end
return T
