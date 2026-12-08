local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, Alerts = require("model/session"), require("view/alerts")
local T = {}
function T.accepted_text()
    Session.Reset(); local title, text = Alerts.Text("accepted", { notice = Session.FindNotice("n1"), role = "DPS" })
    assert(title == "You're in: Amascut with Harrow" and text == "World 84 - UK. You are DPS. Open the party to see what to do next.")
end
function T.starting_text()
    Session.Reset(); local title, text = Alerts.Text("starting", { notice = Session.FindNotice("n6"), minutes = 15, now = Session.Now() })
    assert(title == "Vorago starts in 15 minutes" and text == "Sat 19:00 - World 47 - Portuguese")
end
function T.other_texts()
    assert(Alerts.Text("applicant", { name = "Mossgiant", role = "DPS", line = "Meets all 3" }) == "Mossgiant wants to join as DPS")
    local title, text = Alerts.Text("left", { name = "Tindra", role = "DPS" }); assert(title == "Tindra left the group" and text == "Their DPS seat is back on the board.")
end
function T.apply_fires_accepted()
    Session.Reset(); local seen; Session.OnAlert(function(kind) seen = kind end); Session.Apply("n1", "DPS"); assert(seen == "accepted")
    seen = nil; Session.Apply("n2", "DPS"); assert(seen == nil)
end
function T.show_respects_the_setting()
    Session.Reset(); local before = #Fake.roots; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
    Session.Settings().alerts = false; Alerts.Show("left", { name = "Tindra", role = "DPS" }); assert(#Fake.roots == before + 1)
end
function T.pin_fires_applicant()
    Session.Reset(); local seen; Session.OnAlert(function(kind, data) seen = data end); Session.Pin(Session.FindNotice("n1"))
    assert(seen.name == "Mossgiant" and seen.role == "DPS" and seen.line == "Meets all 3")
end
return T
