require("mock_api").install()
local Export = require("tools/export-data")
local T = {}

function T.lists_every_boss_with_its_size_modes_and_roles()
    local d = Export.Build()
    assert(#d.bosses == 7)
    assert(d.bosses[1].id == "amascut" and d.bosses[1].maxSize == 5)
    assert(d.bosses[1].modes[2] == "Enrage 100%")
    assert(d.bosses[4].id == "zamorak" and d.bosses[4].roles[2] == "Witcher")
    assert(d.anyRole == "Any role")
end

function T.lists_world_numbers_only()
    local d = Export.Build()
    assert(#d.worlds == 140)
    assert(d.worlds[1] == 1 and type(d.worlds[84]) == "number")
end

function T.lists_skills_purposes_and_loot_rules()
    local d = Export.Build()
    assert(#d.skills == 29 and d.skills[29] == "Necromancy")
    assert(#d.purposes == 6 and d.purposes[5] == "hunt")
    assert(#d.loot == 2 and d.loot[2] == "ffa")
end

function T.presets_say_who_may_send_them_and_the_status_they_set()
    local d = Export.Build()
    assert(#d.presets == 11)
    assert(d.presets[1].id == "ready" and d.presets[1].status == "Ready" and d.presets[1].hostOnly == false)
    assert(d.presets[7].id == "hop" and d.presets[7].hostOnly == true and d.presets[7].takesNumber == true)
    assert(d.presets[7].status == "")
end

function T.json_is_the_same_every_time_with_keys_in_a_fixed_order()
    local json = Export.Json()
    assert(json == Export.Json())
    assert(json:find('"anyRole":"Any role"', 1, true))
    assert(json:find('{"id":"hop","hostOnly":true,"takesNumber":true,"status":""}', 1, true))
    assert(json:find('{"id":"zamorak","name":"Zamorak","modes":["Normal"],"maxSize":5,"massSize":5,"roles":["Base tank","Witcher","DPS"],"achievements":[', 1, true))
    assert(json:find('"massKeySeats":6', 1, true))
end

function T.bosses_carry_their_mass_size_and_achievement_ids()
    local d = Export.Build()
    assert(d.massKeySeats == 6)
    assert(d.bosses[2].id == "vorago" and d.bosses[2].maxSize == 7 and d.bosses[2].massSize == 50)
    assert(#d.bosses[2].achievements == 38 and d.bosses[2].achievements[1] == 3836)
    assert(d.bosses[6].id == "croesus" and d.bosses[6].massSize == 50 and #d.bosses[6].achievements == 0)
    assert(#d.purposes == 6 and d.purposes[6] == "mass")
end

return T
