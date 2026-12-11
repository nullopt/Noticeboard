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
local Confirm = require("view/confirm")
local Holder = require("view/holder")
local Alerts = require("view/alerts")

local GroupView = {}

-- { page, actions, root, shape, and what a poll updates in place: party, messages, applicants, partyHeading,
-- applicantsHeading, and sigs: each table's rows as last given (rowsSignature) }
local built
local ticked = {}    -- step id -> true, kept across refreshes while I stay in the group they were made in
local tickedIn       -- the notice id of that group
-- Sizes from the mockup (screen 5): table rows 24 high under a 30-unit header, messages five rows deep, the
-- say buttons four to a row and the host's three.
local ROW_HEIGHT, HEADER_HEIGHT = 24, 30
local MESSAGE_ROWS = 5
local PARTY_ROWS = 10   -- rows the party table shows before it scrolls (a mass can have 50 seats)
local SAY_PER_ROW, HOST_PER_ROW = 4, 3
local CELL_PADDING = 8   -- PrettyUI's table cell padding, so drawn cells line up with plain ones
local FRAME = 0x716B61FF -- the thin line around the messages
-- The message list's place, kept across rebuilds: the last message it showed (its notice and number: every answer
-- brings new tables) and where it was scrolled to.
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

-- Buttons at the right of their row; a positive one is drawn as PrettyUI's positive button.
local function rightButtons(host, buttons)
    local row = host:AddContainer({ direction = "row" })
    row:AddContainer({ grow = 1, height = 1 })
    for _, b in ipairs(buttons) do
        if b.positive then row:AddFancyButton(b.text, b.action, { variant = "positive" }) else row:AddSimpleButton(b.text, b.action) end
    end
end

-- A heading that carries a count ("Party - 3 / 5"), in a holder so a poll redraws it alone when its text changes.
local function countHeading(host, textOf)
    local h = { textOf = textOf }
    h.section = Holder.Add(host, function(inner)
        h.text = textOf()
        title(inner, h.text)
    end)
    return h
end

local function redrawHeading(h)
    if h and h.textOf() ~= h.text then Holder.Redraw(h.section) end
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

-- A table's rows as a string, from the fields its cells show: equal strings, the same cells.
local function rowsSignature(rows, keys)
    local out = {}
    for i, row in ipairs(rows) do
        local fields = {}
        for j, key in ipairs(keys) do fields[j] = tostring(row[key]) end
        out[i] = table.concat(fields, "\31")
    end
    return table.concat(out, "\30")
end

local PARTY_KEYS = { "id", "me", "role", "player", "world", "worldColour", "status", "muted" }
local APPLICANT_KEYS = { "id", "player", "wants", "check" }

-- The messages are only ever added to: the group, the newest number and how many stand for them all.
local function messagesSignature(party)
    local last = party.messages[#party.messages]
    return tostring(party.notice.id) .. "#" .. tostring(last and last.seq) .. "#" .. #party.messages
end

-- A table as high as its rows (at least one), under the header.
local function fitHeight(rows) return HEADER_HEIGHT + ROW_HEIGHT * math.max(1, #rows) end

-- stretch is said outright: the PrettyUI the game loads stretches only when told to, even with fillWidth, and a
-- table that did not kept its minimum width on a wide window.
local function table_(host, columns, rows, options)
    local opts = { fillWidth = true, stretch = true, rowHeight = ROW_HEIGHT, headerHeight = HEADER_HEIGHT, columns = columns,
                   rows = rows }
    for k, v in pairs(options or {}) do opts[k] = v end
    opts.height = opts.height or fitHeight(rows)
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
    if status == "Not ready" or status == "Away" then return Theme.MUTED end
    return Theme.STATUS.soon   -- "5 minutes", "10 minutes"
end

-- The group on show: the open one, or a completed one the server still reports (up to 15 minutes).
local function shownParty()
    return Session.Party() or Session.Finished()
end

-- The world the group is meant to be on: the latest "Hop to world N", else the notice's own world.
local function targetWorld(party)
    for i = #(party.messages or {}), 1, -1 do
        local m = party.messages[i]
        if m.preset == "hop" and type(m.number) == "number" then return m.number end
    end
    return party.notice and party.notice.world
end

-- A member's world, so the host sees who has not hopped: green on the target, amber elsewhere, dimmed when the
-- member is away (it is the last world they sent before their window closed).
local function worldColour(m, target)
    if m.away then return Theme.MUTED end
    return m.world == target and Theme.STATUS.ready or Theme.TONE.warn
end

-- One row per seat. A mass lists its key seats and its members, and counts its other open seats in one last row,
-- so a 50-seat mass does not draw 50 rows of cells on every change.
local function partyRows(party)
    local rows, openPast = {}, 0
    local mass = party.notice and party.notice.purpose == "mass"
    local target = targetWorld(party)
    for i, m in ipairs(party.members) do
        if m.name then
            local player = m.name
            if m.me then player = "You" elseif m.host then player = m.name .. " (host)" end
            local status = m.away and "Away" or m.status
            rows[#rows + 1] = { id = m.id, me = m.me, role = m.role, player = player, status = status, statusColour = statusColour(status),
                                world = m.world and tostring(m.world) or "", worldColour = m.world and worldColour(m, target) or nil }
        elseif mass and i > Bosses.MASS_KEY_SEATS then
            openPast = openPast + 1
        else
            rows[#rows + 1] = { role = m.role, player = "open on the board", status = "", muted = true }
        end
    end
    if openPast > 0 then
        rows[#rows + 1] = { role = Bosses.ANY_ROLE, player = openPast .. " more open seats", status = "", muted = true }
    end
    return rows
end

local function partyHeight(rows) return math.min(fitHeight(rows), HEADER_HEIGHT + ROW_HEIGHT * PARTY_ROWS) end

-- The host's Remove, on every seated member but me.
local function renderRemove(cell, row, width, height)
    if not row.id or row.me then return nil end
    local name = row.player
    return prettyui.SimpleButton.new(cell, "Remove", function()
        Confirm.Ask({ title = "Remove " .. name .. "?", body = name .. " loses their seat in your group.", label = "Remove",
                      onConfirm = function() act(Session.Remove, row.id) end })
    end,
        { categoryID = "auto", x = 4, y = 2, width = width - 8, height = height - 4 })
end

-- Role, Player, World, Status, and for the host a last column with Remove. A finished group has no World: worlds
-- no longer matter, and its narrower table would cut off Status. The widths are minimums the table stretches; with
-- Remove and a mass's scrollbar they fit the party column at the default window width.
local function addPartyTable(host, party, withRemove, withWorld)
    local function plain(row) return row.muted and Theme.MUTED or Theme.TEXT end
    local columns = {
        { key = "role", label = "Role", width = 80, render = colouredCell("role", plain) },
        { key = "player", label = "Player", width = 100, render = colouredCell("player", plain) },
    }
    if withWorld then
        columns[#columns + 1] = { key = "world", label = "World", width = 50,
                                  render = colouredCell("world", function(row) return row.worldColour or Theme.MUTED end) }
    end
    columns[#columns + 1] = { key = "status", label = "Status", width = 90,
                              render = colouredCell("status", function(row) return row.statusColour or Theme.MUTED end) }
    if withRemove then columns[#columns + 1] = { label = "", width = 100, stretch = false, render = renderRemove } end
    local rows = partyRows(party)
    built.sigs.party = rowsSignature(rows, PARTY_KEYS)
    return table_(host, columns, rows, { height = partyHeight(rows) })
end

local function addParty(column, party, isHost)
    built.partyHeading = countHeading(column, function()
        local shown = shownParty()
        return "Party" .. Theme.SEP .. (shown and Notice.SeatsText(shown.notice) or "")
    end)
    built.party = addPartyTable(column, party, isHost, true)
end

-- Under the left column: what closing the window does.
local function addClosingNote(column, isHost)
    column:AddText({ text = "Keep this window open. Closing it stops Noticeboard: after 2 minutes you show as away, and after 15 "
        .. (isHost and "your notice comes down." or "your seat is freed."), colour = Theme.MUTED })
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
    local m = party.messages[#party.messages]
    local last = m and (tostring(party.notice.id) .. "#" .. tostring(m.seq)) or nil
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
    built.sigs.messages = messagesSignature(party)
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
    local noticeId = Session.Party().notice.id
    if noticeId ~= tickedIn then ticked, tickedIn = {}, noticeId end
    local steps = Session.Steps()
    if #steps == 0 then
        column:AddText("Nothing yet. The host will say what to do.")
        return
    end
    local choices, kept = {}, {}
    for i, step in ipairs(steps) do
        kept[step.id] = ticked[step.id]
        choices[i] = { text = step.text, value = step.id, selected = kept[step.id] == true }
    end
    ticked = kept   -- a step that went away takes its tick with it
    column:AddCheckboxButton(choices, {
        maxLines = 0,
        onChange = function(_, values)
            ticked = {}
            for _, v in ipairs(values) do ticked[v] = true end
        end,
    })
end

-- Above "You are not in a group.": why my group ended, or the group I completed, with its members.
local function addAfterwards(root)
    local ended = Session.Ended()
    if ended then
        local endedTitle, sentence = Alerts.Text("ended", ended)
        title(root, endedTitle)
        root:AddText(sentence)
    end
    local finished = Session.Finished()
    if finished then
        title(root, "Your " .. bossName(finished.notice) .. " group is complete.")
        built.party = addPartyTable(root:AddContainer({ width = 320 }), finished, false, false)
    end
end

local function buildNone(root)
    addAfterwards(root)
    root:AddText("You are not in a group.")
    root:AddText({ text = "Post a notice, or apply to one on the board.", colour = Theme.MUTED })
    root:AddSimpleButton("Post a notice", function() built.actions.post() end)
end

-- Two columns, like the mockup (screen 5): the party on the left, the talk on the right. The party is the wider,
-- 1.4 : 1 (the owner, 2026-12-10): it has a World column, and messages are short presets.
local function columns(root)
    local row = root:AddContainer({ direction = "row", gap = 16 })
    return row:AddContainer({ width = 300, grow = 1.4 }), row:AddContainer({ width = 360, grow = 1 })
end

local function buildMember(root, party)
    local left, right = columns(root)
    addParty(left, party, false)
    addSteps(left)
    addClosingNote(left, false)
    addTalk(right, party, false, { { text = "Leave group", action = function()
        Confirm.Ask({ title = "Leave the group?", body = "You give up your seat. To come back, you would have to apply again.",
                      label = "Leave", onConfirm = function() act(Session.Leave) end })
    end } })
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
        local player, check = a.values.name or "", (Check.HostLine(Check.All(notice, a.values)))
        if a.away then player = player .. " (away)" end
        if a.nameShared then check = "Shared name. " .. check end
        rows[i] = { id = a.id, player = player, wants = a.role, check = check }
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
    addParty(left, party, true)
    built.applicantsHeading = countHeading(left, function()
        return "Applicants" .. Theme.SEP .. #Session.Applicants() .. " waiting"
    end)
    local rows = applicantRows(notice, Session.Applicants())
    built.sigs.applicants = rowsSignature(rows, APPLICANT_KEYS)
    built.applicants = table_(left, {
        { key = "player", label = "Player", width = 85 },
        { key = "wants", label = "Wants", width = 70 },
        { key = "check", label = "Check", width = 180 },
        { label = "", width = 64, stretch = false, render = renderShow },
    }, rows, { emptyText = "No one has applied yet." })
    addClosingNote(left, true)
    local buttons = {}
    if party.notice.allReady then
        buttons[#buttons + 1] = { text = "Complete group", positive = true, action = function() act(Session.Complete) end }
    end
    buttons[#buttons + 1] = { text = "Edit notice", action = function()
        if built.actions.edit then act(built.actions.edit, Session.MyNotice()) end
    end }
    buttons[#buttons + 1] = { text = "Take it down", action = function()
        Confirm.Ask({ title = "Take your notice down?", body = "It comes off the board, and everyone in your group loses their seat.",
                      label = "Take it down", onConfirm = function() act(Session.TakeDown) end })
    end }
    addTalk(right, party, true, buttons)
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
    chat = { last = nil, scrollY = 0 }   -- a new tab opens on the last message
    GroupView.Refresh()
end

-- What the tab is built around. A poll that leaves it the same costs no rebuild: my role, the notice and its
-- version (an edit), its state and whether everyone is ready, the host's steps, and an ended or completed group.
local function shape()
    local parts = { Session.Role() }
    local party = shownParty()
    if party then
        local n = party.notice
        parts[#parts + 1] = table.concat({ tostring(n.id), tostring(n.version), tostring(n.state), tostring(n.allReady == true) }, ",")
    else
        parts[#parts + 1] = ""
    end
    local steps = {}
    for i, step in ipairs(Session.Steps()) do steps[i] = step.id end
    parts[#parts + 1] = table.concat(steps, ",")
    local ended = Session.Ended()
    parts[#parts + 1] = ended and table.concat({ tostring(ended.noticeId), tostring(ended.reason), tostring(ended.at) }, ",") or ""
    parts[#parts + 1] = Session.Finished() and "finished" or ""
    return table.concat(parts, "|")
end

-- The same shape: a table whose rows changed takes its new rows, and the counted headings redraw alone, so a status,
-- an away flag, a message, an applicant or a member joining creates only that table's cells.
local function update()
    local party = shownParty()
    if party and built.party then
        local rows = partyRows(party)
        local sig = rowsSignature(rows, PARTY_KEYS)
        if sig ~= built.sigs.party then
            built.sigs.party = sig
            built.party:SetSize(nil, partyHeight(rows))   -- a mass's row count changes as members join
            built.party:SetRows(rows)
        end
    end
    redrawHeading(built.partyHeading)
    local notice = Session.MyNotice()
    if notice and built.applicants then
        local rows = applicantRows(notice, Session.Applicants())
        local sig = rowsSignature(rows, APPLICANT_KEYS)
        if sig ~= built.sigs.applicants then
            built.sigs.applicants = sig
            built.applicants:SetSize(nil, fitHeight(rows))   -- PrettyUI tells the layout; the same height changes nothing
            built.applicants:SetRows(rows)
        end
    end
    redrawHeading(built.applicantsHeading)
    if Session.Party() and built.messages then
        local sig = messagesSignature(party)
        if sig ~= built.sigs.messages then
            built.sigs.messages = sig
            keepScroll()
            built.messages:SetRows(messageRows(party), true)
            placeMessages(built.messages, party)
        end
    end
end

-- Takes Session's latest state. A changed shape rebuilds the tab; otherwise it updates in place.
function GroupView.Refresh()
    if not built then return end
    local role = Session.Role()
    -- The gear window shows one applicant; it goes once they are no longer waiting.
    local showing = GearView.Showing()
    if showing and (role ~= "host" or not findApplicant(showing)) then GearView.Close() end
    local now = shape()
    if built.root and now == built.shape then
        update()
        return
    end
    keepScroll()
    built.messages, built.party, built.applicants, built.partyHeading, built.applicantsHeading = nil, nil, nil, nil, nil
    built.sigs = {}
    if built.root then built.root:Destroy() end
    built.root = built.page:AddContainer({})
    local party = Session.Party()
    if role == "member" and party then
        buildMember(built.root, party)
    elseif role == "host" and Session.MyNotice() and party then
        buildHost(built.root, Session.MyNotice(), party)
    else
        buildNone(built.root)
    end
    built.shape = now
end

return GroupView
