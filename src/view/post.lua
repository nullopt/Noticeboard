-- Screen 3: posting or editing a notice. Every value is picked; the preview card redraws on each change.
local Session = require("model/session")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local MyWorld = require("model/myworld")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Achievements = require("data/achievements")
local Theme = require("view/theme")
local Combo = require("view/combo")
local Card = require("view/card")
local UiLog = require("view/uilog")
local Holder = require("view/holder")

local PostView = {}

local MAX_REQUIREMENTS = 8
local ROW_HEIGHT, HEADER_HEIGHT = 26, 26

local open      -- { dialog, window, form, editing }
local draft
local start     -- "keep" (an edit, start untouched), "now", "15" or "30"
local pending   -- the requirement being built: { type, what, value }

local MAX_POINTS = 2208   -- the highest combat score in the game, from the owner on 2026-12-09

local TYPES = {
    { label = "Level", value = "level" },
    { label = "Kill count", value = "kills" },
    { label = "Best time", value = "time" },
    { label = "Achievement points", value = "points" },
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
    if kind == "points" then
        local out = range(500, 2000, 250, Format.Number)
        out[#out + 1] = { label = Format.Number(MAX_POINTS), value = MAX_POINTS }
        return out
    end
    return {}
end

local function whatItems(kind)
    local list = kind == "level" and Choices.SKILLS or nil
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
        world = nil, startAt = nil, loot = "split",
        requirements = { { type = "level", skill = "Necromancy", min = 99 }, { type = "kills", min = 25 } },
        autoAccept = false,
    }
end

function PostView.Draft()
    return draft
end

-- The most seats the draft may have: the boss's instance limit for a Mass, its usual team size otherwise.
local function sizeLimit(purpose)
    return Bosses.SizeLimit(boss(), purpose or draft.purpose)
end

-- A purpose is offered when the boss has what it needs (Achievements needs combat tasks) and its size limit holds
-- everyone already seated. Mass holds the most, so it is always offered.
local function offers(purpose)
    if purpose == "achievements" and #Achievements.ForBoss(draft.boss) == 0 then return false end
    return sizeLimit(purpose) >= minimumSize()
end

local function setSize(size)
    size = math.max(minimumSize(), math.min(size, sizeLimit()))
    while #draft.seats < size do draft.seats[#draft.seats + 1] = { role = Bosses.ANY_ROLE } end
    -- Shrink from the end, never removing a seat someone sits in.
    local i = #draft.seats
    while #draft.seats > size and i > 1 do
        if not draft.seats[i].member then table.remove(draft.seats, i) end
        i = i - 1
    end
end

-- An Achievements notice goes for one of the boss's tasks: the first, unless the one it names is on the list.
-- That covers a boss change, and an edit of a task this build does not know, which "Going for" could not show.
local function fitGoal()
    if draft.purpose == "achievements" then
        local tasks, kept = Achievements.ForBoss(draft.boss), false
        for _, a in ipairs(tasks) do kept = kept or a.id == draft.achievement end
        if not kept then draft.achievement = tasks[1] and tasks[1].id end
    else
        draft.achievement = nil
    end
end

-- After a purpose or boss change: a mass names roles for its first seats only, and the goal fits the boss.
local function fitPurpose()
    setSize(#draft.seats)
    if draft.purpose == "mass" then
        for i = Bosses.MASS_KEY_SEATS + 1, #draft.seats do draft.seats[i].role = Bosses.ANY_ROLE end
    end
    fitGoal()
end

local function setPurpose(purpose)
    draft.purpose = purpose
    fitPurpose()
end

local function setBoss(id)
    draft.boss = id
    local b = boss()
    draft.mode = b.modes[1]
    for i, seat in ipairs(draft.seats) do seat.role = i == 1 and b.roles[1] or Bosses.ANY_ROLE end
    draft.requirements = {}
    -- The boss list only offers bosses whose Mass holds everyone seated, so Mass is the last resort.
    if not offers(draft.purpose) then draft.purpose = offers("experienced") and "experienced" or "mass" end
    fitPurpose()
end

local function applyStart()
    if start == "keep" then draft.startAt = open and open.keptStart
    elseif start == "now" then draft.startAt = nil
    elseif start == "15" or start == "30" then draft.startAt = Session.Now() + tonumber(start) end
end

-- What the form would send: 0, 15 or 30 minutes from now, or nil to keep an edited notice's start.
local START_IN = { now = 0, ["15"] = 15, ["30"] = 30 }

function PostView.StartIn()
    return START_IN[start]
end

local redraw

local SETTERS = {
    boss = setBoss,
    size = setSize,
    mode = function(v) draft.mode = v end,
    purpose = setPurpose,
    achievement = function(v) if draft.purpose == "achievements" then draft.achievement = v end end,
    loot = function(v) draft.loot = v end,
    world = function(v) draft.world = v or nil end,   -- false is "Pick a world"
    autoAccept = function(v) draft.autoAccept = v == true end,
    role = function(v, index) if draft.seats[index] then draft.seats[index].role = v end end,
    start = function(v)
        if START_IN[v] == nil and not (v == "keep" and open and open.editing) then return end
        start = v
        applyStart()
    end,
}

-- The part of the form a field's change makes stale, besides the preview (which every change redraws).
local STALE = { boss = "boss", size = "roles", purpose = "purpose" }

-- Fields: boss, mode, purpose, achievement (a task ID), size, world, start ("now", "15" or "30"), loot, autoAccept,
-- role (with a seat index).
function PostView.Set(field, value, index)
    local setter = SETTERS[field]
    if not setter then return end
    setter(value, index)
    if redraw then redraw(STALE[field]) end
end

function PostView.AddRequirement(req)
    if #draft.requirements >= MAX_REQUIREMENTS then return end
    draft.requirements[#draft.requirements + 1] = req
    if redraw then redraw("requirements") end
end

function PostView.RemoveRequirement(index)
    table.remove(draft.requirements, index)
    if redraw then redraw("requirements") end
end

-- Layout, after the mockup: a label column on the left with related controls side by side, the preview on
-- the right, all on one screen. Combo widths leave room for their longest starting label.
PostView.FORM_WIDTH = 540
local LABEL_WIDTH = 100
local ROLES_PER_ROW = 3
local REQUIREMENT_ROWS = 3   -- rows shown before the table scrolls

-- A row of the form: the label, then the controls added by fill(row).
local function line(form, label, fill)
    local row = form:AddContainer({ direction = "row" })
    row:AddText({ text = label, width = LABEL_WIDTH, maxLines = 1 })
    fill(row)
    return row
end

local function itemsOf(list, nameKey)
    local out = {}
    for i, e in ipairs(list) do out[i] = { label = e[nameKey or "name"], value = e.id } end
    return out
end

local function strings(list, suffix)
    local out = {}
    for i, s in ipairs(list) do out[i] = { label = s .. (suffix or ""), value = s } end
    return out
end

local function startItems()
    local items = {
        { label = "Now", value = "now" }, { label = "In 15 minutes", value = "15" }, { label = "In 30 minutes", value = "30" },
    }
    if open.editing then table.insert(items, 1, { label = "Keep the start time", value = "keep" }) end
    return items
end

local function addStarts(form)
    line(form, "Starts", function(row)
        Combo.Add(row, startItems(), start, function(v) PostView.Set("start", v) end, { width = 170 })
    end)
end

-- One box per seat; a mass has boxes for its key seats only, and counts the open seats after them.
local function addRoles(form, b)
    local roles = {}
    for _, role in ipairs(b.roles) do roles[#roles + 1] = role end
    roles[#roles + 1] = Bosses.ANY_ROLE
    local shown = #draft.seats
    if draft.purpose == "mass" then shown = math.min(shown, Bosses.MASS_KEY_SEATS) end
    -- A mass counts its other seats in the label's place on the last row of boxes ("+34 more"; the preview says
    -- what they are). A row of its own made the form outgrow the dialog and scroll, and after the boxes the
    -- count was cut off at the form's edge.
    local extra = #draft.seats - shown
    local lastRowStart = shown - (shown - 1) % ROLES_PER_ROW
    local row
    for i = 1, shown do
        local seat = draft.seats[i]
        if (i - 1) % ROLES_PER_ROW == 0 then
            row = form:AddContainer({ direction = "row" })
            if i > 1 and i == lastRowStart and extra > 0 then
                row:AddText({ text = "+" .. extra .. " more", colour = Theme.MUTED, width = LABEL_WIDTH, maxLines = 1 })
            else
                row:AddText({ text = i == 1 and "Roles" or "", width = LABEL_WIDTH, maxLines = 1 })
            end
        end
        Combo.Add(row, strings(roles, i == 1 and " (me)" or nil), seat.role, function(v) PostView.Set("role", v, i) end,
            { width = i == 1 and 150 or 130 })
    end
end

local function goalItems()
    local out = {}
    for i, a in ipairs(Achievements.ForBoss(draft.boss)) do out[i] = { label = a.name, value = a.id } end
    return out
end

-- "Going for": the task an Achievements notice names. Nothing for any other purpose.
local function addGoal(form)
    if draft.purpose ~= "achievements" then return end
    line(form, "Going for", function(row)
        Combo.Add(row, goalItems(), draft.achievement, function(v) PostView.Set("achievement", v) end, { width = 300 })
    end)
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
    return prettyui.SimpleButton.new(cell, "remove", function() UiLog.Safely(PostView.RemoveRequirement, row.index) end,
        { categoryID = "auto", x = 4, y = 2, width = width - 8, height = height - 4 })
end

local function pendingRequirement()
    local kind, what, value = pending.type, pending.what, pending.value
    if kind == "level" then return { type = kind, skill = what, min = value } end
    if kind == "time" then return { type = kind, max = value } end
    return { type = kind, min = value }
end

local function addRequirements(form)
    form:AddTitle("Requirements")
    local parts = open.parts
    parts.requirements = form:AddTable({
        fillWidth = true, stretch = true, rowHeight = ROW_HEIGHT, headerHeight = HEADER_HEIGHT,   -- stretch said outright: the game's PrettyUI stretches only when told
        height = HEADER_HEIGHT + ROW_HEIGHT * REQUIREMENT_ROWS, emptyText = "No requirements", rows = requirementRows(),
        columns = {
            { key = "kind", label = "Type", width = 130 },
            { key = "what", label = "What", width = 120 },
            { key = "amount", label = "At least", width = 170 },
            { label = "", width = 80, stretch = false, render = renderRemove },
        },
    })
    local row = form:AddContainer({ direction = "row" })
    Combo.Add(row, TYPES, pending.type, function(v) resetPending(v); redraw("pending") end, { width = 190 })
    parts.what = Combo.Add(row, whatItems(pending.type), pending.what, function(v) pending.what = v end,
        { width = 140, disabled = pending.type ~= "level" })
    parts.value = Combo.Add(row, valueItems(pending.type), pending.value, function(v) pending.value = v end, { width = 130 })
    parts.add = row:AddSimpleButton("Add", function() UiLog.Safely(PostView.AddRequirement, pendingRequirement()) end,
        { width = 50, disabled = #draft.requirements >= MAX_REQUIREMENTS })
    form:AddCheckboxButton({ { text = "Accept anyone who meets all of them", value = "auto", selected = draft.autoAccept } }, {
        onChange = function(_, values) PostView.Set("autoAccept", #values > 0) end,
    })
end

-- Every world, starting on the one you are on (see Open); with no world yet, "Pick a world" goes first.
local function worldItems()
    local items = {}
    if not draft.world then items[1] = { label = "Pick a world", value = false } end
    for _, e in ipairs(Worlds.Entries()) do items[#items + 1] = { label = e.label, value = e.id } end
    return items
end

local function modeItems() return strings(boss().modes, " mode") end
local function sizeItems() return range(minimumSize(), sizeLimit(), 1) end

-- Bosses a group of everyone already seated fits: in an edit, a boss whose Mass is smaller is not offered.
local function bossItems()
    local out = {}
    for _, b in ipairs(Bosses.list) do
        if Bosses.SizeLimit(b, "mass") >= minimumSize() then out[#out + 1] = { label = b.name, value = b.id } end
    end
    return out
end

local function purposeItems()
    local out = {}
    for _, p in ipairs(Choices.PURPOSES) do
        if offers(p.id) then out[#out + 1] = { label = p.name, value = p.id } end
    end
    return out
end

local function addForm(form)
    local parts = open.parts
    form:AddTitle("The group")
    line(form, "Boss", function(row)
        Combo.Add(row, bossItems(), draft.boss, function(v) PostView.Set("boss", v) end, { width = 200 })
        parts.mode = Combo.Add(row, modeItems(), draft.mode, function(v) PostView.Set("mode", v) end, { width = 140 })
    end)
    line(form, "Purpose", function(row)
        parts.purpose = Combo.Add(row, purposeItems(), draft.purpose, function(v) PostView.Set("purpose", v) end, { width = 200 })
    end)
    parts.goal = Holder.Add(form, addGoal)
    line(form, "Group size", function(row)
        parts.size = Combo.Add(row, sizeItems(), #draft.seats, function(v) PostView.Set("size", v) end, { width = 70 })
        row:AddText({ text = "World", width = 50, maxLines = 1 })
        Combo.Add(row, worldItems(), draft.world or false, function(v) PostView.Set("world", v) end, { width = 270 })
    end)
    parts.roles = Holder.Add(form, function(host) addRoles(host, boss()) end)
    addStarts(form)
    line(form, "Loot", function(row)
        Combo.Add(row, itemsOf(Choices.LOOT), draft.loot, function(v) PostView.Set("loot", v) end, { width = 150 })
    end)
    addRequirements(form)
end

local function addPreview(column)
    column:AddTitle("How it will look")
    open.parts.preview = Holder.Add(column, function(host) Card.Add(host, draft, Session.Me(), Session.Now()) end)
    column:AddText({ text = "Your notice comes down by itself when the group is full, or 15 minutes after you close Noticeboard.", colour = Theme.MUTED })
end

local save

-- Whether the button may be pressed: the world is one the server knows, and no save is waiting for its answer.
local function canPin()
    return Worlds.Get(draft.world) ~= nil and not open.saving
end

-- Cancel and Pin sit under the form, right-aligned. They are not dialog actions: PrettyUI pins those to the
-- bottom of the content, and its relayout measures them by where they already sit, so each rebuild of the
-- form pushed them further down.
local function addActions(host)
    local row = host:AddContainer({ direction = "row" })
    row:AddContainer({ grow = 1 })
    row:AddFancyButton("Cancel", function() UiLog.Safely(PostView.Close) end)
    -- No listed world, no notice: nobody could find the group.
    open.parts.pin = row:AddFancyButton(open.editing and "Save changes" or "Pin it to the board",
        function() UiLog.Safely(save) end, { variant = "positive", disabled = not canPin() })
end

-- Built once per Open. Picks then redraw only the parts they change (see refresh): every combo box builds
-- its whole dropdown up front, so rebuilding the form on each pick stalled the game for a moment.
local function build()
    open.parts = {}
    open.form = open.window:AddContainer({})
    local columns = open.form:AddContainer({ direction = "row" })
    addForm(columns:AddContainer({ width = PostView.FORM_WIDTH }))
    addPreview(columns:AddContainer({ width = 230, grow = 1 }))
    addActions(open.form)
end

-- The parts of the form made stale since the last redraw: boss, purpose, roles, requirements, pending.
local stale = {}

-- Draws the stale parts again in place, and the preview, which every change touches.
local function refresh()
    local parts, p = stale, open.parts
    stale = {}
    if parts.boss then
        Combo.SetItems(p.mode, modeItems(), draft.mode)
        parts.purpose, parts.requirements = true, true
    end
    if parts.purpose then
        Combo.SetItems(p.purpose, purposeItems(), draft.purpose)
        Combo.SetItems(p.size, sizeItems(), #draft.seats)
        Holder.Redraw(p.goal)
        parts.roles = true
    end
    if parts.roles then Holder.Redraw(p.roles) end
    if parts.requirements then
        p.requirements:SetRows(requirementRows())
        p.add:SetDisabled(#draft.requirements >= MAX_REQUIREMENTS)
    end
    if parts.pending then
        Combo.SetItems(p.what, whatItems(pending.type), pending.what)
        p.what:SetDisabled(pending.type ~= "level")
        Combo.SetItems(p.value, valueItems(pending.type), pending.value)
    end
    p.pin:SetDisabled(not canPin())
    Holder.Redraw(p.preview)
end

-- Redraws happen on the next game tick, never inside a pick: PrettyUI's combo box still uses itself after its
-- onChange returns (it closes its dropdown), so destroying it there raises in the client.
local REDRAW_KEY = "noticeboard-post-redraw"
local redrawPending = false

local function cancelRedraw()
    if redrawPending then Event.Logic.Unsubscribe(REDRAW_KEY) end
    redrawPending = false
    stale = {}
end

-- part: what the change made stale besides the preview, or nil for the preview alone.
redraw = function(part)
    if not open then return end
    if part then stale[part] = true end
    if redrawPending then return end
    redrawPending = true
    Event.Logic.Subscribe(REDRAW_KEY, function()
        redrawPending = false
        Event.Logic.Unsubscribe(REDRAW_KEY)
        if open then UiLog.Safely(refresh) end
    end)
end

function PostView.Close()
    cancelRedraw()
    if open then open.dialog:Destroy() end
    open = nil
end

-- The dialog is closing: forget it, so a pending redraw has nothing to rebuild.
local function finish()
    cancelRedraw()
    open = nil
    return true
end

-- Sends the form and waits for the server: the button stays off until it answers. A yes closes the form; a
-- refusal leaves it as it was (the error popup says why). An answer for a form closed meanwhile does nothing.
save = function()
    if open.saving then return end
    local mine = open
    mine.saving = true
    open.parts.pin:SetDisabled(true)
    local function onDone(ok)
        if open ~= mine then return end
        if ok then
            PostView.Close()
        else
            mine.saving = false
            mine.parts.pin:SetDisabled(not canPin())
        end
    end
    local sent, err = pcall(function()
        if mine.editing then Session.Edit(draft, PostView.StartIn(), onDone)
        else Session.Pin(draft, PostView.StartIn(), onDone) end
    end)
    if not sent then
        mine.saving = false
        mine.parts.pin:SetDisabled(not canPin())
        error(err, 0)
    end
end

-- notice: my notice to edit, or nil to post a new one.
function PostView.Open(parent, notice)
    PostView.Close()
    draft = notice and copy(notice) or PostView.DefaultDraft()
    fitGoal()
    local here = MyWorld.Read()   -- the world you are on, if the server lists it; you can still pick another
    if here and Worlds.Get(here) then draft.world = here end
    start = notice and "keep" or "now"
    resetPending("level")
    open = { editing = notice ~= nil, keptStart = draft.startAt }
    local ok, dialog = pcall(prettyui.Dialog.new, parent, {
        categoryID = "auto",
        title = notice and "Edit your notice" or "Post a notice",
        width = 860,
        height = 640,
        modal = true,
        onDismiss = finish,
        content = function(window)
            open.window = window
            build()
        end,
    })
    if not ok then
        local window = open.window
        open = nil
        if window then window:Destroy() end
        error(dialog, 0)
    end
    open.dialog = dialog
    return dialog
end

return PostView
