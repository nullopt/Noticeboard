-- Colours, separator and sizes shared by every screen.
local Theme = {}

Theme.SEP = " - "
Theme.TEXT = 0xE7D7B0FF
Theme.MUTED = 0xAFA27FFF
Theme.TONE = { good = 0x6FAE4FFF, warn = 0xF2B33DFF, bad = 0xC8402FFF }
Theme.PURPOSE = { learner = 0x4F9A45FF, experienced = 0x3F79B8FF, speed = 0xC8402FFF, achievements = 0x7B5AB8FF,
                  hunt = 0xC28A1CFF }
Theme.WINDOW = { width = 900, height = 560, minWidth = 720, minHeight = 420 }
Theme.CARD_HEIGHT = 190

return Theme
