-- Screen 6: my applications. One row per application, with the button that fits its status.
local Session = require("model/session")
local Format = require("model/format")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Theme = require("view/theme")
local UiLog = require("view/uilog")

local ApplicationsView = {}

local built   -- { table, actions }

local STATUS = { accepted = "Accepted", waiting = "Waiting for the host", declined = "Not this time" }
local ACTION = { accepted = "open", waiting = "withdraw" }
local BUTTON = { open = "Open party", withdraw = "Withdraw" }

local function inPartyOf(noticeId)
    local party = Session.Role() == "member" and Session.Party()
    return party and party.notice.id == noticeId
end

-- What the row's button does: open (or show) the party, withdraw, or nothing. An accepted application
-- cannot open a party while I am in another group.
local function actionFor(app)
    if app.status == "accepted" and Session.Role() ~= "none" and not inPartyOf(app.noticeId) then return nil end
    return ACTION[app.status]
end

function ApplicationsView.Rows()
    local rows, now = {}, Session.Now()
    for i, app in ipairs(Session.Applications()) do
        local notice = Session.FindNotice(app.noticeId)
        local row = { id = app.id, role = app.role, status = STATUS[app.status] or app.status }
        if notice then
            local boss = Bosses.Get(notice.boss)
            row.boss = boss and boss.name or tostring(notice.boss)
            row.purpose = Choices.PurposeName(notice.purpose)
            row.host = notice.host
            row.starts = Format.Start(notice.startAt, now)
            row.noticeId = notice.id
            row.action = actionFor(app)
        else
            row.boss, row.purpose, row.host, row.starts = "Removed", "", "", ""
        end
        rows[i] = row
    end
    return rows
end

function ApplicationsView.Act(row)
    if row.action == "open" then
        if inPartyOf(row.noticeId) or Session.OpenParty(row.id) then built.actions.openParty() end
    elseif row.action == "withdraw" then
        Session.Withdraw(row.id)
    end
end

local function renderButton(cell, row, width, height)
    if not row.action then return nil end
    return prettyui.SimpleButton.new(cell, BUTTON[row.action], function() UiLog.Safely(ApplicationsView.Act, row) end,
        { categoryID = "auto", x = 6, y = 6, width = width - 12, height = height - 12 })
end

function ApplicationsView.Build(page, actions)
    if built then
        built.table:Destroy()
        built.note:Destroy()
    end
    built = { actions = actions }
    built.table = page:AddTable({
        fillWidth = true,
        grow = 1,
        height = 200,
        rowHeight = 40,
        emptyText = "You have not applied to any group.",
        rows = ApplicationsView.Rows(),
        columns = {
            { key = "boss", label = "Boss", width = 140 },
            { key = "purpose", label = "Purpose", width = 110 },
            { key = "host", label = "Host", width = 100 },
            { key = "role", label = "Role", width = 90 },
            { key = "starts", label = "Starts", width = 80 },
            { key = "status", label = "Status", width = 150 },
            { label = "", width = 120, stretch = false, render = renderButton },
        },
    })
    -- In a container: added text cannot be destroyed without leaving a gap in the layout.
    built.note = page:AddContainer({})
    built.note:AddText({ text = "Once you open a party, your other applications are withdrawn for you.", colour = Theme.MUTED })
end

function ApplicationsView.Refresh()
    if built then built.table:SetRows(ApplicationsView.Rows()) end
end

return ApplicationsView
