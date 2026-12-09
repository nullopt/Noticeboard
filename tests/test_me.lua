local Mock = require("mock_api").install()
local Me = require("model/me")
local T = {}
function T.reads_name_and_levels()
    Mock.install(); Mock.player = { name = "Olaf\194\160B", levels = { RANGED = 99, HITPOINTS = 95, NECROMANCY = 130, ATTACK = 0 } }
    local me = Me.Read()
    assert(me.name == "Olaf B" and me.levels.Ranged == 99 and me.levels.Constitution == 95 and me.levels.Necromancy == 120 and me.levels.Attack == 1 and me.levels.Magic == 1)
    local n = 0; for _ in pairs(me.levels) do n = n + 1 end; assert(n == 29)
end
function T.reads_kills_times_and_points()
    Mock.install(); local me = Me.Read()   -- Mock.vars start as the demo player's
    assert(me.kills.vorago == 140 and me.kills["amascut:hard"] == 1034 and me.times["amascut:hard"] == 292 and me.points == 1840)
end
function T.logged_out_reads_nothing() Mock.install(); Mock.player = nil; assert(Me.Available() == false and Me.Name() == nil and Me.Read() == nil) end
return T
