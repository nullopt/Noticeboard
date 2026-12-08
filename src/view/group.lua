-- Screens 4 and 5: the My group tab. What it shows depends on my role: none, member or host.
local Session = require("model/session")
local Format = require("model/format")
local Notice = require("model/notice")
local Check = require("model/check")
local Loadout = require("model/loadout")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Presets = require("data/presets")
local Theme = require("view/theme")
local UiLog = require("view/uilog")

local GroupView = {}

local built          -- { page, actions, root }
local ticked = {}    -- step id -> true, kept across refreshes, cleared when I leave
local selected       -- the applicant whose card is shown; nil means the first one
local BUTTONS_PER_ROW = 3
local ROW_HEIGHT, HEADER_HEIGHT = 30, 28

local function bossName(notice)
    local boss = Bosses.Get(notice.boss)
    return boss and boss.name or tostring(notice.boss)
end

local function heading(notice, withLoot)
    local parts = { bossName(notice), Choices.PurposeName(notice.purpose), "World " .. tostring(notice.world) }
    if withLoot then parts[#parts + 1] = Choices.LootName(notice.loot) end
    return table.concat(parts, Theme.SEP)
end

local function act(fn, ...)
    return UiLog.Safely(fn, ...)
end

-- Buttons in rows of three, so a row never runs past the narrowest window.
local function buttonRows(host, buttons, perRow)
    local row
    for i, b in ipairs(buttons) do
        if (i - 1) % (perRow or BUTTONS_PER_ROW) == 0 then row = host:AddContainer({ direction = "row" }) end
        row:AddSimpleButton(b.text, b.action, { disabled = b.disabled })
    end
end

local function presetButtons(host, hostOnly, enabled, world, perRow)
    local buttons = {}
    for _, preset in ipairs(Presets.list) do
        if (preset.hostOnly == true) == hostOnly then
            local number = preset.takesNumber and world or nil
            buttons[#buttons + 1] = { text = preset.text, disabled = not enabled,
                                      action = function() act(Session.Send, preset.id, number) end }
        end
    end
    buttonRows(host, buttons, perRow)
end

local function table_(host, columns, rows, options)
    local opts = { fillWidth = true, rowHeight = ROW_HEIGHT, headerHeight = HEADER_HEIGHT, columns = columns, rows = rows }
    for k, v in pairs(options or {}) do opts[k] = v end
    opts.height = opts.height or HEADER_HEIGHT + ROW_HEIGHT * math.max(1, #rows)
    return host:AddTable(opts)
end

local function partyRows(party)
    local rows = {}
    for i, m in ipairs(party.members) do
        local player = m.name or "open"
        if m.me then player = "You" elseif m.host then player = m.name .. " (host)" end
        rows[i] = { role = m.role, player = player, status = m.name and m.status or "on the board" }
    end
    return rows
end

local function messageRows(party)
    local rows = {}
    for i, m in ipairs(party.messages) do
        rows[i] = { time = Format.Clock(m.at), from = m.from, message = m.text }
    end
    return rows
end

local function addMessages(root, party)
    root:AddTitle("Messages")
    table_(root, {
        { key = "time", label = "Time", width = 70, stretch = false },
        { key = "from", label = "From", width = 120, stretch = false },
        { key = "message", label = "Message", width = 300 },
    }, messageRows(party), { height = HEADER_HEIGHT + ROW_HEIGHT * 5, emptyText = "No messages yet." })
end

local function addSteps(column)
    column:AddTitle("What to do now")
    local steps = Session.Steps()
    if #steps == 0 then
        column:AddText("Nothing yet. The host will say what to do.")
        return
    end
    local choices = {}
    for i, step in ipairs(steps) do choices[i] = { text = step.text, value = step.id, selected = ticked[step.id] == true } end
    column:AddCheckboxButton(choices, {
        maxLines = 0,
        onChange = function(_, values)
            ticked = {}
            for _, v in ipairs(values) do ticked[v] = true end
        end,
    })
end

local function buildNone(root)
    root:AddText("You are not in a group.")
    root:AddText({ text = "Post a notice, or apply to one on the board.", colour = Theme.MUTED })
    root:AddSimpleButton("Post a notice", function() built.actions.post() end)
end

-- Landscape, like the mockup: party and steps on the left, messages and buttons on the right.
local function buildMember(root, party)
    local notice = party.notice
    local row = root:AddContainer({ direction = "row" })
    local left = row:AddContainer({ width = 300, grow = 1 })
    local right = row:AddContainer({ width = 360, grow = 1.2 })
    left:AddTitle("Party" .. Theme.SEP .. Notice.SeatsText(notice))
    table_(left, {
        { key = "role", label = "Role", width = 90 },
        { key = "player", label = "Player", width = 120 },
        { key = "status", label = "Status", width = 100 },
    }, partyRows(party))
    addSteps(left)

    addMessages(right, party)
    right:AddTitle("Say something")
    presetButtons(right, false, true)
    right:AddTitle("Host only")
    presetButtons(right, true, false, notice.world, 2)
    right:AddSimpleButton("Leave group", function() act(Session.Leave) end, { marginTop = 12 })
end

local function findApplicant(applicants)
    for _, a in ipairs(applicants) do
        if a.id == selected then return a end
    end
    return applicants[1]
end

local function applicantRows(notice, applicants)
    local rows = {}
    for i, a in ipairs(applicants) do
        rows[i] = { id = a.id, player = a.values.name, wants = a.role, check = (Check.HostLine(Check.All(notice, a.values))) }
    end
    return rows
end

local function renderShow(cell, row, width, height)
    return prettyui.SimpleButton.new(cell, "Show", function()
        selected = row.id
        act(GroupView.Refresh)
    end, { categoryID = "auto", x = 6, y = 4, width = width - 12, height = height - 8 })
end

local function decide(fn, applicantId)
    selected = nil   -- the card moves to the first applicant left
    act(fn, applicantId)
end

local function addApplicantCard(column, notice, applicant)
    local values = applicant.values
    column:AddTitle(values.name)
    local buttons = column:AddContainer({ direction = "row" })
    buttons:AddSimpleButton("Accept", function() decide(Session.Accept, applicant.id) end)
    buttons:AddSimpleButton("Decline", function() decide(Session.Decline, applicant.id) end)
    local summary = Check.All(notice, values)
    if summary.total > 0 then
        local columns, row = {}, {}
        for i, result in ipairs(summary.results) do
            local key = "r" .. i
            columns[i] = { key = key, label = Check.Label(result.req), width = 120 }
            row[key] = Check.HaveText(result)
        end
        table_(column, columns, { row })
    end
    column:AddText({ text = "Checked by their plugin.", colour = Theme.MUTED })
    column:AddTitle("Wearing and carrying")
    local objects = values.loadout and Loadout.PackObjects(values.loadout) or {}
    column:AddItemGrid(objects, { columns = 9, rows = 2, tooltip = true })
end

-- Landscape, like the mockup: my group on the left (a third), applicants on the right (two thirds).
local function buildHost(root, notice)
    local row = root:AddContainer({ direction = "row" })
    local left = row:AddContainer({ width = 230, grow = 1 })
    local right = row:AddContainer({ width = 440, grow = 2 })
    left:AddTitle("Your group" .. Theme.SEP .. Notice.SeatsText(notice))
    local seats = {}
    for i, seat in ipairs(notice.seats) do
        local player = seat.member or "open"
        if seat.member == Session.Me().name then player = "You" end
        seats[i] = { role = seat.role, player = player }
    end
    table_(left, { { key = "role", label = "Role", width = 100 }, { key = "player", label = "Player", width = 110 } }, seats)
    buttonRows(left, {
        { text = "Edit notice", action = function()
            if built.actions.edit then act(built.actions.edit, Session.MyNotice()) end
        end },
        { text = "Take it down", action = function() act(Session.TakeDown) end },
    }, 2)
    left:AddTitle("Host only")
    presetButtons(left, true, true, notice.world, 1)

    local applicants = Session.Applicants()
    right:AddTitle("Applicants" .. Theme.SEP .. #applicants .. " waiting")
    table_(right, {
        { key = "player", label = "Player", width = 110 },
        { key = "wants", label = "Wants", width = 90 },
        { key = "check", label = "Check", width = 220 },
        { label = "", width = 80, stretch = false, render = renderShow },
    }, applicantRows(notice, applicants), { emptyText = "No one has applied yet." })
    local applicant = findApplicant(applicants)
    if applicant then addApplicantCard(right, notice, applicant) end
    local party = Session.Party()
    if party then addMessages(right, party) end
end

-- The window title while I am in a group: "Amascut - Experienced - World 84", plus the loot rule as a member.
function GroupView.Title()
    local role = Session.Role()
    if role == "member" and Session.Party() then return heading(Session.Party().notice, true) end
    if role == "host" and Session.MyNotice() then return heading(Session.MyNotice(), false) end
    return nil
end

function GroupView.Build(page, actions)
    if built and built.root then built.root:Destroy() end
    built = { page = page, actions = actions }
    GroupView.Refresh()
end

function GroupView.Refresh()
    if not built then return end
    if built.root then built.root:Destroy() end
    built.root = built.page:AddContainer({})
    local role = Session.Role()
    if role ~= "member" then ticked = {} end
    if role ~= "host" then selected = nil end
    local party = Session.Party()
    if role == "member" and party then
        buildMember(built.root, party)
    elseif role == "host" and Session.MyNotice() then
        buildHost(built.root, Session.MyNotice())
    else
        buildNone(built.root)
    end
end

return GroupView
