-- Screen 3: posting or editing a notice. Every value is picked; the preview card redraws on each change.
local Session = require("model/session")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Theme = require("view/theme")
local Combo = require("view/combo")
local Card = require("view/card")
local UiLog = require("view/uilog")

local PostView = {}

local MAX_REQUIREMENTS = 8
local DAY = 1440
local ROW_HEIGHT, HEADER_HEIGHT = 30, 28
local WEEKDAYS = { "Thu", "Fri", "Sat", "Sun", "Mon", "Tue", "Wed" }

local open      -- { dialog, window, form, editing }
local draft
local start     -- { mode = "now"|"15"|"30"|"set", day = 0..7, slot = 0..47 }
local pending   -- the requirement being built: { type, what, value }

local TYPES = {
    { label = "Level", value = "level" },
    { label = "Kill count", value = "kills" },
    { label = "Best time", value = "time" },
    { label = "Achievement points", value = "points" },
    { label = "Wearing", value = "gear" },
}

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end

local function range(first, last, step, label)
    local out = {}
    for v = first, last, step do out[#out + 1] = { label = label and label(v) or tostring(v), value = v } end
    return out
end

local function valueItems(kind)
    if kind == "level" then return range(1, 120, 1) end
    if kind == "kills" then
        local out = {}
        for _, v in ipairs({ 1, 5, 10, 25, 50, 100, 200, 500, 1000 }) do out[#out + 1] = { label = Format.Number(v), value = v } end
        return out
    end
    if kind == "time" then return range(60, 1800, 30, function(v) return "Under " .. Format.Duration(v) end) end
    if kind == "points" then return range(500, 5000, 250, Format.Number) end
    local tiers = range(60, 100, 5, function(v) return "Tier " .. v end)
    table.insert(tiers, 8, { label = "Tier 92", value = 92 })   -- between 90 and 95
    return tiers
end

local function whatItems(kind)
    local list = kind == "level" and Choices.SKILLS or kind == "gear" and Choices.SLOTS or nil
    if not list then return { { label = "-", value = false } } end
    local out = {}
    for i, name in ipairs(list) do out[i] = { label = name, value = name } end
    return out
end

local function resetPending(kind)
    pending = { type = kind, what = whatItems(kind)[1].value, value = valueItems(kind)[1].value }
end

local function membersSeated(notice)
    return Notice.Filled(notice)
end

-- The smallest group the draft may shrink to: two, or everyone already seated.
local function minimumSize()
    return math.max(2, membersSeated(draft))
end

local function boss()
    return Bosses.Get(draft.boss) or Bosses.list[1]
end

function PostView.DefaultDraft()
    local me = Session.Me()
    return {
        id = "draft", host = me.name, postedAt = Session.Now(), boss = "amascut", mode = "Normal", purpose = "experienced",
        seats = { { role = "Base tank", member = me.name }, { role = "DPS" }, { role = "DPS" }, { role = "DPS" },
                  { role = Bosses.ANY_ROLE } },
        world = 84, startAt = nil, loot = "split",
        requirements = { { type = "level", skill = "Necromancy", min = 99 }, { type = "kills", min = 25 },
                         { type = "gear", slot = "Weapon", tier = 95 } },
        autoAccept = false,
    }
end

function PostView.Draft()
    return draft
end

local function setSize(size)
    size = math.max(minimumSize(), math.min(size, boss().maxSize))
    while #draft.seats < size do draft.seats[#draft.seats + 1] = { role = Bosses.ANY_ROLE } end
    -- Shrink from the end, never removing a seat someone sits in.
    local i = #draft.seats
    while #draft.seats > size and i > 1 do
        if not draft.seats[i].member then table.remove(draft.seats, i) end
        i = i - 1
    end
end

local function setBoss(id)
    draft.boss = id
    local b = boss()
    draft.mode = b.modes[1]
    for i, seat in ipairs(draft.seats) do seat.role = i == 1 and b.roles[1] or Bosses.ANY_ROLE end
    draft.requirements = {}
    setSize(#draft.seats)
end

local function dayStart(minutes)
    return math.floor(minutes / DAY) * DAY
end

local function applyStart()
    local now = Session.Now()
    if start.mode == "now" then draft.startAt = nil
    elseif start.mode == "15" or start.mode == "30" then draft.startAt = now + tonumber(start.mode)
    else
        local at = dayStart(now) + start.day * DAY + start.slot * 30
        if at <= now then draft.startAt = nil else draft.startAt = at end
    end
end

local redraw

local SETTERS = {
    boss = setBoss,
    size = setSize,
    mode = function(v) draft.mode = v end,
    purpose = function(v) draft.purpose = v end,
    world = function(v) draft.world = v end,
    loot = function(v) draft.loot = v end,
    autoAccept = function(v) draft.autoAccept = v == true end,
    role = function(v, index) if draft.seats[index] then draft.seats[index].role = v end end,
    start = function(v)
        if type(v) == "number" then
            local now = Session.Now()
            start.mode, start.day, start.slot = "set", math.floor((v - dayStart(now)) / DAY), math.floor((v % DAY) / 30)
        else
            start.mode = v
        end
        applyStart()
    end,
}

-- Fields: boss, mode, purpose, size, world, start ("now", "15", "30" or minutes), loot, autoAccept, role (with a seat index).
function PostView.Set(field, value, index)
    local setter = SETTERS[field]
    if not setter then return end
    setter(value, index)
    if redraw then redraw() end
end

function PostView.AddRequirement(req)
    if #draft.requirements >= MAX_REQUIREMENTS then return end
    draft.requirements[#draft.requirements + 1] = req
    if redraw then redraw() end
end

function PostView.RemoveRequirement(index)
    table.remove(draft.requirements, index)
    if redraw then redraw() end
end

local function labelled(host, label)
    host:AddText({ text = label, colour = Theme.MUTED, marginTop = 8 })
end

local function itemsOf(list, nameKey)
    local out = {}
    for i, e in ipairs(list) do out[i] = { label = e[nameKey or "name"], value = e.id } end
    return out
end

local function strings(list)
    local out = {}
    for i, s in ipairs(list) do out[i] = { label = s, value = s } end
    return out
end

local function addStarts(form)
    labelled(form, "Starts")
    Combo.Add(form, {
        { label = "Now", value = "now" }, { label = "In 15 minutes", value = "15" },
        { label = "In 30 minutes", value = "30" }, { label = "Set a time", value = "set" },
    }, start.mode, function(v) PostView.Set("start", v) end)
    if start.mode ~= "set" then return end
    local now, days = Session.Now(), {}
    for d = 0, 7 do
        local label = d == 0 and "Today" or d == 1 and "Tomorrow" or WEEKDAYS[(math.floor(now / DAY) + d) % 7 + 1]
        days[#days + 1] = { label = label, value = d }
    end
    Combo.Add(form, days, start.day, function(v) start.day = v; applyStart(); redraw() end)
    Combo.Add(form, range(0, 47, 1, function(slot) return Format.Clock(slot * 30) end), start.slot,
        function(v) start.slot = v; applyStart(); redraw() end)
end

local function requirementRows()
    local rows = {}
    for i, req in ipairs(draft.requirements) do
        local kind = TYPES[1].label
        for _, t in ipairs(TYPES) do if t.value == req.type then kind = t.label end end
        rows[i] = { index = i, kind = kind, what = req.skill or req.slot or "", amount = Check.Label(req) }
    end
    return rows
end

local function renderRemove(cell, row, width, height)
    return prettyui.SimpleButton.new(cell, "Remove", function() UiLog.Safely(PostView.RemoveRequirement, row.index) end,
        { x = 6, y = 4, width = width - 12, height = height - 8 })
end

local function pendingRequirement()
    local kind, what, value = pending.type, pending.what, pending.value
    if kind == "level" then return { type = kind, skill = what, min = value } end
    if kind == "time" then return { type = kind, max = value } end
    if kind == "gear" then return { type = kind, slot = what, tier = value } end
    return { type = kind, min = value }
end

local function addRequirements(form)
    labelled(form, "Requirements")
    local rows = requirementRows()
    form:AddTable({
        fillWidth = true, rowHeight = ROW_HEIGHT, headerHeight = HEADER_HEIGHT,
        height = HEADER_HEIGHT + ROW_HEIGHT * math.max(1, #rows), emptyText = "No requirements", rows = rows,
        columns = {
            { key = "kind", label = "Type", width = 110 },
            { key = "what", label = "What", width = 100 },
            { key = "amount", label = "At least", width = 150 },
            { label = "", width = 90, stretch = false, render = renderRemove },
        },
    })
    Combo.Add(form, TYPES, pending.type, function(v) resetPending(v); redraw() end)
    Combo.Add(form, whatItems(pending.type), pending.what, function(v) pending.what = v end,
        { disabled = pending.type ~= "level" and pending.type ~= "gear" })
    Combo.Add(form, valueItems(pending.type), pending.value, function(v) pending.value = v end)
    form:AddSimpleButton("Add", function() UiLog.Safely(PostView.AddRequirement, pendingRequirement()) end,
        { disabled = #draft.requirements >= MAX_REQUIREMENTS })
end

local function addForm(form)
    local b = boss()
    labelled(form, "Boss")
    Combo.Add(form, itemsOf(Bosses.list), draft.boss, function(v) PostView.Set("boss", v) end)
    labelled(form, "Mode")
    Combo.Add(form, strings(b.modes), draft.mode, function(v) PostView.Set("mode", v) end)
    labelled(form, "Purpose")
    Combo.Add(form, itemsOf(Choices.PURPOSES), draft.purpose, function(v) PostView.Set("purpose", v) end)
    labelled(form, "Group size")
    Combo.Add(form, range(minimumSize(), b.maxSize, 1), #draft.seats, function(v) PostView.Set("size", v) end)
    labelled(form, "World")
    local worlds = {}
    for i, e in ipairs(Worlds.Entries()) do worlds[i] = { label = e.label, value = e.id } end
    Combo.Add(form, worlds, draft.world, function(v) PostView.Set("world", v) end)
    labelled(form, "Roles")
    for i, seat in ipairs(draft.seats) do
        local roles = {}
        for _, role in ipairs(b.roles) do roles[#roles + 1] = role end
        roles[#roles + 1] = Bosses.ANY_ROLE
        local items = {}
        for j, role in ipairs(roles) do items[j] = { label = i == 1 and role .. " (me)" or role, value = role } end
        Combo.Add(form, items, seat.role, function(v) PostView.Set("role", v, i) end)
    end
    addStarts(form)
    labelled(form, "Loot")
    Combo.Add(form, itemsOf(Choices.LOOT), draft.loot, function(v) PostView.Set("loot", v) end)
    addRequirements(form)
    form:AddCheckboxButton({ { text = "Accept anyone who meets all of them", value = "auto", selected = draft.autoAccept } }, {
        onChange = function(_, values) PostView.Set("autoAccept", #values > 0) end,
    })
end

local function addPreview(column)
    column:AddTitle("How it will look")
    Card.Add(column, draft, Session.Me(), Session.Now())
    column:AddText({ text = "Your notice comes down by itself when the group is full or you log out.", colour = Theme.MUTED })
end

local function build()
    if open.form then open.form:Destroy() end
    open.form = open.window:AddContainer({ direction = "row" })
    addForm(open.form:AddContainer({ width = 300, grow = 1 }))
    addPreview(open.form:AddContainer({ width = 230 }))
end

redraw = function()
    if open then UiLog.Safely(build) end
end

function PostView.Close()
    if open then open.dialog:Destroy() end
    open = nil
end

local function save()
    if open.editing then Session.Edit(draft) else Session.Pin(draft) end
    return true
end

-- notice: my notice to edit, or nil to post a new one.
function PostView.Open(parent, notice)
    PostView.Close()
    draft = notice and copy(notice) or PostView.DefaultDraft()
    start = { mode = draft.startAt and "set" or "now", day = 0, slot = 0 }
    if draft.startAt then
        start.day = math.floor((draft.startAt - dayStart(Session.Now())) / DAY)
        start.slot = math.floor((draft.startAt % DAY) / 30)
    end
    resetPending("level")
    open = { editing = notice ~= nil }
    open.dialog = prettyui.Dialog.new(parent, {
        title = notice and "Edit your notice" or "Post a notice",
        width = 780,
        height = 540,
        modal = true,
        actions = {
            { label = "Cancel" },
            { label = notice and "Save changes" or "Pin it to the board", variant = "positive", onClick = save },
        },
        content = function(window)
            open.window = window
            build()
        end,
    })
    return open.dialog
end

return PostView
