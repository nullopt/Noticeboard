-- Noticeboard: entry point. Finds groups through the Noticeboard server: while the board window is open and can be
-- seen, it polls the server at the pace the server sets; with the window closed it sends nothing by itself.
local Session = require("model/session")
local Window = require("view/window")
local Poll = require("model/poll")
local Alerts = require("view/alerts")
local UiLog = require("view/uilog")
local SettingsView = require("view/settings")
local Marquee = require("view/marquee")
local BoardView = require("view/board")

local CONTENT_KEY = "noticeboard-content"
local SETTINGS_KEY = "noticeboard-settings"

Session.Reset()
Window.Init()
Poll.OnLost(Window.Close)          -- logged out for a minute, or another character: the board closes
Poll.VisibleWhen(Window.Visible)
Poll.OnCountdown(function(seconds) UiLog.Safely(BoardView.SetCountdown, seconds) end)
-- An error answers something the player did, so it always shows; anything else only while the window is open, and
-- a group message not while the My group tab already shows it.
Session.OnAlert(function(kind, data)
    if kind ~= "error" then
        if not Window.IsOpen() then return end
        if kind == "message" and Window.ActiveTab() == Window.TAB.GROUP then return end
    end
    UiLog.Safely(Alerts.Show, kind, data)
end)

Event.ContentLayerReady.Subscribe(CONTENT_KEY, function(event)
    Window.MountLauncher(event.component)
end)

Event.SettingsLayerReady.Subscribe(SETTINGS_KEY, function(event)
    UiLog.Safely(SettingsView.Mount, event.component)
end)

-- Called by the client when the plugin is disabled or the client closes (must be global).
-- Each step runs on its own, so one failure does not leave the rest on screen.
function PluginShutdown()
    local steps = {
        function() Event.ContentLayerReady.Unsubscribe(CONTENT_KEY) end,
        function() Event.SettingsLayerReady.Unsubscribe(SETTINGS_KEY) end,
        SettingsView.Destroy,
        Session.DropRequests,
        Window.Shutdown,
        Alerts.Shutdown,
        Marquee.Shutdown,
    }
    for _, step in ipairs(steps) do
        local ok, err = pcall(step)
        if not ok then print("[noticeboard] shutdown: " .. tostring(err)) end
    end
end
