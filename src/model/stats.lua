-- The player's own kill counts, best kill times and combat achievement points, read from the game's player
-- variables. A probe on Beta on 2026-12-09 showed the client receives them, with no permission needed.
-- Values go under Bosses.StatKey names. A value the game does not give is left out, so its requirement
-- shows as not checked.
local Bosses = require("data/bosses")

local Stats = {}

local POINTS = "COMBAT_MASTERY_COMBATSCORE"

local function read(name)
    if name == nil then return nil end
    local ok, value = pcall(function() return var.VarPlayer[name].value end)
    if ok and type(value) == "number" then return value end
    return nil
end

-- The game stores a best time in ticks of 0.6 seconds, and 0 for no kill yet. Whole seconds, rounded down.
local function seconds(ticks)
    if ticks == nil or ticks <= 0 then return nil end
    return math.floor(ticks * 3 / 5)
end

-- { kills = { [key] = count }, times = { [key] = seconds }, points = number or nil }
-- A Normal group counts every kill of the boss, hard mode included.
function Stats.Read()
    local kills, times = {}, {}
    for _, boss in ipairs(Bosses.list) do
        local names = boss.stats or {}
        local hardKey = Bosses.StatKey(boss.id, "Hard")
        local normal, hard = read(names.kills), read(names.hardKills)
        if normal then kills[boss.id] = normal + (hard or 0) end
        kills[hardKey] = hard
        times[boss.id] = seconds(read(names.time))
        times[hardKey] = seconds(read(names.hardTime))
    end
    return { kills = kills, times = times, points = read(POINTS) }
end

return Stats
