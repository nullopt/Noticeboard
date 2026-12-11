-- One function per server endpoint. This is the single place that enforces "no request before consent"
-- (Delete needs only a key, and a key exists only after the player has accepted once)
-- and that holds the player's key: register on demand, one registration at a time, repeat once on no_key.
-- The key is never logged, printed or put in an error message.
local Http = require("net/http")

local Api = {}

local HEADER = "X-Noticeboard-Key"

local cfg = {
    allowed = function() return false end,
    name = function() return "" end,
    key = function() return nil end,
    saveKey = function() end,
}
local registering = false   -- a POST /register is in flight
local waiting = {}          -- functions(result) waiting for that registration
local generation = 0        -- bumped by Use

function Api.Use(config)
    generation = generation + 1
    registering = false     -- Http.Reset calls nobody back: forget the registration and what waited on it
    waiting = {}
    cfg = {
        allowed = config.allowed or cfg.allowed, name = config.name or cfg.name,
        key = config.key or cfg.key, saveKey = config.saveKey or cfg.saveKey,
    }
end

local function consent() return { ok = false, status = 0, error = "consent" } end

local function currentKey()
    local key = cfg.key()
    if type(key) == "string" and key ~= "" then return key end
    return nil
end

-- Runs resume(result) once a registration has answered; starts one unless one is in flight.
local function register(resume)
    -- The name is sent only with consent.
    if not cfg.allowed() then
        resume(consent())
        return
    end
    waiting[#waiting + 1] = resume
    if registering then return end
    registering = true
    local run = generation
    Http.Send("POST", "/register", { name = cfg.name() }, nil, function(result)
        if run ~= generation then return end
        registering = false
        if result.ok and not cfg.allowed() then
            result = consent()      -- consent was withdrawn meanwhile: keep no key
        elseif result.ok then
            local body = result.body
            if type(body) == "table" and type(body.key) == "string" and body.key ~= "" then
                cfg.saveKey(body.key, body.playerId)
            else
                result = { ok = false, status = result.status, error = "bad_answer" }
            end
        end
        local list = waiting
        waiting = {}
        for _, fn in ipairs(list) do fn(result) end
    end)
end

local function keyed(method, path, body, onDone)
    local function send(retried)
        if not cfg.allowed() then
            onDone(consent())
            return
        end
        local key = currentKey()
        if registering or not key then
            register(function(result)
                if result.ok then send(retried) else onDone(result) end
            end)
            return
        end
        local run = generation
        Http.Send(method, path, body, { [HEADER] = key }, function(result)
            if result.error ~= "no_key" or retried or run ~= generation then
                onDone(result)
                return
            end
            if not registering and currentKey() ~= key then
                send(true)   -- another call has already replaced the key: repeat with the new one
            else
                -- replace the key, or wait for the call already replacing it; then repeat with the new key
                register(function(r) if r.ok then send(true) else onDone(r) end end)
            end
        end)
    end
    send(false)
end

local function encode(text)
    return (tostring(text or ""):gsub("[^A-Za-z0-9._%-]", function(c) return string.format("%%%02X", c:byte()) end))
end

function Api.Board(onDone)
    if not cfg.allowed() then
        onDone(consent())
        return
    end
    Http.Send("GET", "/board", nil, nil, onDone)
end

-- world: the world the player is on, so the group sees who has hopped. The caller sends 0 when it cannot be read;
-- nil leaves it out.
function Api.Sync(cursor, world, onDone)
    local path = "/sync?cursor=" .. encode(cursor)
    if type(world) == "number" then path = path .. "&world=" .. string.format("%d", world) end
    keyed("GET", path, nil, onDone)
end

function Api.Post(input, onDone) keyed("POST", "/notices", input, onDone) end

function Api.Edit(noticeId, input, onDone)
    keyed("POST", "/notices/" .. encode(noticeId) .. "/edit", input, onDone)
end

function Api.Close(noticeId, onDone) keyed("POST", "/notices/" .. encode(noticeId) .. "/close", nil, onDone) end

function Api.Complete(noticeId, onDone)
    keyed("POST", "/notices/" .. encode(noticeId) .. "/complete", nil, onDone)
end

function Api.Apply(noticeId, role, values, onDone)
    keyed("POST", "/notices/" .. encode(noticeId) .. "/apply", { role = role, values = values }, onDone)
end

function Api.Message(noticeId, preset, number, onDone)
    keyed("POST", "/notices/" .. encode(noticeId) .. "/messages", { preset = preset, number = number }, onDone)
end

function Api.Leave(noticeId, onDone) keyed("POST", "/notices/" .. encode(noticeId) .. "/leave", nil, onDone) end

function Api.Remove(noticeId, playerId, onDone)
    keyed("POST", "/notices/" .. encode(noticeId) .. "/remove", { playerId = playerId }, onDone)
end

function Api.Accept(appId, onDone) keyed("POST", "/applications/" .. encode(appId) .. "/accept", nil, onDone) end

function Api.Decline(appId, onDone) keyed("POST", "/applications/" .. encode(appId) .. "/decline", nil, onDone) end

function Api.Withdraw(appId, onDone) keyed("POST", "/applications/" .. encode(appId) .. "/withdraw", nil, onDone) end

function Api.Card(appId, onDone) keyed("GET", "/applications/" .. encode(appId), nil, onDone) end

-- Deletes what the server holds for my key, without asking for consent and never registering: with no key there is
-- nothing to delete.
function Api.Delete(onDone)
    local key = currentKey()
    if not key then
        onDone({ ok = true, status = 0 })
        return
    end
    Http.Send("POST", "/me/delete", nil, { [HEADER] = key }, onDone)
end

return Api
