local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, View = require("model/session"), require("view/group")
local function build()
    Session.Reset(); local page, seen = prettyui.SimpleView.new({}, { categoryID = "auto" }), {}
    View.Build(page, { post = function() seen.post = true end }); Session.OnChange(View.Refresh); return page, seen
end
local function join(page) Session.OpenParty(Session.Apply("n1", "DPS").id); return page end
local T = {}
function T.not_in_a_group() local page, seen = build(); assert(Fake.has(page, "You are not in a group.")); Fake.click(page, "Post a notice"); assert(seen.post) end
function T.party_table()
    local page = join(build()); local rows = Fake.find(page, "Table")[1].options.rows
    assert(Fake.has(page, "Party - 4 / 5") and #rows == 5)
    assert(rows[1].player == "Harrow (host)" and rows[4].player == "You" and rows[4].status == "Not ready" and rows[5].player == "open" and rows[5].status == "on the board")
end
function T.checklist() local page = join(build()); local c = Fake.find(page, "CheckboxButton")[1].args[1]; assert(#c == 3 and c[1].text == "Hop to world 84") end
function T.messages() local page = join(build()); local rows = Fake.find(page, "Table")[2].options.rows; assert(#rows == 5 and rows[1].time == "20:24" and rows[1].from == "Harrow" and rows[1].message == "Hop to world 84") end
function T.ready_updates_status_and_log()
    local page = join(build()); Fake.click(page, "Ready")
    assert(Fake.find(page, "Table")[1].options.rows[4].status == "Ready" and #Fake.find(page, "Table")[2].options.rows == 6)
end
function T.host_buttons_are_disabled_for_a_member() local page = join(build()); local ok = pcall(Fake.click, page, "Starting now"); assert(not ok) end
function T.leave() local page = join(build()); Fake.click(page, "Leave group"); assert(Fake.has(page, "You are not in a group.")) end
local function host(page) Session.Pin(Session.FindNotice("n1")); return page end
function T.host_titles() local page = host(build()); assert(Fake.has(page, "Your group - 1 / 5") and Fake.has(page, "Applicants - 3 waiting")) end
function T.applicant_verdicts()
    local rows = Fake.find(host(build()), "Table")[2].options.rows
    assert(rows[1].player == "Mossgiant" and rows[1].wants == "DPS" and rows[1].check == "Meets all 3")
    assert(rows[2].check == "Missing: 25+ kills (has 4)")
end
function T.card_shows_the_first_applicant() local page = host(build()); assert(Fake.has(page, "Mossgiant") and #Fake.find(page, "ItemGrid") == 1 and Fake.has(page, "Checked by their plugin.")) end
function T.accept_fills_a_seat() local page = host(build()); Fake.click(page, "Accept"); assert(Fake.has(page, "Your group - 2 / 5") and Fake.has(page, "Applicants - 2 waiting")) end
function T.decline_all()
    local page = host(build()); Fake.click(page, "Decline"); Fake.click(page, "Decline"); Fake.click(page, "Decline")
    assert(Fake.has(page, "Applicants - 0 waiting") and #Fake.find(page, "ItemGrid") == 0)
end
function T.take_it_down() local page = host(build()); Fake.click(page, "Take it down"); assert(Fake.has(page, "You are not in a group.")) end
function T.host_can_send_host_messages() local page = host(build()); Fake.click(page, "Starting now") end
function T.host_sees_the_messages_they_send()
    local page = host(build()); Fake.click(page, "Starting now")
    local log
    for _, t in ipairs(Fake.find(page, "Table")) do if t.options.columns[1].key == "time" then log = t end end
    assert(log and #log.options.rows == 1 and log.options.rows[1].message == "Starting now")
end
return T
