require("mock_api").install()
local Notice = require("model/notice")
local n = { seats = { { role = "Base tank", member = "Harrow" }, { role = "DPS" }, { role = "DPS" }, { role = "Any role" } } }
local T = {}
function T.seats() assert(Notice.Filled(n) == 1); assert(Notice.SeatsText(n) == "1 / 4") end
function T.open_roles_are_unique() local r = Notice.OpenRoles(n); assert(#r == 2 and r[1] == "DPS" and r[2] == "Any role") end
-- Each open role once, in seat order, with its count when more than one seat of it is open.
function T.needs() assert(Notice.NeedsText(n) == "2 DPS, Any role", Notice.NeedsText(n)) end
function T.needs_drops_a_filled_role()
    local m = { seats = { { role = "Base tank", member = "A" }, { role = "DPS", member = "B" }, { role = "DPS" } } }
    assert(Notice.NeedsText(m) == "DPS", Notice.NeedsText(m))
end
function T.copy_is_deep()
    local original = { a = { b = 1 }, c = "x" }
    local copy = Notice.Copy(original)
    assert(copy ~= original and copy.a ~= original.a and copy.a.b == 1 and copy.c == "x")
    assert(Notice.Copy(5) == 5)
end
function T.full() assert(Notice.NeedsText({ seats = { { role = "DPS", member = "A" } } }) == "Full") end
function T.bosses() local B = require("data/bosses"); assert(B.Get("vorago").maxSize == 7); assert(B.Get("nope") == nil) end
return T
