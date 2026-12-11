-- A combo box over a list of values. The native combo box takes whole-number entry IDs only, and sorts
-- entries by label: entries are numbered here, carry their position as `order` so PrettyUI keeps the list
-- in the order given ("All" and "Any" first), and each pick hands back the value, never the number.
local Combo = {}

local itemsOf = setmetatable({}, { __mode = "k" })   -- control -> its current items

local function entriesFor(items, selectedValue)
    local entries, selectedID = {}, 1
    for i, item in ipairs(items) do
        entries[i] = { label = item.label, id = i, order = i, value = item.value }
        if item.value == selectedValue then selectedID = i end
    end
    return entries, selectedID
end

-- items: { { label = string, value = any } }. onPick(value) runs when the player picks one.
function Combo.Add(parent, items, selectedValue, onPick, options)
    local entries, selectedID = entriesFor(items, selectedValue)
    local opts = { entries = entries, selectedID = selectedID }
    for k, v in pairs(options or {}) do opts[k] = v end
    local control
    opts.onChange = function(_, entryID)
        local item = itemsOf[control] and itemsOf[control][entryID]
        if item then onPick(item.value) end
    end
    control = parent:AddComboBox(opts)
    itemsOf[control] = items
    return control
end

-- Replaces a combo box's items, without calling its onPick.
function Combo.SetItems(control, items, selectedValue)
    local entries, selectedID = entriesFor(items, selectedValue)
    itemsOf[control] = items
    control:SetEntries(entries, selectedID)
end

return Combo
