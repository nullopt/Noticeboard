-- Noticeboard: entry point. Demo data only; nothing is sent or saved.
local Session = require("model/session")
local Window = require("view/window")
local Alerts = require("view/alerts")
local UiLog = require("view/uilog")
local SettingsView = require("view/settings")
local Marquee = require("view/marquee")

local CONTENT_KEY = "noticeboard-content"
local SETTINGS_KEY = "noticeboard-settings"

Session.Reset()
Window.Init()
Session.OnAlert(function(kind, data) UiLog.Safely(Alerts.Show, kind, data) end)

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
        Window.Shutdown,
        Alerts.Shutdown,
        Marquee.Shutdown,
    }
    for _, step in ipairs(steps) do
        local ok, err = pcall(step)
        if not ok then print("[noticeboard] shutdown: " .. tostring(err)) end
    end
end
