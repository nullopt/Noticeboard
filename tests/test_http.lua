local Mock = require("mock_api").install()
local Http = require("net/http")
local T = {}
local function fresh() Mock.install(); Http.Reset() end
local function tick(n) Mock.fire("Logic", { logicTick = n }) end
local function send(method, path, body, headers) local got = {}; Http.Send(method, path, body, headers, function(r) got.r = r end); return got end
function T.get_sends_path_and_headers()
    fresh(); send("GET", "/sync?cursor=", nil, { ["X-Noticeboard-Key"] = "k" }); local r = Mock.requests[1]
    assert(r.method == "GET" and r.path == "/sync?cursor=" and r.headers["X-Noticeboard-Key"] == "k" and r.body == nil)
end
function T.post_encodes_the_body_and_nil_is_an_empty_object()
    fresh(); send("POST", "/a", { preset = "hop", number = 84 }); Mock.answer(Mock.requests[1], { status = 200, data = "{}" })
    send("POST", "/b"); assert(Mock.requests[1].body == '{"number":84,"preset":"hop"}' and Mock.requests[2].body == "{}")
end
function T.ok_answer_is_decoded() fresh(); local g = send("GET", "/board"); Mock.answer(Mock.requests[1], { status = 200, data = '{"now":5}' }); assert(g.r.ok and g.r.status == 200 and g.r.body.now == 5) end
function T.no_content_is_ok_without_a_body() fresh(); local g = send("GET", "/sync"); Mock.answer(Mock.requests[1], { status = 204, data = "" }); assert(g.r.ok and g.r.status == 204 and g.r.body == nil) end
function T.error_code_and_field_are_read_either_way_the_client_reports_them()
    for _, answer in ipairs({ Mock.answer, Mock.answerAsFailure }) do
        fresh(); local g = send("POST", "/notices", {}); answer(Mock.requests[1], { status = 422, data = '{"error":"invalid","field":"world"}' })
        assert(not g.r.ok and g.r.status == 422 and g.r.error == "invalid" and g.r.field == "world")
    end
end
function T.bad_answers_never_raise()
    for _, a in ipairs({ { 502, "<html>Bad gateway</html>" }, { 200, "<html>" }, { 200, '{"now":' }, { 530, "" }, { 404, "[]" } }) do
        fresh(); local g = send("GET", "/board"); Mock.answer(Mock.requests[1], { status = a[1], data = a[2] })
        assert(g.r.ok == false and g.r.error == "bad_answer", a[2])
    end
end
function T.no_answer_is_a_network_error()
    fresh(); local g = send("GET", "/board"); Mock.fail(Mock.requests[1], { timedOut = true }); assert(g.r.error == "network" and g.r.status == 0)
    local h = send("GET", "/board"); Mock.fail(Mock.requests[2], { errorCode = 7, errorInfo = "refused" }); assert(h.r.error == "network")
end
function T.retry_after_is_read_from_the_header()
    fresh(); local g = send("GET", "/sync"); Mock.answer(Mock.requests[1], { status = 429, data = '{"error":"slow_down"}', header = "Date: x\r\nretry-after: 30\r\n" })
    assert(g.r.error == "slow_down" and g.r.retryAfter == 30)
end
function T.one_at_a_time_in_order()
    fresh(); local a, b = send("GET", "/a"), send("GET", "/b"); assert(#Mock.requests == 1 and Http.Busy())
    Mock.answer(Mock.requests[1], { status = 200, data = "{}" }); assert(a.r and #Mock.requests == 2 and Mock.requests[2].path == "/b")
    Mock.answer(Mock.requests[2], { status = 200, data = "{}" }); assert(b.r and not Http.Busy())
end
function T.the_ninth_waiting_request_is_refused()
    fresh(); for i = 1, 9 do send("GET", "/" .. i) end; local g = send("GET", "/10"); assert(g.r and g.r.error == "busy" and #Mock.requests == 1)
end
function T.a_callback_that_raises_does_not_stop_the_queue()
    fresh(); Http.Send("GET", "/a", nil, nil, function() error("boom") end); send("GET", "/b")
    Mock.answer(Mock.requests[1], { status = 200, data = "{}" }); assert(#Mock.requests == 2 and tostring(Mock.db.ui_report):find("boom", 1, true))
end
function T.gives_up_after_thirty_seconds()
    fresh(); local g = send("GET", "/a"); tick(100); tick(100 + 1500); assert(g.r == nil)
    tick(100 + 1501); assert(g.r.error == "network" and not Mock.requests[1].active)
end
function T.the_clock_starts_at_the_first_tick_after_sending()
    fresh(); local g = send("GET", "/a"); tick(50000); assert(g.r == nil)   -- the first tick, long after the send
    tick(50000 + 1501); assert(g.r.error == "network")
end
function T.an_answer_for_a_request_let_go_is_dropped()
    fresh(); local g = send("GET", "/a"); local h = send("GET", "/b"); Http.Reset()
    Mock.answer(Mock.requests[1], { status = 200, data = "{}" }); assert(g.r == nil and h.r == nil and #Mock.requests == 1 and not Http.Busy())
    local k = send("GET", "/c"); tick(1); tick(1502); assert(k.r.error == "network")
    Mock.answer(Mock.requests[2], { status = 200, data = "{}" }); assert(k.r.error == "network")   -- the late answer changes nothing
end
function T.reset_calls_nobody_back() fresh(); local g = send("GET", "/a"); send("GET", "/b"); Http.Reset(); assert(g.r == nil and not Http.Busy() and #Mock.requests == 1) end
local function watching() return Mock.subscribers.Logic ~= nil and Mock.subscribers.Logic["noticeboard-http"] ~= nil end
function T.the_timer_runs_only_while_a_request_is_in_flight()
    fresh()
    assert(not watching())
    send("GET", "/a")
    send("GET", "/b")
    assert(watching())
    Mock.answer(Mock.requests[1], { status = 200, data = "{}" })
    assert(watching())
    Mock.answer(Mock.requests[2], { status = 200, data = "{}" })
    assert(not watching())
    send("GET", "/c")
    assert(watching())
    Http.Reset()
    assert(not watching())
    send("GET", "/d")
    tick(1)
    tick(1 + Http.GIVE_UP + 1)
    assert(not watching())
end
function T.manifest_names_the_server()
    local f = assert(io.open("src/plugin.json")); local m = require("net/json").Decode(f:read("*a")); f:close()
    assert(m.urls.noticeboard == "https://noticeboard.nullopt.com" and m.requiredPermissions[1] == "httpAccess" and #m.requiredPermissions == 1)
end
function T.reset_inside_a_callback_leaves_only_the_new_request_in_flight()
    fresh(); Http.Send("GET", "/a", nil, nil, function() Http.Reset(); Http.Send("GET", "/new", nil, nil, function() end) end); send("GET", "/b")
    Mock.answer(Mock.requests[1], { status = 200, data = "{}" })
    assert(#Mock.requests == 2 and Mock.requests[2].path == "/new" and Http.Busy())
end
function T.a_nil_data_and_header_count_as_empty()
    fresh(); local g = send("GET", "/a"); Mock.answer(Mock.requests[1], { status = 204 }); Mock.requests[1].data = nil
    assert(g.r.ok)
    local h = send("GET", "/b"); local r = Mock.requests[2]; r.active, r.finished, r.responseCode, r.data, r.header = false, true, 429, nil, nil
    r.callback(r); assert(h.r.error == "bad_answer" and h.r.retryAfter == nil)
end
function T.a_cancel_that_calls_back_does_not_report_twice()
    fresh(); local calls = 0; Http.Send("GET", "/a", nil, nil, function() calls = calls + 1 end); send("GET", "/b")
    local r = Mock.requests[1]; local cancel = r.Cancel
    r.Cancel = function(self) cancel(self); Mock.answer(self, { status = 200, data = "{}" }) end
    tick(1); tick(1502)
    assert(calls == 1 and #Mock.requests == 2 and Mock.requests[2].path == "/b")
end
function T.a_cancel_that_raises_still_gives_up_and_the_queue_moves_on()
    fresh(); local g = send("GET", "/a"); send("GET", "/b")
    Mock.requests[1].Cancel = function() error("cancel failed") end
    tick(1); tick(1502)
    assert(g.r.error == "network" and #Mock.requests == 2 and Mock.requests[2].path == "/b")
    Http.Reset(); assert(not Http.Busy())
end
-- Carried from Task 3: a 429 from something in front of the server (a page, not JSON) keeps its Retry-After.
function T.retry_after_is_read_whatever_the_body()
    fresh(); local g = send("GET", "/sync"); Mock.answer(Mock.requests[1], { status = 429, data = "<html>Too many</html>", header = "Retry-After: 30\r\n" })
    assert(g.r.ok == false and g.r.retryAfter == 30)
end
-- Every request that fails without an answer says why on the client's console, which the popup does not.
local function logged(fn)
    fresh(); local lines, saved = {}, log
    log = function(text) lines[#lines + 1] = tostring(text) end
    local ok, err = pcall(fn); log = saved; assert(ok, err)
    return table.concat(lines, "\n")
end
function T.a_failed_request_logs_why()
    local text = logged(function()
        send("GET", "/board"); Mock.fail(Mock.requests[1], { errorCode = 7, errorInfo = "refused" })
    end)
    assert(text:find("GET /board", 1, true) and text:find("code=0", 1, true) and text:find("err=7", 1, true)
        and text:find("refused", 1, true), text)
end
function T.a_request_that_cannot_start_logs_the_error()
    local text = logged(function()
        local saved = HTTPRequest.new
        HTTPRequest.new = function() error("This plugin doesn't have the required httpAccess permission for this function") end
        local g = send("GET", "/sync"); HTTPRequest.new = saved
        assert(g.r.error == "network")
    end)
    assert(text:find("GET /sync", 1, true) and text:find("httpAccess permission", 1, true), text)
end
function T.a_request_given_up_logs_it()
    local text = logged(function()
        send("GET", "/board"); tick(1); tick(1 + Http.GIVE_UP + 1)
    end)
    assert(text:find("GET /board", 1, true) and text:find("no answer", 1, true), text)
end
return T
