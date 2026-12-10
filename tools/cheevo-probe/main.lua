-- Noticeboard achievement probe: a throwaway plugin that finds out how the game groups achievements.
-- Reads every achievement config (ID 1 to MAX_ID, BATCH per logic tick so the game does not stall)
-- and saves one line per achievement to PersistentDB under "cheevo_1", "cheevo_2", ... (ROWS_PER_KEY
-- lines each), plus "cheevo_categories" (each category ID seen, its name, and how many use it) and
-- "cheevo_done". Read them with: python tools/read-report.py cheevo_1 "Noticeboard achievement probe"
-- Line format: id|category|subCategory|progress|name   (progress -2 = complete, -1 = locked, 0 = ready)
local TICK_KEY, MAX_ID, BATCH, ROWS_PER_KEY = "noticeboard-cheevo-probe", 5200, 100, 500

local rows, categories, counts = {}, {}, {}
local nextID, missing = 1, 0

local function categoryName(n)
    if n == nil or n < 0 then return "-" end
    local ok, name = pcall(id.Category.FromID, n)
    return ok and tostring(name) or "?"
end

local function count(n)
    if n and n >= 0 then
        if not counts[n] then categories[#categories + 1] = n end
        counts[n] = (counts[n] or 0) + 1
    end
end

local function readOne(n)
    local ok, cfg = pcall(config.Achievement.FromID, n)
    if not ok or cfg == nil then missing = missing + 1 return end
    local okFields, line = pcall(function()
        count(cfg.category); count(cfg.subCategory)
        return table.concat({ n, cfg.category, cfg.subCategory, cfg.progress,
            (tostring(cfg.name):gsub("[|\r\n]", " ")) }, "|")
    end)
    rows[#rows + 1] = okFields and line or (n .. "|error|" .. tostring(line))
end

local function save()
    local key = 0
    for first = 1, #rows, ROWS_PER_KEY do
        key = key + 1
        PersistentDB:Set("cheevo_" .. key, table.concat(rows, "\n", first, math.min(first + ROWS_PER_KEY - 1, #rows)))
    end
    table.sort(categories)
    local lines = {}
    for i, n in ipairs(categories) do lines[i] = n .. "|" .. categoryName(n) .. "|" .. counts[n] end
    PersistentDB:Set("cheevo_categories", table.concat(lines, "\n"))
    PersistentDB:Set("cheevo_done", string.format("rows=%d missing=%d keys=%d", #rows, missing, key))
end

local function onTick()
    local last = math.min(nextID + BATCH - 1, MAX_ID)
    for n = nextID, last do readOne(n) end
    nextID = last + 1
    if nextID > MAX_ID then
        Event.Logic.Unsubscribe(TICK_KEY)
        save()
    end
end
Event.Logic.Subscribe(TICK_KEY, onTick)

-- Called by the client when the plugin is disabled or the client closes (must be global).
function PluginShutdown()
    Event.Logic.Unsubscribe(TICK_KEY)
end
