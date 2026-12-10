local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Marquee = require("view/marquee")
local T = {}
-- Where a title sits at each game tick: hold at the start, slide left until its end shows, hold, slide back.
function T.short_titles_never_move() for tick = 0, 500 do assert(Marquee.OffsetAt(tick, 0) == 0 and Marquee.OffsetAt(tick, -20) == 0) end end
function T.holds_then_slides_then_holds_then_returns()
    local hold, travel = Marquee.HOLD, 20 / Marquee.SPEED
    assert(Marquee.OffsetAt(0, 20) == 0 and Marquee.OffsetAt(hold - 1, 20) == 0)
    assert(Marquee.OffsetAt(hold + travel / 2, 20) == -10)
    assert(Marquee.OffsetAt(hold + travel, 20) == -20 and Marquee.OffsetAt(2 * hold + travel - 1, 20) == -20)
    assert(Marquee.OffsetAt(2 * hold + 2 * travel, 20) == 0)
end
function T.never_past_either_end() for tick = 0, 2000 do local x = Marquee.OffsetAt(tick, 37); assert(x <= 0 and x >= -37, x) end end
local function host() return prettyui.SimpleView.new({}, { categoryID = "auto" }) end
function T.a_long_title_scrolls_on_logic_ticks()
    Marquee.Shutdown(); local h = host()
    local box = Marquee.Add(h, "Sanctum of Rebirth", { colour = 1, font = 2 })
    box.root.width = 60                       -- narrower than the text (18 characters at 8 = 148)
    for _ = 1, Marquee.HOLD + 40 do Mock.fire("Logic", {}) end
    local label = Fake.find(box, "Text")[1]
    assert(label.content == "Sanctum of Rebirth" and label.pos[1] < 0, tostring(label.pos and label.pos[1]))
end
function T.a_short_title_stays_put()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "Solak", {})
    for _ = 1, Marquee.HOLD + 40 do Mock.fire("Logic", {}) end
    assert(Fake.find(box, "Text")[1].pos[1] == 0)
end
-- Right-aligned text that fits sits against the box's right edge; text that overflows scrolls as usual.
function T.right_aligned_short_text_sits_at_the_right_edge()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "DPS", { align = "right" })
    box.root.width = 100; Mock.fire("Logic", {})
    local label = Fake.find(box, "Text")[1]; assert(label.pos[1] == 100 - label.size[1], tostring(label.pos[1]))
end
function T.right_aligned_long_text_still_scrolls()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "Tank, Healer, DPS, Any role", { align = "right" })
    box.root.width = 60
    for _ = 1, Marquee.HOLD + 40 do Mock.fire("Logic", {}) end
    assert(Fake.find(box, "Text")[1].pos[1] < 0)
end
-- Hovering shows the whole text in a popup that follows the cursor.
function T.tooltip_shows_the_whole_text()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "Tank, Healer, DPS", { tooltip = "Tank, Healer, DPS" })
    local label = Fake.find(box, "Text")[1]
    assert(label.tooltip == "Tank, Healer, DPS" and label.tooltipParent == box.content and label.tooltipHover.followCursor == true)
end
function T.no_tooltip_unless_asked()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "Solak", {})
    local label = Fake.find(box, "Text")[1]; assert(label.tooltip == nil and label.clickthrough == true)
end
function T.stops_ticking_when_its_titles_are_gone()
    Marquee.Shutdown(); local h = host(); local box = Marquee.Add(h, "Angel of Death", {})
    box:Destroy(); Mock.fire("Logic", {}); assert(Mock.subscribers.Logic == nil or next(Mock.subscribers.Logic) == nil)
end
function T.a_title_that_fits_is_placed_once()
    Marquee.Shutdown()
    local h = host()
    local box = Marquee.Add(h, "Solak", {})
    local label = Fake.find(box, "Text")[1]
    local calls = 0
    local setPos = label.SetPos
    label.SetPos = function(self, x, y)
        calls = calls + 1
        return setPos(self, x, y)
    end
    for _ = 1, 100 do Mock.fire("Logic", {}) end
    assert(calls == 0, calls)
end
function T.pausing_stops_the_tick_and_resuming_restarts_it()
    Marquee.Shutdown()
    local h = host()
    Marquee.Add(h, "Solak", {})
    Marquee.Pause()
    assert(Mock.subscribers.Logic["noticeboard-marquee"] == nil)
    Marquee.Add(h, "Vorago", {})
    assert(Mock.subscribers.Logic["noticeboard-marquee"] == nil)
    Marquee.Resume()
    assert(Mock.subscribers.Logic["noticeboard-marquee"])
end
return T
