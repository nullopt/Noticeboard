local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, NoticeView, Theme = require("model/session"), require("view/notice"), require("view/theme")
local Fixtures = require("fixtures")
local function open(id) Fixtures.start(); return NoticeView.Open({}, Session.FindNotice(id)) end
local function labels(d) local out = {}; for i, a in ipairs(d.actions) do out[i] = a.label end; return table.concat(out, ",") end
local T = {}
function T.missing_one()
    local d = open("n2"); assert(labels(d) == "Back to board,Apply")
    d = open("n5")
    assert(labels(d) == "Back to board,Apply anyway")
    assert(Fake.has(d, "You are missing 2 of 3 requirements."))
end
function T.requirements_table()
    local rows = Fake.find(open("n5"), "Table")[1].options.rows
    assert(#rows == 3 and rows[2].requirement == "200+ kills" and rows[2].you == "3" and rows[2].state == "missed")
end
-- Draws one cell of a table column the way PrettyUI does: the column's render, into a fresh host.
local function drawCell(column, row)
    local host = prettyui.SimpleView.new({}, { categoryID = "auto" })
    column.render(host.content, row, column.width, 30)
    return host
end
local function rowIn(rows, state) for _, r in ipairs(rows) do if r.state == state then return r end end end
-- As in the mockup: an unlabelled last column with a tick for a met requirement and a cross for a missed one.
-- The game font has no check glyphs, so they are game sprites (the ones dance-dance-rotation uses).
function T.requirements_are_ticked_or_crossed()
    local tbl = Fake.find(open("n5"), "Table")[1]; local cols, rows = tbl.options.columns, tbl.options.rows
    local last = cols[#cols]; assert(last.label == "" and last.render, "an unlabelled column of marks")
    local tick = Fake.find(drawCell(last, rowIn(rows, "met")), "Sprite")
    local cross = Fake.find(drawCell(last, rowIn(rows, "missed")), "Sprite")
    assert(#tick == 1 and tick[1].spriteID == 26606 and #cross == 1 and cross[1].spriteID == 25889)
end
-- A missed requirement and the player's value are red, as in the mockup; a met one is plain text.
function T.a_missed_requirement_is_red()
    local tbl = Fake.find(open("n5"), "Table")[1]; local cols, rows = tbl.options.columns, tbl.options.rows
    for i = 1, 2 do
        local missed = Fake.find(drawCell(cols[i], rowIn(rows, "missed")), "Text")[1]
        local met = Fake.find(drawCell(cols[i], rowIn(rows, "met")), "Text")[1]
        assert(missed.rgba == Theme.RESULT.missed and met.rgba == Theme.TEXT, "column " .. i)
    end
    assert(Fake.find(drawCell(cols[2], rows[2]), "Text")[1].content == "3")
end
function T.no_requirements() local d = open("n4"); assert(labels(d) == "Back to board,Apply" and #Fake.find(d, "Table") == 0 and Fake.has(d, "This group has no requirements.")) end
function T.role_picker_lists_open_roles() local e = Fake.find(open("n1"), "ComboBox")[1].options.entries; assert(#e == 2 and e[1].label == "DPS" and e[2].label == "Any role") end
function T.apply_uses_the_chosen_role()
    local d = open("n1"); Fake.choose(d, 1, "Any role"); Fake.click(d, "Apply")
    local r = Mock.requests[#Mock.requests]
    assert(d.destroyed and r.path == "/notices/n1/apply" and require("net/json").Decode(r.body).role == "Any role")
    local apps = { Fixtures.application("a1", "n3", "DPS", "waiting"), Fixtures.application("a2", "n6", "DPS", "declined"),
                   Fixtures.application("a_9", "n1", "Any role", "waiting") }
    Mock.answer(r, Fixtures.answer(Fixtures.sync({ cursor = "b.3", applications = apps }), { id = "a_9" }))
    local mine; for _, a in ipairs(Session.Applications()) do if a.id == "a_9" then mine = a end end
    assert(mine and mine.role == "Any role" and mine.noticeId == "n1")
end
function T.already_applied() local d = open("n3"); assert(labels(d) == "Back to board" and Fake.has(d, "You have applied to this group.")) end
function T.full_group()
    Fixtures.start(); local n = Session.FindNotice("n8"); for _, s in ipairs(n.seats) do s.member = s.member or true end
    local d = NoticeView.Open({}, n); assert(labels(d) == "Back to board" and #Fake.find(d, "ComboBox") == 0 and Fake.has(d, "This group is full."))
end
function T.opening_another_closes_the_first() local a = open("n1"); local b = NoticeView.Open({}, Session.FindNotice("n2")); assert(a.destroyed and not b.destroyed) end
function T.in_a_group_already()
    Fixtures.start(); Fixtures.host()
    local d = NoticeView.Open({}, Session.FindNotice("n2")); assert(labels(d) == "Back to board" and Fake.has(d, "You are already in a group."))
end
-- My own notice, or the group I am in, offers a way to the My group tab instead of Apply.
local function openWithGroup(id)
    local went = false
    local d = NoticeView.Open({}, Session.FindNotice(id), function() went = true end)
    return d, function() return went end
end
function T.my_notice_goes_to_my_group()
    Fixtures.start(); Fixtures.host(); local d, went = openWithGroup("n_mine")
    assert(labels(d) == "Back to board,Go to my group" and Fake.has(d, "This is your notice."))
    assert(d.actions[2].onClick() == true and went())
end
function T.my_party_goes_to_my_group()
    Fixtures.start(); Fixtures.member(); local d, went = openWithGroup("n1")
    assert(labels(d) == "Back to board,Go to my group" and Fake.has(d, "This is your group."))
    assert(d.actions[2].onClick() == true and went())
    d = openWithGroup("n2"); assert(labels(d) == "Back to board" and Fake.has(d, "You are already in a group."))
end
-- Landscape, like the mockup: the group and "Apply as" on the left, requirements and the share note on the right.
function T.dialog_is_two_columns()
    local d = open("n3"); local left, right
    for _, c in ipairs(Fake.find(d, "Container")) do
        if c.options.direction == "row" and #c.children == 2 and c.children[1].kind == "Container" then left, right = c.children[1], c.children[2] end
    end
    assert(left and Fake.has(left, "The group") and Fake.has(left, "Normal"))
    assert(#Fake.find(right, "Table") == 1 and not Fake.has(left, "You are missing 1 of 3 requirements."))
end
function T.apply_as_sits_in_the_left_column()
    local d = open("n1"); local box = Fake.find(d, "ComboBox")[1]
    local node = box.parent; while node and not (node.parent and node.parent.options.direction == "row") do node = node.parent end
    assert(node and node == node.parent.children[1])
end
function T.the_sharing_line_says_what_is_sent()
    local function line(id, mutate) Fixtures.start(); if mutate then mutate(Session.Settings()) end
        return NoticeView.Open({}, Session.FindNotice(id)) end
    assert(Fake.has(line("n1"), "Applying shares these with the host: your name, the levels this notice asks for, your kill count and best time at this boss and what you are wearing and carrying right now."))
    assert(Fake.has(line("n4", function(s) s.shareGear = false end), "Applying shares these with the host: your name."))
    assert(Fake.has(line("n3", function(s) s.shareGear = false end), "Applying shares these with the host: your name, the levels this notice asks for, your kill count at this boss."))
    assert(Fake.has(line("n5", function(s) s.shareKills, s.shareGear = false, false end), "Applying shares these with the host: your name, the levels this notice asks for, your combat achievement points."))
end
function T.going_for_shows_on_an_achievements_notice()
    Fixtures.start(); local n = Session.FindNotice("n2"); n.boss, n.purpose, n.achievement = "vorago", "achievements", 3866
    local d = NoticeView.Open({}, n); assert(Fake.has(d, "Going for") and Fake.has(d, "Vorago (HM) (perfect)"))
    assert(not Fake.has(open("n2"), "Going for"))
end
-- A fill-width table stretches its columns into the room: the PrettyUI the game loads does so only when told to.
function T.its_tables_stretch_to_fill()
    local tables = Fake.find(open("n5"), "Table"); assert(#tables > 0)
    for _, t in ipairs(tables) do assert(t.options.fillWidth == true and t.options.stretch == true) end
end
return T
