-- The plugin's log. Errors, and pictures or gear it could not load, go to PersistentDB "ui_report", because
-- the in-game console cannot be copied. The client may only write the database when the plugin is disabled or
-- the client closes.
local UiLog = {}

local REPORT_KEY, MAX_LINES = "ui_report", 200
local lines = {}
local unpackArgs = unpack or table.unpack   -- 5.1 has unpack, 5.4 has table.unpack

function UiLog.Write(text)
    lines[#lines + 1] = "[ui] " .. text
    if #lines > MAX_LINES then table.remove(lines, 1) end
    PersistentDB:Set(REPORT_KEY, table.concat(lines, "\n"))
end

-- Forgets the log, kept and in memory: "Delete everything" removes it with the rest.
function UiLog.Clear()
    lines = {}
    PersistentDB:Delete(REPORT_KEY)
end

local function describe(err)
    if debug and debug.traceback then return debug.traceback(tostring(err), 2) end
    return tostring(err)
end

-- Runs fn(...): an error is printed and logged with its traceback when the client offers one,
-- never raised. Returns whether fn succeeded.
function UiLog.Safely(fn, ...)
    local args = { n = select("#", ...), ... }
    local ok, err = xpcall(function() return fn(unpackArgs(args, 1, args.n)) end, describe)
    if not ok then
        print("[noticeboard] " .. tostring(err))
        UiLog.Write("error " .. tostring(err))
    end
    return ok
end

return UiLog
