-- Screen 2: reading a notice. A dialog with the notice's facts, the requirement check and Apply.
local Session = require("model/session")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Theme = require("view/theme")
local Combo = require("view/combo")

local NoticeView = {}

local open   -- the dialog on screen, if any

local RESULT = { met = "Met", missed = "Missed", unchecked = "Not checked" }
local ROW_HEIGHT, HEADER_HEIGHT = 30, 28

local function bossName(notice)
    local boss = Bosses.Get(notice.boss)
    return boss and boss.name or tostring(notice.boss)
end

local function worldText(number)
    local world = Worlds.Get(number)
    if not world then return tostring(number) end
    return world.world .. Theme.SEP .. Worlds.ShortLocation(world)
end

local function verdictLine(summary)
    if summary.total == 0 then return "This group has no requirements." end
    if summary.missed > 0 then
        return "You are missing " .. summary.missed .. " of " .. summary.total .. " requirements."
    end
    if summary.unchecked > 0 then return summary.met .. " met, " .. summary.unchecked .. " not checked." end
    return "You meet all " .. summary.total .. " requirements."
end

local function hasApplied(notice)
    for _, app in ipairs(Session.Applications()) do
        if app.noticeId == notice.id then return true end
    end
    return false
end

-- Why the player cannot apply, or nil when they can.
local function blocker(notice)
    if notice.id == "mine" then return "This is your notice." end
    if hasApplied(notice) then return "You have applied to this group." end
    if #Notice.OpenRoles(notice) == 0 then return "This group is full." end
    return nil
end

local function addFacts(window, notice)
    local now = Session.Now()
    window:AddText({ text = "Posted " .. Format.Age(notice.postedAt, now) .. " ago by " .. tostring(notice.host),
                     colour = Theme.MUTED })
    local facts = {
        { "Mode", notice.mode },
        { "Seats", Notice.SeatsText(notice) },
        { "World", worldText(notice.world) },
        { "Starts", Format.Start(notice.startAt, now) },
        { "Loot", Choices.LootName(notice.loot) },
    }
    for _, fact in ipairs(facts) do window:AddText(fact[1] .. ": " .. tostring(fact[2])) end
end

local function addRequirements(window, summary)
    if summary.total == 0 then return end
    local rows = {}
    for i, result in ipairs(summary.results) do
        rows[i] = { requirement = Check.Label(result.req), you = Check.HaveText(result), result = RESULT[result.state] }
    end
    window:AddTable({
        fillWidth = true,
        height = HEADER_HEIGHT + ROW_HEIGHT * #rows,
        rowHeight = ROW_HEIGHT,
        headerHeight = HEADER_HEIGHT,
        rows = rows,
        columns = {
            { key = "requirement", label = "Requirement", width = 220 },
            { key = "you", label = "You", width = 100 },
            { key = "result", label = "Result", width = 100 },
        },
    })
end

function NoticeView.Close()
    if open then open:Destroy() end
    open = nil
end

function NoticeView.Open(parent, notice)
    NoticeView.Close()
    local summary = Check.All(notice, Session.Me())
    local _, tone = Check.Verdict(summary)
    local reason = blocker(notice)
    local roles = Notice.OpenRoles(notice)
    local chosen = roles[1]

    local actions = { { label = "Back to board" } }
    if not reason then
        actions[2] = {
            label = tone == "good" and "Apply" or "Apply anyway",
            variant = "positive",
            onClick = function()
                Session.Apply(notice.id, chosen)
                return true
            end,
        }
    end

    open = prettyui.Dialog.new(parent, {
        title = bossName(notice) .. Theme.SEP .. Choices.PurposeName(notice.purpose),
        width = 520,
        height = 460,
        modal = true,
        actions = actions,
        content = function(window)
            addFacts(window, notice)
            if reason then
                window:AddText({ text = reason, marginTop = 12 })
            else
                window:AddText({ text = "Apply as", marginTop = 12 })
                local items = {}
                for i, role in ipairs(roles) do items[i] = { label = role, value = role } end
                Combo.Add(window, items, chosen, function(role) chosen = role end)
            end
            addRequirements(window, summary)
            window:AddText({ text = "Applying shares these with the host: your levels, your " .. bossName(notice)
                .. " kill count and best time, and what you are wearing and carrying right now.", colour = Theme.MUTED })
            window:AddText({ text = verdictLine(summary), colour = Theme.TONE[tone] })
        end,
    })
    return open
end

return NoticeView
