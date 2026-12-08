local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Card, Demo, Theme = require("view/card"), require("data/demo"), require("view/theme")
local function host() return prettyui.SimpleView.new({}, { categoryID = "auto", width = 220, height = 200 }) end
local T = {}
function T.lines()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local t = Fake.texts(h)
    assert(table.concat(t, "|") == "Amascut - 2m|Experienced|Seats 3 / 5|Needs DPS, Any role|World 84 - UK|Starts Now|You qualify", table.concat(t, "|"))
end
function T.verdict_colour()
    local h = host(); Card.Add(h, Demo.notices[5], Demo.me, Demo.now)
    local texts = Fake.find(h, "Text"); assert(texts[#texts].options.colour == Theme.TONE.bad)
end
function T.view_button_opens_the_notice()
    local h, opened = host(), nil; Card.Add(h, Demo.notices[3], Demo.me, Demo.now, function(n) opened = n end)
    Fake.click(h, "View"); assert(opened.id == "n3")
end
function T.no_button_without_a_handler() local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now); assert(#Fake.find(h, "SimpleButton") == 0) end
function T.unknown_boss_and_world_do_not_error()
    local h = host(); Card.Add(h, { id = "x", boss = "mystery", purpose = "learner", seats = {}, world = 999, requirements = {}, postedAt = Demo.now }, Demo.me, Demo.now)
    assert(Fake.has(h, "mystery - 0m") and Fake.has(h, "World 999"))
end
function T.fake_rejects_unknown_methods() local ok = pcall(function() host():AddSpiner() end); assert(not ok) end
function T.view_strings_are_ascii()
    local h = host(); for _, n in ipairs(Demo.notices) do Card.Add(h, n, Demo.me, Demo.now) end
    for _, s in ipairs(Fake.texts(h)) do assert(not s:find("[\128-\255]"), s) end
end
return T
