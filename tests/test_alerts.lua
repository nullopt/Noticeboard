local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Alerts = require("model/session"), require("view/alerts")
local Fixtures = require("fixtures")
local T = {}
function T.accepted_text()
    Fixtures.start(); local title, text = Alerts.Text("accepted", { notice = Session.FindNotice("n1"), role = "DPS" })
    assert(title == "You're in: Amascut with Harrow" and text == "World 84 - UK. You are DPS. Open the party to see what to do next.")
end
function T.starting_text()
    Fixtures.start(); local title, text = Alerts.Text("starting", { notice = Session.FindNotice("n6"), minutes = 15, now = Session.Now() })
    assert(title == "Vorago starts in 15 minutes" and text == "Sat 19:00 - World 47 - Portuguese")
end
function T.other_texts()
    assert(Alerts.Text("applicant", { name = "Mossgiant", role = "DPS", line = "Meets all 3" }) == "Mossgiant wants to join as DPS")
    local title, text = Alerts.Text("left", { name = "Tindra", role = "DPS" }); assert(title == "Tindra left the group" and text == "Their DPS seat is back on the board.")
end
function T.apply_fires_accepted()
    -- Task 9: an accepted application in a sync raises "accepted"; a waiting one does not
end
function T.show_respects_the_setting()
    Fixtures.start(); local before = #Fake.roots; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
    Session.Settings().alerts = false; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
end
function T.pin_fires_applicant()
    -- Task 9: a first applicant in my sync raises "applicant"; Mossgiant's line is "Missing: Tier 100 weapon (not checked)"
end
function T.an_error_reads_as_noticeboard_and_shows_with_alerts_off()
    local title, text = Alerts.Text("error", { text = "That group is full." }); assert(title == "Noticeboard" and text == "That group is full.")
    Fixtures.start(); Session.Settings().alerts = false; local before = #Fake.roots
    Alerts.Show("applicant", { name = "X", role = "DPS", line = "" }); assert(#Fake.roots == before)
    Alerts.Show("error", { text = "That group is full." }); assert(#Fake.roots == before + 1)
end
return T
