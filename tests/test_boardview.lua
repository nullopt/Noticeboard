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
-- The row a card sits in: each card fills a slot of its own, and the slots share the row.
local function rowOf(card)
    local node = card.parent
    while node.options.direction ~= "row" do
        node = node.parent
    end
    return node
end
function T.cards_share_a_row_equally()
    for _, p in ipairs(cards(build())) do
        for _, slot in ipairs(rowOf(p).children) do
            assert(slot.options.grow == 1, "slots grow")
        end
    end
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
    local page = build()
    local row = rowOf(cards(page)[1])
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
-- The cork has no edge shading: on Beta the strips drew pale and dark bands with a line at their inner edge
-- (2026-12-10), and the owner preferred the plain cork. Only the cork, the shadows and the frame are drawn.
function T.the_cork_has_no_edge_shading()
    -- Even a client that still has the old shading pictures draws none.
    Fixtures.start()
    Plugin.resources.shade_top = { imageResource = true, path = "resources/shade_top.png" }
    Plugin.resources.shade_left = { imageResource = true, path = "resources/shade_left.png" }
    local page = mount(); local cork = spriteOfPage(page, Plugin.resources.cork)
    Plugin.resources.shade_top, Plugin.resources.shade_left = nil, nil
    for _, s in ipairs(cork.parent.children) do   -- the cork's own pictures, not the cards'
        if s.kind == "Sprite" then
            assert(s.sprite == Plugin.resources.cork or s.sprite == Plugin.resources.shadow, "an unexpected picture on the cork")
        end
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
-- Back to front: the cork, the shadows, then the cards.
function T.shadows_lie_between_the_cork_and_the_cards()
    local page = build(); BoardView.Refresh()
    local cork = spriteOfPage(page, Plugin.resources.cork)
    assert(#shadows(page) == 8)
    for _, s in ipairs(shadows(page)) do assert(s.movedToBack and cork.backOrder > s.backOrder) end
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
local function cardOf(page, bossName)
    for _, c in ipairs(cards(page)) do
        for _, t in ipairs(Fake.texts(c)) do if t == bossName then return c end end
    end
end
function T.unchanged_board_is_not_redrawn()
    local page = build()
    local zamorak = cardOf(page, "Zamorak")
    take(Fixtures.board())
    assert(cardOf(page, "Zamorak") == zamorak)
    local board = Fixtures.board()
    board.notices[4].seats[3].taken = true
    take(board)
    assert(cardOf(page, "Zamorak") ~= zamorak and #cards(page) == 8)
end
-- Final review 8: the clock moving redraws no card; each card's age and start are set in place.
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
-- A draw that raises leaves its slot unrecorded, so the next refresh draws that card again.
function T.a_draw_that_fails_is_tried_again()
    local page = build()
    local Card = require("view/card")
    local add = Card.Add
    local board = Fixtures.board()
    board.notices[4].seats[3].taken = true
    Card.Add = function()
        Card.Add = add
        error("draw failed")
    end
    Session.TakeBoard(board)
    assert(not pcall(BoardView.Refresh))
    assert(#cards(page) == 7)
    BoardView.Refresh()
    assert(#cards(page) == 8)
end
-- Every node under `node`, as a set.
local function nodesUnder(node, set)
    set = set or {}
    for _, child in ipairs(node.children) do
        set[child] = true
        nodesUnder(child, set)
    end
    return set
end
-- How many nodes make up `node`, itself included.
local function size(node)
    local total = 1
    for _ in pairs(nodesUnder(node)) do
        total = total + 1
    end
    return total
end
-- The nodes a step makes and the nodes it destroys under the page.
local function churn(page, step)
    local before = nodesUnder(page)
    step()
    local after = nodesUnder(page)
    local made, destroyed = 0, 0
    for node in pairs(after) do
        if not before[node] then made = made + 1 end
    end
    for node in pairs(before) do
        if not after[node] then destroyed = destroyed + 1 end
    end
    return made, destroyed
end
-- The column the board's rows go in: the middle of the cork's inset row.
local function grid(page)
    for _, c in ipairs(spriteOfPage(page, Plugin.resources.cork).parent.children) do
        if c.options.direction == "row" then return c.children[2] end
    end
end
local function rows(page)
    local out = {}
    for _, c in ipairs(grid(page).children) do
        if c.options.direction == "row" then out[#out + 1] = c end
    end
    return out
end
-- What a slot holds: its card in a container of its own, or an empty container.
local function slotContent(page, index)
    local row = rows(page)[math.floor((index - 1) / 4) + 1]
    return row.children[(index - 1) % 4 + 1].children[1]
end
function T.one_seat_change_redraws_one_card()
    local page = build()
    local before = cards(page)
    local oldSize = size(slotContent(page, 8))
    local board = Fixtures.board()
    board.notices[5].seats[1].taken = true   -- n5, the last card
    local made, destroyed = churn(page, function() take(board) end)
    local after = cards(page)
    for i = 1, 7 do
        assert(after[i] == before[i], "card " .. i .. " was redrawn")
    end
    assert(after[8] ~= before[8] and Fake.has(after[8], "6 / 7"))
    local newSize = size(slotContent(page, 8))
    local counts = made .. " made, " .. destroyed .. " destroyed, a card is " .. newSize
    assert(made == newSize and destroyed == oldSize, counts)
end
function T.a_notice_removed_from_the_middle_moves_the_rest_up()
    local page, seen = build()
    local before, rowsBefore = cards(page), rows(page)
    local slotsBefore = { rowsBefore[1].children[1], rowsBefore[2].children[4] }
    local oldSizes = 0
    for i = 3, 8 do
        oldSizes = oldSizes + size(slotContent(page, i))
    end
    Fake.click(before[3], "View")
    local board = Fixtures.board()
    for i, n in ipairs(board.notices) do
        if n.id == seen.notice.id then table.remove(board.notices, i) end
    end
    local made, destroyed = churn(page, function() take(board) end)
    local after, rowsAfter = cards(page), rows(page)
    assert(#after == 7 and after[1] == before[1] and after[2] == before[2])
    for i = 3, 7 do
        assert(after[i] ~= before[i] and Fake.texts(after[i])[1] == Fake.texts(before[i + 1])[1], "card " .. i)
    end
    assert(#rowsAfter == 2 and rowsAfter[1] == rowsBefore[1] and rowsAfter[2] == rowsBefore[2])
    assert(rowsAfter[1].children[1] == slotsBefore[1] and rowsAfter[2].children[4] == slotsBefore[2])
    assert(#slotContent(page, 8).children == 0 and #shadows(page) == 7)
    local newSizes = 0
    for i = 3, 8 do
        newSizes = newSizes + size(slotContent(page, i))
    end
    -- The redrawn slots, and the shadow of the slot left empty.
    assert(made == newSizes and destroyed == oldSizes + 1, made .. " made, " .. destroyed .. " destroyed")
end
function T.a_ninth_notice_adds_a_row_and_its_shadows()
    local page = build()
    local before, rowsBefore = cards(page), rows(page)
    local board = Fixtures.board()
    local extra = Fixtures.board().notices[5]   -- a copy of n5, the last card, sorts after it
    extra.id = "n9"
    board.notices[#board.notices + 1] = extra
    local made, destroyed = churn(page, function() take(board) end)
    local after, rowsAfter = cards(page), rows(page)
    assert(#after == 9 and #shadows(page) == 9)
    for i = 1, 8 do
        assert(after[i] == before[i], "card " .. i .. " was redrawn")
    end
    assert(#rowsAfter == 3 and rowsAfter[1] == rowsBefore[1] and rowsAfter[2] == rowsBefore[2])
    -- The row, its four slots, three of them empty, the card in the fourth and its shadow; nothing goes.
    local row = 1 + 4 + 3 + size(slotContent(page, 9)) + 1
    assert(made == row and destroyed == 0, made .. " made, " .. destroyed .. " destroyed, the row is " .. row)
end
function T.the_board_message_replaces_the_rows()
    local page = build()
    Fake.choose(page, 1, "croesus")
    Fake.choose(page, 2, "speed")
    assert(#rows(page) == 0 and #shadows(page) == 0 and Fake.has(page, "No notices match these filters."))
    Fake.choose(page, 2, "any")
    Fake.choose(page, 1, "any")
    assert(#rows(page) == 2 and #cards(page) == 8 and #shadows(page) == 8)
    assert(not Fake.has(page, "No notices match these filters."))
    -- The message's holder is first in the grid with no gap after it, so while empty it moves no row.
    local message = grid(page).children[1]
    assert(message.options.marginBottom == 0 and #message.children[1].children == 0)
end
return T
