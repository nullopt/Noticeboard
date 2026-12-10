-- The world the player is on, read from the friends list title ("World 205"). The plugin API has no call
-- for it, so the title is read from the interface. Checked on Beta, 2026-12-09: the published name for
-- static ID 3 of FRIENDS2 is FRIENDS2__FRIEND_SCROLLING_LAYER, and the published names do not line up
-- with the static IDs, so no id.Component entry names the title and its number is used directly.
-- Only a label whose whole text is "World <number>" is read, so no other text leaves the plugin.
-- The world-hop panel label (WHOP__CURRENT_WORLD) is not used: it can show a different world from the
-- one the player is on.
local MyWorld = {}

local WORLD_TITLE_COMPONENT = 3

-- The world number, or nil when the friends list is not loaded or shows something else.
function MyWorld.Read()
    local title = ui.Interfaces:GetComponent(id.Interface.FRIENDS2, WORLD_TITLE_COMPONENT)
    if title == nil or title.type ~= ui.ComponentType.LABEL then return nil end
    return tonumber(tostring(title.content or ""):match("^World (%d+)$"))
end

return MyWorld
