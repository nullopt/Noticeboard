-- Colours, separator and sizes shared by every screen.
local Theme = {}

Theme.SEP = " - "
Theme.TEXT = 0xE7D7B0FF
Theme.MUTED = 0xAFA27FFF
Theme.GOLD = 0xF2C66DFF
Theme.RULE = 0x6B5530FF   -- the thin lines on a card, like the table border
Theme.OUTLINE = 0x6FCF6FFF   -- around a worn slot a requirement is about
Theme.TONE ={ good = 0x6FAE4FFF, warn = 0xF2B33DFF, bad = 0xC8402FFF }
-- A party member's status, as in the mockup: Ready, or a few minutes away (Not ready is MUTED).
Theme.STATUS = { ready = 0x9FDF7AFF, soon = 0xF0B35AFF }
Theme.PURPOSE = { learner = 0x4F9A45FF, experienced = 0x3F79B8FF, speed = 0xC8402FFF, achievements = 0x7B5AB8FF,
                  hunt = 0xC28A1CFF }
-- How a notice card is coloured. PAPER: dark ink on parchment, from the mockup. PANEL: the window's own
-- colours, for a card drawn as a panel when the parchment picture is not loaded.
Theme.PAPER = {
    text = 0x3A2814FF, muted = 0x7A5D3AFF, name = 0x3A2814FF, rule = 0xB89C6BFF,
    tone = { good = 0x3F7D2CFF, warn = 0xB06A10FF, bad = 0xB5332AFF },
    purpose = { learner = 0x2F6B2AFF, experienced = 0x2A5A93FF, speed = 0xA8301FFF, achievements = 0x5E3F99FF,
                hunt = 0x8A5F0EFF },
}
Theme.PANEL = { text = Theme.TEXT, muted = Theme.MUTED, name = Theme.GOLD, rule = Theme.RULE, tone = Theme.TONE,
                purpose = Theme.PURPOSE }
-- The cork board behind the notices: a dark wood frame, padding inside it, and the gaps between cards and rows
-- that let the cork show through.
Theme.FRAME = 0x55351BFF
Theme.FRAME_WIDTH = 6
Theme.CORK_PAD = 12
Theme.CARD_GAP = 12
Theme.ROW_GAP = 16
Theme.WINDOW = { width = 1000, height = 560, minWidth = 720, minHeight = 420 }
-- Seven rows (26 units; the header 30 for the boss's 28-unit picture), two 5-unit lines, and the card's inset
-- (side 14, top 16), which takes the place of a panel's padding (14), start (12) and border (4).
Theme.CARD_HEIGHT = 236
-- A row child never shrinks below its own width, so cards and filters start small and grow to share the row.
Theme.CARD_MIN_WIDTH = 150
-- 160 leaves a 124-unit text area: an ordered combo box clips a label wider than that when it is built.
Theme.FILTER_MIN_WIDTH = 160

return Theme
