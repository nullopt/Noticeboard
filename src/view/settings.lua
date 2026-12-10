-- Screen 8: sharing, alerts and hidden players, in the client's settings layer. Changes are saved as they are made.
local Session = require("model/session")
local Theme = require("view/theme")
local UiLog = require("view/uilog")
local Sharing = require("view/sharing")
local GateView = require("view/gate")
local Window = require("view/window")

local SettingsView = {}

local view, layer, confirm   -- confirm: the open "Delete everything?" dialog, if any

local ALERTS = {
    { text = "Show alerts over the game", value = "alerts" },
    { text = "Play a sound", value = "alertSound" },
}

local function contains(values, wanted)
    for _, v in ipairs(values) do
        if v == wanted then return true end
    end
    return false
end

-- Checkbox choices for the alerts, each selected from its setting.
local function alertChoices()
    local settings, out = Session.Settings(), {}
    for i, c in ipairs(ALERTS) do out[i] = { text = c.text, value = c.value, selected = settings[c.value] == true } end
    return out
end

local function addSharing(page)
    page:AddTitle("What hosts see when you apply")
    page:AddCheckboxButton(Sharing.Choices(), {
        maxLines = 0,
        onChange = function(_, values)
            Sharing.Apply(values)
            Session.SaveSettings()
        end,
    })
    page:AddText({ text = "Switching one off means a host sees \"not shared\" for it, and any requirement that needs it shows as not checked.",
                   colour = Theme.MUTED })
    page:AddSimpleButton("What Noticeboard reads and sends", function() GateView.Open(Window.Parent()) end)
    page:AddDivider()
    page:AddSimpleButton("Delete everything stored about me", function()
        if confirm then confirm:Destroy() end
        confirm = prettyui.Confirm.new(layer, {
            categoryID = "auto",
            title = "Delete everything?",
            body = "This removes your notice, your applications and your group from the server, and your key and settings from this computer.",
            cancelLabel = "Cancel",
            confirmLabel = "Delete",
            confirmVariant = "negative",
            onConfirm = function()
                Session.DeleteEverything(function() UiLog.Safely(SettingsView.Mount, layer) end)
            end,
        })
    end)
end

local function addAlerts(page)
    page:AddCheckboxButton(alertChoices(), {
        onChange = function(_, values)
            local settings = Session.Settings()
            for _, c in ipairs(ALERTS) do settings[c.value] = contains(values, c.value) end
            Session.SaveSettings()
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
        Session.SaveSettings()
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
