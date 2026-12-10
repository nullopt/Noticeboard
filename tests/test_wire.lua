local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Wire = require("net/wire")
local Json = require("net/json")
local Notice = require("model/notice")
local T = {}
function T.a_board_notice_becomes_a_view_notice()
    local raw = Fixtures.board().notices[1]; local n = Wire.Notice(raw)
    assert(n.id == "n1" and n.host == "Harrow" and n.hostId == "p_harrow" and n.seats[1].member == true and n.seats[4].member == nil)
    assert(Notice.Filled(n) == 3 and #n.seats == 5 and n.version == 1 and n.requirements[1].skill == "Ranged")
    n.seats[1].role = "changed"; assert(raw.seats[1].role == "Base tank")
end
function T.members_carry_their_world()
    local raw = Fixtures.party("n1", "member", { seat = 4 }); raw.seats[2].member.world = 84
    local p = Wire.Party(raw, "p_me"); assert(p.members[2].world == 84 and p.members[3].world == nil)
end
function T.a_party_names_its_members()
    local raw = Fixtures.party("n1", "member", { seat = 4, messages = { Fixtures.message(1, "Harrow", "hop", 84), Fixtures.message(2, "Tindra", "ready") } })
    raw.seats[2].member.status, raw.seats[3].member.away = "Ready", true
    local p = Wire.Party(raw, "p_me")
    assert(p.notice.id == "n1" and p.notice.role == "member" and p.notice.state == "open" and p.notice.seats[2].member == "Tindra" and p.notice.seats[5].member == nil)
    assert(p.members[1].host and p.members[1].name == "Harrow" and p.members[2].status == "Ready" and p.members[3].away and p.members[4].me and p.members[5].name == nil)
    assert(p.messages[1].from == "Harrow" and p.messages[1].text == "Hop to world 84" and p.messages[2].text == "Ready" and p.messages[2].seq == 2)
end
function T.an_unknown_preset_is_dropped()
    local raw = Fixtures.party("n1", "member", { messages = {
        Fixtures.message(1, "Harrow", "newer"), Fixtures.message(2, "Tindra", "ready") } })
    local p = Wire.Party(raw, "p_me")
    assert(#p.messages == 1)
    assert(p.messages[1].seq == 2 and p.messages[1].text == "Ready")
end
function T.a_message_without_a_numeric_seq_is_dropped()
    local raw = Fixtures.party("n1", "member", { messages = { Fixtures.message("1", "Harrow", "ready") } })
    assert(#Wire.Party(raw, "p_me").messages == 0)
end
function T.a_message_with_a_bad_number_is_dropped()
    local raw = Fixtures.party("n1", "member", { messages = {
        Fixtures.message(1, "Harrow", "hop", "<col=ff0000>84"), Fixtures.message(2, "Harrow", "hop", {}),
        Fixtures.message(3, "Harrow", "hop"), Fixtures.message(4, "Harrow", "ready", "5"),
        Fixtures.message(5, "Harrow", "hop", 84) } })
    local p = Wire.Party(raw, "p_me")
    assert(#p.messages == 1)
    assert(p.messages[1].seq == 5 and p.messages[1].text == "Hop to world 84")
end
function T.a_party_with_a_message_that_is_not_a_table_keeps_the_others()
    local raw = Fixtures.party("n1", "member", { messages = { Fixtures.message(1, "Harrow", "ready") } })
    table.insert(raw.messages, 1, 5)
    local p = Wire.Party(raw, "p_me")
    assert(#p.messages == 1 and p.messages[1].seq == 1)
end
function T.a_record_that_is_not_a_table_is_dropped()
    assert(Wire.Notice(5) == nil)
    assert(Wire.Applicant(7, "amascut") == nil)
    assert(Wire.Application(true) == nil)
    local raw = Fixtures.board().notices[1]
    raw.seats[2] = 5
    assert(Wire.Notice(raw) == nil)
    raw = Fixtures.board().notices[1]
    raw.requirements[1] = 5
    assert(Wire.Notice(raw) == nil)
end
function T.a_seat_that_is_not_a_table_is_dropped_from_the_party()
    local raw = Fixtures.party("n1", "member")
    raw.seats[2] = 5
    raw.seats[3].member = 7
    assert(#Wire.Party(raw, "p_me").members == 3)
end
function T.names_lose_tags_and_stop_at_12_characters()
    local raw = Fixtures.party("n1", "member", { messages = { Fixtures.message(1, "Harrow", "ready") } })
    raw.host.name = "<col=ff0000>Mod Ash</col>"
    raw.seats[2].member.name = "<b>Tindra</b>"
    raw.messages[1].from.name = "<col=ff0000>Mod Ash</col>"
    local p = Wire.Party(raw, "p_me")
    assert(p.notice.host == "col=ff0000Mo")
    assert(p.members[2].name == "bTindra/b")
    assert(p.notice.seats[2].member == "bTindra/b")
    assert(p.messages[1].from == "col=ff0000Mo")
    local board = Fixtures.board().notices[1]
    board.host.name = "<col=ff0000>Mod Ash</col>"
    assert(Wire.Notice(board).host == "col=ff0000Mo")
    local applicant = Fixtures.applicant("a_1", "<i>Mossgiant the Great</i>", "DPS")
    assert(Wire.Applicant(applicant, "amascut").values.name == "iMossgiant t")
end
function T.a_notice_with_an_unknown_boss_is_dropped()
    local raw = Fixtures.board().notices[1]
    raw.boss = "newboss"
    assert(Wire.Notice(raw) == nil)
end
function T.a_notice_with_an_unknown_mode_purpose_or_loot_is_dropped()
    for _, field in ipairs({ "mode", "purpose", "loot" }) do
        local raw = Fixtures.board().notices[1]
        raw[field] = "invented"
        assert(Wire.Notice(raw) == nil)
    end
    local raw = Fixtures.board().notices[2]
    raw.mode = "Enrage 100%"
    assert(Wire.Notice(raw) == nil)
end
function T.a_notice_without_a_string_id_is_dropped()
    local raw = Fixtures.board().notices[1]
    raw.id = 7
    assert(Wire.Notice(raw) == nil)
end
function T.a_notice_without_a_numeric_posted_at_is_dropped()
    local raw = Fixtures.board().notices[1]
    raw.postedAt = nil
    assert(Wire.Notice(raw) == nil)
end
function T.a_requirement_of_an_unknown_type_drops_its_notice()
    local raw = Fixtures.board().notices[1]
    raw.requirements[1] = { type = "vibes", min = 3 }
    assert(Wire.Notice(raw) == nil)
end
function T.a_requirement_without_its_number_drops_its_notice()
    for _, req in ipairs({ { type = "kills" }, { type = "time", min = 3 }, { type = "level", skill = "Magic" },
                           { type = "points", min = "9" } }) do
        local raw = Fixtures.board().notices[1]
        raw.requirements[1] = req
        assert(Wire.Notice(raw) == nil)
    end
    assert(Wire.Notice(Fixtures.board().notices[1]) ~= nil)
end
function T.a_notice_with_an_unknown_seat_role_is_dropped()
    local raw = Fixtures.board().notices[1]
    raw.seats[2].role = "Healer"
    assert(Wire.Notice(raw) == nil)
end
function T.a_seat_with_an_unknown_role_is_dropped_from_the_party()
    local raw = Fixtures.party("n1", "member", { seat = 4 })
    raw.seats[2].role = "Healer"
    local p = Wire.Party(raw, "p_me")
    assert(#p.notice.seats == 4 and #p.members == 4)
    assert(p.members[2].name == "Mossgiant" and p.members[3].me)
end
function T.a_malformed_party_raises()
    local raw = Fixtures.party("n1", "member")
    raw.boss = "newboss"
    assert(not pcall(Wire.Party, raw, "p_me"))
    raw = Fixtures.party("n1", "member")
    raw.postedAt = nil
    assert(not pcall(Wire.Party, raw, "p_me"))
end
function T.an_application_needs_an_id_a_known_status_and_a_good_notice()
    local good = Fixtures.application("a_1", "n2", "DPS", "waiting")
    assert(Wire.Application(good).id == "a_1")
    local noId = Fixtures.application("a_1", "n2", "DPS", "waiting")
    noId.id = nil
    assert(Wire.Application(noId) == nil)
    assert(Wire.Application(Fixtures.application("a_1", "n2", "DPS", "pending")) == nil)
    local badNotice = Fixtures.application("a_1", "n2", "DPS", "waiting")
    badNotice.notice.boss = "newboss"
    assert(Wire.Application(badNotice) == nil)
    local noNotice = Fixtures.application("a_1", "n2", "DPS", "waiting")
    noNotice.notice = nil
    assert(Wire.Application(noNotice) == nil)
end
function T.an_applicant_needs_an_id_and_a_role_the_boss_has()
    assert(Wire.Applicant(Fixtures.applicant("a_1", "Sedge", "Any role"), "amascut") ~= nil)
    assert(Wire.Applicant(Fixtures.applicant("a_1", "Sedge", "Healer"), "amascut") == nil)
    local noId = Fixtures.applicant("a_1", "Sedge", "DPS")
    noId.id = nil
    assert(Wire.Applicant(noId, "amascut") == nil)
end
function T.an_applicant_carries_values_the_check_understands()
    local a = Wire.Applicant(Fixtures.applicant("a_1", "Mossgiant", "DPS", { meetsAll = true, hasLoadout = true,
        values = { levels = { Ranged = 99 }, levelSources = { Ranged = "hiscores" }, kills = 412, time = 292, points = 1840 } }), "amascut")
    assert(a.id == "a_1" and a.playerId == "p_mossgiant" and a.meetsAll and a.hasLoadout and a.values.name == "Mossgiant")
    assert(a.values.levels.Ranged == 99 and a.values.levelSources.Ranged == "hiscores" and a.values.kills.amascut == 412 and a.values.times.amascut == 292 and a.values.points == 1840)
    local bare = Wire.Applicant(Fixtures.applicant("a_2", "Sedge", "Any role"), "amascut"); assert(bare.values.kills == nil and bare.values.times == nil)
end
function T.an_applicant_is_read_under_the_stat_key_of_their_notice()
    local raw = Fixtures.applicant("a_1", "Mossgiant", "DPS", { values = { levels = {}, kills = 412, time = 292 } })
    local a = Wire.Applicant(raw, "amascut", "Enrage 1000%")
    assert(a.values.kills["amascut:hard"] == 412)
    assert(a.values.kills.amascut == nil)
    assert(a.values.times["amascut:hard"] == 292)
end
function T.an_applicant_value_that_is_not_a_number_is_left_out()
    local raw = Fixtures.applicant("a_1", "Mossgiant", "DPS", { values = {
        levels = { Ranged = 99, Magic = "99", [1] = 5 }, levelSources = { Ranged = "hiscores", Magic = 7 },
        kills = "lots", time = {}, points = true } })
    local a = Wire.Applicant(raw, "amascut")
    assert(a.values.kills == nil and a.values.times == nil and a.values.points == nil)
    assert(a.values.levels.Ranged == 99 and a.values.levels.Magic == nil and a.values.levels[1] == nil)
    assert(a.values.levelSources.Ranged == "hiscores" and a.values.levelSources.Magic == nil)
    raw.values.levels = "all"
    raw.values.levelSources = 5
    a = Wire.Applicant(raw, "amascut")
    assert(next(a.values.levels) == nil and a.values.levelSources == nil)
end
function T.an_applicants_gear_is_kept_only_when_it_can_be_drawn()
    local gear = Fixtures.loadout()
    local shared = Fixtures.applicant("a_1", "Mossgiant", "DPS", { values = { levels = {}, loadout = gear } })
    local a = Wire.Applicant(shared, "amascut")
    assert(a.values.loadout.at == gear.at and a.values.loadout.pack[1].id == gear.pack[1].id)
    for _, spoil in ipairs({
        function(l) l.at = "noon" end, function(l) l.pack = 5 end, function(l) l.worn = "none" end,
        function(l) l.pack[2] = { id = "x", count = 1 } end, function(l) l.worn.weapon = 7 end }) do
        local bad = Fixtures.loadout()
        spoil(bad)
        local sent = Fixtures.applicant("a_1", "Mossgiant", "DPS", { values = { levels = {}, loadout = bad } })
        assert(Wire.Applicant(sent, "amascut").values.loadout == nil)
    end
end
function T.a_notice_with_a_world_or_start_that_is_not_a_number_is_dropped()
    for field, value in pairs({ world = "<b>84", startAt = "soon" }) do
        local raw = Fixtures.board().notices[1]
        raw[field] = value
        assert(Wire.Notice(raw) == nil)
    end
    local raw = Fixtures.board().notices[1]
    raw.world = nil
    assert(Wire.Notice(raw) == nil)
    raw = Fixtures.board().notices[1]
    raw.startAt = nil
    assert(Wire.Notice(raw) ~= nil)
end
function T.a_level_requirement_for_an_unknown_skill_drops_its_notice()
    local raw = Fixtures.board().notices[1]
    raw.requirements[1] = { type = "level", skill = "<col=ff0000>Magic", min = 90 }
    assert(Wire.Notice(raw) == nil)
end
function T.a_member_status_the_plugin_does_not_know_reads_as_not_ready()
    local raw = Fixtures.party("n1", "member", { seat = 4 })
    raw.seats[2].member.status = "<col=ff0000>Free gold"
    raw.seats[3].member.status = "10 minutes"
    local p = Wire.Party(raw, "p_me")
    assert(p.members[2].status == "Not ready")
    assert(p.members[3].status == "10 minutes")
end
function T.a_message_without_a_numeric_time_or_a_sender_name_is_dropped()
    local late = Fixtures.message(1, "Harrow", "ready")
    late.at = "noon"
    local nameless = Fixtures.message(2, "Harrow", "ready")
    nameless.from = {}
    local unsent = Fixtures.message(3, "Harrow", "ready")
    unsent.from = nil
    local good = Fixtures.message(4, "Tindra", "ready")
    local raw = Fixtures.party("n1", "member", { messages = { late, nameless, unsent, good } })
    local p = Wire.Party(raw, "p_me")
    assert(#p.messages == 1)
    assert(p.messages[1].seq == 4)
end
function T.why_a_group_ended_is_kept_only_for_a_known_boss_and_reason()
    local ended = Wire.Ended({ noticeId = "n1", boss = "amascut", reason = "host_gone", at = 5 })
    assert(ended.noticeId == "n1" and ended.boss == "amascut" and ended.reason == "host_gone" and ended.at == 5)
    assert(Wire.Ended({ noticeId = "n1", boss = "newboss", reason = "host_gone", at = 5 }) == nil)
    assert(Wire.Ended({ noticeId = "n1", boss = "amascut", reason = {}, at = 5 }) == nil)
    assert(Wire.Ended(7) == nil)
    assert(Wire.Ended({ boss = "amascut", reason = "expired", at = "late" }).at == nil)
end
function T.an_application_embeds_its_notice()
    local a = Wire.Application(Fixtures.application("a1", "n3", "DPS", "waiting"))
    assert(a.noticeId == "n3" and a.notice.host == "Olaf B" and a.status == "waiting")
end
local function draft()
    return { boss = "amascut", mode = "Normal", purpose = "experienced", world = 84, loot = "split", autoAccept = false,
             seats = { { role = "Base tank", member = "You" }, { role = "DPS" }, { role = "DPS" }, { role = "DPS" }, { role = "Any role" } },
             requirements = { { type = "level", skill = "Necromancy", min = 99 } }, id = "draft", host = "You", postedAt = 5 }
end
function T.a_draft_becomes_the_post_body()
    assert(Json.Encode(Wire.NoticeInput(draft(), 15)) == '{"autoAccept":false,"boss":"amascut","hostSeat":1,"loot":"split","mode":"Normal",'
        .. '"purpose":"experienced","requirements":[{"min":99,"skill":"Necromancy","type":"level"}],'
        .. '"seats":["Base tank","DPS","DPS","DPS","Any role"],"startIn":15,"world":84}')
end
function T.an_edit_may_leave_the_start_out_and_no_requirements_is_an_empty_array()
    local d = draft(); d.requirements = {}; local text = Json.Encode(Wire.NoticeInput(d, nil))
    assert(not text:find("startIn", 1, true) and text:find('"requirements":[]', 1, true))
end
local ALL = { shareKills = true, sharePoints = true }
function T.values_hold_only_what_the_notice_names()
    local notice = { boss = "amascut", mode = "Normal", requirements = { { type = "level", skill = "Ranged", min = 99 }, { type = "kills", min = 200 } } }
    assert(Json.Encode(Wire.Values(notice, Fixtures.me(), nil, ALL)) == '{"kills":1034,"levels":{"Ranged":120}}')
    assert(Json.Encode(Wire.Values({ boss = "zamorak", requirements = {} }, Fixtures.me(), nil, ALL)) == "{}")
    assert(Json.Encode(Wire.Values(notice, Fixtures.me(), nil)) == '{"levels":{"Ranged":120}}', "nothing more without the settings")
end
function T.kills_time_and_points_follow_the_mode_and_the_switches()
    local reqs = { { type = "kills", min = 200 }, { type = "time", max = 300 }, { type = "points", min = 1500 } }
    local enrage = { boss = "amascut", mode = "Enrage 500%", requirements = reqs }
    local me = Fixtures.me(); me.kills["amascut:hard"], me.times["amascut:hard"] = 900, 250   -- unlike the Normal 1034 and 292
    assert(Json.Encode(Wire.Values(enrage, me, nil, ALL)) == '{"kills":900,"points":1840,"time":250}')
    assert(Json.Encode(Wire.Values(enrage, me, nil, { shareKills = false, sharePoints = true })) == '{"points":1840}')
    assert(Json.Encode(Wire.Values(enrage, me, nil, { shareKills = true, sharePoints = false })) == '{"kills":900,"time":250}')
    -- The demo player has no best time at Solak: a value the game does not give is left out.
    assert(Json.Encode(Wire.Values({ boss = "solak", mode = "Normal", requirements = reqs }, me, nil, ALL)) == '{"kills":12,"points":1840}')
    -- A value outside the server's range is left out too, or the server would refuse the whole application.
    me.times["amascut:hard"] = 0
    assert(Json.Encode(Wire.Values(enrage, me, nil, ALL)) == '{"kills":900,"points":1840}')
end
function T.values_outside_the_servers_range_are_left_out()
    local reqs = { { type = "kills", min = 200 }, { type = "time", max = 300 }, { type = "points", min = 1500 } }
    local notice = { boss = "amascut", requirements = reqs }
    local me = Fixtures.me()
    me.kills.amascut, me.times.amascut, me.points = 1000001, 86401, 100001
    assert(Json.Encode(Wire.Values(notice, me, nil, ALL)) == "{}")
    me.kills.amascut, me.times.amascut, me.points = 0, 86400, 100000
    assert(Json.Encode(Wire.Values(notice, me, nil, ALL)) == '{"kills":0,"points":100000,"time":86400}')
    me.kills.amascut, me.times.amascut, me.points = -1, 1, 0
    assert(Json.Encode(Wire.Values(notice, me, nil, ALL)) == '{"points":0,"time":1}')
end
function T.a_loadout_keeps_28_places()
    local pack = { { id = 385, count = 1 } }; for i = 2, 28 do pack[i] = false end
    local text = Json.Encode(Wire.Values({ requirements = {} }, Fixtures.me(), { at = 7, pack = pack, worn = { weapon = { id = 4151, count = 1 } } }))
    local _, nulls = text:gsub("null", ""); assert(nulls == 27 and text:find('"pack":[{"count":1,"id":385},null,', 1, true) and text:find('"worn":{"weapon":{"count":1,"id":4151}}', 1, true))
end
function T.fixtures_return_new_tables_each_call()
    local a, b = Fixtures.me(), Fixtures.me(); a.kills.amascut = 1; assert(b.kills.amascut == 1034)
    local x, y = Fixtures.board(), Fixtures.board(); x.notices[1].host.name = "Z"; assert(y.notices[1].host.name == "Harrow")
    local l = Fixtures.loadout(); l.pack[1].id = 1; assert(Fixtures.loadout().pack[1].id == 58328)
end
function T.the_achievement_travels_only_with_the_achievements_purpose()
    local d = draft(); d.purpose, d.achievement = "achievements", 3866
    assert(Json.Encode(Wire.NoticeInput(d, 0)):find('"achievement":3866', 1, true))
    d.purpose = "speed"; assert(not Json.Encode(Wire.NoticeInput(d, 0)):find("achievement", 1, true))
end
function T.a_board_notice_keeps_its_achievement()
    local raw = Fixtures.board().notices[1]; raw.achievement = 3866
    assert(Wire.Notice(raw).achievement == 3866 and Wire.Notice(Fixtures.board().notices[2]).achievement == nil)
end
return T
