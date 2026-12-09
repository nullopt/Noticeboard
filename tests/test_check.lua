local Check = require("model/check")
local me = { levels = { Prayer = 99 }, kills = { solak = 12 }, times = { solak = 360 }, points = 1840, gear = { Armour = 92 } }
local function notice(reqs) return { boss = "solak", requirements = reqs } end
local T = {}
function T.labels()
    assert(Check.Label({ type = "level", skill = "Necromancy", min = 99 }) == "99 Necromancy")
    assert(Check.Label({ type = "kills", min = 25 }) == "25+ kills")
    assert(Check.Label({ type = "time", max = 360 }) == "Under 6:00")
    assert(Check.Label({ type = "points", min = 1500 }) == "1,500+ achievement points")
    assert(Check.Label({ type = "gear", slot = "Weapon", tier = 95 }) == "Tier 95 weapon")
end
function T.missing_one_of_three()
    local s = Check.All(notice({ { type = "level", skill = "Prayer", min = 95 }, { type = "kills", min = 50 }, { type = "gear", slot = "Armour", tier = 92 } }), me)
    assert(s.met == 2 and s.missed == 1 and s.unchecked == 0 and s.total == 3)
    local text, tone = Check.Verdict(s); assert(text == "Missing 1 of 3" and tone == "warn")
    local line = Check.HostLine(s); assert(line == "Missing: 50+ kills (has 12)", line)
end
function T.time_must_be_strictly_under()
    assert(Check.One({ type = "time", max = 360 }, me, "solak").state == "missed")
    assert(Check.One({ type = "time", max = 361 }, me, "solak").state == "met")
end
-- A Hard or enrage group asks for the hard-mode kills and time; any other group asks for the boss's own.
function T.a_hard_or_enrage_notice_checks_the_hard_mode_values()
    local values = { kills = { vorago = 420, ["vorago:hard"] = 297 }, times = { vorago = 300, ["vorago:hard"] = 566 } }
    local reqs = { { type = "kills", min = 300 }, { type = "time", max = 400 } }
    local normal = Check.All({ boss = "vorago", mode = "Normal", requirements = reqs }, values)
    local hard = Check.All({ boss = "vorago", mode = "Hard", requirements = reqs }, values)
    assert(normal.met == 2 and hard.missed == 2, normal.met .. " met, " .. hard.missed .. " missed")
    assert(Check.HaveText(hard.results[1]) == "297" and Check.HaveText(hard.results[2]) == "9:26")
    local enrage = Check.All({ boss = "amascut", mode = "Enrage 500%", requirements = { { type = "kills", min = 1 } } }, { kills = { amascut = 34 } })
    assert(enrage.unchecked == 1, "normal kills must not answer for an enrage group")
end
function T.unread_value_is_not_checked()
    local s = Check.All(notice({ { type = "level", skill = "Prayer", min = 95 }, { type = "gear", slot = "Armour", tier = 92 }, { type = "level", skill = "Herblore", min = 96 } }), me)
    assert(s.met == 2 and s.missed == 0 and s.unchecked == 1)
    local text, tone = Check.Verdict(s); assert(text == "2 met, 1 not checked" and tone == "warn")
    assert(Check.HaveText(s.results[3]) == "not checked")
end
function T.values_with_missing_tables() assert(Check.One({ type = "kills", min = 1 }, { name = "X" }, "solak").state == "unchecked") end
function T.no_requirements() local text, tone = Check.Verdict(Check.All(notice({}), me)); assert(text == "No requirements" and tone == "good") end
function T.two_missed_is_bad()
    local _, tone = Check.Verdict(Check.All(notice({ { type = "kills", min = 50 }, { type = "points", min = 3000 } }), me)); assert(tone == "bad")
end
function T.meets_all()
    local s = Check.All(notice({ { type = "level", skill = "Prayer", min = 95 } }), me)
    assert(Check.Verdict(s) == "You qualify"); assert(Check.HostLine(s) == "Meets all 1")
end
function T.have_text()
    local s = Check.All(notice({ { type = "time", max = 400 }, { type = "gear", slot = "Armour", tier = 90 }, { type = "points", min = 1 } }), me)
    assert(Check.HaveText(s.results[1]) == "6:00"); assert(Check.HaveText(s.results[2]) == "Tier 92"); assert(Check.HaveText(s.results[3]) == "1,840")
end
return T
