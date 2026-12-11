-- Pieces of layout that more than one view draws.
local Theme = require("view/theme")

local Parts = {}

-- A section heading: gold, in the bold body font.
function Parts.Heading(parent, text)
    parent:AddText({ text = text, colour = Theme.GOLD, font = id.Font.MUSEO_SANS_15PT_BOLD, maxLines = 1 })
end

-- Buttons at the right of their own row, under the content. They are not dialog actions: PrettyUI pins those to the
-- bottom of the content and measures them by where they already sit, so a rebuild would push them down.
-- buttons: { { text, onClick, variant, disabled, plain } }; plain makes a simple button, not a fancy one. Returns the buttons made, in order.
function Parts.ButtonRow(parent, buttons)
    local row = parent:AddContainer({ direction = "row" })
    row:AddContainer({ grow = 1, height = 1 })
    local made = {}
    for i, b in ipairs(buttons) do
        if b.plain then
            made[i] = row:AddSimpleButton(b.text, b.onClick)
        else
            made[i] = row:AddFancyButton(b.text, b.onClick, { variant = b.variant, disabled = b.disabled })
        end
    end
    return made
end

-- A button that fills a table cell, inset so the row's lines stay visible.
function Parts.CellButton(cell, text, onClick, width, height)
    return prettyui.SimpleButton.new(cell, text, onClick,
        { categoryID = "auto", x = 4, y = 2, width = width - 8, height = height - 4 })
end

return Parts
