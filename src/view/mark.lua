-- A requirement's result drawn in a table cell, as in the mockup: a tick when met, a cross when missed, and
-- the text red when missed (dimmed when it could not be checked). The game font has no check glyphs (in
-- dance-dance-rotation ✔ ✘ drew "?" on Beta, 2026-12-04), so the marks are the game sprites that plugin
-- uses: the tick UnifiedLogs uses (MAD_MAY_16_ICON_CASE_COMPLETE) and a cross (TRH190_ICON_CROSS).
local Theme = require("view/theme")

local Mark = {}

local SPRITE = { met = 26606, missed = 25889 }
local SIZE = 16
local PAD = 8   -- PrettyUI's table cell padding, so drawn cells line up with plain ones
local GAP = 6   -- between a mark and the text after it

local function sprite(cell, state, x, height)
    local mark = prettyui.NewComponent(ui.Sprite, cell)
    mark.spriteID = SPRITE[state]
    mark.clickthrough = true
    mark:SetPos(x, math.floor((height - SIZE) / 2))
    mark:SetSize(SIZE, SIZE)
end

local function text(cell, content, state, x, width, height)
    local t = prettyui.NewComponent(ui.Text, cell)
    t:SetPos(x, 0)
    t:SetSize(math.max(0, width - x - PAD), height)
    t.content = tostring(content or "")
    t.font = id.Font.MUSEO_SANS_13PT_REGULAR
    t.rgba = Theme.RESULT[state] or Theme.TEXT
    t.maxLines = 1
    t.alignVertical = ui.AlignMode.CENTRE
    t.clickthrough = true
end

-- A column render: row[key] in its result's colour, the result being row[stateKey].
function Mark.Text(key, stateKey)
    return function(cell, row, width, height)
        text(cell, row[key], row[stateKey], PAD, width, height)
    end
end

-- A column render: the mark for row[stateKey], centred; with textKey, the mark then row[textKey] after it.
-- A result that was not checked has no mark.
function Mark.Cell(stateKey, textKey)
    return function(cell, row, width, height)
        local state = row[stateKey]
        if not textKey then
            if SPRITE[state] then sprite(cell, state, math.floor((width - SIZE) / 2), height) end
            return
        end
        local x = PAD
        if SPRITE[state] then
            sprite(cell, state, x, height)
            x = x + SIZE + GAP
        end
        text(cell, row[textKey], state, x, width, height)
    end
end

return Mark
