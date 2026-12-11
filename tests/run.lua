-- Usage (from repo root): lua tests/run.lua
-- src/ is the plugin root.
package.path = "src/?.lua;tests/?.lua;./?.lua;" .. package.path

local FILES = { "test_bosses", "test_worlds", "test_myworld", "test_stats", "test_account", "test_me", "test_format",
    "test_notice", "test_check", "test_loadout", "test_board", "test_session", "test_art", "test_card", "test_marquee",
    "test_boardview", "test_noticeview", "test_applicationsview", "test_gate", "test_window", "test_groupview",
    "test_gearview", "test_postview", "test_alerts", "test_settingsview", "test_uilog", "test_exportdata", "test_json",
    "test_http", "test_wire", "test_api", "test_errors", "test_actions", "test_news", "test_poll", "test_cheevoprobe",
    "test_achievements", "test_confirm", "test_main" }
if arg and arg[1] then FILES = { arg[1] } end
local KEPT = { mock_api = true, fake_prettyui = true, fixtures = true }
local passed, failed = 0, 0

-- Every file starts with fresh plugin modules: only test files and the helpers stay loaded.
local function clearPluginModules()
    for name in pairs(package.loaded) do
        if not name:find("^test_") and not KEPT[name] and loadfile("src/" .. name .. ".lua") then
            package.loaded[name] = nil
        end
    end
end

local function run(file)
    clearPluginModules()
    package.loaded[file] = nil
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
