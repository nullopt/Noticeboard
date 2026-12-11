require("mock_api").install()
local Fixtures, Wire = require("fixtures"), require("net/wire")
-- The demo board, as the views see it: the fixtures' board notices through Wire, and the fixtures' player.
local Demo = { notices = {}, me = Fixtures.me(), now = Fixtures.NOW }
for i, n in ipairs(Fixtures.board().notices) do Demo.notices[i] = Wire.Notice(n) end
local Board, Check = require("model/board"), require("model/check")
local function verdict(id)
    for _, n in ipairs(Demo.notices) do if n.id == id then return (Check.Verdict(Check.All(n, Demo.me))) end end
end
local function ids(list) local out = {}; for i, n in ipairs(list) do out[i] = n.id end; return table.concat(out, ",") end
local T = {}
function T.demo_verdicts()
    assert(verdict("n1") == "You qualify"); assert(verdict("n2") == "You qualify")
    assert(verdict("n3") == "Missing 1 of 2"); assert(verdict("n4") == "No requirements")
    assert(verdict("n5") == "Missing 2 of 3"); assert(verdict("n6") == "Missing 1 of 3")
    assert(verdict("n7") == "You qualify"); assert(verdict("n8") == "You qualify")
end
function T.demo_worlds_exist() local W = require("model/worlds"); for _, n in ipairs(Demo.notices) do assert(W.Get(n.world), n.id) end end
function T.sort() assert(ids(Board.Sort(Demo.notices, Demo.me)) == "n7,n8,n1,n4,n2,n3,n6,n5", ids(Board.Sort(Demo.notices, Demo.me))) end
-- The notice I host, or the group I am in, goes first whatever its match.
function T.sort_puts_my_notice_first() assert(ids(Board.Sort(Demo.notices, Demo.me, "n5")) == "n5,n7,n8,n1,n4,n2,n3,n6") end
function T.sort_without_my_notice_on_the_list() assert(ids(Board.Sort(Demo.notices, Demo.me, "n_gone")) == "n7,n8,n1,n4,n2,n3,n6,n5") end
function T.sort_does_not_change_input() Board.Sort(Demo.notices, Demo.me); assert(Demo.notices[1].id == "n1" and Demo.notices[8].id == "n8") end
function T.filter_boss() assert(ids(Board.Filter(Demo.notices, { boss = "vorago" }, Demo.me)) == "n2,n6") end
function T.filter_purpose() assert(ids(Board.Filter(Demo.notices, { purpose = "learner" }, Demo.me)) == "n2,n4") end
function T.filter_role_includes_any_role() assert(ids(Board.Filter(Demo.notices, { role = "Base tank" }, Demo.me)) == "n1,n2,n4,n5,n7") end
function T.filter_region() assert(ids(Board.Filter(Demo.notices, { region = "Portuguese" }, Demo.me)) == "n6") end
function T.filter_qualify_only() assert(ids(Board.Filter(Demo.notices, { qualifyOnly = true }, Demo.me)) == "n1,n2,n4,n7,n8") end
function T.filter_nothing_left() assert(#Board.Filter(Demo.notices, { boss = "croesus", purpose = "speed" }, Demo.me) == 0) end
function T.unknown_world_fails_region_filter()
    assert(#Board.Filter({ { id = "x", boss = "solak", world = 999, seats = {}, requirements = {} } }, { region = "Europe" }, Demo.me) == 0)
end
return T
