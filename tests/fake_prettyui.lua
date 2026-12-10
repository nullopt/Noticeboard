-- A fake PrettyUI that records the tree a view builds, so tests can read it.
-- Unknown method names raise, so a typo fails a test instead of the client.
local Fake = { roots = {} }

local ADD = {
    AddText = "Text", AddTitle = "Title", AddDivider = "Divider", AddPanel = "Panel", AddContainer = "Container",
    AddTabs = "Tabs", AddComboBox = "ComboBox", AddList = "List", AddTable = "Table",
    AddSimpleButton = "SimpleButton", AddFancyButton = "FancyButton", AddCheckboxButton = "CheckboxButton",
    AddRadioButton = "RadioButton", AddItemGrid = "ItemGrid", AddItemSlot = "ItemSlot", AddSlider = "Slider",
}

local HOSTS = { Window = true, Panel = true, SimpleView = true, TabPage = true, Container = true }

local methods = {}
local Node = {}

local function lastTable(args)
    for i = #args, 1, -1 do
        if type(args[i]) == "table" then return args[i] end
    end
    return {}
end

local function newNode(kind, parent, args)
    local node = { kind = kind, args = args, children = {}, parent = parent, destroyed = false }
    node.options = lastTable(args)
    if HOSTS[kind] then
        node.content = { _owner = node }   -- raw children made with NewComponent land under this node
        node.root = { width = 900, height = 560 }
    end
    -- A table scrolls in its own view (PrettyUI's Table.scrollView); this one records the position it is given.
    if kind == "Table" then node.scrollView = { scrollY = 0, SetScrollPosition = function(view, y) view.scrollY = y end } end
    if parent then parent.children[#parent.children + 1] = node end
    return setmetatable(node, Node)
end

Node.__index = function(node, key)
    local m = methods[key]
    if m then return m end
    if type(key) == "string" and key:match("^%u") then error("fake prettyui: unknown method " .. key, 2) end
    return nil
end

-- Content text for text-like nodes and buttons.
local function initContent(node, kind, args)
    local first = args[1]
    if kind == "Text" or kind == "Title" then
        node.content = type(first) == "table" and first.text or first
        if type(first) ~= "table" then node.options = { text = first } end
    elseif kind == "SimpleButton" or kind == "FancyButton" then
        node.content, node.action = args[1], args[2]
        node.options = type(args[3]) == "table" and args[3] or {}
        node.disabled = node.options.disabled == true
    end
end

-- The native combo box takes whole-number entry IDs only ("Invalid value type, expected int" on Beta).
local function checkEntryIDs(entries)
    for _, e in ipairs(entries or {}) do
        local entryID = type(e) == "table" and (e.id or e.value) or nil
        if entryID ~= nil and (type(entryID) ~= "number" or entryID ~= math.floor(entryID)) then
            error("fake prettyui: combo box entry id must be an integer, got " .. tostring(entryID), 3)
        end
    end
end

local function addChild(kind)
    return function(self, ...)
        local args = { ... }
        local node = newNode(kind, self, args)
        initContent(node, kind, args)
        if kind == "ComboBox" then
            checkEntryIDs(node.options.entries)
            node.disabled = node.options.disabled == true
        end
        -- An item slot draws its object as a native sprite in node.item, as PrettyUI's ItemSlot does; a grid's
        -- filled cells are such slots, reached with GetSlot(index).
        if kind == "ItemSlot" and args[1] ~= nil then node.item = newNode("Sprite", node, {}) end
        if kind == "ItemGrid" then
            node.slots = {}
            for i = 1, (node.options.columns or 1) * (node.options.rows or 1) do
                node.slots[i] = { item = (args[1] or {})[i] ~= nil and newNode("Sprite", node, {}) or nil }
            end
        end
        if kind == "Tabs" then
            node.pages = {}
            for i = 1, #(args[1] or {}) do node.pages[i] = newNode("TabPage", node, {}) end
            node.active = node.options.activeIndex or 1
        end
        return node
    end
end

for name, kind in pairs(ADD) do methods[name] = addChild(kind) end

local function markDestroyed(node)
    node.destroyed = true
    for _, child in ipairs(node.children) do markDestroyed(child) end
end

-- AddText and AddTitle return native text. PrettyUI removes only Lua components from the flow layout when
-- they are destroyed (core/layout.lua Layout.manage), so destroying added text leaves its space behind.
local NATIVE = { Text = true, Title = true }

function methods.Destroy(self)
    if self.destroyed then return end
    if NATIVE[self.kind] and self.parent and not self.parent.destroyed then
        error("fake prettyui: destroying added " .. self.kind .. " leaves a gap in the layout; put it in a container", 2)
    end
    markDestroyed(self)
    local parent = self.parent
    if not parent then return end
    for i, child in ipairs(parent.children) do
        if child == self then table.remove(parent.children, i); break end
    end
end

local NOOPS = { "Show", "Hide", "RefreshLayout", "RefreshRowBackgrounds", "Refresh", "SetScrollPosition" }
for _, name in ipairs(NOOPS) do methods[name] = function() end end

function methods.SetSize(self, ...) self.size = { ... } end
-- The real client draws nonzero-category components (made with NewComponent) over category-zero content
-- whatever the construction order, so artwork meant to sit underneath has to be moved to the back.
-- backOrder: a later move puts the component further back.
local backMoves = 0
function methods.MoveToBack(self) backMoves = backMoves + 1; self.movedToBack, self.backOrder = true, backMoves end
function methods.SetPos(self, ...) self.pos = { ... } end
function methods.SetAssociatedObject(self, objectId) self.object = objectId end
function methods.SetModel(self, modelType, modelId) self.modelType, self.modelId = modelType, modelId end
-- As PrettyUI's Window:Close: onClose first, then the window hides.
function methods.Close(self)
    if self.options.onClose then self.options.onClose(self) end
    self.hidden = true
end
function methods.SetTitle(self, title) self.title = title end
function methods.SetHidden(self, hidden) self.hidden = hidden end
-- As prettyui/src/tabs.lua: onChange hears a change of tab, unless notify is false.
function methods.SetActive(self, index, notify)
    local previous = self.active
    self.active = index
    if notify ~= false and previous ~= index and self.options.onChange then
        self.options.onChange(self, index, nil, self.pages and self.pages[index])
    end
end
function methods.GetActiveIndex(self) return self.active or 1 end
function methods.GetPage(self, index) return self.pages[index] end
function methods.GetSlot(self, index) return self.slots[index] end
function methods.SetDisabled(self, a, b)
    if self.kind == "Tabs" then return end
    self.disabled = a == true
end
function methods.SetRows(self, rows) self.options.rows = rows end
function methods.GetRows(self) return self.options.rows end
function methods.SetEntries(self, entries, selectedID)
    checkEntryIDs(entries); self.options.entries = entries; self.options.selectedID = selectedID or 1
end
function methods.Select(self, id) self.options.selectedID = id end
function methods.SetSelected(self, id, selected) self.options.selectedID = id; self.selectedValue = selected end
function methods.GetSelectedValues(self)
    local out = {}
    for _, c in ipairs(self.args[1] or {}) do
        if type(c) == "table" and c.selected then out[#out + 1] = c.value end
    end
    return out
end
function methods.IsSelected(self, value)
    for _, v in ipairs(methods.GetSelectedValues(self)) do
        if v == value then return true end
    end
    return false
end
function methods.SetObjects(self, objects) self.args[1] = objects end
function methods.SetValue(self, value) self.value = value end
function methods.GetValue(self) return self.value end
function methods.SetText(self, text) self.content = text end

-- Every root needs categoryID = "auto": separately constructed roots do not inherit it (05-component-ids.md).
local AUTO_ROOTS = { Window = true, SimpleView = true, Panel = true, Dialog = true, Confirm = true, AchievementPopup = true }

local function root(kind, parent, args)
    if AUTO_ROOTS[kind] and lastTable(args).categoryID ~= "auto" then
        error("fake prettyui: " .. kind .. " root needs categoryID = \"auto\"", 3)
    end
    local node = newNode(kind, nil, args)
    node.parentComponent = parent
    Fake.roots[#Fake.roots + 1] = node
    return node
end

local function constructor(kind)
    return { new = function(parent, ...) return root(kind, parent, { ... }) end }
end

local function dialog(parent, options, kind)
    local node = root(kind, parent, { options })
    node.actions = options.actions or {}
    node.window = newNode("Window", node, { {} })
    if options.content then options.content(node.window) end
    return node
end

local function confirmActions(options)
    local function run(fn) return function() return fn == nil or fn() ~= false end end
    return {
        { label = options.cancelLabel or "CANCEL", onClick = run(options.onCancel) },
        { label = options.confirmLabel or "CONFIRM", variant = options.confirmVariant or "positive", onClick = run(options.onConfirm) },
    }
end

function Fake.install()
    Fake.roots = {}
    prettyui = {
        Window = constructor("Window"),
        SimpleView = constructor("SimpleView"),
        Panel = constructor("Panel"),
        SimpleButton = { new = function(parent, content, action, options)
            local node = root("SimpleButton", parent, { content, action, options })
            initContent(node, "SimpleButton", { content, action, options })
            return node
        end },
        Dialog = { new = function(parent, options) return dialog(parent, options, "Dialog") end },
        Confirm = { new = function(parent, options)
            local node = dialog(parent, options, "Confirm")
            node.actions = confirmActions(options)
            node.window:AddText(options.body or "")
            return node
        end },
        AchievementPopup = { show = function(options) return root("AchievementPopup", nil, { options }) end },
        -- Records the hover text on the target; PrettyUI's attach also makes the target catch the mouse.
        Tooltip = { attach = function(target, parent, value, hover)
            if value == nil then return nil end
            target.tooltip, target.tooltipParent, target.tooltipHover, target.clickthrough = value, parent, hover, false
            return { SetText = function(_, text) target.tooltip = text end, Destroy = function() target.tooltip = nil end }
        end },
        NewComponent = function(nativeType, parent, options)
            local kind = nativeType == ui.Rectangle and "Rectangle" or nativeType == ui.Sprite and "Sprite" or nativeType == ui.Model and "Model" or nativeType == ui.Text and "Text" or "Component"
            if type(parent) == "table" and parent._owner then return newNode(kind, parent._owner, { nativeType, options }) end
            return root(kind, parent, { nativeType, options })
        end,
    }
    return Fake
end

local function walk(node, visit)
    for _, child in ipairs(node.children) do
        visit(child)
        walk(child, visit)
    end
end

function Fake.find(node, kind)
    local out = {}
    walk(node, function(n) if n.kind == kind then out[#out + 1] = n end end)
    return out
end

function Fake.texts(node)
    local out = {}
    walk(node, function(n)
        if n.kind == "Text" or n.kind == "Title" then out[#out + 1] = n.content end
    end)
    return out
end

function Fake.has(node, text)
    for _, t in ipairs(Fake.texts(node)) do
        if t == text then return true end
    end
    return false
end

local function findButton(node, label)
    local found
    walk(node, function(n)
        local isButton = n.kind == "SimpleButton" or n.kind == "FancyButton"
        if not found and isButton and n.content == label then found = n end
    end)
    return found
end

local function clickAction(node, label)
    for _, action in ipairs(node.actions or {}) do
        if action.label == label then
            if action.disabled then error("fake prettyui: action is disabled: " .. label, 3) end
            local result = true
            if action.onClick then result = action.onClick() end
            if result == true then node:Destroy() end
            return true
        end
    end
    return false
end

function Fake.click(node, label)
    local button = findButton(node, label)
    if button then
        if button.disabled then error("fake prettyui: button is disabled: " .. label, 2) end
        button.action(button)
        return
    end
    if clickAction(node, label) then return end
    error("fake prettyui: no button " .. tostring(label), 2)
end

function Fake.choose(node, index, id)
    local combo = Fake.find(node, "ComboBox")[index]
    if not combo then error("fake prettyui: no combo box " .. index, 2) end
    if combo.disabled then error("fake prettyui: combo box " .. index .. " is disabled", 2) end
    local entry
    for _, e in ipairs(combo.options.entries or {}) do
        if type(e) == "table" and (e.id == id or e.value == id) then entry = e end
    end
    if not entry then error("fake prettyui: no entry " .. tostring(id), 2) end
    combo.options.selectedID = entry.id
    if combo.options.onChange then combo.options.onChange(combo, entry.id, entry.label) end
    -- PrettyUI's ordered combo box closes its dropdown after onChange returns (ordered_combo_box.lua), so a
    -- box destroyed by its own onChange raises on the client.
    if combo.destroyed then error("fake prettyui: combo box " .. index .. " was destroyed by its own onChange", 2) end
end

return Fake
