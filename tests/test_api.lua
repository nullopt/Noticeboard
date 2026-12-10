local Mock = require("mock_api").install()
local Http = require("net/http")
local Api = require("net/api")
local T = {}
local saved
local function fresh(key)
    Mock.install(); Http.Reset(); saved = { key = key }
    Api.Use({ allowed = function() return saved.allowed ~= false end, name = function() return "You" end, key = function() return saved.key end,
              saveKey = function(k, id) saved.key, saved.id = k, id end })
end
local function ok(i, data) Mock.answer(Mock.requests[i], { status = 200, data = data or "{}" }) end
function T.the_board_needs_no_key()
    fresh(nil); Api.Board(function() end); local r = Mock.requests[1]
    assert(#Mock.requests == 1 and r.method == "GET" and r.path == "/board" and r.headers["X-Noticeboard-Key"] == nil)
end
function T.sync_sends_the_world_when_known()
    fresh("k"); Api.Sync("c", 205, function() end); assert(Mock.requests[1].path == "/sync?cursor=c&world=205")
    Mock.answer(Mock.requests[1], { status = 204 })   -- one request at a time
    Api.Sync("c", nil, function() end); assert(Mock.requests[2].path == "/sync?cursor=c")
    Mock.answer(Mock.requests[2], { status = 204 })
    Api.Sync("c", 0, function() end); assert(Mock.requests[3].path == "/sync?cursor=c&world=0")
end
function T.registers_before_the_first_keyed_call()
    fresh(nil); local got; Api.Sync("", nil, function(r) got = r end)
    assert(Mock.requests[1].method == "POST" and Mock.requests[1].path == "/register" and Mock.requests[1].body == '{"name":"You"}')
    ok(1, '{"key":"k1","playerId":"p_me"}'); assert(saved.key == "k1" and saved.id == "p_me")
    assert(Mock.requests[2].path == "/sync?cursor=" and Mock.requests[2].headers["X-Noticeboard-Key"] == "k1")
    Mock.answer(Mock.requests[2], { status = 204 }); assert(got.ok and got.status == 204)
end
function T.a_refused_registration_reaches_the_caller()
    fresh(nil); local got; Api.Sync("", nil, function(r) got = r end)
    Mock.answer(Mock.requests[1], { status = 422, data = '{"error":"invalid","field":"name"}' })
    assert(got.error == "invalid" and got.field == "name" and #Mock.requests == 1 and saved.key == nil)
end
function T.ids_in_paths_are_encoded()
    fresh("k")
    Api.Close("a/b?c", function() end)
    assert(Mock.requests[1].path == "/notices/a%2Fb%3Fc/close")
    Mock.answer(Mock.requests[1], { status = 204 })
    Api.Accept("x y", function() end)
    assert(Mock.requests[2].path == "/applications/x%20y/accept")
end
function T.registers_again_once_on_401()
    fresh("old"); local got; Api.Close("n_1", function(r) got = r end)
    Mock.answer(Mock.requests[1], { status = 401, data = '{"error":"no_key"}' })
    assert(Mock.requests[2].path == "/register"); ok(2, '{"key":"new","playerId":"p_2"}')
    assert(Mock.requests[3].path == "/notices/n_1/close" and Mock.requests[3].headers["X-Noticeboard-Key"] == "new" and got == nil)
    Mock.answer(Mock.requests[3], { status = 401, data = '{"error":"no_key"}' })
    assert(got.error == "no_key" and #Mock.requests == 3)
end
function T.nothing_is_sent_when_not_allowed()
    fresh("k"); saved.allowed = false; local a, b
    Api.Board(function(r) a = r end); Api.Sync("", nil, function(r) b = r end)
    assert(#Mock.requests == 0 and a.error == "consent" and b.error == "consent" and not a.ok)
end
function T.delete_needs_a_key_but_not_consent()
    fresh("k1")
    saved.allowed = false
    local got
    Api.Delete(function(r) got = r end)
    assert(#Mock.requests == 1)
    assert(Mock.requests[1].method == "POST" and Mock.requests[1].path == "/me/delete")
    assert(Mock.requests[1].headers["X-Noticeboard-Key"] == "k1")
    ok(1)
    assert(got.ok)
end
function T.delete_without_a_key_sends_nothing()
    fresh(nil); local got; Api.Delete(function(r) got = r end); assert(#Mock.requests == 0 and got.ok)
end
function T.two_calls_share_one_registration()
    fresh(nil); local done = 0; Api.Sync("", nil, function() done = done + 1 end); Api.Close("n_1", function() done = done + 1 end)
    assert(#Mock.requests == 1 and Mock.requests[1].path == "/register"); ok(1, '{"key":"k1","playerId":"p_me"}')
    Mock.answer(Mock.requests[2], { status = 204 }); ok(3)
    assert(#Mock.requests == 3 and done == 2 and Mock.requests[2].path == "/sync?cursor=" and Mock.requests[3].path == "/notices/n_1/close")
    assert(Mock.requests[2].headers["X-Noticeboard-Key"] == "k1" and Mock.requests[3].headers["X-Noticeboard-Key"] == "k1")
end
function T.a_stale_key_repeats_without_registering_twice()
    fresh("old"); Api.Sync("", nil, function() end); Api.Close("n_1", function() end)
    Mock.answer(Mock.requests[1], { status = 401, data = '{"error":"no_key"}' })       -- the sync registers
    Mock.answer(Mock.requests[2], { status = 401, data = '{"error":"no_key"}' })       -- the close was sent with the old key too
    assert(Mock.requests[3].path == "/register"); ok(3, '{"key":"new","playerId":"p_2"}'); Mock.answer(Mock.requests[4], { status = 204 }); ok(5)
    local registers = 0; for _, r in ipairs(Mock.requests) do if r.path == "/register" then registers = registers + 1 end end
    assert(registers == 1 and #Mock.requests == 5 and Mock.requests[5].headers["X-Noticeboard-Key"] == "new")
end
function T.every_endpoint_has_its_path_and_body()
    fresh("k")
    local calls = {
        { function(d) Api.Post({ boss = "solak" }, d) end, "POST", "/notices", '{"boss":"solak"}' },
        { function(d) Api.Edit("n_1", { boss = "solak" }, d) end, "POST", "/notices/n_1/edit", '{"boss":"solak"}' },
        { function(d) Api.Complete("n_1", d) end, "POST", "/notices/n_1/complete", "{}" },
        { function(d) Api.Apply("n_1", "DPS", { levels = { Magic = 99 } }, d) end, "POST", "/notices/n_1/apply", '{"role":"DPS","values":{"levels":{"Magic":99}}}' },
        { function(d) Api.Message("n_1", "hop", 84, d) end, "POST", "/notices/n_1/messages", '{"number":84,"preset":"hop"}' },
        { function(d) Api.Message("n_1", "ready", nil, d) end, "POST", "/notices/n_1/messages", '{"preset":"ready"}' },
        { function(d) Api.Leave("n_1", d) end, "POST", "/notices/n_1/leave", "{}" },
        { function(d) Api.Remove("n_1", "p_x", d) end, "POST", "/notices/n_1/remove", '{"playerId":"p_x"}' },
        { function(d) Api.Accept("a_1", d) end, "POST", "/applications/a_1/accept", "{}" },
        { function(d) Api.Decline("a_1", d) end, "POST", "/applications/a_1/decline", "{}" },
        { function(d) Api.Withdraw("a_1", d) end, "POST", "/applications/a_1/withdraw", "{}" },
        { function(d) Api.Card("a_1", d) end, "GET", "/applications/a_1", nil },
        { function(d) Api.Delete(d) end, "POST", "/me/delete", "{}" },
        { function(d) Api.Sync("3f a.1", nil, d) end, "GET", "/sync?cursor=3f%20a.1", nil },
    }
    for i, c in ipairs(calls) do
        c[1](function() end); local r = Mock.requests[i]
        assert(r.method == c[2] and r.path == c[3] and r.body == c[4] and r.headers["X-Noticeboard-Key"] == "k", c[3]); ok(i)
    end
end
-- Controller ruling F12: Http.Reset calls nobody back, so Api.Use must forget a registration in flight.
function T.use_forgets_a_registration_in_flight()
    fresh(nil); local stale = false
    Api.Sync("", nil, function() stale = true end)
    assert(#Mock.requests == 1 and Mock.requests[1].path == "/register")
    Http.Reset()
    Api.Use({ allowed = function() return true end, name = function() return "You" end, key = function() return saved.key end,
              saveKey = function(k, id) saved.key, saved.id = k, id end })
    Api.Close("n_1", function() end)
    assert(#Mock.requests == 2 and Mock.requests[2].path == "/register" and Mock.requests[2].body == '{"name":"You"}')
    ok(2, '{"key":"k9","playerId":"p_9"}')
    assert(Mock.requests[3].path == "/notices/n_1/close" and Mock.requests[3].headers["X-Noticeboard-Key"] == "k9" and not stale)
end
function T.a_call_made_while_the_key_is_replaced_waits_for_the_new_key()
    fresh("old"); Api.Sync("", nil, function() end)
    Mock.answer(Mock.requests[1], { status = 401, data = '{"error":"no_key"}' })
    assert(Mock.requests[2].path == "/register")
    local got; Api.Close("n_1", function(r) got = r end)
    assert(#Mock.requests == 2)
    ok(2, '{"key":"new","playerId":"p_2"}')
    Mock.answer(Mock.requests[3], { status = 204 }); ok(4)
    local closes = 0; for _, r in ipairs(Mock.requests) do if r.path == "/notices/n_1/close" then closes = closes + 1 end end
    assert(closes == 1 and #Mock.requests == 4 and got.ok and Mock.requests[4].headers["X-Noticeboard-Key"] == "new")
end
function T.consent_withdrawn_during_a_registration_saves_no_key_and_sends_nothing()
    fresh("old"); local got, saves = nil, 0
    Api.Use({ allowed = function() return saved.allowed ~= false end, name = function() return "You" end, key = function() return saved.key end,
              saveKey = function(k, id) saves = saves + 1; saved.key = k end })
    Api.Sync("", nil, function(r) got = r end)
    Mock.answer(Mock.requests[1], { status = 401, data = '{"error":"no_key"}' })
    assert(Mock.requests[2].path == "/register"); saved.allowed = false; saved.key = nil
    ok(2, '{"key":"new","playerId":"p_2"}')
    assert(saves == 0 and saved.key == nil and #Mock.requests == 2 and got.error == "consent")
end
function T.no_key_after_consent_was_withdrawn_does_not_register()
    fresh("old"); local got; Api.Sync("", nil, function(r) got = r end)
    saved.allowed = false
    Mock.answer(Mock.requests[1], { status = 401, data = '{"error":"no_key"}' })
    assert(#Mock.requests == 1 and got.error == "consent")
end
return T
