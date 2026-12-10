-- Screen 7: alerts over the game, shown with PrettyUI's achievement popup.
local Session = require("model/session")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")

local Alerts = {}

local shown = {}   -- popups that may still be on screen, destroyed at shutdown

local function bossName(notice)   -- anything with a .boss
    local boss = Bosses.Get(notice.boss)
    return boss and boss.name or tostring(notice.boss)
end

local ENDED_TEXT = {
    closed = "The host took the notice down.",
    host_gone = "The host was away for too long.",
    expired = "The group ran out of time.",
    removed = "The host removed you from the group.",
    away = "You were away for too long, so your seat was freed.",
    restart = "Noticeboard restarted, so the group was lost.",
}

local TEXTS = {
    accepted = function(d)
        return "You're in: " .. bossName(d.notice) .. " with " .. tostring(d.notice.host),
            Worlds.CardLabel(d.notice.world) .. ". You are " .. d.role .. ". Open the party to see what to do next."
    end,
    message = function(d) return d.from, d.text end,
    applicant = function(d)
        if (d.more or 0) > 0 then return d.name .. " and " .. d.more .. " more have applied", "Open My group to see them." end
        return d.name .. " wants to join as " .. d.role, d.line
    end,
    allReady = function() return "Everyone is ready", "Complete the group to take it off the board." end,
    ended = function(d)
        return bossName(d) .. " group ended", ENDED_TEXT[d.reason] or "The group has ended."
    end,
    left = function(d) return d.name .. " left the group", "Their " .. d.role .. " seat is back on the board." end,
    error = function(d) return "Noticeboard", d.text end,
}

function Alerts.Text(kind, data)
    local text = TEXTS[kind]
    if not text then return tostring(kind), "" end
    return text(data)
end

-- An error answers something the player just did, so it shows even with alerts switched off.
function Alerts.Show(kind, data)
    local settings = Session.Settings()
    if not settings.alerts and kind ~= "error" then return end
    local title, text = Alerts.Text(kind, data)
    local popup = prettyui.AchievementPopup.show({ categoryID = "auto", title = title, text = text, sound = settings.alertSound })
    if popup then shown[#shown + 1] = popup end
    if #shown > 10 then table.remove(shown, 1) end   -- a popup fades after four seconds
end

function Alerts.Shutdown()
    for _, popup in ipairs(shown) do pcall(popup.Destroy, popup) end
    shown = {}
end

return Alerts
