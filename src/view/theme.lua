-- Colours, separator and sizes shared by every screen.
local Theme = {}

Theme.SEP = " - "
Theme.TEXT = 0xE7D7B0FF
Theme.MUTED = 0xAFA27FFF
Theme.GOLD = 0xF2C66DFF
Theme.RULE = 0x6B5530FF   -- the thin lines on a card, like the table border
Theme.TONE = { good = 0x6FAE4FFF, warn = 0xF2B33DFF, bad = 0xC8402FFF }
Theme.PURPOSE = { learner = 0x4F9A45FF, experienced = 0x3F79B8FF, speed = 0xC8402FFF, achievements = 0x7B5AB8FF,
                  hunt = 0xC28A1CFF }
Theme.WINDOW = { width = 900, height = 560, minWidth = 720, minHeight = 420 }
-- Seven 26-unit rows (the last holds the View button), two 5-unit lines, and the panel's padding and border.
Theme.CARD_HEIGHT = 232
-- A row child never shrinks below its own width, so cards and filters start small and grow to share the row.
Theme.CARD_MIN_WIDTH = 150
-- 160 leaves a 124-unit text area: an ordered combo box clips a label wider than that when it is built.
Theme.FILTER_MIN_WIDTH = 160

return Theme
