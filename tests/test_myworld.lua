local Mock = require("mock_api").install()
local MyWorld = require("model/myworld")
local T = {}
function T.reads_the_friends_list_title() Mock.friendsWorld = "World 205"; assert(MyWorld.Read() == 205) end
function T.nil_when_the_friends_list_is_not_loaded() Mock.friendsWorld = nil; assert(MyWorld.Read() == nil) end
function T.nil_for_other_text() Mock.friendsWorld = "Loading..."; assert(MyWorld.Read() == nil) end
function T.nil_when_the_component_is_not_a_label()
    local get = ui.Interfaces.GetComponent
    ui.Interfaces.GetComponent = function() return { type = "LAYER", content = "World 84" } end
    local world = MyWorld.Read()
    ui.Interfaces.GetComponent = get
    assert(world == nil)
end
return T
