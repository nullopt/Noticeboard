local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local UiLog = require("view/uilog")
local T = {}
function T.write_goes_to_the_db() UiLog.Write("hello"); assert(Mock.db.ui_report:find("[ui] hello", 1, true)) end
function T.safely_logs_an_error_instead_of_raising()
    local ok = UiLog.Safely(function() error("boom") end)
    assert(ok == false and Mock.db.ui_report:find("boom", 1, true))
end
function T.safely_passes_success_through() assert(UiLog.Safely(function() end) == true) end
function T.log_is_capped()
    for i = 1, 250 do UiLog.Write("line " .. i) end
    local count = 0; for _ in Mock.db.ui_report:gmatch("[^\n]+") do count = count + 1 end
    assert(count == 200 and Mock.db.ui_report:find("line 250", 1, true))
end
function T.a_failed_window_build_is_logged_and_retried()
    require("fixtures").start()
    local Window = require("view/window")
    local realNew = prettyui.Window.new
    prettyui.Window.new = function() error("no window today") end
    Window.Open()                                  -- must not raise
    assert(Mock.db.ui_report:find("no window today", 1, true))
    prettyui.Window.new = realNew
    Window.Open()
    local windows = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then windows = windows + 1 end end
    assert(windows == 1)
    Window.Shutdown()
end
return T
