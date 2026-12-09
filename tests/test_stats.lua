local Mock = require("mock_api").install()
local Stats = require("model/stats")
local T = {}
local function read(vars) Mock.vars = vars; return Stats.Read() end

-- The owner's own values, as a probe read them on Beta on 2026-12-09 (Vorago's first two were set by hand).
local PROBED = {
    BSLAY_KILLS_AMASCUT_BOSS = 34, BSLAY_KILLS_AMASCUT_BOSS_HARDMODE = 1000,
    BSLAY_KILLS_VORAGO = 123, BSLAY_KILLS_VORAGO_HARDMODE = 297,
    BSLAY_KILLS_SOLAK = 475,
    BSLAY_KILLS_EGWD_ZAMORAK_BOSS = 298, BSLAY_KILLS_EGWD_ZAMORAK_BOSS_SOLO = 101,
    BSLAY_KILLS_NEX2 = 437,
    BSLAY_KILLS_EGWD_BIK_BOSS = 17,
    BSLAY_KILLS_RAID_REBIRTH1_SLAYER_MASTER_BOSS = 1, BSLAY_KILLS_RAID_REBIRTH1_SLAYER_MASTER_BOSS_HARDMODE = 95,
    BOSS_INSTANCE_SCORES_AMASCUT_BOSS = 471, BOSS_INSTANCE_SCORES_AMASCUT_BOSS_HARD = 708,
    BOSS_INSTANCE_SCORES_VORAGO = 500, BOSS_INSTANCE_SCORES_VORAGO_HARD = 944,
    BOSS_INSTANCE_SCORES_SOLAK = 245, BOSS_INSTANCE_SCORES_SOLAK_DUO = 0,
    BOSS_INSTANCE_SCORES_EGWD_ZAMORAK_BOSS = 293, BOSS_INSTANCE_SCORES_EGWD_ZAMORAK_BOSS_HARD = 369,
    BOSS_INSTANCE_SCORES_NEX2 = 67,
    BOSS_INSTANCE_SCORES_EGWD_BIK_BOSS = 620,
    BOSS_INSTANCE_SCORES_RAID_REBIRTH1_SLAYER_MASTER_BOSS = 292, BOSS_INSTANCE_SCORES_RAID_REBIRTH1_SLAYER_MASTER_BOSS_HARD = 219,
    COMBAT_MASTERY_COMBATSCORE = 1500,
}

local function same(got, want, what)
    for key, value in pairs(want) do assert(got[key] == value, what .. " " .. key .. ": " .. tostring(got[key])) end
    for key, value in pairs(got) do assert(want[key] ~= nil, what .. " has an extra " .. key .. " = " .. tostring(value)) end
end

-- A Normal group counts every kill of the boss; a Hard or enrage group counts the hard-mode kills only.
function T.kills_for_every_boss()
    same(read(PROBED).kills, { amascut = 1034, ["amascut:hard"] = 1000, vorago = 420, ["vorago:hard"] = 297, solak = 475,
        zamorak = 298, aod = 437, croesus = 17, sanctum = 96, ["sanctum:hard"] = 95 }, "kills")
end
-- The game stores a best time in ticks of 0.6 seconds: Croesus 620 ticks showed in game as 6:12.
function T.times_for_every_boss_in_whole_seconds_rounded_down()
    same(read(PROBED).times, { amascut = 282, ["amascut:hard"] = 424, vorago = 300, ["vorago:hard"] = 566, solak = 147,
        zamorak = 175, aod = 40, croesus = 372, sanctum = 175, ["sanctum:hard"] = 131 }, "times")
end
function T.points_are_the_combat_score() assert(read(PROBED).points == 1500) end
function T.a_time_of_zero_is_no_time_yet()
    assert(read({ BOSS_INSTANCE_SCORES_SOLAK = 0, BOSS_INSTANCE_SCORES_VORAGO_HARD = 0 }).times.solak == nil)
    assert(Stats.Read().times["vorago:hard"] == nil)
end
function T.no_kills_is_a_count_of_zero() assert(read({ BSLAY_KILLS_SOLAK = 0 }).kills.solak == 0) end
function T.a_variable_the_client_lacks_reads_as_nothing()
    local s = read({ BSLAY_KILLS_VORAGO_HARDMODE = 297 })
    assert(s.points == nil and s.kills.solak == nil and s.times.solak == nil)
    assert(s.kills.vorago == nil and s.kills["vorago:hard"] == 297, "all kills are unknown without the normal count")
end
function T.a_value_that_is_not_a_number_reads_as_nothing() assert(read({ BSLAY_KILLS_SOLAK = "12" }).kills.solak == nil) end
-- Every skill on the form has a level. Constitution is the game's HITPOINTS. The server takes 1 to 120.
function T.levels_for_every_skill()
    Mock.install(); Mock.player = { name = "You", levels = { RANGED = 99, HITPOINTS = 95, NECROMANCY = 130, ATTACK = 0 } }
    local levels = Stats.Read().levels; Mock.install()
    assert(levels.Ranged == 99 and levels.Constitution == 95 and levels.Necromancy == 120 and levels.Attack == 1 and levels.Magic == 1)
    local n = 0; for _ in pairs(levels) do n = n + 1 end; assert(n == 29, n)
end
-- In the lobby the game has no player: a level of 1 or a count of 0 there would read as a missed requirement.
function T.logged_out_reads_nothing()
    Mock.install(); Mock.player = nil
    local s = Stats.Read(); Mock.install()
    assert(next(s.levels) == nil and next(s.kills) == nil and next(s.times) == nil and s.points == nil)
end
function T.a_level_the_game_will_not_give_is_left_out()
    Mock.install(); local real = Player.GetLevelUncapped
    Player.GetLevelUncapped = function(skill) if skill == "MAGIC" then error("no such skill") end return real(skill) end
    local levels = Stats.Read().levels; Mock.install()
    assert(levels.Magic == nil and levels.Ranged == 120)
end
function T.a_game_call_that_fails_reads_as_nothing()
    local real = var; var = nil
    local ok, s = pcall(Stats.Read); var = real
    assert(ok and next(s.kills) == nil and next(s.times) == nil and s.points == nil, tostring(s))
end
return T
