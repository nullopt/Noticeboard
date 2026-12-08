local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, BoardView = require("model/session"), require("view/board")
local function build()
    Session.Reset(); local page = prettyui.SimpleView.new({}, { categoryID = "auto" })
    local seen = {}; BoardView.Build(page, { openNotice = function(n) seen.notice = n end, post = function() seen.post = true end })
    return page, seen
end
local T = {}
function T.eight_cards_in_two_rows() local page = build(); assert(#Fake.find(page, "Panel") == 8) end
function T.best_match_first() local page = build(); assert(Fake.texts(Fake.find(page, "Panel")[1])[1] == "Amascut - 2m") end
function T.filtering_rebuilds_the_grid()
    local page = build(); Fake.choose(page, 1, "vorago")
    assert(#Fake.find(page, "Panel") == 2); Fake.choose(page, 1, "any"); assert(#Fake.find(page, "Panel") == 8)
end
function T.part_filled_last_row() local page = build(); Fake.choose(page, 2, "learner"); assert(#Fake.find(page, "Panel") == 2) end
function T.empty_state()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    assert(#Fake.find(page, "Panel") == 0 and Fake.has(page, "No notices match these filters."))
end
function T.view_and_post_call_back()
    local page, seen = build(); Fake.click(Fake.find(page, "Panel")[1], "View"); Fake.click(page, "Post a notice")
    assert(seen.notice.id == "n1" and seen.post)
end
function T.refresh_shows_a_new_notice() local page = build(); Session.Pin(Session.FindNotice("n4")); BoardView.Refresh(); assert(#Fake.find(page, "Panel") == 9) end
-- PrettyUI never shrinks a row child below its own width (36-container-api.md), so every row must fit the
-- narrowest window. Own widths when none is given: panel 300, combo box 240 (panel.lua, combo_box.lua).
local DEFAULT_WIDTH = { Panel = 300, ComboBox = 240, Container = 0 }
local function ownWidth(node)
    local w = node.options.width or DEFAULT_WIDTH[node.kind]
    assert(w, "give the " .. node.kind .. " in a row an explicit width")
    return w
end
function T.rows_fit_the_narrowest_window()
    local page = build(); local limit = require("view/theme").WINDOW.minWidth - 40
    for _, c in ipairs(Fake.find(page, "Container")) do
        if c.options.direction == "row" then
            local total = 8 * (#c.children - 1)
            for _, child in ipairs(c.children) do total = total + ownWidth(child) end
            assert(total <= limit, "row needs " .. total .. ", window has " .. limit)
        end
    end
end
function T.cards_share_a_row_equally()
    for _, p in ipairs(Fake.find(build(), "Panel")) do assert(p.options.grow == 1, "card panels grow") end
end
-- The native combo box sorts by label; entries with an `order` keep it (17-field-controls-api.md).
function T.all_and_any_stay_first()
    local firsts = {}
    for i, c in ipairs(Fake.find(build(), "ComboBox")) do
        for j, e in ipairs(c.options.entries) do assert(e.order == j, "combo " .. i .. " entry " .. j .. " has no order") end
        firsts[i] = c.options.entries[1].label
    end
    assert(table.concat(firsts, ",") == "All bosses,Any purpose,Any role,Any region", table.concat(firsts, ","))
end
-- An ordered combo box is built at its own width, then grows. A label wider than its text area at that
-- moment is scrolled to its end and stays clipped ("ny purpose" on Beta). Text area = width - 24 (arrow)
-- - 12 (margins); Museo Sans 15pt is about 8 units a character.
function T.starting_label_fits_the_starting_width()
    for _, c in ipairs(Fake.find(build(), "ComboBox")) do
        local label = c.options.entries[c.options.selectedID].label
        assert(c.options.width - 36 >= 8 * #label, label .. " does not fit width " .. c.options.width)
    end
end
return T
