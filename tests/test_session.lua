local Mock = require("mock_api").install()
local Session = require("model/session")
local T = {}
local function fresh() Session.Reset(); return Session end
-- Applying snapshots my backpack and worn gear, if I share gear.
function T.apply_snapshots_my_gear_when_sharing()
    Mock.setInv("INV", { [1] = { 385, 1 } }, 28); Mock.setInv("WORN", { [4] = { 4151, 1 } }, 19)
    local S = fresh(); S.Apply("n2", "DPS"); assert(S.Me().loadout.pack[1].id == 385 and S.Me().loadout.worn.weapon.id == 4151)
end
function T.apply_without_sharing_sends_no_gear()
    Mock.setInv("INV", { [1] = { 385, 1 } }, 28); Mock.setInv("WORN", {}, 19)
    local S = fresh(); S.Settings().shareGear = false; S.Apply("n2", "DPS"); assert(S.Me().loadout == nil)
end
-- The snapshot is optional: a game call that fails must not stop the application.
function T.apply_works_when_reading_gear_fails()
    Mock.setInv("INV", {}, 28); Mock.setInv("WORN", {}, 19)
    Mock.invs.INV.GetSlot = function() error("slot read failed") end
    local S = fresh(); local ok, app = pcall(S.Apply, "n2", "DPS"); Mock.invs = {}
    assert(ok and app.status == "waiting" and S.Me().loadout == nil, tostring(app))
    assert(tostring(Mock.db.ui_report):find("slot read failed", 1, true))
end
-- My kill counts, best times and points are the game's, never the demo's.
function T.my_kills_times_and_points_come_from_the_game()
    Mock.install(); Mock.vars = { BSLAY_KILLS_SOLAK = 475, BOSS_INSTANCE_SCORES_SOLAK = 245, COMBAT_MASTERY_COMBATSCORE = 1500 }
    local me = fresh().Me(); Mock.install()
    assert(me.kills.solak == 475 and me.times.solak == 147 and me.points == 1500 and me.kills.amascut == nil)
end
function T.my_levels_come_from_the_game()
    Mock.install(); Mock.player = { name = "You", levels = { MAGIC = 77 } }
    local levels = fresh().Me().levels; Mock.install()
    assert(levels.Magic == 77 and levels.Ranged == 1)
end
-- A kill made since the plugin loaded counts when I apply.
function T.applying_reads_my_values_again()
    Mock.install(); local S = fresh(); Mock.vars.BSLAY_KILLS_SOLAK = 13; S.Apply("n4", "Any role")
    local kills = S.Me().kills.solak; Mock.install()
    assert(kills == 13, tostring(kills))
end
-- Accept says whether the applicant got a seat.
function T.accept_reports_whether_they_were_seated()
    local S = fresh(); S.Pin(S.FindNotice("n1")); assert(S.Accept(S.Applicants()[1].id) == true)
    for _, seat in ipairs(S.MyNotice().seats) do seat.member = seat.member or "Filler" end
    assert(S.Accept(S.Applicants()[1].id) == false and #S.Applicants() == 2)
end
function T.apply_works_when_inventories_are_missing()
    Mock.invs = {}
    local S = fresh(); assert(S.Apply("n2", "DPS").status == "waiting" and S.Me().loadout == nil)
end
function T.starts_with_two_applications() local S = fresh(); assert(S.Role() == "none" and #S.Applications() == 2) end
function T.apply_auto_accepts_when_qualified() local a = fresh().Apply("n1", "DPS"); assert(a.status == "accepted") end
function T.apply_waits_otherwise() assert(fresh().Apply("n2", "DPS").status == "waiting") end
function T.apply_twice_is_one_application() local S = fresh(); S.Apply("n2", "DPS"); S.Apply("n2", "DPS"); assert(#S.Applications() == 3) end
function T.open_party_needs_acceptance() local S = fresh(); assert(S.OpenParty("a1") == false and S.Role() == "none") end
function T.open_party_seats_me_and_withdraws_live_applications()
    local S = fresh(); local a = S.Apply("n1", "DPS"); assert(S.OpenParty(a.id) == true)
    assert(S.Role() == "member")
    local p = S.Party(); assert(#p.members == 5 and p.members[4].me and p.members[4].role == "DPS" and p.members[5].name == nil)
    local left = {}; for _, x in ipairs(S.Applications()) do left[x.noticeId] = true end
    assert(left.n1 and left.n6 and not left.n3)          -- n3 starts in 4 minutes: withdrawn. n6 is scheduled: kept
end
function T.steps_come_from_host_messages()
    local S = fresh(); S.OpenParty(S.Apply("n1", "DPS").id); local s = S.Steps()
    assert(#s == 3 and s[1].text == "Hop to world 84" and s[2].text == "Join the friends chat of Harrow" and s[3].text == "Wait for Harrow's group invite in game")
end
function T.ready_sets_my_status()
    local S = fresh(); S.OpenParty(S.Apply("n1", "DPS").id); local before = #S.Party().messages; S.Send("ready")
    assert(S.Party().members[4].status == "Ready" and #S.Party().messages == before + 1)
end
function T.member_cannot_send_host_messages()
    local S = fresh(); S.OpenParty(S.Apply("n1", "DPS").id); local before = #S.Party().messages; S.Send("hop", 84); assert(#S.Party().messages == before)
end
function T.pin_makes_me_host()
    local S = fresh(); S.Pin(S.FindNotice("n1"))
    assert(S.Role() == "host" and S.MyNotice().seats[1].member == "You" and #S.Applicants() == 3 and #S.Notices() == 9)
    assert(require("model/notice").Filled(S.MyNotice()) == 1 and S.FindNotice("n1").seats[2].member == "Tindra")
end
function T.accept_seats_the_applicant()
    local S = fresh(); S.Pin(S.FindNotice("n1")); local id = S.Applicants()[1].id; S.Accept(id)
    assert(#S.Applicants() == 2); local seated = false
    for _, seat in ipairs(S.MyNotice().seats) do if seat.member == "Mossgiant" then seated = true end end; assert(seated)
end
function T.take_down() local S = fresh(); S.Pin(S.FindNotice("n1")); S.TakeDown(); assert(S.Role() == "none" and S.MyNotice() == nil and #S.Notices() == 8) end
function T.leave() local S = fresh(); S.OpenParty(S.Apply("n1", "DPS").id); S.Leave(); assert(S.Role() == "none" and S.Party() == nil) end
function T.reset_does_not_leak_into_demo() local S = fresh(); S.Pin(S.FindNotice("n1")); S.Reset(); assert(#S.Notices() == 8 and require("data/demo").notices[1].seats[4].member == nil) end
function T.on_change_fires_once_per_action() local S = fresh(); local n = 0; S.OnChange(function() n = n + 1 end); S.Apply("n2", "DPS"); assert(n == 1) end
-- Saying something changes only my party's chat, and says so, so the views can skip the rest.
function T.send_reports_a_chat_change()
    local S = fresh(); S.OpenParty(S.Apply("n1", "DPS").id); local seen = {}
    S.OnChange(function(what) seen[#seen + 1] = what or "all" end); S.Send("ready"); S.Leave()
    assert(table.concat(seen, ",") == "chat,all", table.concat(seen, ","))
end
function T.preset_text() local P = require("data/presets"); assert(P.Text(P.Get("hop"), 84) == "Hop to world 84" and P.Text(P.Get("ready")) == "Ready") end
function T.edit_replaces_my_notice_and_keeps_its_identity()
    local S = fresh(); S.Pin(S.FindNotice("n1")); local n = 0; S.OnChange(function() n = n + 1 end)
    local draft = require("model/session").MyNotice(); local copy = {}; for k, v in pairs(draft) do copy[k] = v end
    copy.world, copy.id, copy.host = 68, "draft", "Someone"; S.Edit(copy)
    assert(S.MyNotice().world == 68 and S.MyNotice().id == "mine" and S.MyNotice().host == "You" and n == 1)
end
function T.edit_needs_a_notice() local S = fresh(); S.Edit({ world = 68 }); assert(S.MyNotice() == nil) end
function T.pin_reports_whether_it_pinned()
    local S = fresh(); assert(S.Pin(S.FindNotice("n1")) == true and S.Pin(S.FindNotice("n2")) == false)
end
-- Being accepted is joining: no extra step before the board and the party show it.
function T.auto_accept_joins_at_once()
    local S = fresh(); S.Apply("n1", "DPS")
    assert(S.Role() == "member" and S.Party().members[4].me and require("model/notice").Filled(S.FindNotice("n1")) == 4)
end
function T.open_party_on_the_party_i_am_in_is_fine() local S = fresh(); local a = S.Apply("n1", "DPS"); assert(S.OpenParty(a.id) == true) end
function T.accepted_while_hosting_does_not_join()
    local S = fresh(); S.Pin(S.FindNotice("n4")); S.Apply("n1", "DPS"); assert(S.Role() == "host")
end
return T
