-- Draws one notice. The only module that knows how a notice looks (spec 6.2), laid out like the mockup:
-- a parchment sheet pinned to the board, with the boss and the age at the right, the purpose, label/value
-- rows, then the verdict. Without the parchment picture it is a panel in the window's own colours.
local Theme = require("view/theme")
local Check = require("model/check")
local Format = require("model/format")
local Notice = require("model/notice")
local Worlds = require("model/worlds")
local Bosses = require("data/bosses")
local Choices = require("data/choices")
local Achievements = require("data/achievements")
local Marquee = require("view/marquee")
local Art = require("view/art")

local Card = {}

local LABEL_WIDTH = 64
-- Must match tools/make-board-art.py: the pin's size. (The parchment picture is about a card's size; the board
-- casts the card's shadow.)
local PIN_SIZE = 16
-- The card's rows sit this far in from the parchment's sides and top, as a panel's padding would put them.
local INSET = { side = 14, top = 16, gap = 8 }
local ROW_GAP = 2   -- the space after a row, as between plain text lines

local function bold() return id.Font.MUSEO_SANS_15PT_BOLD end

local function row(panel)
    return panel:AddContainer({ direction = "row", gap = 4, marginBottom = ROW_GAP })
end

-- A row is a native layer, which clips what it holds, and a right-aligned value's last letter ("East", "Now")
-- reaches a little past its measured width. Ending the row with a spacer leaves it room (the gap plus 1).
local function endRow(r)
    r:AddContainer({ width = 1 })
end

-- A thin line across the card, as in the mockup. PrettyUI's Divider is a 60-unit sprite, so this is a
-- 1-unit native rectangle (made through NewComponent, like PrettyUI's own list borders) in its own container.
-- edgeToEdge: the line's container starts at x = 0 and spans the panel's whole inner width, past the flow
-- padding. A native rectangle is clipped by its parent, so the container itself must be that wide.
local function rule(panel, palette, edgeToEdge)
    local options = { height = 1, marginBottom = 4 }
    if edgeToEdge then options.x, options.width, options.widthAnchor = 0, 0, 1.0 end
    local box = panel:AddContainer(options)
    local line = prettyui.NewComponent(ui.Rectangle, box.content)
    line:SetSize(0, 1, 1.0, 0)
    line.fill = true
    line.rgba = palette.rule
    line.clickthrough = true
end

-- The boss's face before its name: its picture from the plugin's resources (the image files are 28 x 28), or,
-- when the client has not loaded it (it only sees files present when it started), its trophy item drawn as a
-- native item sprite (as PrettyUI's ItemSlot draws items, without the frame).
local ICON_SIZE = 28

local function picture(boss) return Art.Image("boss_" .. boss.id) end

local function icon(header, boss, muted)
    if not boss then return end
    local image = picture(boss)
    if not (image or boss.icon) then return end
    local box = header:AddContainer({ width = ICON_SIZE, height = ICON_SIZE })
    local face = prettyui.NewComponent(ui.Sprite, box.content)
    if image then face.sprite = image else face:SetAssociatedObject(boss.icon) end
    face:SetSize(ICON_SIZE, ICON_SIZE)
    face.clickthrough = true
    if muted then face.alpha = 0.5 end
end

-- The age's own width: the widest age it can show ("59m"), so a longer one set in place still fits. Measured once.
local ageWidth
local function widestAge()
    if not ageWidth then
        local ok, width = pcall(function() return config.Font.FromID(id.Font.MUSEO_SANS_15PT_REGULAR):GetStringWidth("59m", false) end)
        ageWidth = (ok and type(width) == "number") and width + 4 or 28
    end
    return ageWidth
end

-- scrolls: a value that can be wider than the card scrolls side to side, and shows in full on hover.
-- Returns the value's text, or nil when it scrolls.
local function fact(panel, palette, label, value, muted, scrolls)
    local r = row(panel)
    r:AddText({ text = label, colour = palette.muted, width = LABEL_WIDTH, maxLines = 1, shadowed = palette.shadowed })
    local colour = muted and palette.muted or palette.text
    if scrolls then
        Marquee.Add(r, value, { colour = colour, font = id.Font.MUSEO_SANS_15PT_REGULAR, align = "right", tooltip = value,
                                shadowed = palette.shadowed })
    end
    local text
    if not scrolls then
        text = r:AddText({ text = value, colour = colour, grow = 1, maxLines = 1, alignHorizontal = ui.AlignMode.BOTTOMRIGHT,
                           shadowed = palette.shadowed })
    end
    endRow(r)
    return text
end

-- The pin at the top centre, in the purpose's colour. No pin when its picture is not loaded.
local function pin(card, palette, purpose, muted)
    local image = Art.Image("pin")
    if not image then return end
    local head = prettyui.NewComponent(ui.Sprite, card.content)
    head.sprite = image
    head:SetSize(PIN_SIZE, PIN_SIZE, 0, 0)
    head:SetPos(-PIN_SIZE / 2, 2, 0.5, 0)
    head.rgba = palette.purpose[purpose] or palette.text
    head.clickthrough = true
    if muted then head.alpha = 0.5 end
end

-- The green border round the group I am in, so it stands out from the cards I could apply to. Four filled
-- bars along the card's inner edges, sized against the card like the rule above: an unfilled rectangle drew
-- nothing on a card on Beta. Inside the edge, since the card clips anything past it.
local BORDER = 4
local function bar(card, x, y, xAnchor, yAnchor, w, h, wAnchor, hAnchor)
    local edge = prettyui.NewComponent(ui.Rectangle, card.content)
    edge:SetPos(x, y, xAnchor, yAnchor)
    edge:SetSize(w, h, wAnchor, hAnchor)
    edge.fill = true
    edge.rgba = Theme.MINE
    edge.clickthrough = true
end
local function border(card)
    bar(card, 0, 0, 0, 0, 0, BORDER, 1.0, 0)                 -- top
    bar(card, 0, -BORDER, 0, 1.0, 0, BORDER, 1.0, 0)         -- bottom
    bar(card, 0, 0, 0, 0, BORDER, 0, 0, 1.0)                 -- left
    bar(card, -BORDER, 0, 1.0, 0, BORDER, 0, 0, 1.0)         -- right
end

-- The card itself and the column its rows go in: parchment with a pin, or a panel without the picture.
local function sheet(host, options, notice, mine)
    local paper = Art.Image("parchment")
    if not paper then
        local panel = host:AddPanel(options)
        if mine then border(panel) end
        return panel, panel, Theme.PANEL
    end
    options.scrollable = nil
    local card = host:AddContainer(options)
    -- Opaque even when greyed out: faded over the cork, the muted ink would fall below WCAG AA contrast.
    Art.Backdrop(card, paper)
    if mine then border(card) end   -- under the pin, which goes through it
    pin(card, Theme.PAPER, notice.purpose, mine)
    return card, Art.Inset(card, INSET), Theme.PAPER
end

-- layout: optional placement options from the host, such as { width = ..., grow = 1 } in a row.
-- mine: "Your group" or "Your notice" for the group I am in; the card is greyed out and says so instead of
-- the verdict, since I cannot apply to it.
-- Returns the card, and its times: what Card.SetNow updates as the clock moves, without redrawing the card.
function Card.Add(host, notice, values, now, onOpen, layout, mine)
    local options = { height = Theme.CARD_HEIGHT, scrollable = false }
    for k, v in pairs(layout or {}) do options[k] = v end
    local card, body, palette = sheet(host, options, notice, mine)
    local boss = Bosses.Get(notice.boss)
    local verdict, tone = Check.Verdict(Check.All(notice, values))
    local function colour(c) return mine and palette.muted or c end

    local header = row(body)
    icon(header, boss, mine)
    -- A long name scrolls in its own box; the age keeps its own width, so it always fits.
    Marquee.Add(header, boss and boss.name or tostring(notice.boss), { colour = colour(palette.name), font = bold(),
                                                                      shadowed = palette.shadowed })
    local age = header:AddText({ text = Format.Age(notice.postedAt, now), colour = palette.muted, maxLines = 1,
                                 width = widestAge(), alignHorizontal = ui.AlignMode.BOTTOMRIGHT, shadowed = palette.shadowed })
    endRow(header)
    rule(body, palette, true)
    -- The mode joins the purpose when it is not the usual one: "Experienced - Enrage 1000%". An Achievements notice
    -- names its task instead ("Achievements - Vorago (HM) (perfect)"), whose names already say "(HM)". The line
    -- scrolls when it is too long and shows in full on hover; it is a marquee row on every card, so every card is
    -- the same height. A bare purpose always fits, so it has no hover text to repeat it.
    local bare = Choices.PurposeName(notice.purpose)
    local purpose = bare
    local goal = notice.purpose == "achievements" and Achievements.Name(notice.achievement)
    if goal then purpose = purpose .. Theme.SEP .. goal
    elseif notice.mode and notice.mode ~= "Normal" then purpose = purpose .. Theme.SEP .. notice.mode end
    local line = row(body)
    Marquee.Add(line, purpose, { colour = colour(palette.purpose[notice.purpose] or palette.text), font = bold(),
                                tooltip = purpose ~= bare and purpose or nil, shadowed = palette.shadowed })
    endRow(line)
    fact(body, palette, "Seats", Notice.SeatsText(notice), mine)
    fact(body, palette, "Needs", Notice.NeedsText(notice), mine, true)
    fact(body, palette, "World", Worlds.ShortLabel(notice.world), mine)
    local start = fact(body, palette, "Starts", Format.Start(notice.startAt, now), mine)

    rule(body, palette)
    local footer = row(body)
    footer:AddText({ text = mine or verdict, colour = colour(palette.tone[tone]), font = bold(), grow = 1, maxLines = 1,
                       shadowed = palette.shadowed })
    if onOpen then
        footer:AddSimpleButton("View", function() onOpen(notice) end, { width = 56 })
    end
    endRow(footer)
    return card, { age = age, start = start, postedAt = notice.postedAt, startAt = notice.startAt }
end

-- Sets a card's age and start for the time now (whole minutes), touching only the text that changed.
function Card.SetNow(times, now)
    local age, start = Format.Age(times.postedAt, now), Format.Start(times.startAt, now)
    if times.age and times.age.content ~= age then times.age.content = age end
    if times.start and times.start.content ~= start then times.start.content = start end
end

return Card
