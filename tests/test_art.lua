local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Art = require("view/art")
local function host() return prettyui.SimpleView.new({}, { categoryID = "auto" }):AddContainer({}) end
local T = {}
-- The sprite fills its host and lets clicks through to the buttons drawn over it.
function T.backdrop_fills_its_host_and_lets_clicks_through()
    local h = host(); local s = Art.Backdrop(h, Plugin.resources.cork, { tiling = true })
    assert(s.parent == h and s.sprite == Plugin.resources.cork and s.isTiling == true and s.clickthrough == true)
    assert(s.size[1] == 0 and s.size[2] == 0 and s.size[3] == 1.0 and s.size[4] == 1.0)
end
-- Made with NewComponent, the sprite would draw over the content laid out on top of it unless moved to the
-- back (PrettyUI does the same for its own backgrounds: list.lua, panel_surface.lua).
function T.backdrop_is_moved_behind_the_content()
    assert(Art.Backdrop(host(), Plugin.resources.cork).movedToBack == true)
end
-- The client ignores visualMargins on a sprite (sprite.md), so nothing sets them.
function T.backdrop_fades_when_asked()
    local s = Art.Backdrop(host(), Plugin.resources.parchment, { alpha = 0.5 })
    assert(s.visualMargins == nil and s.alpha == 0.5 and s.isTiling == false)
end
-- A container has no padding, so spacers make it.
function T.inset_pads_with_spacers()
    local h = host(); local inner = Art.Inset(h, { side = 12, top = 10, bottom = 6, gap = 16 })
    local row = h.children[1]
    assert(row.options.direction == "row" and row.options.gap == 0 and row.options.marginTop == 10)
    assert(row.children[1].options.width == 12 and row.children[3].options.width == 12)
    assert(row.children[2] == inner and inner.options.grow == 1 and inner.options.gap == 16)
    assert(h.children[2].options.height == 6)
end
function T.missing_image_logs_once_per_name()
    local saved = Plugin.resources; Plugin.resources = { ribbon = {} }
    assert(Art.Image("cork") == nil and Art.Image("cork") == nil); Plugin.resources = saved
    local report = PersistentDB:Get("ui_report")
    local _, count = report:gsub("no picture cork; resources: ribbon", "")
    assert(count == 1, report)
end
return T
