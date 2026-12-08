-- A combo box over a list of values. The native combo box takes whole-number entry IDs only,
-- so entries are numbered here and each pick hands back the value, never the number.
local Combo = {}

-- items: { { label = string, value = any } }. onPick(value) runs when the player picks one.
function Combo.Add(host, items, selectedValue, onPick, options)
    local entries, selectedID = {}, 1
    for i, item in ipairs(items) do
        entries[i] = { label = item.label, id = i, value = item.value }
        if item.value == selectedValue then selectedID = i end
    end
    local opts = { entries = entries, selectedID = selectedID }
    for k, v in pairs(options or {}) do opts[k] = v end
    opts.onChange = function(_, entryID)
        local item = items[entryID]
        if item then onPick(item.value) end
    end
    return host:AddComboBox(opts)
end

return Combo
