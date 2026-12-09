-- The player's own name and stats, read from the game. Functions sit on the module table so tests can replace them.
local Stats = require("model/stats")

local Me = {}

function Me.Available()
    return Player.IsAvailable()
end

-- The display name, with non-breaking spaces turned into plain ones; nil when not logged in.
function Me.Name()
    if not Me.Available() then return nil end
    local entity = Player.GetEntity()
    if entity == nil or entity.displayName == nil then return nil end
    return (string.gsub(entity.displayName, "\194\160", " "))
end

function Me.Read()
    local name = Me.Name()
    if name == nil then return nil end
    local stats = Stats.Read()
    return { name = name, levels = stats.levels, kills = stats.kills, times = stats.times, points = stats.points }
end

return Me
