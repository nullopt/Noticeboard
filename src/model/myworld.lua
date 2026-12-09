-- The world the player is on, read from the friends list title ("World 205"). The plugin API has no call
-- for it. Static ID 3 was found by probing the interface on Beta: the published component names for
-- FRIENDS2 do not line up with its static IDs, so there is no id.Component entry to use.
-- WHOP__CURRENT_WORLD (the world-hop panel) is no good: it read "World 123" while the player was on 205.
local MyWorld = {}

local FRIENDS_TITLE = 3

-- The world number, or nil when the friends list is not loaded or shows something else.
function MyWorld.Read()
    local title = ui.Interfaces:GetComponent(id.Interface.FRIENDS2, FRIENDS_TITLE)
    if title == nil or title.type ~= ui.ComponentType.LABEL then return nil end
    return tonumber(tostring(title.content or ""):match("^World (%d+)$"))
end

return MyWorld
