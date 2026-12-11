local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Json = require("net/json")
local Session = require("model/session")
local T = {}
local alerts = {}
Session.OnAlert(function(kind, data) alerts[#alerts + 1] = { kind = kind, data = data } end)   -- once: listeners outlive a reset
local function start(as) Fixtures.start(); if as then Fixtures[as]() end; alerts = {} end
local function last() return Mock.requests[#Mock.requests] end
local function body() return Json.Decode(last().body) end
function T.apply_sends_the_named_levels_and_my_gear()
    start(); Mock.setInv("INV", { [1] = { 385, 1 } }, 28); Mock.setInv("WORN", { [4] = { 4151, 1 } }, 19)
    Session.Apply("n2", "DPS"); local b = body()
    assert(last().method == "POST" and last().path == "/notices/n2/apply" and b.role == "DPS" and b.values.levels.Magic == 99)
    local n = 0; for _ in pairs(b.values.levels) do n = n + 1 end
    assert(n == 1 and b.values.kills == nil and #b.values.loadout.pack == 28 and b.values.loadout.pack[1].id == 385 and b.values.loadout.worn.weapon.id == 4151)
end
function T.apply_without_sharing_gear_sends_none()
    start(); Mock.setInv("INV", { [1] = { 385, 1 } }, 28); Mock.setInv("WORN", {}, 19)
    Session.Settings().shareGear = false; Session.Apply("n2", "DPS"); assert(body().values.loadout == nil)
end
function T.apply_goes_ahead_when_reading_gear_fails()
    start(); Mock.setInv("INV", {}, 28); Mock.setInv("WORN", {}, 19); Mock.invs.INV.GetSlot = function() error("slot read failed") end
    Session.Apply("n2", "DPS"); assert(last().path == "/notices/n2/apply" and body().values.loadout == nil and tostring(Mock.db.ui_report):find("slot read failed", 1, true))
end
-- n1 is Enrage, so its kill count and time are read under "amascut:hard"; it asks for no points.
function T.apply_sends_kills_and_time_for_the_mode_when_shared()
    start(); Session.Apply("n1", "DPS"); local v = body().values
    assert(v.kills == 1034 and v.time == 292 and v.points == nil)
    start(); Session.Settings().shareKills = false; Session.Apply("n1", "DPS"); v = body().values
    assert(last().path == "/notices/n1/apply" and v.kills == nil and v.time == nil)
end
function T.apply_to_a_notice_i_cannot_see_does_nothing()
    start(); local before = #Mock.requests; Session.Apply("n_gone", "DPS"); assert(#Mock.requests == before and #alerts == 0)
end
function T.the_answer_is_applied_without_a_poll()
    start(); Session.Apply("n2", "DPS"); local before = #Mock.requests
    Mock.answer(last(), { status = 201, data = Json.Encode({ id = "a_9", sync = Fixtures.sync({ nextPollSeconds = 5, applications = Json.Array({ Fixtures.application("a_9", "n2", "DPS", "waiting") }) }) }) })
    assert(#Session.Applications() == 1 and Session.Applications()[1].id == "a_9" and Session.NextSyncSeconds() == 5 and #Mock.requests == before and #alerts == 0)
end
function T.a_refusal_raises_an_error_alert_and_changes_nothing()
    start(); Session.Apply("n2", "DPS"); Mock.answer(last(), { status = 409, data = '{"error":"notice_full"}' })
    assert(#alerts == 1 and alerts[1].kind == "error" and alerts[1].data.text == "That group is full." and #Session.Applications() == 2 and not Session.WantsSync())
end
function T.stale_error_asks_for_a_sync()
    start(); Session.Withdraw("a1"); Mock.answer(last(), { status = 404, data = '{"error":"not_found"}' })
    assert(alerts[1].data.text == "That notice is no longer on the board." and Session.WantsSync())
    Session.TakeSync(Fixtures.sync({ cursor = "b.9" })); assert(not Session.WantsSync())
end
function T.applying_to_a_full_or_vanished_notice_takes_it_off_my_board()
    start(); local seen = {}; Session.OnChange(function(what) seen[#seen + 1] = what or "all" end)
    Session.Apply("n2", "DPS"); Mock.answer(last(), { status = 409, data = '{"error":"notice_full"}' })
    assert(Session.FindNotice("n2") == nil and #Session.Notices() == 7 and seen[#seen] == "board" and not Session.WantsSync())
    Session.Apply("n4", "Any role"); Mock.answer(last(), { status = 404, data = '{"error":"not_found"}' }); assert(#Session.Notices() == 6 and Session.WantsSync())
    start(); Session.Apply("n2", "DPS"); Mock.answer(last(), { status = 409, data = '{"error":"already_applied"}' }); assert(#Session.Notices() == 8)
end
function T.the_same_action_twice_is_one_request()
    start(); local before = #Mock.requests; Session.Withdraw("a1"); Session.Withdraw("a1"); assert(#Mock.requests == before + 1)
    Mock.answer(last(), { status = 200, data = Json.Encode({ sync = Fixtures.sync() }) }); Session.Withdraw("a1"); assert(#Mock.requests == before + 2)
end
function T.pin_posts_the_draft()
    start(); local draft = { boss = "amascut", mode = "Normal", purpose = "experienced", world = 84, loot = "split", autoAccept = false, requirements = {},
                             seats = { { role = "Base tank", member = "You" }, { role = "DPS" }, { role = "DPS" }, { role = "DPS" }, { role = "Any role" } } }
    Session.Pin(draft, 15); local b = body()
    assert(last().path == "/notices" and b.startIn == 15 and b.hostSeat == 1 and b.world == 84 and #b.seats == 5 and b.seats[1] == "Base tank")
end
function T.edit_leaves_the_start_alone_unless_told()
    start("host"); local draft = Session.MyNotice(); Session.Edit(draft, nil)
    assert(last().path == "/notices/n_mine/edit" and body().startIn == nil); Mock.answer(last(), { status = 200, data = Json.Encode({ sync = Fixtures.sync() }) })
    Fixtures.host(); Session.Edit(Session.MyNotice(), 30); assert(body().startIn == 30)
end
-- One request goes out at a time, so each is answered (here: refused) before the next can be seen.
function T.host_actions_have_their_paths()
    start("host"); local function refuse() Mock.answer(last(), { status = 409, data = '{"error":"seat_taken"}' }) end
    Session.Accept("a_1"); assert(last().path == "/applications/a_1/accept"); refuse()
    Session.Decline("a_2"); assert(last().path == "/applications/a_2/decline"); refuse()
    Session.Remove("p_tindra"); assert(last().path == "/notices/n_mine/remove" and body().playerId == "p_tindra"); refuse()
    Session.Complete(); assert(last().path == "/notices/n_mine/complete"); refuse()
    Session.TakeDown(); assert(last().path == "/notices/n_mine/close")
end
function T.pin_tells_the_form_how_it_went()
    start(); local results = {}
    local function draft()
        return { boss = "solak", mode = "Normal", purpose = "learner", world = 84, loot = "split", autoAccept = false, requirements = {},
                 seats = { { role = "Base tank", member = "You" }, { role = "DPS" } } }
    end
    Session.Pin(draft(), 0, function(ok) results[#results + 1] = ok end); Mock.answer(last(), { status = 429, data = '{"error":"too_many_notices"}' })
    Session.Pin(draft(), 0, function(ok) results[#results + 1] = ok end); Mock.answer(last(), { status = 201, data = Json.Encode({ id = "n_9", sync = Fixtures.sync() }) })
    assert(#results == 2 and results[1] == false and results[2] == true)
end
function T.leaving_depends_on_my_role()
    start("member"); Session.Leave(); assert(last().path == "/notices/n1/leave")
    start("host"); Session.Leave(); assert(last().path == "/notices/n_mine/close")
    start(); local before = #Mock.requests; Session.Leave(); Session.TakeDown(); assert(#Mock.requests == before)
end
function T.messages_respect_who_may_send_them()
    start("member"); local before = #Mock.requests; Session.Send("hop", 84); Session.Send("nonsense"); assert(#Mock.requests == before)
    Session.Send("ready"); assert(last().path == "/notices/n1/messages" and last().body == '{"preset":"ready"}')
    start("host"); Session.Send("hop", 84); assert(last().body == '{"number":84,"preset":"hop"}')
end
function T.a_card_is_fetched_only_when_there_is_gear()
    start("host"); local got, before = nil, #Mock.requests
    Session.ShowCard("a_3", function(a) got = a end); assert(got.values.name == "Sedge" and #Mock.requests == before)
    got = nil; Session.ShowCard("a_1", function(a) got = a end); assert(got == nil and last().method == "GET" and last().path == "/applications/a_1")
    local card = Fixtures.applicant("a_1", "Mossgiant", "DPS", { hasLoadout = true, values = { levels = { Ranged = 99 }, loadout = Fixtures.loadout() } })
    Mock.answer(last(), { status = 200, data = Json.Encode(card) }); assert(got.values.name == "Mossgiant" and got.values.loadout.pack[1].id == 58328)
end
function T.delete_everything_forgets_the_account_only_when_the_server_agrees()
    start("host"); local done = false; Session.DeleteEverything(function() done = true end); assert(last().path == "/me/delete")
    Mock.answer(last(), { status = 503, data = '{"error":"full"}' }); assert(not done and Mock.db.account_You ~= nil and alerts[1].kind == "error")
    Session.DeleteEverything(function() done = true end); Mock.answer(last(), { status = 200, data = "{}" })
    assert(done and Mock.db.account_You == nil and Session.Ready() == "consent" and Session.Role() == "none")
end
-- "Delete everything" means the plugin's own log too: it goes, and the next line starts a fresh one.
function T.delete_everything_clears_the_plugins_log()
    start("host"); local UiLog = require("view/uilog"); UiLog.Write("before")
    Session.DeleteEverything(); Mock.answer(last(), { status = 200, data = "{}" })
    assert(Mock.db.ui_report == nil, "the log is gone: " .. tostring(Mock.db.ui_report))
    UiLog.Write("after"); assert(not tostring(Mock.db.ui_report):find("before", 1, true), "the old lines do not come back")
end
-- The server knows no account for my key (no_key), so there is nothing left there to delete: the
-- account is forgotten here too, without registering and without an error.
function T.delete_everything_refused_for_an_unknown_key_forgets_the_account()
    start("host"); local done = false; Session.DeleteEverything(function() done = true end); local before = #Mock.requests
    Mock.answer(last(), { status = 401, data = '{"error":"no_key"}' })
    assert(done and Mock.db.account_You == nil and Session.Ready() == "consent" and Session.Role() == "none")
    assert(#Mock.requests == before and #alerts == 0)
end
-- Deleting resets the session, and so empties the request queue: what waited behind the delete never goes out.
function T.delete_everything_drops_what_was_waiting()
    start(); local done = false; Session.DeleteEverything(function() done = true end); local delete = last()
    Session.Withdraw("a1"); local before = #Mock.requests   -- waits behind the delete
    Mock.answer(delete, { status = 200, data = "{}" })
    assert(done and #Mock.requests == before and not require("net/http").Busy())
end
-- With no key yet there is nothing on the server to delete; a registration already on its way is let go, and the
-- key it brings back is never saved.
function T.delete_everything_lets_go_of_a_registration()
    local Account = require("model/account")
    Fixtures.start({ consent = false }); Account.Save("You", { consent = Account.SHARING_VERSION, settings = {} }); Session.Reset(); Fixtures.answers()
    Session.Withdraw("a1"); local register = last(); assert(register.path == "/register" and #Mock.requests == 1)
    local done = false; Session.DeleteEverything(function() done = true end)
    assert(done and register.cancelled and Mock.db.account_You == nil and #Mock.requests == 1)
    Mock.answer(register, { status = 200, data = '{"key":"k2","playerId":"p_me"}' })
    assert(Mock.db.account_You == nil and #Mock.requests == 1)
end
function T.delete_before_accepting_sends_nothing()
    Fixtures.start({ consent = false }); Session.Settings().shareGear = false; Session.SaveSettings(); local done = false
    Session.DeleteEverything(function() done = true end)
    assert(done and #Mock.requests == 0 and Mock.db.account_You == nil and Session.Settings().shareGear == true)
end
function T.delete_everything_with_an_old_consent_deletes_on_the_server()
    local Account = require("model/account")
    Fixtures.start({ consent = false })
    Account.Save("You", { consent = 3, key = "k1", settings = {} })
    Session.Reset()
    assert(Session.Ready() == "consent")
    local done = false
    Session.DeleteEverything(function() done = true end)
    assert(#Mock.requests == 1 and last().path == "/me/delete")
    assert(last().headers["X-Noticeboard-Key"] == "k1")
    assert(not done and Mock.db.account_You ~= nil)
    Mock.answer(last(), { status = 200, data = "{}" })
    assert(done and Mock.db.account_You == nil)
end
function T.delete_everything_while_logged_out_deletes_on_the_server()
    start()
    local player = Mock.player
    Mock.player = nil
    local before = #Mock.requests
    local done = false
    Session.DeleteEverything(function() done = true end)
    assert(#Mock.requests == before + 1 and last().path == "/me/delete")
    assert(last().headers["X-Noticeboard-Key"] == "k")
    assert(not done and Mock.db.account_You ~= nil)
    Mock.answer(last(), { status = 200, data = "{}" })
    assert(done and Mock.db.account_You == nil)
    Mock.player = player
end
function T.a_delete_dropped_before_its_answer_says_it_was_not_sent()
    start("host")
    local done = false
    Session.DeleteEverything(function() done = true end)
    assert(#alerts == 0)
    Session.DropRequests()
    assert(#alerts == 1 and alerts[1].kind == "error" and not done and Mock.db.account_You ~= nil)
    assert(alerts[1].data.text == "Delete everything was not sent. Press it again in Settings.")
end
function T.pressing_delete_again_while_it_is_sending_says_nothing()
    start("host")
    local done = 0
    Session.DeleteEverything(function() done = done + 1 end)
    local first = last()
    local before = #Mock.requests
    Session.DeleteEverything(function() done = done + 1 end)
    assert(#Mock.requests == before and #alerts == 0 and done == 0)
    Mock.answer(first, { status = 200, data = "{}" })
    assert(done == 1 and #alerts == 0 and Mock.db.account_You == nil)
end
function T.no_action_is_sent_before_accepting()
    Fixtures.start({ consent = false }); alerts = {}; Session.Apply("n2", "DPS"); Session.Withdraw("a1"); Session.Send("ready")
    assert(#Mock.requests == 0)
end
-- Even with a board, applications and a group of my own on show, no action sends anything until I accept.
function T.no_action_is_sent_before_accepting_whatever_is_shown()
    Fixtures.start({ consent = false }); Fixtures.answers(); Fixtures.host(); alerts = {}
    local draft = { boss = "solak", mode = "Normal", purpose = "learner", world = 84, loot = "split", autoAccept = false, requirements = {},
                    seats = { { role = "Base tank", member = "You" }, { role = "DPS" } } }
    Session.Apply("n2", "DPS"); Session.Withdraw("a1"); Session.Pin(draft, 0); Session.Edit(Session.MyNotice(), nil)
    Session.Accept("a_1"); Session.Decline("a_2"); Session.Remove("p_tindra"); Session.Complete(); Session.Send("starting")
    Session.ShowCard("a_1", function() end); Session.TakeDown(); Session.Leave(); Session.DeleteEverything(function() end)
    assert(#Mock.requests == 0 and #alerts > 0 and alerts[1].data.text == "Accept what Noticeboard reads and sends first.")
end
local function hostSync(parts)
    local party = Fixtures.party("n1", "host", { seat = 1, id = "n_mine", autoAccept = parts.autoAccept ~= false })
    return Fixtures.sync({ notice = party, nextPollSeconds = 5, cursor = parts.cursor or "b.2", applicants = Json.Array(parts.applicants or {}) })
end
local meets = Fixtures.meets
local function count() return #Mock.requests end
function T.taking_a_state_sends_nothing_and_a_follow_up_accepts_one()
    start(); local before = count(); Session.TakeSync(hostSync({ applicants = { meets("a_1", "Mossgiant"), meets("a_2", "Quillon") } })); assert(count() == before)
    Session.FollowUp(); assert(count() == before + 1 and last().path == "/applications/a_1/accept")
    Session.FollowUp(); assert(count() == before + 1)   -- one follow-up at a time
end
function T.auto_accept_skips_the_tried_and_the_switched_off()
    start(); Session.TakeSync(hostSync({ applicants = { meets("a_1", "Mossgiant") } })); Session.FollowUp()
    Mock.answer(last(), { status = 409, data = '{"error":"no_seat"}' }); local before = count()
    for _, a in ipairs(alerts) do assert(a.kind ~= "error") end   -- a follow-up fails quietly
    Session.TakeSync(hostSync({ applicants = { meets("a_1", "Mossgiant") }, cursor = "b.3" })); Session.FollowUp(); assert(count() == before)
    start(); before = count(); Session.TakeSync(hostSync({ applicants = { meets("a_1", "Mossgiant") }, autoAccept = false })); Session.FollowUp(); assert(count() == before)
    start(); before = count(); Session.TakeSync(hostSync({ applicants = { Fixtures.applicant("a_1", "Mossgiant", "DPS") } })); Session.FollowUp(); assert(count() == before)
end
function T.nothing_is_sent_when_the_host_changes_the_requirements()
    start()   -- start() already showed a1 waiting on n3 at version 1
    local before = count()
    local app = Fixtures.application("a1", "n3", "DPS", "waiting")
    app.notice.version = 2
    app.needsValues = true
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = Json.Array({ app }) }))
    Session.FollowUp()
    assert(count() == before)
    app.notice.version = 3
    Session.TakeSync(Fixtures.sync({ cursor = "b.3", applications = Json.Array({ app }) }))
    Session.FollowUp()
    assert(count() == before)
    assert(#Session.Applications() == 1)
    assert(#alerts == 0)
end
function T.nothing_is_sent_for_an_application_first_seen_in_a_sync()
    start()
    Session.Reset()
    local before = count()
    local app = Fixtures.application("a_5", "n2", "DPS", "waiting")
    app.needsValues = true
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = Json.Array({ app }) }))
    Session.FollowUp()
    assert(count() == before)
end
function T.a_sync_raises_its_news()
    start("member"); local party = Fixtures.party("n1", "member", { seat = 4 }); party.seats[2].member = nil
    Session.TakeSync(Fixtures.sync({ notice = party, cursor = "b.5" })); assert(#alerts == 1 and alerts[1].kind == "left" and alerts[1].data.name == "Tindra")
end
-- An answer the session cannot take must still tell the form it is over, or the form would wait forever.
function T.a_malformed_answer_still_ends_the_wait()
    start(); local results = {}
    local draft = { boss = "solak", mode = "Normal", purpose = "learner", world = 84, loot = "split", autoAccept = false, requirements = {},
                    seats = { { role = "Base tank", member = "You" }, { role = "DPS" } } }
    Session.Pin(draft, 0, function(ok) results[#results + 1] = ok end)
    Mock.answer(last(), { status = 201, data = Json.Encode({ id = "n_9", sync = { notice = { boss = "solak", seats = { 5 } } } }) })
    assert(#results == 1 and results[1] == false, "onDone ran once, with false")
    assert(#alerts == 1 and alerts[1].kind == "error", "the player is told")
    local before = #Mock.requests; Session.Pin(draft, 0); assert(#Mock.requests == before + 1, "the action is free to send again")
end
function T.a_duplicate_pin_still_answers_its_caller()
    start(); local results = {}
    local draft = { boss = "solak", mode = "Normal", purpose = "learner", world = 84, loot = "split", autoAccept = false, requirements = {},
                    seats = { { role = "Base tank", member = "You" }, { role = "DPS" } } }
    Session.Pin(draft, 0); local before = #Mock.requests
    Session.Pin(draft, 0, function(ok) results[#results + 1] = ok end)
    assert(#Mock.requests == before and #results == 1 and results[1] == false)
end
function T.an_answer_after_a_reset_changes_nothing_but_ends_the_wait()
    start(); local results = {}
    local draft = { boss = "solak", mode = "Normal", purpose = "learner", world = 84, loot = "split", autoAccept = false, requirements = {},
                    seats = { { role = "Base tank", member = "You" }, { role = "DPS" } } }
    Session.Pin(draft, 0, function(ok) results[#results + 1] = ok end); local r = last()
    Session.Reset(); Mock.answer(r, { status = 201, data = Json.Encode({ id = "n_9", sync = Fixtures.hostSync() }) })
    assert(#results == 1 and results[1] == false and Session.Role() == "none", "done ran " .. #results .. " times")
end
return T
