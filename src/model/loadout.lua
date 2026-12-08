-- A player's gear at the moment they apply: the 28 backpack slots and the worn equipment by slot.
-- Shape: { at = minutes, pack = { [1..28] = { id, count } or false }, worn = { <key> = { id, count } } }.
local UiLog = require("view/uilog")

local Loadout = {}

Loadout.PACK_SLOTS = 28

-- The game's equipment tab, row by row: head, pocket / cape, neck, ammo / weapon, body, off-hand /
-- legs / hands, feet, ring. Auras are gone from the game, so the top-left place stays empty.
Loadout.WORN_LAYOUT = {
    { key = "head", row = 1, col = 2 }, { key = "pocket", row = 1, col = 3 },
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

-- The WORN inventory's 1-based slot for each worn key: the game's wear positions plus one. Checked on Beta
-- through the "worn slot" log lines Capture writes.
Loadout.WORN_INDEX = { head = 1, cape = 2, neck = 3, weapon = 4, body = 5, offhand = 6, legs = 8, hands = 10, feet = 11,
                       ring = 13, ammo = 14, pocket = 18 }

local function readable(inv)
    return inv ~= nil and inv.isValid ~= false
end

-- A slot's item, or nil when it is empty (the slot itself nil, no object, or a negative object id).
local function itemAt(inv, index)
    local slot = inv:GetSlot(index)
    if not slot or not slot.obj or (slot.obj.id or -1) < 0 then return nil end
    return { id = slot.obj.id, count = slot.count or 1 }
end

-- My gear right now, or nil when the game has not loaded my backpack or worn inventory.
function Loadout.Capture(now)
    local pack, worn = Inventory.Find(config.Inv.INV), Inventory.Find(config.Inv.WORN)
    if not readable(pack) or not readable(worn) then return nil end
    local out = { at = now, pack = {}, worn = {} }
    for i = 1, Loadout.PACK_SLOTS do out.pack[i] = itemAt(pack, i) or false end
    for i = 1, worn.slotCount or 0 do
        local item = itemAt(worn, i)
        if item then UiLog.Write("worn slot " .. i .. ": " .. item.id) end
    end
    for key, index in pairs(Loadout.WORN_INDEX) do out.worn[key] = itemAt(worn, index) end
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
