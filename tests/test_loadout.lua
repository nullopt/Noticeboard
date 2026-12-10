require("fake_prettyui").install()
local Mock = require("mock_api").install()
local L = require("model/loadout")
local T = {}
-- The worn layout of the game's equipment tab: head, pocket / cape, neck, ammo / weapon, body, off-hand /
-- legs / hands, feet, ring. Auras are gone from the game, so there is no aura slot.
function T.worn_layout_is_the_rs3_body()
    assert(#L.WORN_LAYOUT == 12)
    local at = {}
    for _, s in ipairs(L.WORN_LAYOUT) do at[s.key] = s.row .. "/" .. s.col end
    assert(at.aura == nil and L.WORN_INDEX.aura == nil and at.head == "1/2" and at.pocket == "1/3" and at.cape == "2/1" and at.neck == "2/2"
        and at.ammo == "2/3" and at.weapon == "3/1" and at.body == "3/2" and at.offhand == "3/3" and at.legs == "4/2"
        and at.hands == "5/1" and at.feet == "5/2" and at.ring == "5/3")
end
function T.highlights_follow_gear_requirements()
    local h = L.Highlights({ requirements = { { type = "gear", slot = "Weapon", tier = 95 }, { type = "gear", slot = "Armour", tier = 92 },
                                              { type = "gear", slot = "Shield", tier = 90 }, { type = "kills", min = 5 } } })
    assert(h.weapon and h.body and h.offhand and not h.head)
end
function T.no_gear_requirement_no_highlight() assert(next(L.Highlights({ requirements = {} })) == nil) end
function T.pack_objects_keep_slot_and_count()
    local o = L.PackObjects({ pack = { { id = 385, count = 1 }, false, { id = 565, count = 219 } }, worn = {} })
    assert(o[1].object.id == 385 and o[1].quantity == 1 and o[2] == nil and o[3].object.id == 565 and o[3].quantity == 219)
end
-- The demo loadout is the owner's preset, as logged on Beta: a two-handed bow, so the off-hand is empty.
function T.demo_applicants_wear_the_owners_preset()
    local worn = require("fixtures").loadout().worn
    local want = { head = 56130, cape = 52504, neck = 51073, weapon = 53426, body = 56118, legs = 56136,
                   hands = 52034, feet = 56122, ring = 51468, ammo = 52586, pocket = 52494 }
    for _, s in ipairs(L.WORN_LAYOUT) do assert((worn[s.key] and worn[s.key].id) == want[s.key], s.key) end
end
function T.demo_applicants_share_except_sedge()
    local loadout = require("fixtures").loadout()
    assert(loadout.worn.weapon.id == 53426 and #loadout.pack == L.PACK_SLOTS)
    -- Sedge, the third applicant, shares no loadout (a sync applicant carries none; the card adds it for the others)
    local Session, Fixtures = require("model/session"), require("fixtures")
    Fixtures.start(); Fixtures.host()
    local list = Session.Applicants()
    assert(list[1].hasLoadout and list[2].hasLoadout and not list[3].hasLoadout and list[3].values.loadout == nil)
    assert(Fixtures.me().loadout == nil and Fixtures.me().items == nil)
end
-- Capture reads the game's backpack (INV) and worn (WORN) inventories into a snapshot.
function T.capture_reads_pack_and_worn()
    Mock.setInv("INV", { [1] = { 385, 1 }, [3] = { 565, 219 } }, 28)
    Mock.setInv("WORN", { [4] = { 4151, 1 }, [15] = { 20000, 1 }, [18] = { 30000, 1 } }, 19)
    local l = L.Capture(100)
    assert(l.at == 100 and l.pack[1].id == 385 and l.pack[2] == false and l.pack[3].count == 219 and #l.pack == 28)
    assert(l.worn.weapon.id == 4151 and l.worn.pocket.id == 30000 and l.worn.head == nil)
    for _, item in pairs(l.worn) do assert(item.id ~= 20000, "the old aura position is not shown") end
end
function T.capture_without_inventories_is_nil()
    Mock.invs = {}; assert(L.Capture(1) == nil)
    Mock.setInv("INV", {}, 28); Mock.setInv("WORN", {}, 19); Mock.invs.WORN.isValid = false; assert(L.Capture(1) == nil)
end
-- An empty slot can come back as nil, with no object, or with a negative object id.
function T.capture_treats_odd_empty_slots_as_empty()
    Mock.setInv("INV", {}, 28); Mock.setInv("WORN", {}, 19)
    local slots = { [1] = { count = 0 }, [2] = { obj = { id = -1 }, count = 0 } }
    Mock.invs.INV.GetSlot = function(_, i) return slots[i] end
    local l = L.Capture(1); assert(l.pack[1] == false and l.pack[2] == false and l.pack[3] == false)
end
-- The slot order was checked on Beta (2026-12-08), so capture no longer logs each worn slot.
function T.capture_does_not_log_worn_slots()
    Mock.db = {}; Mock.setInv("INV", {}, 28); Mock.setInv("WORN", { [4] = { 4151, 1 } }, 19); L.Capture(1)
    assert(not tostring(Mock.db.ui_report):find("worn slot", 1, true), tostring(Mock.db.ui_report))
end
return T
