local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Session = require("model/session")
local T = {}
function T.ready_follows_login_and_consent()
    Fixtures.start({ consent = false }); assert(Session.Ready() == "consent")
    Session.AcceptSharing(); assert(Session.Ready() == "ok" and Mock.db.account_You.consent == 4)
    Mock.player = nil; Session.Reset(); assert(Session.Ready() == "logged_out" and Session.Me().name == nil)
end
function T.a_newer_sharing_text_asks_again()
    Fixtures.start(); Mock.db.account_You.consent = 0; Session.Reset(); assert(Session.Ready() == "consent")
    Mock.db.account_You.consent = true; Session.Reset(); assert(Session.Ready() == "consent")
end
function T.same_identity_notices_another_character()
    Fixtures.start(); assert(Session.SameIdentity()); Mock.player = { name = "Other", levels = {} }; assert(not Session.SameIdentity())
    assert(not Session.CheckIdentity() and Session.Me().name == "Other" and #Session.Notices() == 0)
    assert(Session.Ready() == "consent")
end
function T.ready_does_not_reset()
    Fixtures.start(); Mock.player = { name = "Other", levels = {} }
    Session.Ready()
    assert(Session.Name() == "You")
end
function T.check_identity_resets_for_another_character()
    Fixtures.start(); assert(Session.CheckIdentity() and Session.Name() == "You")
    Mock.player = { name = "Other", levels = {} }
    assert(Session.CheckIdentity() == false)
    assert(Session.Name() == "Other")
    assert(Session.CheckIdentity())
end
function T.no_player_for_a_moment_is_not_another_character()
    Fixtures.start(); Fixtures.member(); Mock.player = nil
    assert(Session.SameIdentity() and Session.Ready() == "logged_out" and Session.Role() == "member" and Session.Cursor() ~= "")   -- a world hop keeps the state
end
function T.reset_empties_the_request_queue()
    Fixtures.start(); local Http = require("net/http"); Http.Send("GET", "/board", nil, nil, function() end); assert(Http.Busy()); Session.Reset(); assert(not Http.Busy())
end
function T.drop_requests_tells_waiting_forms_no()
    Fixtures.start()
    local Http = require("net/http")
    local heard = {}
    Session.Pin({ boss = "amascut", mode = "Normal", purpose = "experienced", world = 84, loot = "split",
        autoAccept = false, requirements = {}, seats = { { role = "DPS", member = "You" }, { role = "DPS" } } }, 15,
        function(ok) heard[#heard + 1] = ok end)
    assert(Http.Busy())
    Session.DropRequests()
    assert(#heard == 1 and heard[1] == false)
    assert(not Http.Busy())
end
function T.the_board_is_drawn_from_the_answer()
    Fixtures.start(); assert(#Session.Notices() == 8 and Session.BoardLoaded() and Session.FindNotice("n1").host == "Harrow" and Session.Now() == Fixtures.NOW)
end
function T.now_advances_with_the_ticks()
    Fixtures.start(); Session.Tick(100); Session.TakeBoard(Fixtures.board())
    Session.Tick(100 + 2999); assert(Session.Now() == Fixtures.NOW); Session.Tick(100 + 3000); assert(Session.Now() == Fixtures.NOW + 1)
end
function T.as_a_member()
    Fixtures.start(); Fixtures.member(); local p = Session.Party()
    assert(Session.Role() == "member" and p.notice.id == "n1" and p.members[4].me and p.members[1].host and #p.messages == 5 and Session.MyNotice() == nil)
    local s = Session.Steps(); assert(#s == 3 and s[1].text == "Hop to world 84" and s[2].text == "Join the friends chat of Harrow")
    assert(not Session.IsMine(Session.FindNotice("n1")))
end
local function memberSeeing(messages)
    Fixtures.start()
    local party = Fixtures.party("n1", "member", { seat = 4, messages = messages })
    Session.TakeSync(Fixtures.sync({ notice = party }))
end
function T.steps_show_the_latest_hop()
    memberSeeing({
        Fixtures.message(1, "Harrow", "hop", 84),
        Fixtures.message(2, "Harrow", "fc"),
        Fixtures.message(3, "Harrow", "hop", 42),
    })
    local steps = Session.Steps()
    assert(#steps == 2)
    assert(steps[1].id == "hop:42" and steps[1].text == "Hop to world 42")
    assert(steps[2].id == "fc" and steps[2].text == "Join the friends chat of Harrow")
end
function T.a_repeated_hop_is_one_step()
    memberSeeing({
        Fixtures.message(1, "Harrow", "hop", 84),
        Fixtures.message(2, "Harrow", "hop", 42),
        Fixtures.message(3, "Harrow", "hop", 84),
    })
    local steps = Session.Steps()
    assert(#steps == 1)
    assert(steps[1].id == "hop:84" and steps[1].text == "Hop to world 84")
end
function T.as_a_host()
    Fixtures.start(); Fixtures.host()
    assert(Session.Role() == "host" and Session.MyNotice().id == "n_mine" and Session.IsMine(Session.MyNotice()) and #Session.Applicants() == 3)
    assert(Session.Applicants()[1].values.name == "Mossgiant" and Session.Applicants()[1].values.kills["amascut:hard"] == 412 and Session.NextSyncSeconds() == 5)
end
function T.a_completed_group_is_no_group()
    Fixtures.start(); Session.TakeSync(Fixtures.sync({ notice = Fixtures.party("n1", "member", { seat = 4, state = "completed" }) }))
    assert(Session.Role() == "none" and Session.Party() == nil and Session.Finished().members[1].name == "Harrow")
end
function T.why_my_group_ended_is_kept()
    Fixtures.start(); Session.TakeSync(Fixtures.sync({ ended = { noticeId = "n1", boss = "amascut", reason = "host_gone", at = Fixtures.NOW } }))
    assert(Session.Ended().reason == "host_gone" and Session.Role() == "none")
end
function T.an_applicant_with_a_bad_value_does_not_block_the_sync()
    Fixtures.start()
    local sync = Fixtures.hostSync()
    sync.applicants[2].values.kills = "lots"
    sync.applicants[2].values.levels.Ranged = {}
    Session.TakeSync(sync)
    assert(#Session.Applicants() == 3)
    assert(Session.Cursor() == sync.cursor)
    assert(Session.Applicants()[2].values.kills == nil)
end
function T.an_ended_group_that_names_no_known_boss_is_not_kept()
    Fixtures.start()
    Session.TakeSync(Fixtures.sync({ ended = { noticeId = "n1", boss = "newboss", reason = "host_gone", at = 5 } }))
    assert(Session.Ended() == nil)
end
function T.changes_say_how_much_changed()
    Fixtures.start(); Fixtures.member(); local seen = {}; Session.OnChange(function(what) seen[#seen + 1] = what or "all" end)
    Session.TakeBoard(Fixtures.board())
    local party = Fixtures.party("n1", "member", { seat = 4 })
    Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b.2" }))
    party.messages = { Fixtures.message(1, "Harrow", "starting") }; party.seats[2].member.status = "Ready"
    Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b.3" }))
    Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b.4", now = Fixtures.NOW + 1 }))
    assert(table.concat(seen, ",") == "board,all,all", table.concat(seen, ","))   -- the last sync changed nothing that shows
end
function T.my_applications_bring_their_notices()
    Fixtures.start(); local board = Fixtures.board(); table.remove(board.notices, 3); Session.TakeBoard(board)
    assert(#Session.Notices() == 7 and Session.FindNotice("n3").host == "Olaf B" and Session.Applications()[1].noticeId == "n3")
end
function T.the_poll_loop_can_read_its_timing()
    Fixtures.start(); assert(Session.NextSyncSeconds() == 0 and Session.NextBoardSeconds() == 20 and Session.Online())
    Session.Tick(700); Session.TakeSync(Fixtures.sync({ nextPollSeconds = 3, cursor = "b.7" }))
    assert(Session.NextSyncSeconds() == 3 and Session.Cursor() == "b.7" and Session.SyncTick() == 700)
    Session.Tick(900); Session.SyncUnchanged(); assert(Session.SyncTick() == 900 and Session.Cursor() == "b.7")
end
function T.going_offline_is_its_own_kind_of_change()
    Fixtures.start(); local seen = {}; Session.OnChange(function(what) seen[#seen + 1] = what or "all" end)
    Session.SetOnline(false); Session.SetOnline(false); Session.SetOnline(true); assert(table.concat(seen, ",") == "online,online")
end
function T.reset_forgets_the_server_state()
    Fixtures.start(); Fixtures.host(); Session.Reset()
    assert(Session.Role() == "none" and #Session.Notices() == 0 and Session.Cursor() == "" and not Session.BoardLoaded() and Session.Ready() == "ok")
end
-- A registration sent for one character and answered after another has appeared keeps its key nowhere.
function T.a_key_that_arrives_for_another_character_is_not_kept()
    Fixtures.start({ consent = false }); Session.AcceptSharing(); require("net/api").Sync("", nil, function() end)
    assert(Mock.requests[#Mock.requests].path == "/register")
    Mock.db.account_Other = { name = "Other", consent = require("model/account").SHARING_VERSION, settings = {} }; Mock.player = { name = "Other", levels = {} }
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = '{"key":"kYou","playerId":"p_me"}' })
    assert(Mock.db.account_Other.key == nil and Mock.db.account_You.key == nil)
end
function T.settings_are_saved_with_the_account()
    Fixtures.start(); Session.Settings().shareGear = false; Session.SaveSettings(); assert(Mock.db.account_You.settings.shareGear == false)
end
-- Settings belong to whoever is playing now, even when nothing else has asked since they logged in.
function T.settings_follow_the_character_playing()
    Fixtures.start(); Fixtures.host(); Mock.player.name = "Other"
    Session.CheckIdentity()
    Session.Settings().shareGear = false; Session.SaveSettings()
    assert(Mock.db.account_Other.settings.shareGear == false and Mock.db.account_You.settings.shareGear == nil and Session.Role() == "none")
    Fixtures.start(); local player = Mock.player; Mock.player = nil; Session.Reset()   -- started at the lobby
    Mock.player = player; Session.CheckIdentity(); Session.Settings().shareGear = false; Session.SaveSettings()
    assert(Mock.db.account_You.settings.shareGear == false)
end
function T.saving_settings_for_a_character_who_left_saves_nothing()
    Fixtures.start(); Session.Settings().shareGear = false; Mock.player.name = "Other"; Session.SaveSettings()
    assert(Mock.db.account_You.settings.shareGear == nil and Mock.db.account_Other == nil and Session.Settings().shareGear == true)
end
-- Malformed server data on the poll path is taken without an error.
function T.a_message_number_that_is_not_a_number_is_skipped()
    Fixtures.start(); Fixtures.member(); local alerts = {}; Session.OnAlert(function(kind) alerts[#alerts + 1] = kind end)
    local s = Fixtures.memberSync(); s.cursor = "b.9"
    s.notice.messages[6] = Fixtures.message("6", "Tindra", "ready"); s.notice.messages[7] = Fixtures.message(7, "Tindra", "omw")
    assert(pcall(Session.TakeSync, s)); assert(#alerts == 1 and alerts[1] == "message")
end
function T.a_sync_that_cannot_be_taken_keeps_the_old_cursor()
    Fixtures.start()
    Session.TakeSync({ cursor = "b.4" })
    local role = Session.Role()
    local bad = Fixtures.memberSync()
    bad.notice.boss = "newboss"
    bad.notice.seats[1].member = 7
    assert(not pcall(Session.TakeSync, bad))
    assert(Session.Cursor() == "b.4" and Session.Role() == role)
end

function T.a_sync_whose_application_has_no_id_leaves_it_out_and_is_taken()
    Fixtures.start()
    Session.TakeSync({ cursor = "b.4" })
    local noId = Fixtures.application("a_5", "n2", "DPS", "waiting")
    noId.id = nil
    local kept = Fixtures.application("a_6", "n3", "DPS", "waiting")
    assert(pcall(Session.TakeSync, Fixtures.sync({ cursor = "b.5", applications = { noId, kept } })))
    assert(Session.Cursor() == "b.5")
    assert(#Session.Applications() == 1 and Session.Applications()[1].id == "a_6")
end
function T.one_malformed_notice_leaves_the_rest_of_the_board()
    Fixtures.start()
    local board = Fixtures.board()
    board.notices[3].postedAt = nil
    Session.TakeBoard(board)
    assert(#Session.Notices() == 7)
    assert(Session.Notices()[3].id == "n4")
end
function T.a_board_with_a_notice_that_is_not_a_table_keeps_the_rest()
    Fixtures.start()
    local board = Fixtures.board()
    table.insert(board.notices, 3, 5)
    Session.TakeBoard(board)
    assert(#Session.Notices() == 8)
end
function T.a_sync_with_records_that_are_not_tables_is_taken()
    Fixtures.start()
    local s = Fixtures.hostSync()
    table.insert(s.applicants, 1, 7)
    table.insert(s.applications, 1, true)
    assert(pcall(Session.TakeSync, s))
    assert(#Session.Applicants() == 3 and #Session.Applications() == 0)
end
function T.a_sync_without_a_cursor_cannot_be_taken()
    Fixtures.start()
    Session.TakeSync({ cursor = "b.4" })
    assert(not pcall(Session.TakeSync, { notice = nil }))
    assert(Session.Cursor() == "b.4")
end
function T.a_group_with_no_known_boss_cannot_be_taken()
    for _, boss in ipairs({ "newboss", 42 }) do
        Fixtures.start()
        Session.TakeSync({ cursor = "b.2" })
        local s = Fixtures.hostSync()
        s.notice.boss = boss
        s.cursor = "b.3"
        assert(not pcall(Session.TakeSync, s))
        assert(Session.Cursor() == "b.2" and #Session.Applicants() == 0)
    end
end
function T.an_applicant_with_an_unknown_role_is_left_out_of_the_sync()
    Fixtures.start()
    local s = Fixtures.hostSync()
    s.applicants[1].role = "Healer"
    assert(pcall(Session.TakeSync, s))
    assert(#Session.Applicants() == 2)
end
-- Reading my stats again under another character starts that character afresh, so the last
-- character's group never sits beside the newcomer's stats.
function T.refreshing_me_as_another_character_resets()
    Fixtures.start(); Fixtures.host(); assert(Session.Role() == "host")
    Mock.player = { name = "Other", levels = {} }; Session.CheckIdentity()
    assert(Session.Me().name == "Other" and Session.Role() == "none" and #Session.Notices() == 0)
end
-- ... and nothing an action or a follow-up started for the last character goes out under the newcomer's name.
function T.an_apply_made_as_another_character_sends_nothing()
    Fixtures.start(); Mock.db.account_Other = { name = "Other", consent = require("model/account").SHARING_VERSION, key = "k_other", settings = {} }
    Mock.player = { name = "Other", levels = {} }; Session.Apply("n2", "DPS")
    assert(#Mock.requests == 0 and Session.Me().name == "Other")
end
return T
