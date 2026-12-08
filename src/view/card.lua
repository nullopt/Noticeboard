-- Draws one notice. The only module that knows how a notice looks (spec 6.2).
local Theme = require("view/theme")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")

local Card = {}

local function line(panel, text, colour)
    panel:AddText({ text = text, colour = colour or Theme.TEXT, maxLines = 1 })
end

-- layout: optional placement options from the host, such as { width = ..., grow = 1 } in a row.
function Card.Add(host, notice, values, now, onOpen, layout)
    local options = { height = Theme.CARD_HEIGHT, scrollable = false }
    for k, v in pairs(layout or {}) do options[k] = v end
    local panel = host:AddPanel(options)
    local boss = Bosses.Get(notice.boss)
    local verdict, tone = Check.Verdict(Check.All(notice, values))
    line(panel, (boss and boss.name or tostring(notice.boss)) .. Theme.SEP .. Format.Age(notice.postedAt, now))
    line(panel, Choices.PurposeName(notice.purpose), Theme.PURPOSE[notice.purpose])
    line(panel, "Seats " .. Notice.SeatsText(notice))
    line(panel, "Needs " .. Notice.NeedsText(notice))
    line(panel, Worlds.CardLabel(notice.world), Theme.MUTED)
    line(panel, "Starts " .. Format.Start(notice.startAt, now), Theme.MUTED)
    line(panel, verdict, Theme.TONE[tone])
    if onOpen then
        panel:AddSimpleButton("View", function() onOpen(notice) end)
    end
    return panel
end

return Card
