local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, View, GearView = require("model/session"), require("view/group"), require("view/gear")
local Theme = require("view/theme")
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
        if t.options.columns[1].key == "player" then local b = last.render({}, t.options.rows[row], 80, 30); b.action(b); return end
    end
    error("no applicants table")
end
local function join(page) Session.OpenParty(Session.Apply("n1", "DPS").id); return page end
-- The tables by their first column: the party (role), the messages (time) and the applicants (player).
local function tableOf(page, key)
    for _, t in ipairs(Fake.find(page, "Table")) do if t.options.columns[1].key == key then return t end end
end
local T = {}
function T.not_in_a_group() local page, seen = build(); assert(Fake.has(page, "You are not in a group.")); Fake.click(page, "Post a notice"); assert(seen.post) end
-- Like the mockup: Role, Player, Status; Ready in green, a few minutes in amber, Not ready dimmed, and an
-- open seat dimmed as "open on the board".
function T.party_table()
    local page = join(build()); local t = tableOf(page, "role"); local rows = t.options.rows
    assert(Fake.has(page, "Party - 4 / 5") and #rows == 5 and t.options.columns[3].label == "Status")
    assert(rows[1].player == "Harrow (host)" and rows[4].player == "You" and rows[4].status == "Not ready" and rows[4].statusColour == Theme.MUTED)
    assert(rows[5].player == "open on the board" and rows[5].status == "" and rows[5].muted == true)
end
function T.checklist() local page = join(build()); local c = Fake.find(page, "CheckboxButton")[1].args[1]; assert(#c == 3 and c[1].text == "Hop to world 84") end
-- Messages are a list in a thin frame, as in the mockup: no header, the time dimmed and the sender in gold.
function T.messages()
    local page = join(build()); local t = tableOf(page, "time"); local rows = t.options.rows
    assert(#rows == 5 and rows[1].time == "20:24" and rows[1].from == "Harrow" and rows[1].message == "Hop to world 84")
    assert(t.options.headerHeight == 0 and t.options.columns[1].colour == Theme.MUTED and t.options.columns[2].colour == Theme.GOLD)
    assert(#Fake.find(t.parent, "Rectangle") == 4, "the frame is four lines")
end
-- The time fits its column: "20:26" needs about 40 units at the table's font, after the cell padding.
function T.time_is_not_cut_off()
    local col = tableOf(join(build()), "time").options.columns[1]; assert(col.width - 2 * 8 >= 40, col.width)
end
-- The messages open on the last one, and go back to it when a message comes in (or I press a chat button).
function T.messages_scroll_to_the_last()
    local page = join(build()); assert(tableOf(page, "time").scrollView.scrollY == 5 * 24)
    Fake.click(page, "Banking"); assert(tableOf(page, "time").scrollView.scrollY == 6 * 24)
end
-- A chat button changes only the messages and the statuses, so the tab updates those two tables in place
-- instead of rebuilding itself.
function T.a_chat_button_updates_the_tab_in_place()
    local page = join(build()); local log, party = tableOf(page, "time"), tableOf(page, "role")
    Fake.click(page, "Ready")
    assert(tableOf(page, "time") == log and not log.destroyed and not party.destroyed)
    assert(#log.options.rows == 6 and party.options.rows[4].status == "Ready" and log.scrollView.scrollY == 6 * 24)
end
-- A rebuild with no new message (an applicant, a status) keeps where I had scrolled to.
function T.messages_keep_their_place_without_a_new_one()
    local page = join(build()); tableOf(page, "time").scrollView.scrollY = 24
    View.Refresh(); assert(tableOf(page, "time").scrollView.scrollY == 24)
end
function T.ready_updates_status_and_log()
    local page = join(build()); Fake.click(page, "Ready")
    local row = tableOf(page, "role").options.rows[4]
    assert(row.status == "Ready" and row.statusColour == Theme.STATUS.ready and #tableOf(page, "time").options.rows == 6)
end
-- Gold headings in the body font, as in the mockup, not PrettyUI's Cinzel titles.
function T.headings_are_gold_text()
    local page = join(build()); assert(#Fake.find(page, "Title") == 0)
    for _, t in ipairs(Fake.find(page, "Text")) do
        if t.content == "Party - 4 / 5" or t.content == "Messages" or t.content == "Say something" then assert(t.options.colour == Theme.GOLD, t.content) end
    end
end
-- The buttons in rows as in the mockup: four, then two; the host's three, then two.
function T.button_rows_like_the_mockup()
    local page = join(build()); local counts = {}
    for _, c in ipairs(Fake.find(page, "Container")) do
        local n = #Fake.find(c, "SimpleButton")
        if c.options.direction == "row" and n > 0 and n == #c.children then counts[#counts + 1] = n end
    end
    assert(table.concat(counts, ",") == "4,2,3,2", table.concat(counts, ","))
end
function T.host_buttons_are_disabled_for_a_member() local page = join(build()); local ok = pcall(Fake.click, page, "Starting now"); assert(not ok) end
function T.leave() local page = join(build()); Fake.click(page, "Leave group"); assert(Fake.has(page, "You are not in a group.")) end
local function host(page) Session.Pin(Session.FindNotice("n1")); return page end
function T.host_titles() local page = host(build()); assert(Fake.has(page, "Party - 1 / 5") and Fake.has(page, "Applicants - 3 waiting")) end
function T.applicant_verdicts()
    local rows = tableOf(host(build()), "player").options.rows
    assert(rows[1].player == "Mossgiant" and rows[1].wants == "DPS" and rows[1].check == "Meets all 4")
    assert(rows[2].check == "Missing: 200+ kills (has 4)")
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
    assert(Fake.has(page, "Party - 2 / 5") and Fake.has(page, "Applicants - 2 waiting") and d.destroyed)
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
    local log = tableOf(page, "time")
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
-- The host gets the party layout too: applicants where a member has "What to do now", and Edit notice and
-- Take it down where a member has Leave group.
function T.host_screen_is_two_columns()
    local left, right = columns(host(build()))
    assert(left and Fake.has(left, "Party - 1 / 5") and Fake.has(left, "Applicants - 3 waiting") and not Fake.has(left, "What to do now"))
    assert(Fake.has(right, "Messages") and Fake.has(right, "Say something") and Fake.has(right, "Host only"))
    assert(pcall(Fake.click, right, "Edit notice") and not pcall(Fake.click, right, "Leave group"))
end
return T
