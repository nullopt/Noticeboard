local Notice = require("model/notice")
local n = { seats = { { role = "Base tank", member = "Harrow" }, { role = "DPS" }, { role = "DPS" }, { role = "Any role" } } }
local T = {}
function T.seats() assert(Notice.Filled(n) == 1); assert(Notice.SeatsText(n) == "1 / 4") end
function T.open_roles_are_unique() local r = Notice.OpenRoles(n); assert(#r == 2 and r[1] == "DPS" and r[2] == "Any role") end
function T.needs() assert(Notice.NeedsText(n) == "DPS, Any role") end
function T.full() assert(Notice.NeedsText({ seats = { { role = "DPS", member = "A" } } }) == "Full") end
function T.bosses() local B = require("data/bosses"); assert(B.Get("vorago").maxSize == 7); assert(B.Get("nope") == nil) end
return T
