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

local BoardView = {}

local CARDS_PER_ROW = 4
local ANY = "any"
-- A fresh table each time: PrettyUI writes layout results into the options it is given.
local function cardLayout() return { width = Theme.CARD_MIN_WIDTH, grow = 1 } end

local built        -- { page, actions, filterRow, cork, grid, rows }
local filters = {}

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

local function addFilters(page, actions)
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
    second:AddSimpleButton("Post a notice", function() actions.post() end, { width = 120 })
    return filterArea
end

-- The cork board the notices are pinned to: the tiled cork picture (if the client has loaded it) inside a
-- dark wood frame. Made once per Build; Refresh only rebuilds the rows. Returns the board and the grid
-- column the rows go in.
local function addCork(page)
    local cork = page:AddContainer({ gap = 0 })
    local image = Art.Image("cork")
    if image then Art.Backdrop(cork, image, { tiling = true }) end
    local frame = prettyui.NewComponent(ui.Rectangle, cork.content)
    frame:SetSize(0, 0, 1.0, 1.0)
    frame.fill = false
    frame.outlineThickness = Theme.FRAME_WIDTH
    frame.rgba = Theme.FRAME
    frame.clickthrough = true
    local pad = Theme.CORK_PAD
    return cork, Art.Inset(cork, { side = pad, top = pad, bottom = pad, gap = Theme.ROW_GAP })
end

function BoardView.Build(page, actions)
    if built then
        built.filterRow:Destroy()
        built.cork:Destroy()
    end
    filters = {}
    built = { page = page, actions = actions, filterRow = addFilters(page, actions), rows = {} }
    built.cork, built.grid = addCork(page)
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
    for _, row in ipairs(built.rows) do row:Destroy() end
    built.rows = {}
end

-- What my own card says, if this notice is the group I am in.
local function mineLabel(notice)
    if notice.id == "mine" then return "Your notice" end
    local party = Session.Role() == "member" and Session.Party()
    if party and party.notice.id == notice.id then return "Your group" end
    return nil
end

function BoardView.Refresh()
    if not built then return end
    clearGrid()
    local me, now = Session.Me(), Session.Now()
    local notices = Board.Sort(Board.Filter(Session.Notices(), filters, me), me)
    if #notices == 0 then
        -- In a container: destroying added text directly would leave its space in the layout.
        local empty = built.grid:AddContainer({})
        empty:AddText({ text = "No notices match these filters.", colour = Theme.PAPER.text })
        built.rows[1] = empty
    end
    for i = 1, #notices, CARDS_PER_ROW do
        local row = built.grid:AddContainer({ direction = "row", gap = Theme.CARD_GAP })
        built.rows[#built.rows + 1] = row
        for j = i, i + CARDS_PER_ROW - 1 do
            -- Empty containers pad a short last row so every card keeps a quarter of the width.
            if notices[j] then
                Card.Add(row, notices[j], me, now, built.actions.openNotice, cardLayout(), mineLabel(notices[j]))
            else
                row:AddContainer(cardLayout())
            end
        end
    end
    built.grid:RefreshLayout()
    logLayout(#notices)
end

return BoardView
