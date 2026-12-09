-- Fake game API globals: ui, id, config, Event, log.
local Mock = { subscribers = {}, db = {} }

local function selfNamed()
    return setmetatable({}, { __index = function(_, key) return key end })
end

local function eventFor(name)
    return {
        Subscribe = function(key, fn)
            Mock.subscribers[name] = Mock.subscribers[name] or {}
            Mock.subscribers[name][key] = fn
        end,
        Unsubscribe = function(key)
            if Mock.subscribers[name] then Mock.subscribers[name][key] = nil end
        end,
    }
end

local function deepCopy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for k, v in pairs(value) do copy[deepCopy(k)] = deepCopy(v) end
    return copy
end

local Request = {}
Request.__index = Request

local function start(request, method, body, callback)
    if request.active then error("request is already active", 3) end
    request.method, request.body, request.callback, request.active = method, body, callback, true
end
function Request:AddHeader(key, value) self.headers[key] = value end
function Request:Get(callback) start(self, "GET", nil, callback) end
function Request:Post(data, callback) start(self, "POST", data, callback) end
-- Cancel calls nobody; a test may still answer the request, to play a client that calls back anyway.
function Request:Cancel() self.active, self.cancelled = false, true end

local function complete(request, fields)
    request.active, request.finished = false, true
    for k, v in pairs(fields) do request[k] = v end
    if request.callback then request.callback(request) end
end

-- reply = { status = 200, data = "", header = "" }
function Mock.answer(request, reply)
    complete(request, { successful = true, failed = false, timedOut = false, responseCode = reply.status,
        data = reply.data or "", header = reply.header or "" })
end

-- The same answer, flagged as the client might flag a 4xx.
function Mock.answerAsFailure(request, reply)
    complete(request, { successful = false, failed = true, timedOut = false, responseCode = reply.status,
        data = reply.data or "", header = reply.header or "" })
end

-- No answer: { timedOut = true } or { errorCode = 7, errorInfo = "..." }.
function Mock.fail(request, reason)
    complete(request, { successful = false, failed = not reason.timedOut, timedOut = reason.timedOut or false,
        responseCode = 0, data = "", errorCode = reason.errorCode or 0, errorInfo = reason.errorInfo or "" })
end

function Mock.install()
    Mock.subscribers = {}
    -- The friends list's title label, "World <n>", or nil when its interface is not loaded.
    Mock.friendsWorld = "World 84"
    local function getComponent(_, interfaceID, staticID)
        if staticID == nil then return { width = 1920, height = 1080 } end   -- a combined component ID
        if interfaceID == "FRIENDS2" and staticID == 3 and Mock.friendsWorld then
            return { type = "LABEL", content = Mock.friendsWorld }
        end
    end
    ui = { Interfaces = { GetComponent = getComponent }, AlignMode = selfNamed(), Rectangle = { name = "Rectangle" }, Sprite = { name = "Sprite" }, Model = { name = "Model" }, Text = { name = "Text" }, Margin = { new = function(...) return { ... } end },
           ModelType = selfNamed(), ComponentType = selfNamed() }
    id = { Component = selfNamed(), Interface = selfNamed(), Sprite = selfNamed(), Font = selfNamed() }
    config = { Obj = { FromID = function(n) return { id = n, name = "obj " .. n } end }, Inv = selfNamed() }
    -- Inventories by config name ("INV", "WORN"); fill with Mock.setInv.
    Mock.invs = {}
    Inventory = { Find = function(cfg) return Mock.invs[cfg] end }
    -- Player variables by name (var.VarPlayer.<NAME>.value); a name not listed is a variable the client lacks.
    -- These start as the kill counts, best time and points of the demo player: Amascut 1,034 kills (all on
    -- enrage) with a best of 487 ticks (4:52), and a combat score of 1,840.
    Mock.vars = {
        BSLAY_KILLS_AMASCUT_BOSS = 0, BSLAY_KILLS_AMASCUT_BOSS_HARDMODE = 1034,
        BOSS_INSTANCE_SCORES_AMASCUT_BOSS = 487, BOSS_INSTANCE_SCORES_AMASCUT_BOSS_HARD = 487,
        BSLAY_KILLS_VORAGO = 140, BSLAY_KILLS_SOLAK = 12, BSLAY_KILLS_EGWD_ZAMORAK_BOSS = 0, BSLAY_KILLS_NEX2 = 3,
        BSLAY_KILLS_EGWD_BIK_BOSS = 40, BSLAY_KILLS_RAID_REBIRTH1_SLAYER_MASTER_BOSS = 18,
        COMBAT_MASTERY_COMBATSCORE = 1840,
    }
    var = { VarPlayer = setmetatable({}, { __index = function(_, name)
        if Mock.vars[name] ~= nil then return { value = Mock.vars[name] } end
    end }) }
    -- The logged-in player, or nil for logged out. A level not listed is 1. These start as the demo player's.
    Mock.player = { name = "You", levels = { NECROMANCY = 99, PRAYER = 99, DEFENCE = 99, MAGIC = 99, RANGED = 120 } }
    SkillType = selfNamed()
    Player = {
        IsAvailable = function() return Mock.player ~= nil end,
        GetLevelUncapped = function(skill) return Mock.player.levels[skill] or 1 end,
    }
    local events = {}
    Event = setmetatable({}, { __index = function(_, name)
        events[name] = events[name] or eventFor(name)
        return events[name]
    end })
    log = function() end
    Vector3 = { new = function(x, y, z) return { x = x, y = y, z = z } end }
    -- Plugin.resources mirrors src/resources: files are keyed by name without extension.
    local resources = {}
    for _, b in ipairs({ "amascut", "vorago", "solak", "zamorak", "aod", "croesus", "sanctum" }) do
        resources["boss_" .. b] = { imageResource = true, path = "resources/boss_" .. b .. ".png" }
    end
    for _, name in ipairs({ "parchment", "cork", "pin", "shade_top", "shade_left", "shadow" }) do
        resources[name] = { imageResource = true, path = "resources/" .. name .. ".png" }
    end
    Plugin = { resources = resources, urls = { noticeboard = "https://noticeboard.nullopt.com" } }
    Mock.db = {}
    PersistentDB = {}
    -- The real database stores a copy and hands back a copy.
    function PersistentDB:Set(key, value) Mock.db[key] = deepCopy(value) return true end
    function PersistentDB:Get(key) return deepCopy(Mock.db[key]) end
    function PersistentDB:Delete(key) Mock.db[key] = nil return true end
    -- HTTP: every request made, in order. Answer them with Mock.answer, Mock.answerAsFailure, Mock.fail.
    Mock.requests = {}
    HTTPRequest = {
        new = function(base, path)
            local request = setmetatable({ base = base, path = path, headers = {}, active = false, finished = false,
                successful = false, failed = false, timedOut = false, responseCode = 0, errorCode = 0,
                errorInfo = "", data = "", header = "" }, Request)
            Mock.requests[#Mock.requests + 1] = request
            return request
        end,
    }
    -- The player: nil means logged out.
    Mock.player = { name = "You", levels = {} }
    Player = {
        IsAvailable = function() return Mock.player ~= nil end,
        GetEntity = function() return Mock.player and { displayName = Mock.player.name } end,
        GetLevelUncapped = function(skill) return Mock.player and Mock.player.levels[skill] or 1 end,
    }
    SkillType = selfNamed()
    return Mock
end

-- items: { [slot] = { objectId, count } }; other slots up to slotCount are empty (GetSlot returns nil).
function Mock.setInv(name, items, slotCount)
    local slots = {}
    for i, it in pairs(items) do slots[i] = { obj = { id = it[1] }, count = it[2] } end
    Mock.invs[name] = { isValid = true, slotCount = slotCount, GetSlot = function(_, i) return slots[i] end }
end

function Mock.fire(eventName, payload)
    for _, fn in pairs(Mock.subscribers[eventName] or {}) do fn(payload) end
end

return Mock
