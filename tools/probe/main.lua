-- Noticeboard probe: a throwaway plugin that finds out how the client's HTTP requests behave.
-- Runs eight requests one after another, watches Player.IsAvailable() for a minute (hop world once),
-- and writes a report to PersistentDB under "probe_report". Read it with tools/read-report.py.
local REPORT_KEY, TICK_KEY = "probe_report", "noticeboard-probe"
local WATCH_TICKS, WATCH_EVERY, CANCEL_WAIT = 3000, 25, 100

local say = log or print -- the client's Lua console (log); captured at load so the tests can silence it
local lines = {}
local count = 0          -- logic ticks since loading
local pending = {}       -- { due = tick, run = fn }
local watching = true
local key                -- the key the server gave; never stored in the report

local function save() PersistentDB:Set(REPORT_KEY, table.concat(lines, "\n")) end
local function add(line) lines[#lines + 1] = line; save(); say("[probe] " .. line) end
local function tidy(text) return (tostring(text):gsub("\r\n", " ; "):gsub("[\r\n]", " ; ")) end
local function hideKey(text)
    if key and key ~= "" then
        local at = text:find(key, 1, true)
        while at do
            text = text:sub(1, at - 1) .. "<key>" .. text:sub(at + #key)
            at = text:find(key, at + 5, true)
        end
    end
    return text
end

local function displayName()
    local ok, entity = pcall(Player.GetEntity)
    local name = ok and entity and entity.displayName
    return type(name) == "string" and name or ""
end
local function bytesOf(text)
    local out = {}
    for i = 1, #text do out[i] = string.byte(text, i) end
    return table.concat(out, ",")
end

local function stopWatching()
    watching = false
    Event.Logic.Unsubscribe(TICK_KEY)
end

say("[probe] started: watching for a world hop for the next minute")
local lastAvailable, lastName = Player.IsAvailable(), displayName()
add("player | available=" .. tostring(lastAvailable) .. " name=[" .. lastName .. "] bytes=" .. bytesOf(lastName))

local function onTick(event)
    count = count + 1
    local now = type(event) == "table" and event.logicTick or count
    if count % WATCH_EVERY == 0 and watching then
        local available, name = Player.IsAvailable(), displayName()
        if available ~= lastAvailable or name ~= lastName then
            lastAvailable, lastName = available, name
            add("available | tick=" .. tostring(now) .. " value=" .. tostring(available) .. " name=[" .. name .. "]")
        end
    end
    for i = #pending, 1, -1 do
        if count >= pending[i].due then table.remove(pending, i).run() end
    end
    if watching and count >= WATCH_TICKS then
        add("watch | ended")
        stopWatching()
    end
end
Event.Logic.Subscribe(TICK_KEY, onTick)

local steps, runStep
local function finish(label, request, started)
    local data = hideKey(request.data or "")
    add(string.format("%s | ok=%s failed=%s timedOut=%s code=%s err=%s info=%s ticks=%d bytes=%d data=%s | header=%s",
        label, tostring(request.successful), tostring(request.failed), tostring(request.timedOut),
        tostring(request.responseCode), tostring(request.errorCode), tostring(request.errorInfo),
        count - started, #data, tidy(data:sub(1, 80)), tidy(hideKey(request.header or ""))))
end

steps = {
    { "healthz", "GET", "/healthz" },
    { "board", "GET", "/board" },
    { "nokey", "GET", "/sync" },
    { "postnokey", "POST", "/notices", function() return "{}" end },
    { "register", "POST", "/register", function() return '{"name":"' .. displayName():gsub("\194\160", " ") .. '"}' end,
        function(request) key = (request.data or ""):match('"key":"([^"]+)"') end },
    { "sync200", "GET", function() return "/sync?cursor=" end, nil,
        function(request) steps.cursor = (request.data or ""):match('"cursor":"([^"]+)"') end, true },
    { "sync204", "GET", function() return "/sync?cursor=" .. (steps.cursor or "") end, nil, nil, true },
}

local function lastStep()
    local request
    local ok, err = pcall(function()
        request = HTTPRequest.new(Plugin.urls.noticeboard, "/board")
        request:Get(function() steps.called = true end)
        request:Cancel()
    end)
    if not ok then
        add("cancel | error=" .. tidy(err))
        return add("done | 8 steps")
    end
    pending[#pending + 1] = { due = count + CANCEL_WAIT, run = function()
        add("cancel | callback=" .. tostring(steps.called == true) .. " cancelled=" .. tostring(request.cancelled))
        add("done | 8 steps")
    end }
end

function runStep(n)
    local step = steps[n]
    if not step then return lastStep() end
    local label, method, path, body, after, needsKey = step[1], step[2], step[3], step[4], step[5], step[6]
    if needsKey and not key then
        add(label .. " | skipped")
        return runStep(n + 1)
    end
    local started = count
    local function done(finished)
        if after then after(finished) end
        finish(label, finished, started)
        runStep(n + 1)
    end
    -- Without httpAccess the client may refuse here; report what it says and go on.
    local ok, err = pcall(function()
        local request = HTTPRequest.new(Plugin.urls.noticeboard, type(path) == "function" and path() or path)
        if needsKey then request:AddHeader("X-Noticeboard-Key", key) end
        if method == "POST" then request:Post(body(), done) else request:Get(done) end
    end)
    if not ok then
        add(label .. " | error=" .. tidy(err))
        return runStep(n + 1)
    end
end

-- httpAccess is optional in the manifest so the probe loads without it; the requests wait until it is granted.
local function hasHttp()
    return not Plugin.HasPermission or Plugin.HasPermission(PluginPermissions.httpAccess)
end
if hasHttp() then
    runStep(1)
else
    add("permission | httpAccess=false (waiting: ppe noticeboard-probe httpAccess)")
    -- Checked every 25 ticks rather than by event: a console grant (ppe) may not raise OptionalPermissionChanged.
    -- After 250 ticks (about 5 s) without a grant, try the requests anyway and report what the client does.
    local waited = 0
    local function wait()
        if hasHttp() then
            add("permission | httpAccess=true")
            runStep(1)
        elseif waited >= 250 then
            add("permission | still false after " .. waited .. " ticks; trying the requests anyway")
            runStep(1)
        else
            waited = waited + WATCH_EVERY
            pending[#pending + 1] = { due = count + WATCH_EVERY, run = wait }
        end
    end
    wait()
end

-- Called by the client when the plugin is disabled or the client closes (must be global).
function PluginShutdown()
    stopWatching()
end
