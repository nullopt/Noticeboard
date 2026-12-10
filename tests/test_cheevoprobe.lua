local Mock = require("mock_api").install()
local T = {}
local CONFIGS = {
    [3842] = { name = "No hit | tank", category = 7, subCategory = 70, progress = -2 },
    [3843] = { name = "Reflect", category = 7, subCategory = 70, progress = -1 },
    [12] = { name = "Quest", category = 2, subCategory = -1, progress = 0 },
}
local function run()
    Mock.install()
    config.Achievement = { FromID = function(n)
        if n == 13 then error("bad id") end
        return CONFIGS[n]
    end }
    id.Category = { FromID = function(n) return "cat" .. n end }
    dofile("tools/cheevo-probe/main.lua")
end
local function ticks(n) for _ = 1, n do Mock.fire("Logic", {}) end end

function T.reads_in_batches_and_saves_once_finished()
    run(); ticks(51)
    assert(Mock.db.cheevo_done == nil, "not finished after 51 of 52 ticks")
    ticks(1)
    assert(Mock.db.cheevo_done == "rows=3 missing=5197 keys=1", Mock.db.cheevo_done)
    assert(Mock.subscribers.Logic["noticeboard-cheevo-probe"] == nil)
end
function T.one_line_per_achievement_with_pipes_removed_from_names()
    run(); ticks(52)
    assert(Mock.db.cheevo_1 == "12|2|-1|0|Quest\n3842|7|70|-2|No hit   tank\n3843|7|70|-1|Reflect", Mock.db.cheevo_1)
end
function T.categories_are_listed_with_names_and_counts()
    run(); ticks(52)
    assert(Mock.db.cheevo_categories == "2|cat2|1\n7|cat7|2\n70|cat70|2", Mock.db.cheevo_categories)
end
return T
