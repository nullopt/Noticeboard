-- The four tick boxes for what a host sees when you apply. Settings and the sharing screen both show them.
local Session = require("model/session")

local Sharing = {}

local CHOICES = {
    { text = "Your name and levels (always shared)", value = "levels", selected = true, disabled = true },
    { text = "Kill counts and best times, for the boss you apply to", value = "kills", key = "shareKills" },
    { text = "Combat achievement points", value = "points", key = "sharePoints" },
    { text = "What you are wearing and carrying, at the moment you apply", value = "gear", key = "shareGear" },
}

local function contains(values, wanted)
    for _, v in ipairs(values) do
        if v == wanted then return true end
    end
    return false
end

-- The choices, each selected from the settings.
function Sharing.Choices()
    local settings, out = Session.Settings(), {}
    for i, c in ipairs(CHOICES) do
        out[i] = { text = c.text, value = c.value, disabled = c.disabled,
                   selected = c.selected or (c.key ~= nil and settings[c.key] == true) }
    end
    return out
end

-- Sets shareKills, sharePoints and shareGear from the ticked values.
function Sharing.Apply(values)
    local settings = Session.Settings()
    for _, c in ipairs(CHOICES) do
        if c.key then settings[c.key] = contains(values, c.value) end
    end
end

-- Sets the one switch for the box clicked (its value), leaving the others as they are.
function Sharing.Set(value, selected)
    for _, c in ipairs(CHOICES) do
        if c.key and c.value == value then Session.Settings()[c.key] = selected == true end
    end
end

return Sharing
