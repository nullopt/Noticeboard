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

local built        -- { page, actions, filterRow, cork, backs, grid, rows, shadows, times }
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

-- The cork's edge shading: strips of fixed depth along each side (the bottom and right ones flipped), so it
-- stays the same however tall the board grows. Each is moved to the back, so call this before the cork.
-- Adds each strip to `backs`.
local function addShade(cork, backs)
    local depth = Theme.CORK_SHADE
    local top, left = Art.Image("shade_top"), Art.Image("shade_left")
    local function strip(image, w, h, wAnchor, hAnchor, x, y, xAnchor, yAnchor, flip)
        if not image then return end
        local s = Art.Backdrop(cork, image)
        backs[#backs + 1] = s
        s:SetSize(w, h, wAnchor, hAnchor)
        s:SetPos(x, y, xAnchor, yAnchor)
        if flip then s[flip] = true end
    end
    strip(top, 0, depth, 1.0, 0, 0, 0, 0, 0)
    strip(top, 0, depth, 1.0, 0, 0, -depth, 0, 1.0, "isFlippedVertical")
    strip(left, depth, 0, 0, 1.0, 0, 0, 0, 0)
    strip(left, depth, 0, 0, 1.0, -depth, 0, 1.0, 0, "isFlippedHorizontally")
end

-- The cork board the notices are pinned to, as in the mockup: the tiled cork picture (if the client has
-- loaded it), shaded toward a dark wood frame. Made once per Build; Refresh only rebuilds the rows. Returns
-- the board, the grid column the rows go in, and the cork's own pictures from front to back.
local function addCork(page)
    local cork = page:AddContainer({ gap = 0 })
    local backs = {}
    addShade(cork, backs)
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

-- One shadow on the cork under each of the first `count` cards. A card clips what it holds, so the cork lays
-- the shadows out itself. The cards share each row equally, so card k of a row starts at
-- side + k * (width + gap), where width = (corkWidth - 2 * side - (n - 1) * gap) / n: a fixed offset plus k/n
-- of the cork's width. Anchored that way, the shadows follow the cards when the window is resized.
local function castShadows(count)
    local image = Art.Image("shadow")
    if not image then return end
    local n, side, top = CARDS_PER_ROW, Theme.CORK_INSET.side, Theme.CORK_INSET.top
    local gap, height, blur = Theme.CARD_GAP, Theme.CARD_HEIGHT, SHADOW.blur
    for i = 0, count - 1 do
        local k, r = i % n, math.floor(i / n)
        local shadow = Art.Backdrop(built.cork, image)
        shadow:SetPos(side - 2 * k * side / n + k * gap / n - blur, top + r * (height + Theme.ROW_GAP) - blur + SHADOW.drop, k / n, 0)
        shadow:SetSize(-2 * side / n - (n - 1) * gap / n + 2 * blur, height + 2 * blur, 1 / n, 0)
        built.shadows[#built.shadows + 1] = shadow
    end
    -- Moving each shadow to the back put it behind the cork: send the shading and then the cork back again.
    for _, back in ipairs(built.backs) do back:MoveToBack() end
end

function BoardView.Build(page, actions)
    if built then
        built.filterRow:Destroy()
        built.cork:Destroy()
    end
    filters = {}
    built = { page = page, actions = actions, rows = {}, shadows = {}, times = {} }
    built.filterRow = addFilters(page, actions, built)
    built.cork, built.grid, built.backs = addCork(page)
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
        count, geometry(built.filterRow), geometry(built.cork), geometry(built.rows[1])))
end

local function clearGrid()
    for _, shadow in ipairs(built.shadows) do shadow:Destroy() end
    built.shadows = {}
    for _, row in ipairs(built.rows) do row:Destroy() end
    built.rows, built.times = {}, {}
end

-- The group I am in: the notice I host, or the one whose party I joined. Returns its ID and what its card says.
local function myGroup()
    local mine = Session.MyNotice()
    if mine then return mine.id, "Your notice" end
    local party = Session.Role() == "member" and Session.Party()
    if party then return party.notice.id, "Your group" end
    return nil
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

-- What the grid would draw, as a string: if it equals the last one, no card needs redrawing. Only the cards shown
-- count (or, with none, the message instead); the count line has its own holder, and the ages and starts are set
-- in place.
local function signatureOf(shown, me)
    if #shown == 0 then return emptyMessage(#Session.BoardNotices()) end
    local parts = {}
    for _, n in ipairs(shown) do
        local seats = {}
        for i, seat in ipairs(n.seats or {}) do seats[i] = tostring(seat.role) .. (seat.member and "+" or "-") end
        local verdict = Check.Verdict(Check.All(n, me))
        parts[#parts + 1] = table.concat({ tostring(n.id), tostring(n.version), table.concat(seats, ","), verdict,
            mineLabel(n) or "" }, "|")
    end
    return table.concat(parts, ";")
end

function BoardView.Refresh()
    if not built then return end
    local me, now = Session.Me(), Session.Now()
    local sorted = Board.Sort(Board.Filter(Session.BoardNotices(), filters, me), me, (myGroup()))
    local total = #sorted
    local notices = {}
    for i = 1, math.min(total, BoardView.MAX_CARDS) do notices[i] = sorted[i] end
    local countLine = total > BoardView.MAX_CARDS and ("Showing " .. BoardView.MAX_CARDS .. " of " .. total) or nil
    if countLine ~= built.countLine then
        built.countLine = countLine
        Holder.Redraw(built.counter)
    end
    local signature = signatureOf(notices, me)
    if signature == built.signature then
        for _, times in ipairs(built.times) do Card.SetNow(times, now) end
        return
    end
    built.signature = signature
    clearGrid()
    if #notices == 0 then
        -- In a container: destroying added text directly would leave its space in the layout. No ink colour
        -- reaches WCAG AA contrast on the speckled cork, so the message goes on a parchment slip; without the
        -- picture it is plain text in the window's own colour.
        local message = emptyMessage(#Session.BoardNotices())
        local empty = built.grid:AddContainer({})
        local paper = Art.Image("parchment")
        if paper then
            Art.Backdrop(empty, paper)
            Art.Inset(empty, { side = 14, top = 10, bottom = 10 })
                :AddText({ text = message, colour = Theme.PAPER.text, shadowed = false })
        else
            empty:AddText(message)
        end
        built.rows[1] = empty
    end
    for i = 1, #notices, CARDS_PER_ROW do
        local row = built.grid:AddContainer({ direction = "row", gap = Theme.CARD_GAP })
        built.rows[#built.rows + 1] = row
        for j = i, i + CARDS_PER_ROW - 1 do
            -- Empty containers pad a short last row so every card keeps a quarter of the width.
            if notices[j] then
                local _, times = Card.Add(row, notices[j], me, now, built.actions.openNotice, cardLayout(), mineLabel(notices[j]))
                built.times[#built.times + 1] = times
            else
                row:AddContainer(cardLayout())
            end
        end
    end
    castShadows(#notices)
    built.grid:RefreshLayout()
    logLayout(#notices)
end

return BoardView
