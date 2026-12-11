-- The settings page: sharing, alerts and hidden players, in the client's settings layer.
-- Changes are saved as they are made.
local Session = require("model/session")
local Theme = require("view/theme")
local UiLog = require("view/uilog")
local Sharing = require("view/sharing")
local GateView = require("view/gate")
local Window = require("view/window")
local Confirm = require("view/confirm")

local SettingsView = {}

local view, layer, confirm   -- confirm: the open "Delete everything?" dialog, if any
local subscribed = false
local changing, stale = false, false   -- a change is being made; a reset came during it

local LOGGED_OUT = "Log in to change these."

local ALERTS = {
    { text = "Show alerts over the game", value = "alerts" },
    { text = "Play a sound", value = "alertSound" },
}

-- Checkbox choices for the alerts, each selected from its setting.
local function alertChoices()
    local settings, out = Session.Settings(), {}
    for i, c in ipairs(ALERTS) do out[i] = { text = c.text, value = c.value, selected = settings[c.value] == true } end
    return out
end

-- Makes a change the player asked for. Reading the settings first resets the session if another character is
-- playing, which redraws this view; the redraw waits until the change is made, so it shows it.
local function change(fn)
    changing = true
    UiLog.Safely(fn)
    changing = false
    if stale then
        stale = false
        UiLog.Safely(SettingsView.Mount, layer)
    end
end

-- A reset redraws the view, unless the settings window is shut (or its layer gone): opening it raises
-- SettingsLayerReady, which draws it afresh, so nothing is made for a window nobody can see.
local function onSessionChange(what)
    if what ~= "reset" or not view then return end
    if changing then
        stale = true
        return
    end
    local ok, shown = pcall(function() return layer.visibleGlobal end)
    if ok and shown ~= false then UiLog.Safely(SettingsView.Mount, layer) end
end

-- A change applies only the box clicked: the other ticks on screen may be the last character's.
local function addSharing(page)
    page:AddTitle("What hosts see when you apply")
    if Session.Name() == nil then
        page:AddText(LOGGED_OUT)
    else
        page:AddCheckboxButton(Sharing.Choices(), {
            maxLines = 0,
            onChange = function(_, _, value, selected)
                change(function()
                    Sharing.Set(value, selected)
                    Session.SaveSettings()
                end)
            end,
        })
    end
    page:AddText({ text = "Switching one off means a host sees \"not shared\" for it, and any requirement that needs it shows as not checked.",
                   colour = Theme.MUTED })
    page:AddSimpleButton("What Noticeboard reads and sends", function() GateView.Open(Window.Parent()) end)
    page:AddDivider()
    if Session.Name() == nil then
        page:AddText("Log in to delete everything.")
        return
    end
    page:AddSimpleButton("Delete everything stored about me", function()
        if confirm then confirm:Destroy() end
        confirm = prettyui.Confirm.new(layer, {
            categoryID = "auto",
            height = Confirm.HEIGHT,
            title = "Delete everything?",
            body = "This removes your notice, your applications and your group from the server, and your key and settings from this computer.",
            cancelLabel = "Cancel",
            confirmLabel = "Delete",
            confirmVariant = "negative",
            onConfirm = function() Session.DeleteEverything() end,   -- its reset redraws the view
        })
    end)
end

local function addAlerts(page)
    if Session.Name() == nil then
        page:AddText(LOGGED_OUT)
        return
    end
    page:AddCheckboxButton(alertChoices(), {
        onChange = function(_, _, value, selected)
            change(function()
                local settings = Session.Settings()
                for _, c in ipairs(ALERTS) do
                    if c.value == value then settings[value] = selected == true end
                end
                Session.SaveSettings()
            end)
        end,
    })
end

local function addHidden(page)
    local hidden = Session.Settings().hidden
    if #hidden == 0 then
        page:AddText("You have not hidden anyone.")
        return
    end
    local chosen   -- the name picked: the list on screen may be the last character's
    local entries = {}
    for i, name in ipairs(hidden) do entries[i] = { label = name, id = i } end
    page:AddList({ entries = entries, maxSelected = 1, height = 120,
                   onChange = function(_, entryID, selected) chosen = selected and hidden[entryID] or nil end })
    page:AddText({ text = "This list stays on your computer.", colour = Theme.MUTED })
    page:AddSimpleButton("Show again", function()
        if not chosen then return end
        change(function()
            local names = Session.Settings().hidden
            for i = #names, 1, -1 do
                if names[i] == chosen then table.remove(names, i) end
            end
            Session.SaveSettings()
            stale = true   -- the list is drawn again without the name
        end)
    end)
end

function SettingsView.Destroy()
    if confirm then confirm:Destroy() end
    if view then view:Destroy() end
    view, confirm = nil, nil
end

-- Drawn again whenever the session resets, so it always shows the settings of the character playing.
function SettingsView.Mount(component)
    if not subscribed then
        subscribed = true
        Session.OnChange(onSessionChange)
    end
    SettingsView.Destroy()
    layer = component
    Session.Settings()   -- another character playing resets first, so this draw shows theirs
    view = prettyui.SimpleView.new(component, { categoryID = "auto", width = component.width, height = component.height })
    local tabs = view:AddTabs({ { text = "Sharing" }, { text = "Alerts" }, { text = "Hidden players" } }, { grow = 1 })
    addSharing(tabs:GetPage(1))
    addAlerts(tabs:GetPage(2))
    addHidden(tabs:GetPage(3))
end

return SettingsView
