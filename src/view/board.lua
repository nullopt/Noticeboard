-- Screen 1: the board. Filters along the top, notices four to a row, best match first.
local Session = require("model/session")
local Board = require("model/board")
local Card = require("view/card")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Worlds = require("model/worlds")
local UiLog = require("view/uilog")
local Combo = require("view/combo")
local Theme = require("view/theme")
local Art = require("view/art")
local Holder = require("view/holder")
local Check = require("model/check")
local Poll = require("model/poll")

local BoardView = {}

local CARDS_PER_ROW = 4
BoardView.MAX_CARDS = 24
local COUNTDOWN_WIDTH = 130
-- The mockup's drop shadow under each card (0 6px 12px): resources/shadow.png is the card's size plus `blur`
-- on every side, laid `drop` lower than the card.
local SHADOW = { blur = 12, drop = 6 }
local ANY = "any"
-- A fresh table each time: PrettyUI writes layout results into the options it is given.
local function cardLayout() return { width = Theme.CARD_MIN_WIDTH, grow = 1 } end

local built        -- { page, actions, filterRow, counter, countLine, countdown, cork, backs, grid, message, rows }
local filters = {}
local lastSeconds   -- the last countdown given, so a rebuilt board starts with it

local function items(first, list)
    local out = { { label = first, value = ANY } }
    for _, e in ipairs(list) do out[#out + 1] = e end
    return out
end

-- The roles of the chosen boss, after the box's own "Any role" entry. No boss: only "Any role".
local function roleItems(bossId)
    local list = { { label = Bosses.ANY_ROLE, value = ANY } }
    local boss = bossId and Bosses.Get(bossId)
    for _, role in ipairs(boss and boss.roles or {}) do
        if role ~= Bosses.ANY_ROLE then list[#list + 1] = { label = role, value = role } end
    end
    return list
end

local function filterBox(row, first, list, key)
    return Combo.Add(row, items(first, list), filters[key] or ANY, function(value)
        if value == ANY then filters[key] = nil else filters[key] = value end
        UiLog.Safely(BoardView.Refresh)
    end, { width = Theme.FILTER_MIN_WIDTH, grow = 1 })
end

function BoardView.CountdownText(seconds)
    if seconds == nil then return "" end
    if seconds <= 0 then return "Refreshing..." end
    return "Refreshing in " .. seconds .. "s"
end

-- Puts the countdown on its label. Creates and destroys nothing, so it can run every second.
function BoardView.SetCountdown(seconds)
    lastSeconds = seconds
    if built and built.countdown then built.countdown.content = BoardView.CountdownText(seconds) end
end

local function addFilters(page, actions, state)
    local filterArea = page:AddContainer({})
    local row = filterArea:AddContainer({ direction = "row" })
    local bosses, purposes, regions = {}, {}, {}
    for _, b in ipairs(Bosses.list) do bosses[#bosses + 1] = { label = b.name, value = b.id } end
    for _, p in ipairs(Choices.PURPOSES) do purposes[#purposes + 1] = { label = p.name, value = p.id } end
    for _, r in ipairs(Worlds.REGIONS) do regions[#regions + 1] = { label = r, value = r } end
    -- Roles belong to a boss, so the role filter waits for a boss and is cleared when the boss changes.
    local roleBox
    Combo.Add(row, items("All bosses", bosses), ANY, function(value)
        if value == ANY then filters.boss = nil else filters.boss = value end
        filters.role = nil
        Combo.SetItems(roleBox, roleItems(filters.boss), ANY)
        roleBox:SetDisabled(filters.boss == nil)
        UiLog.Safely(BoardView.Refresh)
    end, { width = Theme.FILTER_MIN_WIDTH, grow = 1 })
    filterBox(row, "Any purpose", purposes, "purpose")
    roleBox = Combo.Add(row, roleItems(nil), ANY, function(value)
        if value == ANY then filters.role = nil else filters.role = value end
        UiLog.Safely(BoardView.Refresh)
    end, { width = Theme.FILTER_MIN_WIDTH, grow = 1, disabled = true })
    filterBox(row, "Any region", regions, "region")
    local second = filterArea:AddContainer({ direction = "row" })
    second:AddCheckboxButton({ { text = "Only ones I qualify for", value = "qualify", selected = filters.qualifyOnly } }, {
        onChange = function(_, values)
            filters.qualifyOnly = #values > 0 or nil
            UiLog.Safely(BoardView.Refresh)
        end,
        width = 220,
    })
    -- "Showing 24 of N", in a holder of no width of its own that takes up the slack in the row.
    state.counter = Holder.Add(second, function(inner)
        if state.countLine then inner:AddText({ text = state.countLine, colour = Theme.MUTED, maxLines = 1 }) end
    end, { width = 0, grow = 1 })
    -- The countdown is one raw text, set in place; a container 130 wide holds it, as group.lua's cells do.
    local box = second:AddContainer({ width = COUNTDOWN_WIDTH, height = 30 })
    local label = prettyui.NewComponent(ui.Text, box.content)
    label:SetPos(0, 0)
    label:SetSize(0, 0, 1.0, 1.0)
    label.content = BoardView.CountdownText(lastSeconds)
    label.font = id.Font.MUSEO_SANS_13PT_REGULAR
    label.rgba = Theme.MUTED
    label.maxLines = 1
    label.alignHorizontal = ui.AlignMode.TOPLEFT
    label.alignVertical = ui.AlignMode.CENTRE
    label.clickthrough = true
    state.countdown = label
    second:AddSimpleButton("Refresh", function() Poll.RefreshBoard() end, { width = 90 })
    second:AddSimpleButton("Post a notice", function() actions.post() end, { width = 120 })
    return filterArea
end

-- The cork board the notices are pinned to, as in the mockup: the tiled cork picture (if the client has
-- loaded it) in a dark wood frame. The mockup also shades the cork toward the frame; edge strips drew pale and
-- dark bands with a line at their inner edge on Beta, and the owner preferred the plain cork (2026-12-10).
-- Made once per Build; Refresh only redraws the cards. Returns the board, the grid column the rows go in, and
-- the cork's own pictures, which go back behind the shadows.
local function addCork(page)
    local cork = page:AddContainer({ gap = 0 })
    local backs = {}
    local image = Art.Image("cork")
    if image then backs[#backs + 1] = Art.Backdrop(cork, image, { tiling = true }) end
    local frame = prettyui.NewComponent(ui.Rectangle, cork.content)
    frame:SetSize(0, 0, 1.0, 1.0)
    frame.fill = false
    frame.outlineThickness = Theme.FRAME_WIDTH
    frame.rgba = Theme.FRAME
    frame.clickthrough = true
    local inset = Theme.CORK_INSET
    return cork, Art.Inset(cork, { side = inset.side, top = inset.top, bottom = inset.bottom, gap = Theme.ROW_GAP }), backs
end

-- The shadow on the cork under the card in slot `index` (counted from 0). A card clips what it holds, so the cork
-- lays the shadows out itself. The cards share each row equally, so card k of a row starts at
-- side + k * (width + gap), where width = (corkWidth - 2 * side - (n - 1) * gap) / n: a fixed offset plus k/n
-- of the cork's width. Anchored that way, the shadows follow the cards when the window is resized.
local function castShadow(index, image)
    local n, side, top = CARDS_PER_ROW, Theme.CORK_INSET.side, Theme.CORK_INSET.top
    local gap, height, blur = Theme.CARD_GAP, Theme.CARD_HEIGHT, SHADOW.blur
    local k, r = index % n, math.floor(index / n)
    local shadow = Art.Backdrop(built.cork, image)
    local x = side - 2 * k * side / n + k * gap / n - blur
    shadow:SetPos(x, top + r * (height + Theme.ROW_GAP) - blur + SHADOW.drop, k / n, 0)
    shadow:SetSize(-2 * side / n - (n - 1) * gap / n + 2 * blur, height + 2 * blur, 1 / n, 0)
    return shadow
end

-- What the board shows in place of the rows when no card is shown, in a holder first in the grid. Without a
-- message it is empty, and with no gap after it, it moves no row. No ink colour reaches WCAG AA contrast on the
-- speckled cork, so the message goes on a parchment slip; without the picture it is plain text in the window's
-- own colour.
local function addMessage(grid)
    local message = { signature = "" }
    message.holder = Holder.Add(grid, function(inner)
        if not message.text then return end
        local paper = Art.Image("parchment")
        if paper then
            Art.Backdrop(inner, paper)
            Art.Inset(inner, { side = 14, top = 10, bottom = 10 })
                :AddText({ text = message.text, colour = Theme.PAPER.text, shadowed = false })
        else
            inner:AddText(message.text)
        end
    end, { marginBottom = 0 })
    return message
end

function BoardView.Build(page, actions)
    if built then
        if built.filterRow then built.filterRow:Destroy() end
        if built.cork then built.cork:Destroy() end
    end
    filters = {}
    built = { page = page, actions = actions, rows = {} }
    built.filterRow = addFilters(page, actions, built)
    built.cork, built.grid, built.backs = addCork(page)
    built.message = addMessage(built.grid)
    BoardView.Refresh()
end

-- Logged after each refresh: where the filters, the grid and its first row sit after a refresh, as the client lays them out.
local function geometry(component)
    local root = component and component.root
    if not root then return "?" end
    return tostring(root.y) .. "+" .. tostring(root.height)
end

local function logLayout(count)
    UiLog.Write(string.format("board refresh: %d notices, filters %s, cork %s, row1 %s",
        count, geometry(built.filterRow), geometry(built.cork), geometry(built.rows[1] and built.rows[1].container)))
end

-- One card's place in a row: a holder that draws slot.shown, or nothing to pad a short last row so every card
-- keeps a quarter of the width. A new slot starts empty, so a row is never left part made; its card is drawn
-- after. slot.times is what Card.SetNow updates on its card.
local function addSlot(row)
    local slot = { signature = "" }
    slot.holder = Holder.Add(row, function(inner)
        slot.times = nil
        local shown = slot.shown
        if not shown then return end
        local _, times = Card.Add(inner, shown.notice, shown.me, shown.now, built.actions.openNotice, nil, shown.mine)
        slot.times = times
    end, cardLayout())
    return slot
end

local function addRow()
    local row = { container = built.grid:AddContainer({ direction = "row", gap = Theme.CARD_GAP }), slots = {} }
    for k = 1, CARDS_PER_ROW do
        row.slots[k] = addSlot(row.container)
    end
    built.rows[#built.rows + 1] = row
end

local function dropLastRow()
    local row = table.remove(built.rows)
    for _, slot in ipairs(row.slots) do
        if slot.shadow then slot.shadow:Destroy() end
    end
    row.container:Destroy()
end

-- Draws a part again when what it shows (its signature) changed, and says whether it did. The signature is
-- cleared while the part draws, so a draw that fails is tried again on the next refresh.
local function redrawIfChanged(part, signature)
    if part.signature == signature then return false end
    part.signature = nil
    Holder.Redraw(part.holder)
    part.signature = signature
    return true
end

-- The group I am in: the notice I host, or the one whose party I joined. Returns its ID and what its card says.
local function myGroup()
    local group = Session.MyGroup()
    if not group then return nil end
    return group.id, Session.Role() == "host" and "Your notice" or "Your group"
end

-- What my own card says, if this notice is the group I am in.
local function mineLabel(notice)
    local id, label = myGroup()
    if id ~= nil and id == notice.id then return label end
    return nil
end

local function emptyMessage(unfiltered)
    if not Session.BoardLoaded() then return "Loading the board..." end
    if unfiltered == 0 then return "The board is empty. Post the first notice." end
    return "No notices match these filters."
end

-- What a card draws, as a string: while it stays the same, its slot needs no redraw. The ages and starts are set
-- in place.
local function signatureOf(notice, me, mine)
    local seats = {}
    for i, seat in ipairs(notice.seats or {}) do
        seats[i] = tostring(seat.role) .. (seat.member and "+" or "-")
    end
    local verdict = Check.Verdict(Check.All(notice, me))
    local parts = { tostring(notice.id), tostring(notice.version), table.concat(seats, ","), verdict, mine or "" }
    return table.concat(parts, "|")
end

-- Adds rows at the end, or drops them from the end, until there are `count`. Says whether any changed.
local function fitRows(count)
    local changed = #built.rows ~= count
    while #built.rows < count do
        addRow()
    end
    while #built.rows > count do
        dropLastRow()
    end
    return changed
end

-- Redraws the slots whose card changed and sets the clock on the rest; a slot casts a shadow while it holds a
-- card. Says whether any slot was redrawn.
local function drawSlots(shown, now)
    local image = Art.Image("shadow")
    local changed, cast = false, false
    for r, row in ipairs(built.rows) do
        for k, slot in ipairs(row.slots) do
            local index = (r - 1) * CARDS_PER_ROW + k
            slot.shown = shown[index]
            if redrawIfChanged(slot, slot.shown and slot.shown.signature or "") then
                changed = true
            elseif slot.times then
                Card.SetNow(slot.times, now)
            end
            if slot.shown and image and not slot.shadow then
                slot.shadow = castShadow(index - 1, image)
                cast = true
            elseif not slot.shown and slot.shadow then
                slot.shadow:Destroy()
                slot.shadow = nil
            end
        end
    end
    -- Moving each shadow to the back put it behind the cork: send the cork back again.
    if cast then
        for _, back in ipairs(built.backs) do
            back:MoveToBack()
        end
    end
    return changed
end

function BoardView.Refresh()
    if not built then return end
    local me, now = Session.Me(), Session.Now()
    local sorted = Board.Sort(Board.Filter(Session.BoardNotices(), filters, me), me, (myGroup()))
    local total = #sorted
    local countLine = total > BoardView.MAX_CARDS and ("Showing " .. BoardView.MAX_CARDS .. " of " .. total) or nil
    if countLine ~= built.countLine then
        built.countLine = countLine
        Holder.Redraw(built.counter)
    end
    local shown = {}
    for i = 1, math.min(total, BoardView.MAX_CARDS) do
        local notice = sorted[i]
        local mine = mineLabel(notice)
        shown[i] = { notice = notice, me = me, now = now, mine = mine, signature = signatureOf(notice, me, mine) }
    end
    local changed = fitRows(math.ceil(#shown / CARDS_PER_ROW))
    built.message.text = #shown == 0 and emptyMessage(#Session.BoardNotices()) or nil
    changed = redrawIfChanged(built.message, built.message.text or "") or changed
    changed = drawSlots(shown, now) or changed
    if not changed then return end
    built.grid:RefreshLayout()
    logLayout(#shown)
end

return BoardView
