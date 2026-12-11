-- The player's own values that requirements are checked against, read from the game: skill levels, kill
-- counts, best kill times and combat achievement points. The last three come from the game's player
-- variables; a probe on Beta on 2026-12-09 showed the client receives them, with no permission needed.
-- Kill counts and times go under Bosses.StatKey names. A value the game does not give is left out, so its
-- requirement shows as not checked.
local Bosses = require("data/bosses")
local Choices = require("data/choices")

local Stats = {}

Stats.MAX_LEVEL = 120   -- the highest level a requirement can ask for

local POINTS = "COMBAT_MASTERY_COMBATSCORE"
local SKILL_TYPE = { Constitution = "HITPOINTS" }   -- the others are the skill's name in capitals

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

-- The level the player's XP gives, held to 1..120.
local function level(skill)
    local typeName = SKILL_TYPE[skill] or string.upper(skill)
    local ok, value = pcall(function() return Player.GetLevelUncapped(SkillType[typeName]) end)
    if not ok or type(value) ~= "number" then return nil end
    return math.max(1, math.min(Stats.MAX_LEVEL, value))
end

local function loggedOut()
    local ok, available = pcall(function() return Player.IsAvailable() end)
    return ok and available == false
end

-- { levels = { [skill] = level }, kills = { [key] = count }, times = { [key] = seconds }, points = number or nil }
-- A Normal group counts every kill of the boss, hard mode included. Logged out, everything is left out.
function Stats.Read()
    local levels, kills, times = {}, {}, {}
    if loggedOut() then return { levels = levels, kills = kills, times = times } end
    for _, skill in ipairs(Choices.SKILLS) do levels[skill] = level(skill) end
    for _, boss in ipairs(Bosses.list) do
        local names = boss.stats or {}
        local hardKey = Bosses.StatKey(boss.id, "Hard")
        local normal, hard = read(names.kills), read(names.hardKills)
        if normal then kills[boss.id] = normal + (hard or 0) end
        kills[hardKey] = hard
        times[boss.id] = seconds(read(names.time))
        times[hardKey] = seconds(read(names.hardTime))
    end
    return { levels = levels, kills = kills, times = times, points = read(POINTS) }
end

return Stats
