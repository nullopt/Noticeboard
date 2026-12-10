local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, BoardView, Theme = require("model/session"), require("view/board"), require("view/theme")
local Fixtures = require("fixtures")
local function mount()
    local page = prettyui.SimpleView.new({}, { categoryID = "auto" })
    local seen = {}; BoardView.Build(page, { openNotice = function(n) seen.notice = n end, post = function() seen.post = true end })
    return page, seen
end
local function build() Fixtures.start(); return mount() end
-- A card is a notice drawn on parchment: the card-height parent of a parchment sprite (the empty-state slip is
-- parchment too, but not a card).
local function cards(page)
    local out = {}
    for _, s in ipairs(Fake.find(page, "Sprite")) do
        if s.sprite == Plugin.resources.parchment and not s.destroyed and s.parent.options.height == Theme.CARD_HEIGHT then
            out[#out + 1] = s.parent
        end
    end
    return out
end
local function spriteOfPage(page, image)
    for _, s in ipairs(Fake.find(page, "Sprite")) do if s.sprite == image and not s.destroyed then return s end end
end
local function isCard(node)
    return node.children[1] ~= nil and node.children[1].sprite == Plugin.resources.parchment and node.options.height == Theme.CARD_HEIGHT
end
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
-- A board answer with a ninth notice draws nine cards.
function T.refresh_shows_a_new_notice()
    local page = build()
    local board = Fixtures.board()
    local extra = Fixtures.board().notices[4]; extra.id = "n9"
    board.notices[#board.notices + 1] = extra
    Session.TakeBoard(board); BoardView.Refresh(); assert(#cards(page) == 9)
end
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
    local page = build(); Fixtures.host("n4")
    local board = Fixtures.board(); board.notices[4].id = "n_mine"   -- the board lists my notice under its own ID
    Session.TakeBoard(board); BoardView.Refresh()
    assert(cardSaying(page, "Your notice") and not cardSaying(page, "Your group"))
    Fixtures.start(); Fixtures.member(); BoardView.Refresh()
    local mine = cardSaying(page, "Your group"); assert(mine and Fake.has(mine, "Amascut"))
end
-- My notice, or the group I am in, is the first card whatever its match (n1, the group I join, sorts third).
function T.my_notice_and_my_party_come_first()
    local page = build(); Fixtures.host("n5"); BoardView.Refresh()
    assert(Fake.has(cards(page)[1], "Your notice"))
    Fixtures.start(); Fixtures.member(); BoardView.Refresh()
    assert(Fake.has(cards(page)[1], "Your group"))
end
-- The notices are pinned to cork: a tiled cork picture behind the grid, inside a dark wood frame.
function T.cork_and_frame_behind_the_grid()
    local page = build(); local cork = spriteOfPage(page, Plugin.resources.cork)
    assert(cork and cork.isTiling and cork.clickthrough and cork.size[3] == 1.0 and cork.size[4] == 1.0)
    local frame = Fake.find(cork.parent, "Rectangle")[1]
    assert(frame.parent == cork.parent and frame.fill == false and frame.outlineThickness == 8 and frame.rgba == 0x55351BFF)
    assert(frame.clickthrough and frame.size[3] == 1.0 and frame.size[4] == 1.0)
end
function T.cork_shows_between_cards()
    local page = build(); local row = cards(page)[1].parent
    assert(row.options.gap == 12 and row.parent.options.gap == 16)
end
-- Refreshing rebuilds the cards only: the cork and frame stay, so they do not pile up.
function T.art_is_made_once_per_build()
    local page = build(); BoardView.Refresh(); BoardView.Refresh()
    local corks, frames = 0, 0
    for _, s in ipairs(Fake.find(page, "Sprite")) do if s.sprite == Plugin.resources.cork and not s.destroyed then corks = corks + 1 end end
    for _, r in ipairs(Fake.find(page, "Rectangle")) do if r.outlineThickness and not r.destroyed then frames = frames + 1 end end
    assert(corks == 1 and frames == 1, corks .. " corks, " .. frames .. " frames")
end
-- No ink colour reaches WCAG AA contrast on the speckled cork, so the message is written on a parchment slip.
function T.empty_state_is_written_on_parchment()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    for _, t in ipairs(Fake.find(page, "Text")) do
        if t.content == "No notices match these filters." then
            assert(t.options.colour == Theme.PAPER.text and t.options.shadowed == false)
            local node, slip = t.parent, nil
            while node and not slip do
                if node.children[1] and node.children[1].sprite == Plugin.resources.parchment then slip = node end
                node = node.parent
            end
            assert(slip, "no parchment behind the message")
            return
        end
    end
    error("no empty message")
end
-- Without the cork picture the board still works, in its frame.
function T.board_builds_without_cork()
    Fixtures.start()   -- installs the game's globals again, so the cork goes after it
    local saved = Plugin.resources.cork; Plugin.resources.cork = nil
    local ok, err = pcall(function()
        local page = mount(); local frames = 0
        for _, r in ipairs(Fake.find(page, "Rectangle")) do if r.outlineThickness == 8 then frames = frames + 1 end end
        assert(#cards(page) == 8 and frames == 1 and spriteOfPage(page, Plugin.resources.cork) == nil)
    end)
    Plugin.resources.cork = saved; assert(ok, err)
end
-- As in the mockup (an inset shadow 30 units deep): the cork darkens toward the frame. Four strips of fixed
-- depth, so the shading stays the same however many rows the board grows to. Over the cork, under the notes.
function T.cork_darkens_toward_the_frame()
    local page = build(); local cork = spriteOfPage(page, Plugin.resources.cork)
    local strips = {}
    for _, s in ipairs(Fake.find(cork.parent, "Sprite")) do
        if s.sprite == Plugin.resources.shade_top or s.sprite == Plugin.resources.shade_left then strips[#strips + 1] = s end
    end
    assert(#strips == 4, #strips .. " strips")
    local top, bottom, left, right = strips[1], strips[2], strips[3], strips[4]
    assert(top.sprite == Plugin.resources.shade_top and top.size[2] == 32 and top.size[3] == 1.0 and not top.isFlippedVertical)
    assert(bottom.sprite == Plugin.resources.shade_top and bottom.isFlippedVertical and bottom.pos[2] == -32 and bottom.pos[4] == 1.0)
    assert(left.sprite == Plugin.resources.shade_left and left.size[1] == 32 and left.size[4] == 1.0 and not left.isFlippedHorizontally)
    assert(right.sprite == Plugin.resources.shade_left and right.isFlippedHorizontally and right.pos[1] == -32 and right.pos[3] == 1.0)
    for _, s in ipairs(strips) do
        assert(s.clickthrough and s.movedToBack and cork.backOrder > s.backOrder, "the cork goes behind the shading")
    end
end
-- The mockup's padding inside its 8-unit frame: 12 at the sides and bottom, 16 at the top.
function T.cork_padding_matches_the_mockup()
    local cork = spriteOfPage(build(), Plugin.resources.cork).parent
    local row, last
    for _, c in ipairs(cork.children) do
        if c.kind == "Container" then last = c end
        if c.options.direction == "row" then row = c end
    end
    assert(row.options.marginTop == 24 and row.children[1].options.width == 20 and row.children[3].options.width == 20)
    assert(last.options.height == 20)
end
-- Each card casts the mockup's drop shadow (0 6px 12px) onto the cork, into the gaps around it. The cork lays
-- the shadows out itself (a card clips what it holds): a picture 12 units bigger than the card on every side,
-- 6 lower, anchored to quarters of the cork's width so it follows the cards when the window is resized.
local function shadows(page)
    local out = {}
    for _, s in ipairs(Fake.find(page, "Sprite")) do
        if s.sprite == Plugin.resources.shadow and not s.destroyed then out[#out + 1] = s end
    end
    return out
end
function T.each_card_casts_a_shadow_onto_the_board()
    local page = build(); local list = shadows(page)
    local cork = spriteOfPage(page, Plugin.resources.cork).parent
    assert(#list == 8 and list[1].parent == cork and list[1].clickthrough)
    -- Card 1 (column 0, row 0): the card is at x 20 + 0, y 24, a quarter of (cork width - 40 - 3 x 12) wide.
    local p, s = list[1].pos, list[1].size
    assert(p[1] == 20 - 12 and p[2] == 24 - 12 + 6 and p[3] == 0 and s[1] == -10 - 9 + 24 and s[2] == 236 + 24 and s[3] == 0.25, table.concat(p, ",") .. " / " .. table.concat(s, ","))
    -- Card 6 (column 1, row 1).
    p = list[6].pos
    assert(p[1] == 20 - 10 + 3 - 12 and p[2] == 24 + 252 - 12 + 6 and p[3] == 0.25, table.concat(p, ","))
end
function T.shadows_follow_the_filter()
    local page = build(); Fake.choose(page, 1, "vorago"); assert(#shadows(page) == 2)
    BoardView.Refresh(); BoardView.Refresh(); assert(#shadows(page) == 2)
end
-- Back to front: the cork, its edge shading, the shadows, then the cards.
function T.shadows_lie_between_the_cork_and_the_cards()
    local page = build(); BoardView.Refresh()
    local cork = spriteOfPage(page, Plugin.resources.cork)
    local shade = spriteOfPage(page, Plugin.resources.shade_top)
    assert(#shadows(page) == 8)
    for _, s in ipairs(shadows(page)) do
        assert(s.movedToBack and shade.backOrder > s.backOrder and cork.backOrder > shade.backOrder)
    end
end
local Json = require("net/json")
-- A board answer of n copies of n4, with the IDs x1..xn.
local function bigBoard(n)
    local board, list = Fixtures.board(), {}
    for i = 1, n do local copy = {}; for k, v in pairs(board.notices[4]) do copy[k] = v end; copy.id = "x" .. i; list[i] = copy end
    board.notices, board.total = Json.Array(list), n; return board
end
local function take(board) Session.TakeBoard(board); BoardView.Refresh() end
function T.draws_at_most_24_cards()
    local page = build(); take(bigBoard(300)); assert(#cards(page) == 24 and Fake.has(page, "Showing 24 of 300"))
    take(bigBoard(10)); assert(#cards(page) == 10 and not Fake.has(page, "Showing 24 of 300"))
end
function T.unchanged_board_is_not_redrawn()
    local page = build(); local first = cards(page)[1]; take(Fixtures.board()); assert(cards(page)[1] == first)
    local board = Fixtures.board(); board.notices[4].seats[3].taken = true; take(board); assert(cards(page)[1] ~= first and #cards(page) == 8)
end
-- Final review 8: the clock moving redraws no card; each card's age and start are set in place.
local function cardOf(page, bossName)
    for _, c in ipairs(cards(page)) do
        for _, t in ipairs(Fake.texts(c)) do if t == bossName then return c end end
    end
end
function T.ages_and_starts_move_in_place()
    local page = build(); local before = cards(page); local croesus, solak = cardOf(page, "Croesus"), cardOf(page, "Solak")
    assert(Fake.has(croesus, "20m") and not Fake.has(solak, "Now"))   -- Solak starts four minutes from now
    local board = Fixtures.board(); board.now = board.now + 5; take(board)
    local after = cards(page); assert(#after == #before); for i = 1, #before do assert(after[i] == before[i]) end
    assert(Fake.has(croesus, "25m") and not Fake.has(croesus, "20m") and Fake.has(solak, "Now"))
    board = Fixtures.board(); board.now = board.now + 60; take(board); assert(Fake.has(croesus, "1h") and cards(page)[1] == before[1])
end
-- Final review 2: only what the cards show redraws them. A notice beyond the 24 shown, or hidden by the filters,
-- comes and goes without a card being made; the count line redraws on its own.
local function same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end
function T.a_notice_beyond_the_cards_shown_redraws_no_card()
    local page = build(); local board = bigBoard(300); take(board); local before = cards(page)
    table.remove(board.notices, 200); board.total = 299; take(board)
    assert(same(cards(page), before) and Fake.has(page, "Showing 24 of 299") and not Fake.has(page, "Showing 24 of 300"))
end
function T.a_notice_the_filters_hide_redraws_no_card()
    local page = build(); Fake.choose(page, 1, "vorago"); local before = cards(page); assert(#before == 2)
    local board = Fixtures.board(); local extra = Fixtures.board().notices[4]; extra.id = "n9"; board.notices[#board.notices + 1] = extra
    take(board); assert(same(cards(page), before))
    Fake.choose(page, 1, "any"); assert(#cards(page) == 9)
end
function T.the_empty_message_still_follows_the_board()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed"); assert(Fake.has(page, "No notices match these filters."))
    local none = Fixtures.board(); none.notices, none.total = Json.Array({}), 0; take(none)
    assert(Fake.has(page, "The board is empty. Post the first notice.") and not Fake.has(page, "No notices match these filters."))
end
function T.refresh_asks_the_poll_loop()
    local page = build(); local asked, Poll = 0, require("model/poll"); local real = Poll.RefreshBoard
    Poll.RefreshBoard = function() asked = asked + 1 end; Fake.click(page, "Refresh"); Poll.RefreshBoard = real; assert(asked == 1)
end
function T.the_countdown_reads_well()
    assert(BoardView.CountdownText(12) == "Refreshing in 12s" and BoardView.CountdownText(0) == "Refreshing..." and BoardView.CountdownText(nil) == "")
end
function T.the_countdown_touches_nothing_else()
    local page = build(); local first, sprites = cards(page)[1], #Fake.find(page, "Sprite")
    BoardView.SetCountdown(12); BoardView.SetCountdown(11)
    assert(Fake.has(page, "Refreshing in 11s") and not Fake.has(page, "Refreshing in 12s"))
    BoardView.SetCountdown(nil)
    assert(not Fake.has(page, "Refreshing in 11s") and not Fake.has(page, "Refreshing in 12s"))
    assert(cards(page)[1] == first and #Fake.find(page, "Sprite") == sprites)
end
function T.an_empty_board_says_which_kind_of_empty()
    local page = build(); Session.Reset(); BoardView.Refresh(); assert(Fake.has(page, "Loading the board..."))
    local none = Fixtures.board(); none.notices, none.total = Json.Array({}), 0; take(none)
    assert(Fake.has(page, "The board is empty. Post the first notice."))
end
function T.my_own_notice_is_marked()
    local page = build(); Fixtures.host(); local board = Fixtures.board(); board.notices[1].id = "n_mine"; take(board); assert(Fake.has(page, "Your notice"))
end
-- /board is cached for up to 10 s, so the board puts my own notice (from the sync) right.
local function mineOnBoard(board)
    local n = board.notices[1]; n.id, n.host = "n_mine", { id = "p_me", name = "You" }; return board
end
local function mineCards(page)
    local out = {}
    for _, c in ipairs(cards(page)) do if Fake.has(c, "Your notice") then out[#out + 1] = c end end
    return out
end
function T.my_notice_shows_after_pin_though_the_board_lacks_it()
    local page = build(); assert(#cards(page) == 8 and #mineCards(page) == 0)
    Fixtures.host(); BoardView.Refresh()
    assert(#cards(page) == 9 and #mineCards(page) == 1)
    take(mineOnBoard(Fixtures.board()))   -- /board catches up: still one card for it
    assert(#cards(page) == 8 and #mineCards(page) == 1)
end
function T.my_notice_shows_its_edit_while_the_board_is_stale()
    local page = build(); take(mineOnBoard(Fixtures.board())); Fixtures.host()
    local sync = Fixtures.hostSync(); sync.notice.version, sync.notice.world = 2, 68
    Session.TakeSync(sync); BoardView.Refresh()
    local mine = mineCards(page); assert(#mine == 1 and #cards(page) == 8)
    assert(Fake.has(mine[1], require("model/worlds").ShortLabel(68)))
end
function T.my_notice_goes_when_taken_down_though_the_board_still_lists_it()
    local page = build(); Fixtures.host(); take(mineOnBoard(Fixtures.board()))
    assert(#mineCards(page) == 1)
    local sync = Fixtures.sync({}); sync.notice = nil; Session.TakeSync(sync); BoardView.Refresh()
    assert(#mineCards(page) == 0 and #cards(page) == 7)
end
function T.my_notice_counts_in_the_cap()
    local page = build(); take(bigBoard(24)); Fixtures.host(); BoardView.Refresh()
    assert(#cards(page) == 24 and Fake.has(page, "Showing 24 of 25"))
end
return T
