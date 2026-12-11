-- Usage (from repo root): lua tests/run.lua
-- src/ is the plugin root.
package.path = "src/?.lua;tests/?.lua;./?.lua;" .. package.path

-- test_groupview leaves a change listener behind that redraws My group on every change, so the window tests run before it.
local FILES = { "test_bosses", "test_worlds", "test_myworld", "test_stats", "test_account", "test_me","test_format", "test_notice", "test_check", "test_loadout","test_board", "test_session", "test_art", "test_card", "test_marquee", "test_boardview", "test_noticeview", "test_applicationsview", "test_gate", "test_window", "test_groupview", "test_gearview","test_postview", "test_alerts", "test_settingsview", "test_uilog", "test_exportdata", "test_json", "test_http", "test_wire", "test_api", "test_errors", "test_actions", "test_news", "test_poll", "test_cheevoprobe", "test_achievements", "test_confirm",
                "test_main" }
local passed, failed = 0, 0

local function run(file)
    local ok, suite = pcall(require, file)
    if not ok then
        failed = failed + 1
        print("FAIL " .. file .. " (load): " .. tostring(suite))
        return
    end
    local names = {}
    for name in pairs(suite) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local ok2, err = pcall(suite[name])
        if ok2 then
            passed = passed + 1
            print("PASS " .. file .. "." .. name)
        else
            failed = failed + 1
            print("FAIL " .. file .. "." .. name .. ": " .. tostring(err))
        end
    end
end

for _, file in ipairs(FILES) do
    run(file)
end

print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
