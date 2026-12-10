local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, View = require("model/session"), require("view/settings")
local Fixtures = require("fixtures")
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
    local confirm = Fake.roots[#Fake.roots]; assert(confirm.kind == "Confirm"); Fake.click(confirm, "Delete")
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
function T.a_changed_box_is_saved()
    local box = Fake.find(mount(), "CheckboxButton")[1]; box.options.onChange(box, { "levels", "points" })
    assert(Mock.db.account_You.settings.shareKills == false and Mock.db.account_You.settings.shareGear == false)
end
function T.alerts_has_two_choices() assert(#Fake.find(mount(), "CheckboxButton")[2].args[1] == 2) end
function T.nobody_is_hidden_at_first() assert(Fake.has(mount(), "You have not hidden anyone.")) end
function T.delete_everything_asks_the_server()
    local view = mount(); Fake.click(view, "Delete everything stored about me"); Fake.click(Fake.roots[#Fake.roots], "Delete")
    local r = Mock.requests[#Mock.requests]; assert(r.method == "POST" and r.path == "/me/delete")
    Mock.answer(r, { status = 200, data = "{}" }); assert(Mock.db.account_You == nil)
end
function T.settings_before_accepting_send_nothing()
    Fixtures.start({ consent = false }); View.Mount({ width = 572, height = 300 }); local view = Fake.roots[#Fake.roots]
    local box = Fake.find(view, "CheckboxButton")[1]; box.options.onChange(box, { "levels" })
    Fake.click(view, "What Noticeboard reads and sends"); Fake.click(view, "Delete everything stored about me")
    Fake.click(Fake.roots[#Fake.roots], "Delete"); assert(#Mock.requests == 0)
end
return T
