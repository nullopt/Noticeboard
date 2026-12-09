local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, BoardView, Theme = require("model/session"), require("view/board"), require("view/theme")
local function build()
    Session.Reset(); local page = prettyui.SimpleView.new({}, { categoryID = "auto" })
    local seen = {}; BoardView.Build(page, { openNotice = function(n) seen.notice = n end, post = function() seen.post = true end })
    return page, seen
end
-- A card is the notice drawn on parchment: the parent of each parchment sprite.
local function cards(page)
    local out = {}
    for _, s in ipairs(Fake.find(page, "Sprite")) do
        if s.sprite == Plugin.resources.parchment and not s.destroyed then out[#out + 1] = s.parent end
    end
    return out
end
local function spriteOfPage(page, image)
    for _, s in ipairs(Fake.find(page, "Sprite")) do if s.sprite == image and not s.destroyed then return s end end
end
local function isCard(node) return node.children[1] ~= nil and node.children[1].sprite == Plugin.resources.parchment end
local T = {}
function T.eight_cards_in_two_rows() local page = build(); assert(#cards(page) == 8) end
function T.best_match_first() local page = build(); assert(Fake.texts(cards(page)[1])[1] == "Croesus") end
function T.filtering_rebuilds_the_grid()
    local page = build(); Fake.choose(page, 1, "vorago")
    assert(#cards(page) == 2); Fake.choose(page, 1, "any"); assert(#cards(page) == 8)
end
function T.part_filled_last_row() local page = build(); Fake.choose(page, 2, "learner"); assert(#cards(page) == 2) end
function T.empty_state()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    assert(#cards(page) == 0 and Fake.has(page, "No notices match these filters."))
end
function T.view_and_post_call_back()
    local page, seen = build(); Fake.click(cards(page)[1], "View"); Fake.click(page, "Post a notice")
    assert(seen.notice.id == "n7" and seen.post)
end
function T.refresh_shows_a_new_notice() local page = build(); Session.Pin(Session.FindNotice("n4")); BoardView.Refresh(); assert(#cards(page) == 9) end
-- PrettyUI never shrinks a row child below its own width (36-container-api.md), so every row must fit the
-- narrowest window. Own widths when none is given: panel 300, combo box 240 (panel.lua, combo_box.lua).
local DEFAULT_WIDTH = { Panel = 300, ComboBox = 240, Container = 0 }
local function ownWidth(node)
    local w = node.options.width or DEFAULT_WIDTH[node.kind]
    assert(w, "give the " .. node.kind .. " in a row an explicit width")
    return w
end
local function insideCard(node)
    node = node.parent
    while node do
        if isCard(node) then return true end
        node = node.parent
    end
    return false
end
-- Board rows only: the rows inside a card share the card's width, which the board row already sets.
function T.rows_fit_the_narrowest_window()
    local page = build(); local limit = require("view/theme").WINDOW.minWidth - 40
    for _, c in ipairs(Fake.find(page, "Container")) do
        if c.options.direction == "row" and not insideCard(c) then
            local total = (c.options.gap or 8) * (#c.children - 1)
            for _, child in ipairs(c.children) do total = total + ownWidth(child) end
            assert(total <= limit, "row needs " .. total .. ", window has " .. limit)
        end
    end
end
function T.cards_share_a_row_equally()
    for _, p in ipairs(cards(build())) do assert(p.options.grow == 1, "cards grow") end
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
-- Roles belong to a boss: the role filter lists the chosen boss's roles, and waits for a boss.
local function roleBox(page) return Fake.find(page, "ComboBox")[3] end
local function labels(box) local out = {}; for i, e in ipairs(box.options.entries) do out[i] = e.label end; return table.concat(out, ",") end
function T.role_filter_waits_for_a_boss()
    local box = roleBox(build()); assert(box.disabled and labels(box) == "Any role", labels(box))
end
function T.role_filter_lists_the_chosen_boss_roles()
    local page = build(); Fake.choose(page, 1, "vorago"); local box = roleBox(page)
    assert(not box.disabled and labels(box) == "Any role,Base tank,Bomb tank,DPS", labels(box))
    Fake.choose(page, 1, "solak"); assert(labels(roleBox(page)) == "Any role,Base tank,DPS", labels(roleBox(page)))
end
function T.changing_boss_clears_the_role()
    local page = build(); Fake.choose(page, 1, "vorago"); Fake.choose(page, 3, "Base tank")
    assert(#cards(page) == 1)                       -- n2 has an open Base tank seat; n6 has none
    Fake.choose(page, 1, "solak"); assert(#cards(page) == 1 and roleBox(page).options.selectedID == 1)
    Fake.choose(page, 1, "any"); assert(roleBox(page).disabled and #cards(page) == 8)
end
function T.empty_message_goes_without_a_trace()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    Fake.choose(page, 2, "any")
    assert(#cards(page) == 1 and not Fake.has(page, "No notices match these filters."))
end
local function cardSaying(page, text)
    for _, p in ipairs(cards(page)) do if Fake.has(p, text) then return p end end
end
function T.my_notice_and_my_party_are_marked()
    local page = build(); Session.Pin(Session.FindNotice("n4")); BoardView.Refresh()
    assert(cardSaying(page, "Your notice") and not cardSaying(page, "Your group"))
    Session.Reset(); Session.OpenParty(Session.Apply("n1", "DPS").id); BoardView.Refresh()
    local mine = cardSaying(page, "Your group"); assert(mine and Fake.has(mine, "Amascut"))
end
-- The notices are pinned to cork: a tiled cork picture behind the grid, inside a dark wood frame.
function T.cork_and_frame_behind_the_grid()
    local page = build(); local cork = spriteOfPage(page, Plugin.resources.cork)
    assert(cork and cork.isTiling and cork.clickthrough and cork.size[3] == 1.0 and cork.size[4] == 1.0)
    local frame = Fake.find(cork.parent, "Rectangle")[1]
    assert(frame.parent == cork.parent and frame.fill == false and frame.outlineThickness == 6 and frame.rgba == Theme.FRAME)
    assert(frame.clickthrough and frame.size[3] == 1.0 and frame.size[4] == 1.0)
end
function T.cork_shows_between_cards()
    local page = build(); local row = cards(page)[1].parent
    assert(row.options.gap == 12 and Theme.CARD_GAP == 12 and row.parent.options.gap == 16 and Theme.ROW_GAP == 16)
end
-- Refreshing rebuilds the cards only: the cork and frame stay, so they do not pile up.
function T.art_is_made_once_per_build()
    local page = build(); BoardView.Refresh(); BoardView.Refresh()
    local corks, frames = 0, 0
    for _, s in ipairs(Fake.find(page, "Sprite")) do if s.sprite == Plugin.resources.cork and not s.destroyed then corks = corks + 1 end end
    for _, r in ipairs(Fake.find(page, "Rectangle")) do if r.outlineThickness and not r.destroyed then frames = frames + 1 end end
    assert(corks == 1 and frames == 1, corks .. " corks, " .. frames .. " frames")
end
function T.empty_state_reads_on_cork()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    for _, t in ipairs(Fake.find(page, "Text")) do
        if t.content == "No notices match these filters." then assert(t.options.colour == Theme.PAPER.text); return end
    end
    error("no empty message")
end
-- Without the cork picture the board still works, in its frame.
function T.board_builds_without_cork()
    local saved = Plugin.resources.cork; Plugin.resources.cork = nil
    local ok, err = pcall(function()
        local page = build(); local frames = 0
        for _, r in ipairs(Fake.find(page, "Rectangle")) do if r.outlineThickness == 6 then frames = frames + 1 end end
        assert(#cards(page) == 8 and frames == 1 and spriteOfPage(page, Plugin.resources.cork) == nil)
    end)
    Plugin.resources.cork = saved; assert(ok, err)
end
return T
