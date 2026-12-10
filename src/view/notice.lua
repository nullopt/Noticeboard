-- Screen 2: reading a notice. A dialog with the notice's facts, the requirement check and Apply.
local Session = require("model/session")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Achievements = require("data/achievements")
local Theme = require("view/theme")
local Combo = require("view/combo")
local Mark = require("view/mark")

local NoticeView = {}

local open   -- the dialog on screen, if any

local ROW_HEIGHT, HEADER_HEIGHT = 30, 28

local function bossName(notice)
    local boss = Bosses.Get(notice.boss)
    return boss and boss.name or tostring(notice.boss)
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
    if Session.IsMine(notice) then return "This is your notice." end
    if Session.InMyGroup(notice) then return "This is your group." end
    if Session.Role() ~= "none" then return "You are already in a group." end
    if hasApplied(notice) then return "You have applied to this group." end
    if #Notice.OpenRoles(notice) == 0 then return "This group is full." end
    return nil
end

local function fact(column, label, value)
    local row = column:AddContainer({ direction = "row", gap = 4, marginBottom = 2 })
    row:AddText({ text = label, colour = Theme.MUTED, width = 70, maxLines = 1 })
    row:AddText({ text = tostring(value), grow = 1, maxLines = 1 })
end

local function addFacts(column, notice)
    local now = Session.Now()
    column:AddTitle("The group")
    local facts = {
        { "Mode", notice.mode },
    }
    local goal = notice.purpose == "achievements" and Achievements.Name(notice.achievement)
    if goal then facts[#facts + 1] = { "Going for", goal } end
    for _, f in ipairs({
        { "Seats", Notice.SeatsText(notice) },
        { "World", Worlds.ShortLabel(notice.world) },
        { "Starts", Format.Start(notice.startAt, now) },
        { "Loot", Choices.LootName(notice.loot) },
    }) do facts[#facts + 1] = f end
    for _, f in ipairs(facts) do fact(column, f[1], f[2]) end
end

local function addRequirements(window, summary)
    if summary.total == 0 then return end
    local rows = {}
    for i, result in ipairs(summary.results) do
        rows[i] = { requirement = Check.Label(result.req), you = Check.HaveText(result), state = result.state }
    end
    window:AddTable({
        fillWidth = true, stretch = true,   -- said outright: the game's PrettyUI stretches only when told
        height = HEADER_HEIGHT + ROW_HEIGHT * #rows,
        rowHeight = ROW_HEIGHT,
        headerHeight = HEADER_HEIGHT,
        rows = rows,
        columns = {
            { key = "requirement", label = "Requirement", width = 170, render = Mark.Text("requirement", "state") },
            { key = "you", label = "You", width = 90, render = Mark.Text("you", "state") },
            { key = "state", label = "", width = 40, render = Mark.Cell("state") },
        },
    })
end

-- What applying really sends, from the notice's requirements and the sharing switches.
local function sharingLine(notice)
    local has = {}
    for _, req in ipairs(notice.requirements or {}) do has[req.type] = true end
    local settings = Session.Settings()
    local text = "Applying shares these with the host: your name"
    if has.level then text = text .. ", the levels this notice asks for" end
    if settings.shareKills and (has.kills or has.time) then
        text = text .. ", your " .. (has.kills and has.time and "kill count and best time" or has.kills and "kill count" or "best time")
            .. " at this boss"
    end
    if settings.sharePoints and has.points then text = text .. ", your combat achievement points" end
    if settings.shareGear then text = text .. " and what you are wearing and carrying right now" end
    return text .. "."
end

function NoticeView.Close()
    if open then open:Destroy() end
    open = nil
end

-- openGroup: shows the My group tab; offered on the notice of the group I am in, in place of Apply.
function NoticeView.Open(parent, notice, openGroup)
    NoticeView.Close()
    local summary = Check.All(notice, Session.Me())
    local _, tone = Check.Verdict(summary)
    local reason = blocker(notice)
    local roles = Notice.OpenRoles(notice)
    local chosen = roles[1]

    local actions = { { label = "Back to board" } }
    if openGroup and Session.InMyGroup(notice) then
        actions[2] = {
            label = "Go to my group",
            variant = "positive",
            onClick = function()
                openGroup()
                return true
            end,
        }
    elseif not reason then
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
        categoryID = "auto",
        title = bossName(notice) .. Theme.SEP .. Choices.PurposeName(notice.purpose),
        width = 780,
        height = 420,
        modal = true,
        actions = actions,
        -- Landscape, like the mockup: the group and "Apply as" on the left, requirements on the right.
        content = function(window)
            window:AddText({ text = "Posted " .. Format.Age(notice.postedAt, Session.Now()) .. " ago by " .. tostring(notice.host),
                             colour = Theme.MUTED })
            local row = window:AddContainer({ direction = "row" })
            local left = row:AddContainer({ width = 280, grow = 1 })
            local right = row:AddContainer({ width = 360, grow = 1.35 })
            addFacts(left, notice)
            if reason then
                left:AddText({ text = reason, marginTop = 8 })
            else
                local applyRow = left:AddContainer({ direction = "row", marginTop = 8 })
                applyRow:AddText({ text = "Apply as", width = 70, maxLines = 1 })
                local items = {}
                for i, role in ipairs(roles) do items[i] = { label = role, value = role } end
                Combo.Add(applyRow, items, chosen, function(role) chosen = role end, { width = 160, grow = 1 })
            end
            addRequirements(right, summary)
            right:AddText({ text = sharingLine(notice), colour = Theme.MUTED })
            window:AddText({ text = verdictLine(summary), colour = Theme.TONE[tone], marginTop = 8 })
        end,
    })
    return open
end

return NoticeView
