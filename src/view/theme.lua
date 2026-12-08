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
-- Seven rows (26 units; the header 30 for the boss's 28-unit head), two 5-unit lines, padding and border.
Theme.CARD_HEIGHT = 236
-- A row child never shrinks below its own width, so cards and filters start small and grow to share the row.
Theme.CARD_MIN_WIDTH = 150
-- Camera distance for a boss's chat head. On Beta 1000 (the API's example) showed part of a face; 3000 and
-- 4500 were still too close.
Theme.HEAD_VIEW_DISTANCE = 8000
-- Idle animation for a boss's chat head: CHATIDLENEU1, the human chat-head idle (Seq.csv).
Theme.HEAD_ANIM = 579
-- 160 leaves a 124-unit text area: an ordered combo box clips a label wider than that when it is built.
Theme.FILTER_MIN_WIDTH = 160

return Theme
