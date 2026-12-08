-- Screen 8: sharing, alerts and hidden players, in the client's settings layer. Nothing is saved yet.
local Session = require("model/session")
local Theme = require("view/theme")
local UiLog = require("view/uilog")

local SettingsView = {}

local view, layer, confirm   -- confirm: the open "Delete everything?" dialog, if any

local SHARING = {
    { text = "Your name and levels (always shared)", value = "levels", selected = true, disabled = true },
    { text = "Kill counts and best times, for the boss you apply to", value = "kills", key = "shareKills" },
    { text = "Combat achievement points", value = "points", key = "sharePoints" },
    { text = "What you are wearing and carrying, at the moment you apply", value = "gear", key = "shareGear" },
}

local ALERTS = {
    { text = "Show alerts over the game", value = "alerts" },
    { text = "Play a sound", value = "alertSound" },
    { text = "Alert me 15 minutes before a scheduled group", value = "alertBeforeStart" },
}

local function contains(values, wanted)
    for _, v in ipairs(values) do
        if v == wanted then return true end
    end
    return false
end

-- Checkbox choices for a group, each selected from its setting.
local function choices(list, keyOf)
    local settings, out = Session.Settings(), {}
    for i, c in ipairs(list) do
        local key = keyOf(c)
        out[i] = { text = c.text, value = c.value, disabled = c.disabled,
                   selected = c.selected or (key ~= nil and settings[key] == true) }
    end
    return out
end

local function addSharing(page)
    page:AddTitle("What hosts see when you apply")
    page:AddCheckboxButton(choices(SHARING, function(c) return c.key end), {
        maxLines = 0,
        onChange = function(_, values)
            local settings = Session.Settings()
            for _, c in ipairs(SHARING) do
                if c.key then settings[c.key] = contains(values, c.value) end
            end
        end,
    })
    page:AddText({ text = "Switching one off means a host sees \"not shared\" for it, and any requirement that needs it shows as not checked.",
                   colour = Theme.MUTED })
    page:AddDivider()
    page:AddSimpleButton("Delete everything stored about me", function()
        if confirm then confirm:Destroy() end
        confirm = prettyui.Confirm.new(layer, {
            categoryID = "auto",
            title = "Delete everything?",
            body = "This clears your applications, your notice, your group and these settings.",
            cancelLabel = "Cancel",
            confirmLabel = "Delete",
            confirmVariant = "negative",
            onConfirm = function()
                Session.Reset()
                UiLog.Safely(SettingsView.Mount, layer)
            end,
        })
    end)
end

local function addAlerts(page)
    page:AddCheckboxButton(choices(ALERTS, function(c) return c.value end), {
        onChange = function(_, values)
            local settings = Session.Settings()
            for _, c in ipairs(ALERTS) do settings[c.value] = contains(values, c.value) end
        end,
    })
end

local function addHidden(page)
    local hidden = Session.Settings().hidden
    if #hidden == 0 then
        page:AddText("You have not hidden anyone.")
        return
    end
    local chosen
    local entries = {}
    for i, name in ipairs(hidden) do entries[i] = { label = name, id = i } end
    page:AddList({ entries = entries, maxSelected = 1, height = 120,
                   onChange = function(_, entryID, selected) chosen = selected and entryID or nil end })
    page:AddText({ text = "This list stays on your computer.", colour = Theme.MUTED })
    page:AddSimpleButton("Show again", function()
        if not chosen then return end
        table.remove(hidden, chosen)
        UiLog.Safely(SettingsView.Mount, layer)
    end)
end

function SettingsView.Destroy()
    if confirm then confirm:Destroy() end
    if view then view:Destroy() end
    view, confirm = nil, nil
end

function SettingsView.Mount(component)
    SettingsView.Destroy()
    layer = component
    view = prettyui.SimpleView.new(component, { categoryID = "auto", width = component.width, height = component.height })
    local tabs = view:AddTabs({ { text = "Sharing" }, { text = "Alerts" }, { text = "Hidden players" } }, { grow = 1 })
    addSharing(tabs:GetPage(1))
    addAlerts(tabs:GetPage(2))
    addHidden(tabs:GetPage(3))
end

return SettingsView
