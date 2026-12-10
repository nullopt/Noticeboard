local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, View = require("model/session"), require("view/applications")
local Fixtures = require("fixtures")
local function build()
    Fixtures.start(); local page, opened = prettyui.SimpleView.new({}, { categoryID = "auto" }), {}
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
    build(); Fixtures.member(); View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.noticeId == "n1" then row = r end end
    assert(row and row.status == "Accepted" and row.action == "open")
end
function T.empty()
    build(); assert(#View.Rows() == 2)
    local function answer(path, apps)
        local r = Mock.requests[#Mock.requests]; assert(r.path == path)
        Mock.answer(r, Fixtures.answer(Fixtures.sync({ cursor = "b." .. #apps, applications = apps })))
    end
    Session.Withdraw("a1"); answer("/applications/a1/withdraw", { Fixtures.application("a2", "n6", "DPS", "declined") })
    Session.Withdraw("a2"); answer("/applications/a2/withdraw", {})
    View.Refresh(); assert(#View.Rows() == 0)
end
function T.open_party_again_just_shows_it()
    local _, opened = build(); Fixtures.member(); View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.id == "a_9" then row = r end end
    assert(row.action == "open"); View.Act(row); assert(opened.yes)
end
function T.no_open_button_while_in_another_group()
    build()   -- I host n4 and hold an accepted application to n1
    local party = Fixtures.party("n4", "host"); party.id, party.host = "n_mine", { id = "p_me", name = "You" }
    Session.TakeSync(Fixtures.sync({ notice = party, applications = { Fixtures.application("a_9", "n1", "DPS", "accepted") } }))
    View.Refresh()
    local row; for _, r in ipairs(View.Rows()) do if r.id == "a_9" then row = r end end
    assert(row.status == "Accepted" and row.action == nil)
end
function T.a_closed_application_says_why()
    Fixtures.start(); local app = Fixtures.application("a_7", "n2", "DPS", "closed"); app.reason = "boss_changed"
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = require("net/json").Array({ app }) }))
    local row = View.Rows()[1]; assert(row.status == "The group changed boss" and row.action == nil)
end
function T.a_closed_application_otherwise_says_closed()
    Fixtures.start(); local app = Fixtures.application("a_7", "n2", "DPS", "closed")
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = require("net/json").Array({ app }) }))
    local row = View.Rows()[1]; assert(row.status == "Closed" and row.action == nil)
end
function T.a_waiting_application_says_when_the_group_is_full()
    Fixtures.start(); assert(View.Rows()[1].status == "Waiting for the host")
    local app = Fixtures.application("a1", "n3", "DPS", "waiting"); for _, seat in ipairs(app.notice.seats) do seat.taken = true end
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = require("net/json").Array({ app }) }))
    local row = View.Rows()[1]; assert(row.status == "Waiting, group is full" and row.action == "withdraw")
end
-- Withdraw cannot be undone, so it asks first.
function T.withdraw_asks_the_server()
    build(); local before = #Mock.requests; View.Act(View.Rows()[1])
    local d = Fake.roots[#Fake.roots]
    assert(d.kind == "Confirm" and d.options.title == "Withdraw your application?" and #Mock.requests == before)
    Fake.click(d, "Withdraw"); assert(Mock.requests[#Mock.requests].path == "/applications/a1/withdraw")
end
function T.the_note_says_when_other_applications_go()
    local page = build(); assert(Fake.has(page, "When you are accepted into a group, your other applications are withdrawn for you."))
end
-- A fill-width table stretches its columns into the room: the PrettyUI the game loads does so only when told to.
function T.its_tables_stretch_to_fill()
    local page = build(); local tables = Fake.find(page, "Table"); assert(#tables > 0)
    for _, t in ipairs(tables) do assert(t.options.fillWidth == true and t.options.stretch == true) end
end
return T
