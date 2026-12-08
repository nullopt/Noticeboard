-- A player's gear at the moment they apply: the 28 backpack slots and the worn equipment by slot.
-- Shape: { at = minutes, pack = { [1..28] = { id, count } or false }, worn = { <key> = { id, count } } }.
local Loadout = {}

Loadout.PACK_SLOTS = 28

-- The game's equipment tab, row by row: aura, head, pocket / cape, neck, ammo / weapon, body, off-hand /
-- legs / hands, feet, ring.
Loadout.WORN_LAYOUT = {
    { key = "aura", row = 1, col = 1 }, { key = "head", row = 1, col = 2 }, { key = "pocket", row = 1, col = 3 },
    { key = "cape", row = 2, col = 1 }, { key = "neck", row = 2, col = 2 }, { key = "ammo", row = 2, col = 3 },
    { key = "weapon", row = 3, col = 1 }, { key = "body", row = 3, col = 2 }, { key = "offhand", row = 3, col = 3 },
    { key = "legs", row = 4, col = 2 },
    { key = "hands", row = 5, col = 1 }, { key = "feet", row = 5, col = 2 }, { key = "ring", row = 5, col = 3 },
}

-- A gear requirement's slot (data/choices SLOTS) and the worn slot it is about.
local GEAR_SLOT = { Weapon = "weapon", Shield = "offhand", Armour = "body" }

-- The worn slots the notice's gear requirements are about, as a set.
function Loadout.Highlights(notice)
    local out = {}
    for _, req in ipairs(notice.requirements or {}) do
        if req.type == "gear" and GEAR_SLOT[req.slot] then out[GEAR_SLOT[req.slot]] = true end
    end
    return out
end

-- The backpack as PrettyUI ItemGrid entries, by slot; empty slots are left out.
function Loadout.PackObjects(loadout)
    local out = {}
    for i = 1, Loadout.PACK_SLOTS do
        local item = loadout.pack[i]
        if item then out[i] = { object = config.Obj.FromID(item.id), quantity = item.count } end
    end
    return out
end

return Loadout
