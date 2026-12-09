-- The plugin's own pictures (src/resources), and how the board lays them behind its content.
local UiLog = require("view/uilog")

local Art = {}

-- Names already reported missing, so each is logged once.
local missing = {}

-- resources/<name>.png, or nil when the client has not loaded it (it only sees files present when it
-- started). The first miss of each name logs the resource names the client does see.
function Art.Image(name)
    local resources = Plugin.resources or {}
    local image = resources[name]
    if image == nil and not missing[name] then
        missing[name] = true
        local names = {}
        for k in pairs(resources) do names[#names + 1] = tostring(k) end
        table.sort(names)
        UiLog.Write("no picture " .. name .. "; resources: " .. table.concat(names, ","))
    end
    return image
end

-- A raw sprite filling the host, behind the host's content. Made with NewComponent it gets a nonzero category,
-- which the client draws over category-zero content whatever the construction order, so it is moved to the
-- back (as PrettyUI does for its own backgrounds: list.lua, panel_surface.lua).
-- Clicks pass through it to the buttons on top. options: tiling (repeat the image instead of stretching
-- it), margins (3 x 3 slice: edges this wide keep their size), alpha.
function Art.Backdrop(host, image, options)
    options = options or {}
    local sprite = prettyui.NewComponent(ui.Sprite, host.content)
    sprite.sprite = image
    sprite:SetSize(0, 0, 1.0, 1.0)
    sprite.clickthrough = true
    sprite.isTiling = options.tiling == true
    if options.margins then sprite.visualMargins = ui.Margin.new(options.margins) end
    if options.alpha then sprite.alpha = options.alpha end
    sprite:MoveToBack()
    return sprite
end

-- A container has no padding, so spacers make it: a row of [side | inner | side], marginTop above it, and
-- an optional spacer of `bottom` below. Returns inner, which lays its children out with `gap`.
function Art.Inset(host, inset)
    local row = host:AddContainer({ direction = "row", gap = 0, marginTop = inset.top })
    row:AddContainer({ width = inset.side })
    local inner = row:AddContainer({ grow = 1, gap = inset.gap or 8 })
    row:AddContainer({ width = inset.side })
    if (inset.bottom or 0) > 0 then host:AddContainer({ height = inset.bottom }) end
    return inner
end

return Art
