-- An applicant's gear, for the host to check by eye: their requirement results, then the backpack and worn
-- equipment they had when they applied, laid out like the game's, with Accept and Decline.
local Session = require("model/session")
local Check = require("model/check")
local Format = require("model/format")
local Loadout = require("model/loadout")
local Theme = require("view/theme")
local Mark = require("view/mark")
local UiLog = require("view/uilog")

local GearView = {}

GearView.SLOT_GAP = 6
local SLOT = 40        -- PrettyUI's ItemSlot size
local OUTLINE = 2      -- the outline's width; slots sit this far in from the worn box's edge
local ROW_HEIGHT, HEADER_HEIGHT = 30, 28
local REQUIREMENTS_PER_ROW = 4
-- The backpack laid out 7 wide and 4 tall, as the owner keeps it in game. PrettyUI fills the grid row by
-- row, so slot order matches the game's. PACK_GAP is PrettyUI's default ItemGrid gap.
local PACK_COLUMNS, PACK_ROWS, PACK_GAP = 7, 4, 2

local open   -- { dialog, applicantId }

-- Item icons are 36 x 32 in the game (seen on Beta), but PrettyUI's ItemSlot draws them in a 32 x 32
-- square, squashing them. Redraw the icon at its own shape. The art sits about a unit up and left inside
-- its 36 x 32 box (measured on a Beta screenshot: average gaps 5.7 left / 8.2 right, 4.5 top / 6.0 bottom),
-- so the box goes one unit right and down of the slot's centre for the art to look centred.
local ICON_WIDTH, ICON_HEIGHT = 36, 32
local ICON_NUDGE = 1
local function unsquash(slot)
    if not slot or not slot.item then return end
    slot.item:SetPos((SLOT - ICON_WIDTH) / 2 + ICON_NUDGE, (SLOT - ICON_HEIGHT) / 2 + ICON_NUDGE)
    slot.item:SetSize(ICON_WIDTH, ICON_HEIGHT)
end

local function cell(n)
    return OUTLINE + (n - 1) * (SLOT + GearView.SLOT_GAP)
end

-- The requirement results, four to a table so up to 8 (the most Post allows) fit the window's width.
local function addRequirements(window, notice, values)
    local tables = {}
    for i, result in ipairs(Check.All(notice, values).results) do
        if (i - 1) % REQUIREMENTS_PER_ROW == 0 then tables[#tables + 1] = { columns = {}, row = {} } end
        local t, key = tables[#tables], "r" .. i
        t.columns[#t.columns + 1] = { key = key, label = Check.Label(result.req), width = 120,
                                      render = Mark.Cell(key .. "State", key) }
        t.row[key], t.row[key .. "State"] = Check.HaveText(result), result.state
    end
    -- PrettyUI reads a table's columns when it is built, so each is complete before it is added.
    for _, t in ipairs(tables) do
        window:AddTable({ fillWidth = true, stretch = true, rowHeight = ROW_HEIGHT, headerHeight = HEADER_HEIGHT,
                          height = HEADER_HEIGHT + ROW_HEIGHT, columns = t.columns, rows = { t.row } })
    end
end

-- A filled rectangle behind the slot, showing past its edge: the slot a requirement is about.
local function outline(box, row, col)
    local rect = prettyui.NewComponent(ui.Rectangle, box.content)
    rect:SetPos(cell(col) - OUTLINE, cell(row) - OUTLINE)
    rect:SetSize(SLOT + 2 * OUTLINE, SLOT + 2 * OUTLINE)
    rect.fill = true
    rect.rgba = Theme.OUTLINE
    rect.clickthrough = true
end

local function addWorn(column, loadout, highlights)
    column:AddText({ text = "Worn", colour = Theme.MUTED, maxLines = 1 })
    local size = 2 * OUTLINE + 3 * SLOT + 2 * GearView.SLOT_GAP
    local box = column:AddContainer({ width = size, height = 2 * OUTLINE + 5 * SLOT + 4 * GearView.SLOT_GAP })
    for _, s in ipairs(Loadout.WORN_LAYOUT) do
        if highlights[s.key] then outline(box, s.row, s.col) end
    end
    for _, s in ipairs(Loadout.WORN_LAYOUT) do
        local item = loadout.worn[s.key]
        local object = item and config.Obj.FromID(item.id) or nil
        unsquash(box:AddItemSlot(object, {
            x = cell(s.col), y = cell(s.row), quantity = item and item.count or nil, tooltip = object and object.name or nil,
        }))
    end
end

local function addGear(window, notice, loadout)
    if not loadout then
        window:AddText({ text = "They chose not to share their gear.", marginTop = 8 })
        return
    end
    local row = window:AddContainer({ direction = "row", gap = 24 })
    local pack = row:AddContainer({ width = PACK_COLUMNS * SLOT + (PACK_COLUMNS - 1) * PACK_GAP })
    pack:AddText({ text = "Backpack", colour = Theme.MUTED, maxLines = 1 })
    local grid = pack:AddItemGrid(Loadout.PackObjects(loadout), { columns = PACK_COLUMNS, rows = PACK_ROWS, tooltip = true })
    for i = 1, Loadout.PACK_SLOTS do unsquash(grid:GetSlot(i)) end
    addWorn(row:AddContainer({ width = 3 * SLOT + 2 * GearView.SLOT_GAP + 2 * OUTLINE }), loadout, Loadout.Highlights(notice))
end

-- Where the values came from, as one muted line: a level from the hiscores or checked by their plugin (a level
-- without a source is the plugin's), and kill counts, times and points, which only their plugin reads. "" when
-- there is nothing to say.
local KEPT_BY_PLUGIN = "Kill count, best time and points were checked by their plugin."

local function levelsLine(values)
    local skills = {}
    for skill in pairs(values.levels or {}) do skills[#skills + 1] = skill end
    if #skills == 0 then return nil end
    table.sort(skills)
    local sources = values.levelSources or {}
    local function from(skill) return sources[skill] == "hiscores" and "hiscores" or "plugin" end
    local hiscores = 0
    for _, skill in ipairs(skills) do
        if from(skill) == "hiscores" then hiscores = hiscores + 1 end
    end
    if hiscores == #skills then return "Levels are from the hiscores." end
    if hiscores == 0 then return "Levels were checked by their plugin." end
    local parts = {}
    for _, skill in ipairs(skills) do
        local source = from(skill) == "hiscores" and "from the hiscores." or "checked by their plugin."
        parts[#parts + 1] = skill .. " " .. source
    end
    return table.concat(parts, " ")
end

local function hasAny(t) return type(t) == "table" and next(t) ~= nil end

function GearView.SourcesLine(values)
    local parts = {}
    parts[#parts + 1] = levelsLine(values)
    if hasAny(values.kills) or hasAny(values.times) or values.points ~= nil then parts[#parts + 1] = KEPT_BY_PLUGIN end
    return table.concat(parts, " ")
end

function GearView.Close()
    if open then open.dialog:Destroy() end
    open = nil
end

function GearView.Showing()
    return open and open.applicantId or nil
end

-- Forgets the dialog before the session changes, so the refresh that follows does not close it again; the
-- dialog closes itself (the handler returns true). The server's answer comes later: a refusal shows the error
-- alert. A failing action is logged, and the window still closes.
local function decide(fn, applicantId)
    open = nil
    UiLog.Safely(fn, applicantId)
    return true
end

function GearView.Open(parent, notice, applicant)
    GearView.Close()
    local values = applicant.values
    local loadout = values.loadout
    local dialog = prettyui.Dialog.new(parent, {
        categoryID = "auto",
        title = values.name .. Theme.SEP .. applicant.role,
        width = 560,
        height = 620,   -- room for a second row of requirements without a scrollbar
        modal = true,
        actions = {
            { label = "Decline", onClick = function() return decide(Session.Decline, applicant.id) end },
            { label = "Accept", variant = "positive", onClick = function() return decide(Session.Accept, applicant.id) end },
        },
        content = function(window)
            if applicant.nameShared then
                window:AddText({ text = "Another account is using this name. Check who you invite.", colour = Theme.RESULT.missed })
            end
            if loadout then
                window:AddText({ text = "Gear at " .. Format.Clock(loadout.at) .. ", when they applied", colour = Theme.MUTED })
            end
            addRequirements(window, notice, values)
            local sources = GearView.SourcesLine(values)
            if sources ~= "" then window:AddText({ text = sources, colour = Theme.MUTED }) end
            addGear(window, notice, loadout)
        end,
    })
    open = { dialog = dialog, applicantId = applicant.id }
    return dialog
end

return GearView
