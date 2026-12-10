local Achievements = require("data/achievements")
local T = {}
function T.each_boss_has_its_combat_tasks()
    local want = { vorago = 38, amascut = 27, aod = 21, solak = 20, zamorak = 20, sanctum = 35, croesus = 0 }
    for boss, n in pairs(want) do assert(#Achievements.ForBoss(boss) == n, boss .. " " .. #Achievements.ForBoss(boss)) end
    assert(#Achievements.ForBoss("nope") == 0)
end
function T.names_by_id()
    assert(Achievements.Name(3866) == "Vorago (HM) (perfect)")
    assert(Achievements.Name(3855) == "Dry as a Bone")
    assert(Achievements.Name(1419) == nil, "kill-count tiers are left out")
    assert(Achievements.Name(-1) == nil)
end
function T.lists_are_in_id_order_and_ascii()
    for _, boss in ipairs({ "vorago", "amascut", "aod", "solak", "zamorak", "sanctum" }) do
        local list = Achievements.ForBoss(boss)
        for i, a in ipairs(list) do
            assert(i == 1 or list[i - 1].id < a.id, boss)
            assert(not a.name:find("[\128-\255]"), a.name)
        end
    end
end
return T
