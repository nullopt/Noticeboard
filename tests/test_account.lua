local Mock = require("mock_api").install()
local Account = require("model/account")
local T = {}
function T.a_new_record_has_the_defaults()
    Mock.install(); local r = Account.Load("Zezima")
    assert(r.consent == false and r.key == nil and r.settings.shareGear and r.settings.alerts and r.settings.alertBeforeStart == nil)
end
function T.default_settings_are_fresh_each_time()
    local a, b = Account.DefaultSettings(), Account.DefaultSettings()
    assert(a ~= b and a.shareKills and a.sharePoints and a.shareGear and a.alerts and a.alertSound)
    a.shareKills = false
    assert(Account.DefaultSettings().shareKills == true)
end
function T.records_are_kept_per_name()
    Mock.install(); local r = Account.Load("Olaf B"); r.consent, r.key, r.settings.shareGear = true, "k1", false; Account.Save("Olaf B", r)
    assert(Mock.db.account_Olaf_B ~= nil and Account.Load("Olaf B").key == "k1" and Account.Load("Olaf B").settings.shareGear == false)
    assert(Account.Load("Zezima").key == nil)
end
function T.an_old_record_gains_new_settings()
    Mock.install(); Mock.db.account_Zezima = { consent = true, settings = { shareGear = false } }
    local r = Account.Load("Zezima"); assert(r.consent and r.settings.shareGear == false and r.settings.alertSound == true)
end
function T.two_names_with_one_storage_key_do_not_share_a_record()
    Mock.install(); local r = Account.Load("Olaf B"); r.key = "k1"; Account.Save("Olaf B", r)
    assert(Account.KeyFor("Olaf-B") == Account.KeyFor("Olaf B") and Account.Load("Olaf-B").key == nil and Account.Load("Olaf B").key == "k1")
end
function T.a_saved_record_is_a_copy()
    Mock.install(); local r = Account.Load("Zezima"); Account.Save("Zezima", r); r.key = "changed after saving"; assert(Account.Load("Zezima").key == nil)
end
function T.forget_removes_it() Mock.install(); Account.Save("Zezima", Account.Load("Zezima")); Account.Forget("Zezima"); assert(Mock.db.account_Zezima == nil) end
return T
