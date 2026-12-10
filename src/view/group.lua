-- Screens 4 and 5: the My group tab. What it shows depends on my role: none, member or host.
local Session = require("model/session")
local Format = require("model/format")
local Notice = require("model/notice")
local Check = require("model/check")
local GearView = require("view/gear")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Presets = require("data/presets")
local Theme = require("view/theme")
local UiLog = require("view/uilog")

local GroupView = {}

local built          -- { page, actions, root }
local ticked = {}    -- step id -> true, kept across refreshes, cleared when I leave
-- Sizes from the mockup (screen 5): table rows 24 high under a 30-unit header, messages five rows deep, the
-- say buttons four to a row and the host's three.
local ROW_HEIGHT, HEADER_HEIGHT = 24, 30
local MESSAGE_ROWS = 5
local SAY_PER_ROW, HOST_PER_ROW = 4, 3
local CELL_PADDING = 8   -- PrettyUI's table cell padding, so drawn cells line up with plain ones
local FRAME = 0x716B61FF -- the thin line around the messages
-- The tab is rebuilt on most changes, so the message list's place is kept here: the last message it showed
-- and where it was scrolled to.
local chat = { last = nil, scrollY = 0 }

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

-- A section heading as in the mockup: gold, in the bold body font.
local function title(host, text)
    host:AddText({ text = text, colour = Theme.GOLD, font = id.Font.MUSEO_SANS_15PT_BOLD, maxLines = 1 })
end

local function rect(box, rgba)
    local r = prettyui.NewComponent(ui.Rectangle, box.content)
    r.fill = true
    r.rgba = rgba
    r.clickthrough = true
    return r
end

-- A thin frame on the box's edges, drawn over what is in it.
local function frame(box)
    rect(box, FRAME):SetSize(0, 1, 1.0, 0)
    local bottom = rect(box, FRAME); bottom:SetPos(0, -1, 0, 1.0); bottom:SetSize(0, 1, 1.0, 0)
    rect(box, FRAME):SetSize(1, 0, 0, 1.0)
    local right = rect(box, FRAME); right:SetPos(-1, 0, 1.0, 0); right:SetSize(1, 0, 0, 1.0)
end

-- The line above the bottom buttons: light over dark, as in the mockup.
local function divider(host)
    local box = host:AddContainer({ height = 2 })
    rect(box, 0x665A3AFF):SetSize(0, 1, 1.0, 0)
    local dark = rect(box, 0x12100DFF); dark:SetPos(0, 1); dark:SetSize(0, 1, 1.0, 0)
end

-- Buttons in rows of perRow; PrettyUI rows do not wrap.
local function buttonRows(host, buttons, perRow)
    local row
    for i, b in ipairs(buttons) do
        if (i - 1) % perRow == 0 then row = host:AddContainer({ direction = "row" }) end
        row:AddSimpleButton(b.text, b.action, { disabled = b.disabled })
    end
end

-- Buttons at the right of their row.
local function rightButtons(host, buttons)
    local row = host:AddContainer({ direction = "row" })
    row:AddContainer({ grow = 1, height = 1 })
    for _, b in ipairs(buttons) do row:AddSimpleButton(b.text, b.action) end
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
    opts.height = opts.height or opts.headerHeight + ROW_HEIGHT * math.max(1, #rows)
    return host:AddTable(opts)
end

-- A table cell whose text colour comes from its row (a table colours by column): colourOf(row) picks it.
local function colouredCell(key, colourOf)
    return function(cell, row, width, height)
        local text = prettyui.NewComponent(ui.Text, cell)
        text:SetPos(CELL_PADDING, 0)
        text:SetSize(width - 2 * CELL_PADDING, height)
        text.content = tostring(row[key] or "")
        text.font = id.Font.MUSEO_SANS_13PT_REGULAR
        text.rgba = colourOf(row)
        text.maxLines = 1
        text.alignVertical = ui.AlignMode.CENTRE
        text.clickthrough = true
        return nil
    end
end

local function statusColour(status)
    if status == "Ready" then return Theme.STATUS.ready end
    if status == "Not ready" then return Theme.MUTED end
    return Theme.STATUS.soon   -- "5 minutes", "10 minutes"
end

local function partyRows(party)
    local rows = {}
    for i, m in ipairs(party.members) do
        if m.name then
            local player = m.name
            if m.me then player = "You" elseif m.host then player = m.name .. " (host)" end
            rows[i] = { role = m.role, player = player, status = m.status, statusColour = statusColour(m.status) }
        else
            rows[i] = { role = m.role, player = "open on the board", status = "", muted = true }
        end
    end
    return rows
end

local function addParty(column, party)
    title(column, "Party" .. Theme.SEP .. Notice.SeatsText(party.notice))
    local function plain(row) return row.muted and Theme.MUTED or Theme.TEXT end
    built.party = table_(column, {
        { key = "role", label = "Role", width = 90, render = colouredCell("role", plain) },
        { key = "player", label = "Player", width = 130, render = colouredCell("player", plain) },
        { key = "status", label = "Status", width = 100, render = colouredCell("status", function(row) return row.statusColour or Theme.MUTED end) },
    }, partyRows(party))
end

local function messageRows(party)
    local rows = {}
    for i, m in ipairs(party.messages) do
        rows[i] = { time = Format.Clock(m.at), from = m.from, message = m.text }
    end
    return rows
end

-- On the last message when it is new (one came in, or I pressed a chat button), else where I left it.
-- PrettyUI's Table has no scroll method; its scroll view has (Table:Rebuild uses it), and clamps.
local function placeMessages(list, party)
    local last = party.messages[#party.messages]
    local view = list.scrollView
    if view then view:SetScrollPosition(last ~= chat.last and #party.messages * ROW_HEIGHT or chat.scrollY) end
    chat.last = last
end

local function keepScroll()
    local view = built.messages and built.messages.scrollView
    if view then chat.scrollY = view.scrollY or 0 end
end

-- Messages as the mockup's framed list: no header, the time dimmed, the sender in gold.
local function addMessages(column, party)
    title(column, "Messages")
    local height = ROW_HEIGHT * MESSAGE_ROWS
    local box = column:AddContainer({ height = height })
    local rows = messageRows(party)
    local list = table_(box, {
        { key = "time", label = "", width = 60, stretch = false, colour = Theme.MUTED },
        { key = "from", label = "", width = 90, stretch = false, colour = Theme.GOLD },
        { key = "message", label = "", width = 300 },
    }, rows, { height = height, headerHeight = 0, emptyText = "No messages yet.",
               colours = { rowOdd = 0x181613FF, rowEven = 0x181613FF } })
    frame(box)
    placeMessages(list, party)
    built.messages = list
end

-- The right column, the same for host and member: messages, the say buttons, the host's buttons (greyed for a
-- member), a line, then the buttons for leaving.
local function addTalk(column, party, isHost, bottomButtons)
    addMessages(column, party)
    title(column, "Say something")
    presetButtons(column, false, true, nil, SAY_PER_ROW)
    column:AddText({ text = "Host only", colour = Theme.MUTED, maxLines = 1 })
    presetButtons(column, true, isHost, party.notice.world, HOST_PER_ROW)
    divider(column)
    rightButtons(column, bottomButtons)
end

local function addSteps(column)
    title(column, "What to do now")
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

-- Two columns, like the mockup (screen 5): the party on the left, the talk on the right, 1 : 1.2.
local function columns(root)
    local row = root:AddContainer({ direction = "row", gap = 16 })
    return row:AddContainer({ width = 300, grow = 1 }), row:AddContainer({ width = 360, grow = 1.2 })
end

local function buildMember(root, party)
    local left, right = columns(root)
    addParty(left, party)
    addSteps(left)
    addTalk(right, party, false, { { text = "Leave group", action = function() act(Session.Leave) end } })
end

local function findApplicant(id)
    for _, a in ipairs(Session.Applicants()) do
        if a.id == id then return a end
    end
    return nil
end

local function applicantRows(notice, applicants)
    local rows = {}
    for i, a in ipairs(applicants) do
        rows[i] = { id = a.id, player = a.values.name, wants = a.role, check = (Check.HostLine(Check.All(notice, a.values))) }
    end
    return rows
end

-- Show opens the applicant's gear window, where the host accepts or declines them. An applicant who shared their
-- gear is fetched from the server first; the window opens when the answer comes, if they are still waiting.
local function openGear(applicant)
    if built and built.actions.gear and Session.MyNotice() and findApplicant(applicant.id) then
        built.actions.gear(Session.MyNotice(), applicant)
    end
end

local function renderShow(cell, row, width, height)
    return prettyui.SimpleButton.new(cell, "Show", function() act(Session.ShowCard, row.id, openGear) end,
        { categoryID = "auto", x = 4, y = 2, width = width - 8, height = height - 4 })
end

-- The member's layout, with the applicants where a member has "What to do now", and the host's own buttons
-- where a member has Leave group.
local function buildHost(root, notice, party)
    local left, right = columns(root)
    addParty(left, party)
    local applicants = Session.Applicants()
    title(left, "Applicants" .. Theme.SEP .. #applicants .. " waiting")
    table_(left, {
        { key = "player", label = "Player", width = 85 },
        { key = "wants", label = "Wants", width = 70 },
        { key = "check", label = "Check", width = 180 },
        { label = "", width = 64, stretch = false, render = renderShow },
    }, applicantRows(notice, applicants), { emptyText = "No one has applied yet." })
    addTalk(right, party, true, {
        { text = "Edit notice", action = function()
            if built.actions.edit then act(built.actions.edit, Session.MyNotice()) end
        end },
        { text = "Take it down", action = function() act(Session.TakeDown) end },
    })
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

-- A chat change (my own message) changes only the messages and the statuses, and my own message is never a
-- step (steps come from the host, who has no steps list), so the two tables take their new rows in place:
-- rebuilding the tab's buttons and tables stalls the game for a moment. False when there are no tables.
local function refreshChat()
    local party = Session.Party()
    if not (party and built.party and built.messages) then return false end
    keepScroll()
    built.party:SetRows(partyRows(party))
    built.messages:SetRows(messageRows(party), true)
    placeMessages(built.messages, party)
    return true
end

-- what is Session's change: "chat" updates the tables in place, anything else rebuilds the tab.
function GroupView.Refresh(what)
    if not built then return end
    if what == "chat" and refreshChat() then return end
    keepScroll()
    built.messages, built.party = nil, nil
    if built.root then built.root:Destroy() end
    built.root = built.page:AddContainer({})
    local role = Session.Role()
    if role ~= "member" then ticked = {} end
    -- The gear window shows one applicant; it goes once they are no longer waiting.
    local showing = GearView.Showing()
    if showing and (role ~= "host" or not findApplicant(showing)) then GearView.Close() end
    local party = Session.Party()
    if role == "member" and party then
        buildMember(built.root, party)
    elseif role == "host" and Session.MyNotice() and party then
        buildHost(built.root, Session.MyNotice(), party)
    else
        buildNone(built.root)
    end
end

return GroupView
