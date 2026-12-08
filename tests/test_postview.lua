local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, PostView = require("model/session"), require("view/post")
local function open() Session.Reset(); return PostView.Open({}) end
local T = {}
function T.default_draft() open(); local d = PostView.Draft(); assert(d.boss == "amascut" and #d.seats == 5 and #d.requirements == 3 and d.seats[1].role == "Base tank") end
function T.preview_matches_the_draft() local dlg = open(); assert(Fake.has(dlg, "Amascut - 0m") and Fake.has(dlg, "Seats 1 / 5") and Fake.has(dlg, "Needs DPS, Any role")) end
function T.world_list_has_every_world() local dlg = open(); local found = false
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do if #c.options.entries == 137 then found = true end end; assert(found)
end
function T.pin() local dlg = open(); Fake.click(dlg, "Pin it to the board"); assert(Session.Role() == "host" and Session.MyNotice().boss == "amascut" and dlg.destroyed) end
function T.cancel_changes_nothing() local dlg = open(); Fake.click(dlg, "Cancel"); assert(Session.Role() == "none" and dlg.destroyed) end
function T.changing_boss_resets_roles_and_requirements()
    open(); PostView.Set("boss", "croesus"); local d = PostView.Draft()
    assert(#d.requirements == 0 and #d.seats == 4 and d.seats[2].role == "Any role" and d.mode == "Normal")
end
function T.group_size() open(); PostView.Set("size", 3); assert(#PostView.Draft().seats == 3); PostView.Set("size", 5); assert(PostView.Draft().seats[5].role == "Any role") end
function T.requirements_stop_at_eight()
    open(); for _ = 1, 10 do PostView.AddRequirement({ type = "kills", min = 5 }) end; assert(#PostView.Draft().requirements == 8)
end
function T.remove_requirement() open(); PostView.RemoveRequirement(1); assert(#PostView.Draft().requirements == 2 and PostView.Draft().requirements[1].type == "kills") end
function T.start_in_fifteen_minutes() open(); PostView.Set("start", "15"); assert(PostView.Draft().startAt == Session.Now() + 15) end
function T.edit_keeps_members()
    Session.Reset(); Session.Pin(Session.FindNotice("n1")); Session.Accept(Session.Applicants()[1].id)
    local dlg = PostView.Open({}, Session.MyNotice()); PostView.Set("world", 68); Fake.click(dlg, "Save changes")
    assert(Session.MyNotice().world == 68 and require("model/notice").Filled(Session.MyNotice()) == 2)
end
return T
