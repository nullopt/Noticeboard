local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, View, GearView = require("model/session"), require("view/group"), require("view/gear")
local Theme = require("view/theme")
local Fixtures = require("fixtures")
local Json = require("net/json")
local function last() return Mock.requests[#Mock.requests] end
local function build()
    Fixtures.start(); local page, seen = prettyui.SimpleView.new({}, { categoryID = "auto" }), {}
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
local function join(page) Fixtures.member(); return page end
-- The server's answer to my chat button: my message is the sixth, and a preset with a status sets mine.
local function said(preset, status)
    local sync = Fixtures.memberSync(); local party = sync.notice
    party.messages[#party.messages + 1] = Fixtures.myMessage(6, preset)
    if status then party.seats[4].member.status = status end
    sync.cursor = "b.3"; Mock.answer(last(), Fixtures.answer(sync))
end
-- The tables by their first column: the party (role), the messages (time) and the applicants (player).
local function tableOf(page, key)
    for _, t in ipairs(Fake.find(page, "Table")) do if t.options.columns[1].key == key then return t end end
end
local T = {}
function T.not_in_a_group() local page, seen = build(); assert(Fake.has(page, "You are not in a group.")); Fake.click(page, "Post a notice"); assert(seen.post) end
-- Role, Player, Status; Ready in green, a few minutes in amber, Not ready dimmed, and an
-- open seat dimmed as "open on the board".
function T.party_table()
    local page = join(build()); local t = tableOf(page, "role"); local rows = t.options.rows
    assert(Fake.has(page, "Party - 4 / 5") and #rows == 5 and t.options.columns[4].label == "Status")
    assert(rows[1].player == "Harrow (host)" and rows[4].player == "You" and rows[4].status == "Not ready" and rows[4].statusColour == Theme.MUTED)
    assert(rows[5].player == "open on the board" and rows[5].status == "" and rows[5].muted == true)
end
function T.checklist() local page = join(build()); local c = Fake.find(page, "CheckboxButton")[1].args[1]; assert(#c == 3 and c[1].text == "Hop to world 84") end
-- Messages are a list in a thin frame, no header, the time dimmed and the sender in gold.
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
    Fake.click(page, "Banking"); assert(last().path == "/notices/n1/messages" and last().body == '{"preset":"banking"}')
    said("banking"); assert(tableOf(page, "time").scrollView.scrollY == 6 * 24)
end
-- A chat button changes only the messages and the statuses, so the tab updates those two tables in place
-- instead of rebuilding itself.
function T.a_chat_button_updates_the_tab_in_place()
    local page = join(build()); local log, party = tableOf(page, "time"), tableOf(page, "role")
    assert(#log.options.rows == 5 and party.options.rows[4].status == "Not ready")
    Fake.click(page, "Ready"); assert(last().path == "/notices/n1/messages" and last().body == '{"preset":"ready"}')
    said("ready", "Ready")
    assert(tableOf(page, "time") == log and tableOf(page, "role") == party)
    assert(#log.options.rows == 6 and party.options.rows[4].status == "Ready" and log.scrollView.scrollY == 6 * 24)
end
-- A rebuild with no new message (an applicant, a status) keeps where I had scrolled to.
function T.messages_keep_their_place_without_a_new_one()
    local page = join(build()); tableOf(page, "time").scrollView.scrollY = 24
    View.Refresh(); assert(tableOf(page, "time").scrollView.scrollY == 24)
end
function T.ready_updates_status_and_log()
    local page = join(build())
    local row = tableOf(page, "role").options.rows[4]
    assert(row.status == "Not ready" and #tableOf(page, "time").options.rows == 5)
    Fake.click(page, "Ready"); said("ready", "Ready")
    row = tableOf(page, "role").options.rows[4]
    assert(row.status == "Ready" and row.statusColour == Theme.STATUS.ready and #tableOf(page, "time").options.rows == 6)
end
-- Gold headings in the body font, not PrettyUI's Cinzel titles.
function T.headings_are_gold_text()
    local page = join(build()); assert(#Fake.find(page, "Title") == 0)
    for _, t in ipairs(Fake.find(page, "Text")) do
        if t.content == "Party - 4 / 5" or t.content == "Messages" or t.content == "Say something" then assert(t.options.colour == Theme.GOLD, t.content) end
    end
end
-- The buttons in rows: four, then two; the host's three, then two.
function T.button_rows_four_then_two()
    local page = join(build()); local counts = {}
    for _, c in ipairs(Fake.find(page, "Container")) do
        local n = #Fake.find(c, "SimpleButton")
        if c.options.direction == "row" and n > 0 and n == #c.children then counts[#counts + 1] = n end
    end
    assert(table.concat(counts, ",") == "4,2,3,2", table.concat(counts, ","))
end
function T.host_buttons_are_disabled_for_a_member() local page = join(build()); local ok = pcall(Fake.click, page, "Starting now"); assert(not ok) end
-- The last confirm dialog, if one is open.
local function confirmDialog()
    local r = Fake.roots[#Fake.roots]; if r and r.kind == "Confirm" and not r.destroyed then return r end
end
-- Leave group, Take it down and Remove cannot be undone, so each asks first; Cancel sends nothing.
function T.leave()
    local page = join(build()); assert(Fake.has(page, "Party - 4 / 5")); local before = #Mock.requests
    Fake.click(page, "Leave group"); local d = confirmDialog()
    assert(d and d.options.title == "Leave the group?" and d.options.confirmVariant == "negative" and #Mock.requests == before)
    Fake.click(d, "Leave")
    assert(last().path == "/notices/n1/leave" and Fake.has(page, "Party - 4 / 5"))
    Mock.answer(last(), Fixtures.answer(Fixtures.sync({ cursor = "b.3" }))); assert(Fake.has(page, "You are not in a group."))
end
local function host(page) Fixtures.host(); return page end
-- The server's answer to a host's action: the host sync, changed by edit(sync).
local function answered(edit)
    local sync = Fixtures.hostSync(); sync.cursor = "b.3"; edit(sync); Mock.answer(last(), Fixtures.answer(sync))
end
local function without(sync, applicantId)
    for i, a in ipairs(sync.applicants) do if a.id == applicantId then table.remove(sync.applicants, i); return end end
end
function T.host_titles() local page = host(build()); assert(Fake.has(page, "Party - 1 / 5") and Fake.has(page, "Applicants - 3 waiting")) end
function T.applicant_verdicts()
    local rows = tableOf(host(build()), "player").options.rows
    assert(rows[1].player == "Mossgiant" and rows[1].wants == "DPS" and rows[1].check == "Meets all 3")
    assert(rows[2].check == "Missing: 200+ kills (has 4)")
end
-- Accept, Decline and the gear live in the applicant's own window, not on the tab.
function T.host_tab_has_no_applicant_card()
    local page = host(build()); assert(#Fake.find(page, "ItemGrid") == 0 and not pcall(Fake.click, page, "Accept"))
    assert(not Fake.has(page, "Levels were checked by their plugin.") and not Fake.has(page, "Levels are from the hiscores."))
end
-- Quillon shared their gear, so the window waits for their card from the server; Sedge did not, so theirs opens at once.
function T.show_opens_that_applicants_gear()
    local page, seen = build(); host(page); clickShow(page, 2)
    assert(seen.gear == nil and last().method == "GET" and last().path == "/applications/a_2")
    local card = Fixtures.applicant("a_2", "Quillon", "DPS", { hasLoadout = true, values = { levels = {}, loadout = Fixtures.loadout() } })
    Mock.answer(last(), { status = 200, data = Json.Encode(card) })
    assert(seen.gear.applicant.values.name == "Quillon" and seen.gear.applicant.values.loadout and seen.gear.notice == Session.MyNotice())
    seen.gear = nil; clickShow(page, 3); assert(seen.gear.applicant.values.name == "Sedge" and last().path == "/applications/a_2")
end
function T.accepting_in_the_window_updates_the_tab()
    local page = host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1])
    assert(Fake.has(page, "Party - 1 / 5") and Fake.has(page, "Applicants - 3 waiting")); Fake.click(d, "Accept")
    assert(d.destroyed and last().path == "/applications/a_1/accept")
    answered(function(sync)
        sync.notice.seats[2].member = { id = "p_mossgiant", name = "Mossgiant", status = "Not ready", away = false }; without(sync, "a_1")
    end)
    assert(Fake.has(page, "Party - 2 / 5") and Fake.has(page, "Applicants - 2 waiting") and GearView.Showing() == nil)
end
function T.gear_window_closes_when_its_applicant_is_gone()
    host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1])
    assert(GearView.Showing() == "a_1" and not d.destroyed); Session.Decline(Session.Applicants()[1].id)
    assert(last().path == "/applications/a_1/decline" and not d.destroyed)
    answered(function(sync) without(sync, "a_1") end); assert(GearView.Showing() == nil and d.destroyed)
end
function T.gear_window_stays_while_its_applicant_waits()
    host(build()); local d = GearView.Open({}, Session.MyNotice(), Session.Applicants()[1])
    Session.Decline(Session.Applicants()[2].id); assert(last().path == "/applications/a_2/decline")
    answered(function(sync) without(sync, "a_2") end); assert(#Session.Applicants() == 2 and GearView.Showing() == "a_1" and not d.destroyed)
end
function T.take_it_down()
    local page = host(build()); assert(Fake.has(page, "Party - 1 / 5")); local before = #Mock.requests
    Fake.click(page, "Take it down"); local d = confirmDialog()
    assert(d and d.options.title == "Take your notice down?" and #Mock.requests == before)
    Fake.click(d, "Take it down")
    assert(last().path == "/notices/n_mine/close")
    Mock.answer(last(), Fixtures.answer(Fixtures.sync({ cursor = "b.3" }))); assert(Fake.has(page, "You are not in a group."))
end
function T.host_can_send_host_messages() local page = host(build()); Fake.click(page, "Starting now") end
function T.host_sees_the_messages_they_send()
    local page = host(build()); local log = tableOf(page, "time")
    assert(log and #log.options.rows == 0); Fake.click(page, "Starting now")
    assert(last().path == "/notices/n_mine/messages" and last().body == '{"preset":"starting"}')
    answered(function(sync) sync.notice.messages = { Fixtures.myMessage(1, "starting") } end)
    log = tableOf(page, "time"); assert(#log.options.rows == 1 and log.options.rows[1].message == "Starting now")
end
-- Landscape: two columns side by side.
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
local cursor = 10
-- Each takes one more sync, which change(party, applicants) may alter first, and returns the page. build() also
-- returns what the actions saw, so change is used only when it is a function.
local function sync(page, party, applicants, parts)
    cursor = cursor + 1; parts = parts or {}
    parts.notice, parts.applicants, parts.cursor = party, Json.Array(applicants or {}), "b." .. cursor
    parts.nextPollSeconds = parts.nextPollSeconds or 3
    Session.TakeSync(Fixtures.sync(parts)); return page
end
local function asMember(page, change)
    local party = Fixtures.party("n1", "member", { seat = 4 }); if type(change) == "function" then change(party) end; return sync(page, party)
end
local function asHost(page, change)
    local party = Fixtures.party("n1", "host", { seat = 4, id = "n_mine" }); party.host = { id = "p_me", name = "You" }
    local applicants = { Fixtures.applicant("a_1", "Mossgiant", "DPS"), Fixtures.applicant("a_2", "Quillon", "DPS") }
    if type(change) == "function" then change(party, applicants) end; return sync(page, party, applicants)
end
local function row(page, key, i) return tableOf(page, key).options.rows[i] end
-- The button a table's last column draws for a row, or nil.
local function lastCell(page, key, i)
    local t = tableOf(page, key); return t.options.columns[#t.options.columns].render({}, t.options.rows[i], 64, 24)
end
function T.an_away_member_says_away()
    local page = asMember(build(), function(party) party.seats[2].member.away = true end); assert(row(page, "role", 2).status == "Away")
    assert(row(page, "role", 2).statusColour == Theme.MUTED)
end
-- The World column: every member's world, green on the group's world (the latest hop, else the notice's), amber
-- elsewhere, dimmed when away (the last world they sent), empty when unknown.
local function worldCell(page, i)
    local t = tableOf(page, "role"); local column
    for _, c in ipairs(t.options.columns) do if c.key == "world" then column = c end end
    local host = prettyui.SimpleView.new({}, { categoryID = "auto" })
    column.render(host.content, t.options.rows[i], column.width, 30)
    return Fake.find(host, "Text")[1]
end
function T.the_party_shows_each_members_world()
    local page = asMember(build(), function(party)
        party.seats[1].member.world, party.seats[2].member.world = 84, 85
        party.messages = { Fixtures.message(1, "Harrow", "hop", 84) }
    end)
    local t = tableOf(page, "role"); assert(t.options.columns[3].label == "World", t.options.columns[3].label)
    assert(worldCell(page, 1).content == "84" and worldCell(page, 1).rgba == Theme.STATUS.ready)
    assert(worldCell(page, 2).content == "85" and worldCell(page, 2).rgba == Theme.TONE.warn)
end
function T.the_latest_hop_sets_the_target()
    local page = asMember(build(), function(party)
        party.seats[2].member.world = 85
        party.messages = { Fixtures.message(1, "Harrow", "hop", 84), Fixtures.message(2, "Harrow", "hop", 85) }
    end)
    assert(worldCell(page, 2).rgba == Theme.STATUS.ready)
end
function T.with_no_hop_the_notices_world_is_the_target()
    local page = asMember(build(), function(party) party.seats[2].member.world = 84 end)   -- n1 is on 84
    assert(worldCell(page, 2).rgba == Theme.STATUS.ready)
end
function T.an_away_members_world_is_muted()
    local page = asMember(build(), function(party) party.seats[2].member.world, party.seats[2].member.away = 85, true end)
    assert(worldCell(page, 2).content == "85" and worldCell(page, 2).rgba == Theme.MUTED)
end
function T.a_member_without_a_world_shows_nothing()
    local page = asMember(build()); assert(worldCell(page, 2).content == "")
end
-- A hop gives the party table new rows in place (the signature includes the world), without rebuilding it.
function T.a_hop_updates_the_party()
    local page = asMember(build(), function(party) party.seats[2].member.world = 84 end)
    local before = tableOf(page, "role")
    asMember(page, function(party) party.seats[2].member.world = 85 end)
    assert(tableOf(page, "role") == before and worldCell(page, 2).content == "85" and worldCell(page, 2).rgba == Theme.TONE.warn)
end
function T.the_party_column_is_wider_than_the_talk()
    local left, right = columns(join(build()))
    assert(left.options.grow == 1.4 and right.options.grow == 1, tostring(left.options.grow) .. " " .. tostring(right.options.grow))
end
function T.the_host_can_remove_a_member_but_not_themselves()
    local page = asHost(build()); assert(lastCell(page, "role", 4) == nil and lastCell(page, "role", 5) == nil)   -- me, and an open seat
    local before = #Mock.requests
    local button = lastCell(page, "role", 2); button.action(button); local d = confirmDialog()
    assert(d and d.options.title == "Remove Tindra?" and #Mock.requests == before)
    Fake.click(d, "Remove"); local r = Mock.requests[#Mock.requests]
    assert(r.path == "/notices/n_mine/remove" and r.body == '{"playerId":"p_tindra"}')
end
function T.cancel_sends_nothing()
    local page = host(build()); local before = #Mock.requests
    Fake.click(page, "Take it down"); Fake.click(confirmDialog(), "Cancel")
    assert(#Mock.requests == before and confirmDialog() == nil)
end
function T.complete_group_appears_when_everyone_is_ready()
    local page = asHost(build()); assert(not pcall(Fake.click, page, "Complete group"))
    asHost(page, function(party) party.allReady = true end); Fake.click(page, "Complete group")
    assert(Mock.requests[#Mock.requests].path == "/notices/n_mine/complete")
end
function T.a_shared_name_and_an_away_applicant_are_flagged()
    local page = asHost(build(), function(_, applicants) applicants[1].nameShared, applicants[2].away = true, true end)
    assert(row(page, "player", 1).check:find("^Shared name%. ") and row(page, "player", 2).player == "Quillon (away)")
end
function T.the_tab_says_what_closing_the_window_does()
    local page = asHost(build())
    assert(Fake.has(page, "Keep this window open. Closing it stops Noticeboard: after 2 minutes you show as away, and after 15 your notice comes down."))
    page = asMember(build())
    assert(Fake.has(page, "Keep this window open. Closing it stops Noticeboard: after 2 minutes you show as away, and after 15 your seat is freed."))
end
function T.an_ended_group_says_why()
    local page = sync(build(), nil, nil, { nextPollSeconds = 0, ended = { noticeId = "n1", boss = "amascut", reason = "host_gone", at = Fixtures.NOW } })
    assert(Fake.has(page, "Amascut group ended") and Fake.has(page, "The host was away for too long.") and Fake.has(page, "You are not in a group."))
end
function T.a_completed_group_lists_its_members()
    local page = sync(build(), Fixtures.party("n1", "member", { seat = 4, state = "completed" }), nil, { nextPollSeconds = 0 })
    assert(Fake.has(page, "Your Amascut group is complete.") and row(page, "role", 1).player:find("Harrow", 1, true))
    assert(not pcall(Fake.click, page, "Leave group"))
end
-- A finished group's table has no World column: worlds no longer matter, and its narrow table would cut off Status.
function T.a_completed_group_has_no_world_column()
    local page = sync(build(), Fixtures.party("n1", "member", { seat = 4, state = "completed" }), nil, { nextPollSeconds = 0 })
    for _, c in ipairs(tableOf(page, "role").options.columns) do assert(c.key ~= "world") end
    local sum = 0; for _, c in ipairs(tableOf(page, "role").options.columns) do sum = sum + c.width end
    assert(sum <= 320, sum)   -- the finished group's container is 320 wide
end
-- The host's table, with Remove and a mass's scrollbar (18), fits the party column at the default window width
-- (about 436 units: window 1000 less borders, padding and the 16 gap, split 1.4 : 1).
function T.the_hosts_party_table_fits_its_column()
    local page = asHost(build()); local sum = 18
    local cols = tableOf(page, "role").options.columns
    for _, c in ipairs(cols) do sum = sum + c.width end
    assert(sum <= 440, sum)
    assert(cols[#cols].width >= 100, "Remove needs 100 to show its label")   -- it does not stretch; 80 showed "Remo..." on Beta
end
-- Every table here fills its column and stretches its columns into the room. The PrettyUI the game loads stretches
-- only when told to, even with fillWidth, so the party table kept its minimum width on a wide window.
function T.every_table_stretches_to_fill()
    local page = asHost(build())
    for _, key in ipairs({ "role", "player", "time" }) do
        local t = tableOf(page, key); assert(t.options.fillWidth == true and t.options.stretch == true, key)
    end
end
function T.a_poll_keeps_the_tab_while_its_shape_holds()
    local page = asHost(build()); local party, applicants = tableOf(page, "role"), tableOf(page, "player")
    asHost(page, function(p, apps)
        p.seats[2].member.status, p.seats[3].member.away = "Ready", true; p.messages = { Fixtures.message(1, "Tindra", "omw") }
        apps[3] = Fixtures.applicant("a_3", "Sedge", "Any role")
    end)
    assert(tableOf(page, "role") == party and tableOf(page, "player") == applicants and not party.destroyed)
    assert(row(page, "role", 2).status == "Ready" and row(page, "role", 3).status == "Away" and #applicants.options.rows == 3)
    assert(Fake.has(page, "Applicants - 3 waiting") and not Fake.has(page, "Applicants - 2 waiting"))
end
function T.a_member_joining_updates_the_count_in_place()
    local page = asMember(build()); local party = tableOf(page, "role"); assert(Fake.has(page, "Party - 4 / 5"))
    asMember(page, function(p) p.seats[5].member = { id = "p_wren", name = "Wren", status = "Not ready", away = false } end)
    assert(tableOf(page, "role") == party and Fake.has(page, "Party - 5 / 5") and row(page, "role", 5).player == "Wren")
end
local function liveBoxes(page) return Fake.find(page, "CheckboxButton") end
function T.a_host_step_arriving_updates_the_checklist()
    local page = asMember(build()); assert(Fake.has(page, "Nothing yet. The host will say what to do.") and #liveBoxes(page) == 0)
    asMember(page, function(p) p.messages = { Fixtures.message(1, "Harrow", "hop", 84) } end)
    assert(#liveBoxes(page) == 1 and liveBoxes(page)[1].args[1][1].text == "Hop to world 84" and not Fake.has(page, "Nothing yet. The host will say what to do."))
end
local function hopMessages(...)
    local messages = {}
    for i, world in ipairs({ ... }) do
        messages[i] = Fixtures.message(i, "Harrow", "hop", world)
    end
    return messages
end
local function checklist(page)
    local boxes = liveBoxes(page)
    assert(#boxes == 1)
    return boxes[1].args[1]
end
local function tick(page, ...)
    local box = liveBoxes(page)[1]
    box.args[2].onChange(box, { ... })
end
function T.a_new_hop_clears_the_old_tick()
    local page = asMember(build(), function(p) p.messages = hopMessages(84) end)
    tick(page, "hop:84")
    local messages = hopMessages(84)
    messages[2] = Fixtures.message(2, "Harrow", "fc")
    asMember(page, function(p) p.messages = messages end)
    assert(checklist(page)[1].selected == true)
    asMember(page, function(p) p.messages = hopMessages(84, 42) end)
    local choices = checklist(page)
    assert(#choices == 1 and choices[1].text == "Hop to world 42" and choices[1].selected == false)
end
function T.a_hop_that_comes_back_is_not_ticked()
    local page = asMember(build(), function(p) p.messages = hopMessages(84) end)
    tick(page, "hop:84")
    asMember(page, function(p) p.messages = hopMessages(84, 42) end)
    asMember(page, function(p) p.messages = hopMessages(84, 42, 84) end)
    local choices = checklist(page)
    assert(#choices == 1 and choices[1].text == "Hop to world 84" and choices[1].selected == false)
end
function T.going_offline_does_not_touch_the_tab()
    local page = asMember(build()); local party = tableOf(page, "role"); Session.SetOnline(false); Session.SetOnline(true); assert(tableOf(page, "role") == party)
end
-- A poll answer holds new tables for the same messages: with no new message, the list stays where I scrolled it.
function T.a_poll_keeps_the_messages_where_i_left_them()
    local page = join(build()); tableOf(page, "time").scrollView.scrollY = 24
    local s = Fixtures.memberSync(); s.cursor = "b.9"; s.notice.seats[1].member.status = "Not ready"; Session.TakeSync(s)
    assert(tableOf(page, "time").scrollView.scrollY == 24)
end
-- More applicants than the table was built for: it grows to show them all, as a rebuilt one would.
function T.the_applicants_table_grows_with_a_new_applicant()
    local page = asHost(build()); local t = tableOf(page, "player")
    asHost(page, function(_, apps) apps[3] = Fixtures.applicant("a_3", "Sedge", "Any role") end)
    assert(t.size and t.size[2] == 30 + 3 * 24)
end
-- A sync redraws only the tables whose rows changed (each SetRows makes every cell, and the party's
-- and applicants' buttons, again).
local function countSetRows(page)
    local calls = {}
    for _, key in ipairs({ "role", "player", "time" }) do
        local t = tableOf(page, key); local real = t.SetRows; calls[key] = 0
        t.SetRows = function(self, ...) calls[key] = calls[key] + 1; return real(self, ...) end
    end
    return calls
end
function T.a_sync_redraws_only_the_tables_that_changed()
    local page = asHost(build()); local calls = countSetRows(page)
    local message = Fixtures.message(1, "Tindra", "omw")
    asHost(page, function(p) p.messages = { message } end)                           -- a message
    assert(calls.time == 1 and calls.role == 0 and calls.player == 0)
    asHost(page, function(p, apps) p.messages = { message }; apps[3] = Fixtures.applicant("a_3", "Sedge", "Any role") end)
    assert(calls.time == 1 and calls.role == 0 and calls.player == 1)                -- an applicant
    asHost(page, function(p, apps) p.messages = { message }; apps[3] = Fixtures.applicant("a_3", "Sedge", "Any role")
        p.seats[2].member.status = "Ready" end)
    assert(calls.time == 1 and calls.role == 1 and calls.player == 1)                -- a status
    asHost(page, function(p, apps) p.messages = { message }; apps[3] = Fixtures.applicant("a_3", "Sedge", "Any role")
        p.seats[2].member.status = "Ready"; p.autoAccept = true end)
    assert(calls.time == 1 and calls.role == 1 and calls.player == 1)                -- nothing the tables show
end
-- My 50-seat Vorago mass: me in seat 1, then `others` more members in seats 2 onwards.
local function hostMass(others)
    local sync = Fixtures.hostSync(); local n = sync.notice
    n.boss, n.mode, n.purpose = "vorago", "Normal", "mass"
    local seats = { n.seats[1] }
    for i = 2, 50 do
        seats[i] = { role = "Any role", member = i <= others + 1 and { id = "p_m" .. i, name = "M" .. i, status = "Not ready", away = false } or nil }
    end
    n.seats = seats; Session.TakeSync(sync)
end
function T.a_mass_lists_its_key_seats_and_counts_the_other_open_ones()
    local page = build(); hostMass(2); View.Refresh()
    local rows = tableOf(page, "role").options.rows
    assert(#rows == 7, #rows); assert(rows[3].player == "M3" and rows[4].player == "open on the board")
    assert(rows[7].player == "44 more open seats" and rows[7].muted == true)
end
function T.a_full_mass_table_scrolls_instead_of_growing()
    local page = build(); hostMass(40); View.Refresh()
    local t = tableOf(page, "role")
    assert(#t.options.rows == 42, #t.options.rows)   -- 41 members, then one row for the 9 open seats
    assert(t.options.height <= 30 + 24 * 10, t.options.height)
end
-- A rebuild that raises leaves the shape unrecorded, so the next refresh builds the tab again.
function T.a_group_draw_that_fails_is_tried_again()
    local page = build()
    local addContainer = page.AddContainer
    page.AddContainer = function()
        page.AddContainer = addContainer
        error("draw failed")
    end
    assert(not pcall(Fixtures.member))
    View.Refresh()
    assert(tableOf(page, "role"))
    assert(Fake.has(page, "Party - 4 / 5"))
end
local function kindOf(page, label)
    for _, kind in ipairs({ "SimpleButton", "FancyButton" }) do
        for _, b in ipairs(Fake.find(page, kind)) do
            if b.content == label then return kind end
        end
    end
end
-- Leave group, Edit notice and Take it down are plain buttons; only Complete group is drawn fancy.
function T.the_bottom_buttons_keep_their_kinds()
    local member = join(build())
    assert(kindOf(member, "Leave group") == "SimpleButton")
    local page = asHost(build())
    assert(kindOf(page, "Edit notice") == "SimpleButton")
    assert(kindOf(page, "Take it down") == "SimpleButton")
    assert(kindOf(page, "Complete group") == nil)
    asHost(page, function(party) party.allReady = true end)
    assert(kindOf(page, "Complete group") == "FancyButton")
    assert(kindOf(page, "Edit notice") == "SimpleButton")
end
return T
