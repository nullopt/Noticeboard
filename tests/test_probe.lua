local Mock = require("mock_api").install()
local T = {}
local tick
local function run()
    Mock.install(); Mock.player = { name = "Olaf\194\160B", levels = {} }; tick = 0
    local print_, log_ = print, log; print, log = function() end, nil
    dofile("tools/probe/main.lua")
    print, log = print_, log_
end
local function ticks(n) for _ = 1, n do tick = tick + 1; Mock.fire("Logic", { logicTick = tick }) end end
local function answerAll()
    local key = '{"key":"v1.p_1.T2xhZiBC.sig","playerId":"p_1"}'
    local state = '{"cursor":"b.7","now":1}'
    local data = { "ok", '{"notices":[]}', '{"error":"no_key"}', '{"error":"no_key"}', key, state, "" }
    local status = { 200, 200, 401, 401, 200, 200, 204 }
    for i = 1, 7 do Mock.answer(Mock.requests[i], { status = status[i], data = data[i], header = "X: y" }) end
end
function T.runs_every_step_in_order()
    run(); answerAll()
    local paths = {}; for i, r in ipairs(Mock.requests) do paths[i] = r.method .. " " .. r.path end
    assert(table.concat(paths, ",") == "GET /healthz,GET /board,GET /sync,POST /notices,POST /register,"
        .. "GET /sync?cursor=,GET /sync?cursor=b.7,GET /board", table.concat(paths, ","))
    assert(Mock.requests[5].body == '{"name":"Olaf B"}')
    assert(Mock.requests[6].headers["X-Noticeboard-Key"] == "v1.p_1.T2xhZiBC.sig")
    assert(Mock.requests[8].cancelled)   -- the last step cancels its request at once
end
function T.report_has_a_line_for_each_step_and_never_the_key()
    run(); answerAll(); ticks(100); local report = Mock.db.probe_report
    for _, label in ipairs({ "player", "healthz", "board", "nokey", "postnokey", "register", "sync200", "sync204", "cancel", "done" }) do
        assert(report:find("\n" .. label .. " |", 1, true) or report:find("^" .. label .. " |"), label)
    end
    assert(report:find("cancel | callback=false", 1, true) and not report:find("T2xhZiBC", 1, true))
end
function T.a_step_that_fails_is_reported_and_the_probe_goes_on()
    run(); Mock.fail(Mock.requests[1], { timedOut = true })
    assert(Mock.db.probe_report:find("healthz | ok=false failed=false timedOut=true", 1, true) and #Mock.requests == 2)
end
function T.the_watch_reports_the_player_going_and_coming_back()
    run(); ticks(50); local player = Mock.player; Mock.player = nil; ticks(50); Mock.player = player; ticks(50)
    local report = Mock.db.probe_report
    assert(report:find("available | tick=75 value=false", 1, true) and report:find("available | tick=125 value=true", 1, true))
    ticks(3000); assert(Mock.db.probe_report:find("watch | ended", 1, true) and Mock.subscribers.Logic["noticeboard-probe"] == nil)
end
return T
