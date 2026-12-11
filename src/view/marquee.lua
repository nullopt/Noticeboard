-- A one-line text that scrolls side to side when it is wider than its box, and stays put when it fits.
-- The box clips the text; one Event.Logic subscription moves every marquee on screen.
local UiLog = require("view/uilog")

local Marquee = {}

Marquee.HOLD = 75     -- ticks to wait at each end (Event.Logic runs 50 times a second)
Marquee.SPEED = 0.5   -- interface units per tick
local HEIGHT = 24
local KEY = "noticeboard-marquee"

local items = {}
local subscribed = false
local paused = false

-- The title's x at a tick: hold at the start, slide left until its end shows, hold, slide back. Pure.
function Marquee.OffsetAt(tick, overflow)
    if overflow <= 0 then return 0 end
    local travel = math.ceil(overflow / Marquee.SPEED)
    local t = tick % (2 * (Marquee.HOLD + travel))
    if t < Marquee.HOLD then return 0 end
    t = t - Marquee.HOLD
    if t < travel then return -math.min(overflow, math.floor(t * Marquee.SPEED)) end
    t = t - travel
    if t < Marquee.HOLD then return -overflow end
    t = t - Marquee.HOLD
    return -overflow + math.min(overflow, math.floor(t * Marquee.SPEED))
end

local function measure(text, font)
    local ok, width = pcall(function() return config.Font.FromID(font):GetStringWidth(text, false) end)
    if ok and type(width) == "number" then return width + 4 end
    return #text * 8 + 4
end

local function stop()
    if subscribed then Event.Logic.Unsubscribe(KEY) end
    subscribed = false
end

local step

local function subscribe()
    if subscribed or paused or #items == 0 then return end
    subscribed = true
    Event.Logic.Subscribe(KEY, function() UiLog.Safely(step) end)
end

function step()
    for i = #items, 1, -1 do
        local item = items[i]
        if item.box.destroyed or item.box.root == nil then
            table.remove(items, i)
        else
            local overflow = item.width - item.box.root.width
            local x = (item.right and overflow < 0) and -overflow or Marquee.OffsetAt(item.tick, overflow)
            if x ~= item.x then
                item.label:SetPos(x, 0)
                item.x = x
            end
            item.tick = item.tick + 1
        end
    end
    if #items == 0 then stop() end
end

-- Adds the box (it grows into the row's spare width) and its text. options: colour, font, minWidth;
-- shadowed = false to drop the text's shadow;
-- align = "right" to sit against the right edge when the text fits; tooltip, text shown on hover.
function Marquee.Add(parent, text, options)
    options = options or {}
    local box = parent:AddContainer({ width = options.minWidth or 40, grow = 1, height = HEIGHT })
    local label = prettyui.NewComponent(ui.Text, box.content)
    label.content = text
    label.font = options.font
    label.rgba = options.colour
    label.isShadowed = options.shadowed ~= false
    label.maxLines = 1
    label.alignHorizontal = ui.AlignMode.TOPLEFT
    label.alignVertical = ui.AlignMode.CENTRE
    label.clickthrough = true
    local width = measure(text, options.font)
    label:SetSize(width, HEIGHT)
    label:SetPos(0, 0)
    -- The label spans the whole box whenever it overflows, so hovering anywhere on the box shows the tooltip.
    prettyui.Tooltip.attach(label, box.content, options.tooltip, { followCursor = true })
    items[#items + 1] = { box = box, label = label, width = width, tick = 0, x = 0, right = options.align == "right" }
    subscribe()
    return box
end

-- Stops the tick and keeps it stopped, for as long as the board window is closed.
function Marquee.Pause()
    paused = true
    stop()
end

function Marquee.Resume()
    paused = false
    subscribe()
end

function Marquee.Shutdown()
    stop()
    items = {}
end

return Marquee
