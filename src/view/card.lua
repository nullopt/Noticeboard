-- Draws one notice. The only module that knows how a notice looks (spec 6.2), laid out like the mockup:
-- the boss in gold with the age at the right, the purpose, label/value rows, then the verdict.
local Theme = require("view/theme")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local UiLog = require("view/uilog")
local Marquee = require("view/marquee")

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

-- The boss's face before its name: the chat head of its NPC (a native model of type NPC_HEAD), or, with no
-- head, its trophy item drawn as a native item sprite (as PrettyUI's ItemSlot draws items, without the frame).
local ICON_SIZE = 28
local headsLogged = {}   -- boss id -> true once its head's settings are in the log (diagnostic, Beta)

local function logHead(boss, face)
    if headsLogged[boss.id] then return end
    headsLogged[boss.id] = true
    UiLog.Write(string.format("head %s npc %s: type %s, view %s, model %sx%s", boss.id, tostring(boss.body or boss.head),
        tostring(face.modelType), tostring(face.viewDistance), tostring(face.modelWidth), tostring(face.modelHeight)))
end

local function icon(header, boss, muted)
    if not boss or not (boss.body or boss.head or boss.icon) then return end
    local box = header:AddContainer({ width = ICON_SIZE, height = ICON_SIZE })
    local face
    if boss.body then
        -- The whole NPC, with the camera raised to its head: for bosses whose NPCs have no chat head.
        face = prettyui.NewComponent(ui.Model, box.content)
        face:SetModel(ui.ModelType.NPC_MODEL, boss.body)
        face.viewDistance = boss.headDistance or Theme.HEAD_VIEW_DISTANCE
        face.worldOffset = Vector3.new(0, boss.bodyOffset or 0, 0)
        logHead(boss, face)
    elseif boss.head then
        face = prettyui.NewComponent(ui.Model, box.content)
        face:SetModel(ui.ModelType.NPC_HEAD, boss.head)
        face.viewDistance = boss.headDistance or Theme.HEAD_VIEW_DISTANCE
        logHead(boss, face)
    else
        face = prettyui.NewComponent(ui.Sprite, box.content)
        face:SetAssociatedObject(boss.icon)
    end
    face:SetSize(ICON_SIZE, ICON_SIZE)
    face.clickthrough = true
    if muted then face.alpha = 0.5 end
end

local function fact(panel, label, value, muted)
    local r = row(panel)
    r:AddText({ text = label, colour = Theme.MUTED, width = LABEL_WIDTH, maxLines = 1 })
    r:AddText({ text = value, colour = muted and Theme.MUTED or Theme.TEXT, grow = 1, maxLines = 1, alignHorizontal = ui.AlignMode.BOTTOMRIGHT })
end

-- layout: optional placement options from the host, such as { width = ..., grow = 1 } in a row.
-- mine: "Your group" or "Your notice" for the group I am in; the card is greyed out and says so instead of
-- the verdict, since I cannot apply to it.
function Card.Add(host, notice, values, now, onOpen, layout, mine)
    local options = { height = Theme.CARD_HEIGHT, scrollable = false }
    for k, v in pairs(layout or {}) do options[k] = v end
    local panel = host:AddPanel(options)
    local boss = Bosses.Get(notice.boss)
    local verdict, tone = Check.Verdict(Check.All(notice, values))
    local function colour(c) return mine and Theme.MUTED or c end

    local header = row(panel)
    icon(header, boss, mine)
    -- A long name scrolls in its own box; the age keeps its own width, so it always fits.
    Marquee.Add(header, boss and boss.name or tostring(notice.boss), { colour = colour(Theme.GOLD), font = bold() })
    header:AddText({ text = Format.Age(notice.postedAt, now), colour = Theme.MUTED, maxLines = 1 })
    rule(panel, true)
    panel:AddText({ text = Choices.PurposeName(notice.purpose), colour = colour(Theme.PURPOSE[notice.purpose]), font = bold(),
                    maxLines = 1, marginBottom = ROW_GAP })
    fact(panel, "Seats", Notice.SeatsText(notice), mine)
    fact(panel, "Needs", Notice.NeedsText(notice), mine)
    fact(panel, "World", Worlds.ShortLabel(notice.world), mine)
    fact(panel, "Starts", Format.Start(notice.startAt, now), mine)

    rule(panel)
    local footer = row(panel)
    footer:AddText({ text = mine or verdict, colour = colour(Theme.TONE[tone]), font = bold(), grow = 1, maxLines = 1 })
    if onOpen then
        footer:AddSimpleButton("View", function() onOpen(notice) end, { width = 56 })
    end
    return panel
end

return Card
