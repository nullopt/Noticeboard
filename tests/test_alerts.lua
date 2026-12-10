local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Alerts = require("model/session"), require("view/alerts")
local Fixtures = require("fixtures")
local T = {}
local wired = false   -- listeners outlive a reset, so this one acts only while a test asks
Session.OnAlert(function(kind, data) if wired then Alerts.Show(kind, data) end end)
function T.accepted_text()
    Fixtures.start(); local title, text = Alerts.Text("accepted", { notice = Session.FindNotice("n1"), role = "DPS" })
    assert(title == "You're in: Amascut with Harrow" and text == "World 84 - UK. You are DPS. Open the party to see what to do next.")
end
function T.other_texts()
    assert(Alerts.Text("applicant", { name = "Mossgiant", role = "DPS", line = "Meets all 3" }) == "Mossgiant wants to join as DPS")
    local title, text = Alerts.Text("left", { name = "Tindra", role = "DPS" }); assert(title == "Tindra left the group" and text == "Their DPS seat is back on the board.")
end
function T.apply_fires_accepted()
    Fixtures.start(); wired = true; local before = #Fake.roots
    Session.TakeSync(Fixtures.sync({ cursor = "b.2", applications = { Fixtures.application("a1", "n3", "DPS", "waiting") } })); assert(#Fake.roots == before)
    Fixtures.member()   -- seated in n1 through a_9, from no group
    wired = false
    assert(#Fake.roots == before + 1 and Fake.roots[#Fake.roots].kind == "AchievementPopup")
end
function T.show_respects_the_setting()
    Fixtures.start(); local before = #Fake.roots; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
    Session.Settings().alerts = false; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
end
function T.pin_fires_applicant()
    Fixtures.start(); local seen = {}; local before = #Fake.roots
    Session.OnAlert(function(kind, data) seen[#seen + 1] = { kind = kind, data = data } end)
    wired = true; Fixtures.host(); wired = false   -- three applicants arrive in my first sync as host
    assert(#seen == 1 and seen[1].kind == "applicant" and seen[1].data.name == "Mossgiant" and seen[1].data.more == 2)
    assert(seen[1].data.line == "Missing: Tier 100 weapon (not checked)" and #Fake.roots == before + 1)
end
function T.an_error_reads_as_noticeboard_and_shows_with_alerts_off()
    local title, text = Alerts.Text("error", { text = "That group is full." }); assert(title == "Noticeboard" and text == "That group is full.")
    Fixtures.start(); Session.Settings().alerts = false; local before = #Fake.roots
    Alerts.Show("applicant", { name = "X", role = "DPS", line = "" }); assert(#Fake.roots == before)
    Alerts.Show("error", { text = "That group is full." }); assert(#Fake.roots == before + 1)
end
function T.new_kinds_have_their_words()
    local t, x = Alerts.Text("allReady", {}); assert(t == "Everyone is ready" and x == "Complete the group to take it off the board.")
    t, x = Alerts.Text("ended", { boss = "amascut", reason = "removed" }); assert(t == "Amascut group ended" and x == "The host removed you from the group.")
    t, x = Alerts.Text("ended", { boss = "amascut", reason = "later_reason" }); assert(x == "The group has ended.")
    t, x = Alerts.Text("ended", { boss = "amascut", reason = "restart" }); assert(x == "Noticeboard restarted, so the group was lost.")
    t, x = Alerts.Text("applicant", { name = "Mossgiant", role = "DPS", line = "Meets all 2", more = 2 }); assert(t == "Mossgiant and 2 more have applied" and x == "Open My group to see them.")
    t = Alerts.Text("applicant", { name = "Mossgiant", role = "DPS", line = "Meets all 2", more = 0 }); assert(t == "Mossgiant wants to join as DPS")
end
return T
