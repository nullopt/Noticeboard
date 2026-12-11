-- Colours, separator and sizes shared by every screen.
local Theme = {}

Theme.SEP = " - "
Theme.TEXT = 0xE7D7B0FF
Theme.MUTED = 0xAFA27FFF
Theme.GOLD = 0xF2C66DFF
Theme.RULE = 0x6B5530FF   -- the thin lines on a card, like the table border
Theme.MINE = 0x2E7D32FF   -- round the card of the group I am in: 3.5:1 on parchment, so it reads as a border
Theme.TONE ={ good = 0x6FAE4FFF, warn = 0xF2B33DFF, bad = 0xC8402FFF }
-- A party member's status: Ready, or a few minutes away (Not ready is MUTED).
Theme.STATUS = { ready = 0x9FDF7AFF, soon = 0xF0B35AFF }
-- A requirement's result in a table: plain when met, red when missed, dimmed when not checked.
Theme.RESULT = { met = Theme.TEXT, missed = 0xEE7B6CFF, unchecked = Theme.MUTED }
Theme.PURPOSE = { learner = 0x4F9A45FF, experienced = 0x3F79B8FF, speed = 0xC8402FFF, achievements = 0x7B5AB8FF,
                  hunt = 0xC28A1CFF, mass = 0x6B7A8FFF }
-- How a notice card is coloured. PAPER: dark ink on parchment. Every text colour reaches WCAG 2.2 AA
-- contrast (4.5:1) on the parchment's darkest pixel; the rule is decoration.
-- PANEL: the window's own colours, for a card drawn as a panel when the parchment picture is not loaded.
-- shadowed: the client's black text shadow helps light text on dark panels but smudges ink on paper.
Theme.PAPER = {
    text = 0x3A2814FF, muted = 0x5B452BFF, name = 0x3A2814FF, rule = 0xB89C6BFF, shadowed = false,
    tone = { good = 0x29521DFF, warn = 0x683E09FF, bad = 0x87261FFF },
    purpose = { learner = 0x255321FF, experienced = 0x234A79FF, speed = 0x862619FF, achievements = 0x543889FF,
                hunt = 0x60420AFF, mass = 0x3A4555FF },
}
Theme.PANEL = { text = Theme.TEXT, muted = Theme.MUTED, name = Theme.GOLD, rule = Theme.RULE, tone = Theme.TONE,
                purpose = Theme.PURPOSE, shadowed = true }
-- The cork board behind the notices: an 8-unit dark wood frame with 12 units of cork inside it
-- (16 at the top), with 12 between cards and 16 between rows. Each card
-- casts a shadow onto the cork (view/board.lua).
Theme.FRAME = 0x55351BFF
Theme.FRAME_WIDTH = 8
-- The My group tab: the line round the messages, the light and dark halves of the line above the buttons, and the
-- table rows.
Theme.MESSAGES_FRAME = 0x716B61FF
Theme.DIVIDER_LIGHT = 0x665A3AFF
Theme.DIVIDER_DARK = 0x12100DFF
Theme.TABLE_ROW = 0x181613FF
Theme.CORK_INSET = { side = 20, top = 24, bottom = 20 }
Theme.CARD_GAP = 12
Theme.ROW_GAP = 16
Theme.WINDOW = { width = 1000, height = 560, minWidth = 720, minHeight = 420 }
-- The same for every card, so a row of the board lines up. The header row is 30 units (the boss's 28-unit picture),
-- six rows are 26, the two lines are 5 and the card's inset is 16 at the top: 212, with the rest below the last row.
Theme.CARD_HEIGHT = 236
-- A row child never shrinks below its own width, so cards and filters start small and grow to share the row.
Theme.CARD_MIN_WIDTH = 150
-- 160 leaves a 124-unit text area: an ordered combo box clips a label wider than that when it is built.
Theme.FILTER_MIN_WIDTH = 160

return Theme
