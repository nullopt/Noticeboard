-- Draws one notice. The only module that knows how a notice looks (spec 6.2), laid out like the mockup:
-- the boss in gold with the age at the right, the purpose, label/value rows, then the verdict.
local Theme = require("view/theme")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")

local Card = {}

local LABEL_WIDTH = 64
local ROW_GAP = 2   -- the space after a row, as between plain text lines

local function bold() return id.Font.MUSEO_SANS_15PT_BOLD end

local function row(panel)
    return panel:AddContainer({ direction = "row", gap = 4, marginBottom = ROW_GAP })
end

-- A thin line across the card, as in the mockup. PrettyUI's Divider is a 60-unit sprite, so this is a
-- 1-unit native rectangle (made through NewComponent, like PrettyUI's own list borders) in its own container.
-- edgeToEdge: the line's container starts at x = 0 and spans the panel's whole inner width, past the flow
-- padding. A native rectangle is clipped by its parent, so the container itself must be that wide.
local function rule(panel, edgeToEdge)
    local options = { height = 1, marginBottom = 4 }
    if edgeToEdge then options.x, options.width, options.widthAnchor = 0, 0, 1.0 end
    local box = panel:AddContainer(options)
    local line = prettyui.NewComponent(ui.Rectangle, box.content)
    line:SetSize(0, 1, 1.0, 0)
    line.fill = true
    line.rgba = Theme.RULE
    line.clickthrough = true
end

local function fact(panel, label, value)
    local r = row(panel)
    r:AddText({ text = label, colour = Theme.MUTED, width = LABEL_WIDTH, maxLines = 1 })
    r:AddText({ text = value, colour = Theme.TEXT, grow = 1, maxLines = 1, alignHorizontal = ui.AlignMode.BOTTOMRIGHT })
end

-- layout: optional placement options from the host, such as { width = ..., grow = 1 } in a row.
function Card.Add(host, notice, values, now, onOpen, layout)
    local options = { height = Theme.CARD_HEIGHT, scrollable = false }
    for k, v in pairs(layout or {}) do options[k] = v end
    local panel = host:AddPanel(options)
    local boss = Bosses.Get(notice.boss)
    local verdict, tone = Check.Verdict(Check.All(notice, values))

    local header = row(panel)
    header:AddText({ text = boss and boss.name or tostring(notice.boss), colour = Theme.GOLD, font = bold(), grow = 1, maxLines = 1 })
    header:AddText({ text = Format.Age(notice.postedAt, now), colour = Theme.MUTED, maxLines = 1 })
    rule(panel, true)
    panel:AddText({ text = Choices.PurposeName(notice.purpose), colour = Theme.PURPOSE[notice.purpose], font = bold(),
                    maxLines = 1, marginBottom = ROW_GAP })
    fact(panel, "Seats", Notice.SeatsText(notice))
    fact(panel, "Needs", Notice.NeedsText(notice))
    fact(panel, "World", Worlds.ShortLabel(notice.world))
    fact(panel, "Starts", Format.Start(notice.startAt, now))

    rule(panel)
    local footer = row(panel)
    footer:AddText({ text = verdict, colour = Theme.TONE[tone], font = bold(), grow = 1, maxLines = 1 })
    if onOpen then
        footer:AddSimpleButton("View", function() onOpen(notice) end, { width = 56 })
    end
    return panel
end

return Card
