-- A part of a view drawn again on its own: a holder that keeps its place in the layout, around the content
-- fill(inner) adds, which each redraw replaces. Creating and destroying components is what stalls the game, so a
-- view redraws only the parts that changed. Added text cannot be destroyed without leaving a gap in the layout,
-- so the content sits in a container of its own.
local Holder = {}

-- layout: optional placement options for the holder (such as a width in a row).
function Holder.Add(parent, fill, layout)
    local s = { holder = parent:AddContainer(layout or {}), fill = fill }
    s.inner = s.holder:AddContainer({})
    fill(s.inner)
    return s
end

function Holder.Redraw(s)
    s.inner:Destroy()
    s.inner = s.holder:AddContainer({})
    s.fill(s.inner)
    s.holder:RefreshLayout()
end

return Holder
