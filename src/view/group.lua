-- Screens 4 and 5: the My group tab. What it shows depends on my role: none, member or host.
local Session = require("model/session")
local Format = require("model/format")
local Notice = require("model/notice")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Presets = require("data/presets")
local Theme = require("view/theme")
local UiLog = require("view/uilog")

local GroupView = {}

local built          -- { page, actions, root }
local ticked = {}    -- step id -> true, kept across refreshes, cleared when I leave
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
local function buttonRows(host, buttons)
    local row
    for i, b in ipairs(buttons) do
        if (i - 1) % BUTTONS_PER_ROW == 0 then row = host:AddContainer({ direction = "row" }) end
        row:AddSimpleButton(b.text, b.action, { disabled = b.disabled })
    end
end

local function presetButtons(host, hostOnly, enabled, world)
    local buttons = {}
    for _, preset in ipairs(Presets.list) do
        if (preset.hostOnly == true) == hostOnly then
            local number = preset.takesNumber and world or nil
            buttons[#buttons + 1] = { text = preset.text, disabled = not enabled,
                                      action = function() act(Session.Send, preset.id, number) end }
        end
    end
    buttonRows(host, buttons)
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

local function buildMember(root, party)
    local notice = party.notice
    root:AddTitle(heading(notice, true))
    local row = root:AddContainer({ direction = "row" })
    local left = row:AddContainer({ width = 200, grow = 1 })
    left:AddTitle("Party" .. Theme.SEP .. Notice.SeatsText(notice))
    table_(left, {
        { key = "role", label = "Role", width = 100 },
        { key = "player", label = "Player", width = 140 },
        { key = "status", label = "Status", width = 110 },
    }, partyRows(party))
    addSteps(row:AddContainer({ width = 260 }))

    root:AddTitle("Messages")
    table_(root, {
        { key = "time", label = "Time", width = 70, stretch = false },
        { key = "from", label = "From", width = 120, stretch = false },
        { key = "message", label = "Message", width = 300 },
    }, messageRows(party), { height = HEADER_HEIGHT + ROW_HEIGHT * 5 })
    root:AddTitle("Say something")
    presetButtons(root, false, true)
    root:AddTitle("Host only")
    presetButtons(root, true, false, notice.world)
    root:AddSimpleButton("Leave group", function() act(Session.Leave) end, { marginTop = 12 })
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
    local party = Session.Party()
    if role == "member" and party then
        buildMember(built.root, party)
    else
        buildNone(built.root)
    end
end

return GroupView
