local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, NoticeView = require("model/session"), require("view/notice")
local function open(id) Session.Reset(); return NoticeView.Open({}, Session.FindNotice(id)) end
local function labels(d) local out = {}; for i, a in ipairs(d.actions) do out[i] = a.label end; return table.concat(out, ",") end
local T = {}
function T.missing_one()
    local d = open("n2"); assert(labels(d) == "Back to board,Apply")
    d = open("n5"); assert(labels(d) == "Back to board,Apply anyway" and Fake.has(d, "You are missing 3 of 4 requirements."))
end
function T.requirements_table()
    local rows = Fake.find(open("n5"), "Table")[1].options.rows
    assert(#rows == 4 and rows[2].requirement == "200+ kills" and rows[2].you == "3" and rows[2].result == "Missed")
end
function T.no_requirements() local d = open("n4"); assert(labels(d) == "Back to board,Apply" and #Fake.find(d, "Table") == 0 and Fake.has(d, "This group has no requirements.")) end
function T.role_picker_lists_open_roles() local e = Fake.find(open("n1"), "ComboBox")[1].options.entries; assert(#e == 2 and e[1].label == "DPS" and e[2].label == "Any role") end
function T.apply_uses_the_chosen_role()
    local d = open("n1"); Fake.choose(d, 1, "Any role"); Fake.click(d, "Apply")
    local apps = Session.Applications(); assert(apps[#apps].noticeId == "n1" and apps[#apps].role == "Any role" and d.destroyed)
end
function T.already_applied() local d = open("n3"); assert(labels(d) == "Back to board" and Fake.has(d, "You have applied to this group.")) end
function T.full_group()
    Session.Reset(); local n = Session.FindNotice("n8"); for _, s in ipairs(n.seats) do s.member = s.member or "Someone" end
    local d = NoticeView.Open({}, n); assert(labels(d) == "Back to board" and #Fake.find(d, "ComboBox") == 0 and Fake.has(d, "This group is full."))
end
function T.opening_another_closes_the_first() local a = open("n1"); local b = NoticeView.Open({}, Session.FindNotice("n2")); assert(a.destroyed and not b.destroyed) end
function T.in_a_group_already()
    Session.Reset(); Session.Pin(Session.FindNotice("n1"))
    local d = NoticeView.Open({}, Session.FindNotice("n2")); assert(labels(d) == "Back to board" and Fake.has(d, "You are already in a group."))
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
return T
