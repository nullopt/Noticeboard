local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, View = require("model/session"), require("view/settings")
local Fixtures = require("fixtures")
local Confirm = require("view/confirm")
local Http = require("net/http")
local function mount(hidden) Fixtures.start(); if hidden then Session.Settings().hidden = hidden end; View.Mount({ width = 572, height = 300 }); return Fake.roots[#Fake.roots] end
local T = {}
function T.three_tabs() assert(#Fake.find(mount(), "Tabs")[1].args[1] == 3) end
function T.name_and_levels_cannot_be_switched_off()
    local first = Fake.find(mount(), "CheckboxButton")[1].args[1][1]; assert(first.selected == true and first.disabled == true)
end
function T.sharing_toggle_writes_the_setting()
    local box = Fake.find(mount(), "CheckboxButton")[1]; box.options.onChange(box, { "levels", "points", "gear" }, "kills", false)
    assert(Session.Settings().shareKills == false and Session.Settings().sharePoints == true)
end
function T.hidden_list() local view = mount({ "Brindle", "Stagshead" }); assert(#Fake.find(view, "List")[1].options.entries == 2) end
function T.remount_destroys_the_old_view() local a = mount(); View.Mount({ width = 572, height = 300 }); assert(a.destroyed) end
function T.delete_everything_asks_first()
    local view = mount(); Fixtures.host(); Fake.click(view, "Delete everything stored about me")
    assert(Session.Role() == "host")                                   -- nothing happens until confirmed
    local confirm = Fake.roots[#Fake.roots]
    assert(confirm.kind == "Confirm")
    assert(type(Confirm.HEIGHT) == "number")
    assert(confirm.options.height == Confirm.HEIGHT)
    Fake.click(confirm, "Delete")
    assert(Mock.requests[#Mock.requests].path == "/me/delete" and Session.Role() == "host")
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = "{}" })
    assert(Session.Role() == "none")
end
function T.show_again_removes_the_name()
    local view = mount({ "Brindle", "Stagshead" }); local list = Fake.find(view, "List")[1]; list.options.onChange(list, 1, true)
    Fake.click(Fake.roots[#Fake.roots], "Show again"); assert(#Session.Settings().hidden == 1 and Session.Settings().hidden[1] == "Stagshead")
end
function T.destroy_takes_an_open_confirm_with_it()
    local view = mount(); Fake.click(view, "Delete everything stored about me"); local confirm = Fake.roots[#Fake.roots]
    View.Destroy(); assert(view.destroyed and confirm.destroyed)
end
local function dialogs() local out = {}; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then out[#out + 1] = r end end; return out end
function T.the_sharing_tab_opens_the_screen()
    local view = mount(); Fake.click(view, "What Noticeboard reads and sends")
    assert(#dialogs() == 1 and dialogs()[1].args[1].title == "What Noticeboard reads and sends")
end
-- PrettyUI hands onChange the ticked values, then the box clicked and whether it is now ticked.
function T.a_changed_box_is_saved()
    local box = Fake.find(mount(), "CheckboxButton")[1]; box.options.onChange(box, { "levels", "points", "gear" }, "kills", false)
    assert(Mock.db.account_You.settings.shareKills == false and Mock.db.account_You.settings.shareGear == true)
end
function T.alerts_has_two_choices() assert(#Fake.find(mount(), "CheckboxButton")[2].args[1] == 2) end
function T.nobody_is_hidden_at_first() assert(Fake.has(mount(), "You have not hidden anyone.")) end
function T.delete_everything_asks_the_server()
    local view = mount(); Fake.click(view, "Delete everything stored about me"); Fake.click(Fake.roots[#Fake.roots], "Delete")
    local r = Mock.requests[#Mock.requests]; assert(r.method == "POST" and r.path == "/me/delete")
    Mock.answer(r, { status = 200, data = "{}" }); assert(Mock.db.account_You == nil)
end
function T.delete_everything_gives_up_with_the_board_closed()
    local view = mount()
    Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete")
    local request = Mock.requests[#Mock.requests]
    assert(request.path == "/me/delete" and request.active)
    Mock.fire("Logic", { logicTick = 1 })
    Mock.fire("Logic", { logicTick = 1 + Http.GIVE_UP + 1 })
    assert(not request.active and not Http.Busy())
    assert(Mock.db.account_You ~= nil)
    local before = #Mock.requests
    Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete")
    assert(#Mock.requests == before + 1 and Mock.requests[#Mock.requests].active)
    Mock.answer(Mock.requests[#Mock.requests], { status = 200, data = "{}" })
    assert(Mock.db.account_You == nil)
end
local function hasButton(view, label)
    for _, button in ipairs(Fake.find(view, "SimpleButton")) do
        if button.content == label then return true end
    end
    return false
end
function T.delete_is_offered_only_when_a_character_is_known()
    Fixtures.start()
    local player = Mock.player
    Mock.player = nil
    Session.Reset()
    View.Mount({ width = 572, height = 300 })
    local view = Fake.roots[#Fake.roots]
    assert(Fake.has(view, "Log in to delete everything."))
    assert(not hasButton(view, "Delete everything stored about me"))
    Mock.player = player
    View.Mount({ width = 572, height = 300 })
    view = Fake.roots[#Fake.roots]
    assert(hasButton(view, "Delete everything stored about me"))
    assert(not Fake.has(view, "Log in to delete everything."))
end
function T.a_delete_dropped_with_the_board_closed_shows_a_failure_and_can_be_pressed_again()
    local alerts = {}
    Session.OnAlert(function(kind, data) alerts[#alerts + 1] = { kind = kind, data = data } end)
    local view = mount()
    Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete")
    local request = Mock.requests[#Mock.requests]
    assert(request.path == "/me/delete" and request.active)
    Session.DropRequests()
    assert(#alerts == 1 and alerts[1].kind == "error")
    assert(Mock.db.account_You ~= nil)
    Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete")
    local again = Mock.requests[#Mock.requests]
    assert(again ~= request and again.path == "/me/delete" and again.active)
    Mock.answer(again, { status = 200, data = "{}" })
    assert(Mock.db.account_You == nil)
end
function T.settings_before_accepting_send_nothing()
    Fixtures.start({ consent = false }); View.Mount({ width = 572, height = 300 }); local view = Fake.roots[#Fake.roots]
    local box = Fake.find(view, "CheckboxButton")[1]; box.options.onChange(box, { "levels" })
    Fake.click(view, "What Noticeboard reads and sends"); Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete"); assert(#Mock.requests == 0)
end
local Account, Json = require("model/account"), require("net/json")
local function ticks(view)
    local out = {}; for _, c in ipairs(Fake.find(view, "CheckboxButton")[1].args[1]) do out[c.value] = c.selected end; return out
end
-- Final review 1: another character logs in while the board window is shut, so nothing has asked who is playing.
-- A tick is theirs (only the box clicked: the others on screen were the last character's), the view then shows
-- their ticks, and an application sends what they chose.
function T.a_tick_after_switching_character_is_the_new_characters()
    local view = mount()
    Account.Save("Other", { consent = Account.SHARING_VERSION, key = "k2", settings = { shareKills = false } })
    Mock.player.name = "Other"
    local box = Fake.find(view, "CheckboxButton")[1]; box.options.onChange(box, { "levels", "kills", "points" }, "gear", false)
    assert(Mock.db.account_Other.settings.shareGear == false and Mock.db.account_Other.settings.shareKills == false)
    assert(Mock.db.account_You.settings.shareGear ~= false)
    local now = Fake.roots[#Fake.roots]; assert(view.destroyed and now.kind == "SimpleView" and not now.destroyed)
    local shown = ticks(now); assert(shown.kills == false and shown.points == true and shown.gear == false)
    assert(Session.Ready() == "ok"); Session.TakeBoard(Fixtures.board())
    Mock.setInv("INV", { [1] = { 385, 1 } }, 28); Mock.setInv("WORN", { [4] = { 4151, 1 } }, 19)
    Session.Apply("n2", "DPS"); local r = Mock.requests[#Mock.requests]
    assert(r.path == "/notices/n2/apply" and r.headers["X-Noticeboard-Key"] == "k2" and Json.Decode(r.body).values.loadout == nil)
end
function T.an_alert_tick_after_switching_character_is_the_new_characters()
    local view = mount(); Mock.player.name = "Other"
    local box = Fake.find(view, "CheckboxButton")[2]; box.options.onChange(box, { "alerts" }, "alertSound", false)
    assert(Mock.db.account_Other.settings.alertSound == false and Mock.db.account_Other.settings.alerts == true)
    assert(Mock.db.account_You.settings.alertSound ~= false)
end
-- Show again names the player, so a list drawn for the last character takes nobody off the new one's list.
function T.show_again_after_switching_character_touches_only_the_name_shown()
    local view = mount({ "Brindle", "Stagshead" }); Session.SaveSettings()
    Account.Save("Other", { consent = Account.SHARING_VERSION, settings = { hidden = { "Stagshead", "Wren" } } })
    Mock.player.name = "Other"
    local list = Fake.find(view, "List")[1]; list.options.onChange(list, 1, true); Fake.click(view, "Show again")
    local hidden = Mock.db.account_Other.settings.hidden; assert(#hidden == 2 and hidden[1] == "Stagshead" and hidden[2] == "Wren")
    assert(#Mock.db.account_You.settings.hidden == 2)
end
-- The client started at the lobby: there is nobody to save a tick for, so the view says so instead of ticks.
function T.at_the_lobby_the_view_asks_to_log_in()
    Fixtures.start(); local player = Mock.player; Mock.player = nil; Session.Reset()
    View.Mount({ width = 572, height = 300 }); local view = Fake.roots[#Fake.roots]
    assert(#Fake.find(view, "CheckboxButton") == 0 and Fake.has(view, "Log in to change these."))
    Mock.player = player; View.Mount({ width = 572, height = 300 }); view = Fake.roots[#Fake.roots]   -- logged in, opened again
    assert(not Fake.has(view, "Log in to change these."))
    local box = Fake.find(view, "CheckboxButton")[1]; box.options.onChange(box, { "levels", "kills", "points" }, "gear", false)
    assert(Mock.db.account_You.settings.shareGear == false)
end
-- A reset redraws the view; a board, a sync or the connection does not.
function T.only_a_reset_redraws_the_view()
    local view = mount(); Session.TakeBoard(Fixtures.board()); Fixtures.host(); Session.SetOnline(false); Session.SetOnline(true)
    assert(not view.destroyed)
    Session.Reset(); local now = Fake.roots[#Fake.roots]; assert(view.destroyed and now.kind == "SimpleView" and not now.destroyed)
    View.Destroy(); Session.Reset(); assert(Fake.roots[#Fake.roots] == now)   -- a destroyed view stays destroyed
end
-- With the settings window shut nothing is drawn: opening it again raises SettingsLayerReady, which draws afresh.
function T.a_reset_with_the_settings_window_shut_draws_nothing()
    local layer = { width = 572, height = 300 }; Fixtures.start(); View.Mount(layer); local view = Fake.roots[#Fake.roots]
    layer.visibleGlobal = false; Session.Reset(); assert(not view.destroyed and Fake.roots[#Fake.roots] == view)
end
return T
