local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, View, GearView = require("model/session"), require("view/group"), require("view/gear")
local function build()
    Session.Reset(); local page, seen = prettyui.SimpleView.new({}, { categoryID = "auto" }), {}
    View.Build(page, { post = function() seen.post = true end,
                       gear = function(notice, applicant) seen.gear = { notice = notice, applicant = applicant } end })
    Session.OnChange(View.Refresh); return page, seen
end
-- Clicks Show on an applicants table row: the button is drawn by the table's last column.
local function clickShow(page, row)
    for _, t in ipairs(Fake.find(page, "Table")) do
        local last = t.options.columns[#t.options.columns]
        if last.render then local b = last.render({}, t.options.rows[row], 80, 30); b.action(b); return end
    end
    error("no applicants table")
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
-- Accept, Decline and the gear live in the applicant's own window, not on the tab.
function T.host_tab_has_no_applicant_card()
    local page = host(build()); assert(#Fake.find(page, "ItemGrid") == 0 and not pcall(Fake.click, page, "Accept"))
    assert(not Fake.has(page, "Checked by their plugin."))
end
function T.show_opens_that_applicants_gear()
    local page, seen = build(); host(page); clickShow(page, 2)
    assert(seen.gear.applicant.values.name == "Quillon" and seen.gear.notice == Session.MyNotice())
end
function T.accepting_in_the_window_updates_the_tab()
    local page = host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1]); Fake.click(d, "Accept")
    assert(Fake.has(page, "Your group - 2 / 5") and Fake.has(page, "Applicants - 2 waiting") and d.destroyed)
end
function T.gear_window_closes_when_its_applicant_is_gone()
    host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1])
    Session.Decline(Session.Applicants()[1].id); assert(GearView.Showing() == nil and d.destroyed)
end
function T.gear_window_stays_while_its_applicant_waits()
    host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1])
    Session.Decline(Session.Applicants()[2].id); assert(GearView.Showing() == "p1" and not d.destroyed)
end
function T.take_it_down() local page = host(build()); Fake.click(page, "Take it down"); assert(Fake.has(page, "You are not in a group.")) end
function T.host_can_send_host_messages() local page = host(build()); Fake.click(page, "Starting now") end
function T.host_sees_the_messages_they_send()
    local page = host(build()); Fake.click(page, "Starting now")
    local log
    for _, t in ipairs(Fake.find(page, "Table")) do if t.options.columns[1].key == "time" then log = t end end
    assert(log and #log.options.rows == 1 and log.options.rows[1].message == "Starting now")
end
-- Landscape, like the mockups: two columns side by side.
local function columns(page)
    for _, c in ipairs(Fake.find(page, "Container")) do
        if c.options.direction == "row" and #c.children == 2 and c.children[1].kind == "Container" and c.children[2].kind == "Container" then
            return c.children[1], c.children[2]
        end
    end
end
function T.member_screen_is_two_columns()
    local left, right = columns(join(build()))
    assert(left and Fake.has(left, "Party - 4 / 5") and Fake.has(left, "What to do now"))
    assert(Fake.has(right, "Messages") and Fake.has(right, "Say something") and pcall(Fake.click, right, "Leave group"))
end
function T.host_screen_is_two_columns()
    local left, right = columns(host(build()))
    assert(left and Fake.has(left, "Your group - 1 / 5") and Fake.has(left, "Host only"))
    assert(Fake.has(right, "Applicants - 3 waiting") and Fake.has(right, "Messages"))
end
return T
