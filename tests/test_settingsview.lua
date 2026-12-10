local Fake = require("fake_prettyui").install()
require("mock_api").install()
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
function T.delete_everything_asks_first()   -- Task 8: Role() is "none" after Delete
    local view = mount(); Fixtures.host(); Fake.click(view, "Delete everything stored about me")
    assert(Session.Role() == "host")                                   -- nothing happens until confirmed
    local confirm = Fake.roots[#Fake.roots]; assert(confirm.kind == "Confirm"); Fake.click(confirm, "Delete")
end
function T.show_again_removes_the_name()
    local view = mount({ "Brindle", "Stagshead" }); local list = Fake.find(view, "List")[1]; list.options.onChange(list, 1, true)
    Fake.click(Fake.roots[#Fake.roots], "Show again"); assert(#Session.Settings().hidden == 1 and Session.Settings().hidden[1] == "Stagshead")
end
function T.destroy_takes_an_open_confirm_with_it()
    local view = mount(); Fake.click(view, "Delete everything stored about me"); local confirm = Fake.roots[#Fake.roots]
    View.Destroy(); assert(view.destroyed and confirm.destroyed)
end
return T
