-- Screen 1: the board. Filters along the top, notices four to a row, best match first.
local Session = require("model/session")
local Board = require("model/board")
local Card = require("view/card")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Worlds = require("model/worlds")
local UiLog = require("view/uilog")

local BoardView = {}

local CARDS_PER_ROW = 4
local ANY = "any"

local built        -- { filterRow, grid, actions }
local filters = {}

local function entries(first, list)
    local out = { { label = first, id = ANY } }
    for _, e in ipairs(list) do out[#out + 1] = e end
    return out
end

local function roleEntries()
    local list, seen = { { label = Bosses.ANY_ROLE, id = Bosses.ANY_ROLE } }, { [Bosses.ANY_ROLE] = true }
    for _, boss in ipairs(Bosses.list) do
        for _, role in ipairs(boss.roles) do
            if not seen[role] then
                seen[role] = true
                list[#list + 1] = { label = role, id = role }
            end
        end
    end
    return list
end

local function filterBox(row, first, list, key)
    row:AddComboBox({
        entries = entries(first, list),
        selectedID = filters[key] or ANY,
        onChange = function(_, id)
            if id == ANY then filters[key] = nil else filters[key] = id end
            UiLog.Safely(BoardView.Refresh)
        end,
    })
end

local function addFilters(page, actions)
    local row = page:AddContainer({ direction = "row" })
    local bosses, purposes, regions = {}, {}, {}
    for _, b in ipairs(Bosses.list) do bosses[#bosses + 1] = { label = b.name, id = b.id } end
    for _, p in ipairs(Choices.PURPOSES) do purposes[#purposes + 1] = { label = p.name, id = p.id } end
    for _, r in ipairs(Worlds.REGIONS) do regions[#regions + 1] = { label = r, id = r } end
    filterBox(row, "All bosses", bosses, "boss")
    filterBox(row, "Any purpose", purposes, "purpose")
    filterBox(row, "Any role", roleEntries(), "role")
    filterBox(row, "Any region", regions, "region")
    row:AddCheckboxButton({ { text = "Only ones I qualify for", value = "qualify", selected = filters.qualifyOnly } }, {
        onChange = function(_, values)
            filters.qualifyOnly = #values > 0 or nil
            UiLog.Safely(BoardView.Refresh)
        end,
    })
    row:AddSimpleButton("Post a notice", function() actions.post() end)
    return row
end

function BoardView.Build(page, actions)
    if built then
        built.filterRow:Destroy()
        built.grid:Destroy()
    end
    filters = {}
    built = { actions = actions, filterRow = addFilters(page, actions), grid = page:AddContainer({}), rows = {} }
    BoardView.Refresh()
end

local function clearGrid()
    for _, row in ipairs(built.rows) do row:Destroy() end
    built.rows = {}
end

function BoardView.Refresh()
    if not built then return end
    clearGrid()
    local me, now = Session.Me(), Session.Now()
    local notices = Board.Sort(Board.Filter(Session.Notices(), filters, me), me)
    if #notices == 0 then
        built.rows[1] = built.grid:AddText("No notices match these filters.")
    end
    for i = 1, #notices, CARDS_PER_ROW do
        local row = built.grid:AddContainer({ direction = "row" })
        built.rows[#built.rows + 1] = row
        for j = i, i + CARDS_PER_ROW - 1 do
            -- Empty containers pad a short last row so every card keeps a quarter of the width.
            if notices[j] then Card.Add(row, notices[j], me, now, built.actions.openNotice) else row:AddContainer({}) end
        end
    end
    built.grid:RefreshLayout()
end

return BoardView
