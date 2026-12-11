-- One HTTP request at a time, in the order sent, with a short queue and one result shape.
-- result = { ok, status, body, error, field, retryAfter }
local Json = require("net/json")
local UiLog = require("view/uilog")

local Http = {}
Http.GIVE_UP = 1500   -- logic ticks (30 seconds)
local MAX_WAITING = 8

local queue = {}         -- entries waiting, oldest first
local current            -- the entry in flight
local finishing = false  -- an onDone is running; the next request starts after it
local generation = 0     -- bumped by Reset
local KEY = "noticeboard-http"

local function callDone(entry, result)
    UiLog.Safely(entry.onDone, result)
end

local function networkError() return { ok = false, status = 0, error = "network" } end

-- The popup says only that Noticeboard could not be reached; the client's console says why. Never the key or a body.
local function logFailure(entry, why)
    if type(log) == "function" then
        log("[noticeboard] " .. entry.method .. " " .. entry.path .. " failed: " .. why)
    end
end

local function classify(request)
    local code = tonumber(request.responseCode)
    if request.timedOut or not code or code < 100 then return networkError() end
    local data = request.data or ""
    local decoded
    if data ~= "" then
        local value = Json.Decode(data)
        if type(value) == "table" then decoded = value end
    end
    if code >= 200 and code <= 299 then
        if data == "" then return { ok = true, status = code } end
        if decoded then return { ok = true, status = code, body = decoded } end
        return { ok = false, status = code, error = "bad_answer" }
    end
    local result = { ok = false, status = code, error = "bad_answer" }
    if decoded and type(decoded.error) == "string" then
        local field = decoded.field
        if type(field) ~= "string" then field = nil end
        result.error, result.field = decoded.error, field
    end
    -- Read whatever the body: a 429 from something in front of the server may not be the server's JSON.
    local retry = (request.header or ""):lower():match("retry%-after:%s*(%d+)")
    if retry then result.retryAfter = tonumber(retry) end
    return result
end

local pump

local function finish(entry, result)
    current = nil
    finishing = true
    local before = generation
    callDone(entry, result)
    if generation == before then
        finishing = false
        pump()
    end
end

-- Gives up on the request in flight once it has waited longer than GIVE_UP. The clock starts at the first tick after
-- the request is sent.
local function giveUpWhenLate(event)
    local logicTick = event.logicTick
    local entry = current
    if not entry then return end
    if not entry.startTick then
        entry.startTick = logicTick
        return
    end
    if logicTick - entry.startTick > Http.GIVE_UP then
        logFailure(entry, "no answer in 30 seconds")
        current = nil   -- let go first: a callback fired by Cancel is dropped
        if entry.request then pcall(entry.request.Cancel, entry.request) end
        finish(entry, networkError())
    end
end

local function start(entry)
    current = entry
    Event.Logic.Subscribe(KEY, giveUpWhenLate)
    local ok, err = pcall(function()
        local request = HTTPRequest.new(Plugin.urls.noticeboard, entry.path)
        entry.request = request
        for key, value in pairs(entry.headers or {}) do request:AddHeader(key, value) end
        local function onAnswer(answered)
            if current ~= entry then return end   -- let go: dropped
            local result = classify(answered)
            if result.error == "network" then
                logFailure(entry, string.format("timedOut=%s code=%s err=%s info=%s", tostring(answered.timedOut),
                    tostring(answered.responseCode), tostring(answered.errorCode), tostring(answered.errorInfo)))
            end
            finish(entry, result)
        end
        if entry.method == "POST" then
            request:Post(Json.Encode(entry.body or {}), onAnswer)
        else
            request:Get(onAnswer)
        end
    end)
    if not ok and current == entry then
        logFailure(entry, tostring(err))
        current = nil   -- let go first: a callback fired by Cancel is dropped
        if entry.request then pcall(entry.request.Cancel, entry.request) end
        finish(entry, networkError())
    end
end

pump = function()
    if current or finishing then return end
    local entry = table.remove(queue, 1)
    if entry then
        start(entry)
    else
        Event.Logic.Unsubscribe(KEY)
    end
end

function Http.Send(method, path, body, headers, onDone)
    if (current or finishing) and #queue >= MAX_WAITING then
        callDone({ onDone = onDone }, { ok = false, status = 0, error = "busy" })
        return
    end
    queue[#queue + 1] = { method = method, path = path, body = body, headers = headers, onDone = onDone }
    pump()
end

function Http.Busy() return current ~= nil or #queue > 0 end

function Http.Reset()
    generation = generation + 1
    Event.Logic.Unsubscribe(KEY)
    finishing = false
    local entry = current
    current = nil
    queue = {}
    if entry and entry.request then pcall(entry.request.Cancel, entry.request) end
end

return Http
