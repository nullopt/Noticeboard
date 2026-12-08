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
return T
