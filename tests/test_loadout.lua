require("fake_prettyui").install()
local Mock = require("mock_api").install()
local L = require("model/loadout")
local T = {}
-- The worn layout of the game's equipment tab: aura, head, pocket / cape, neck, ammo / weapon, body, off-hand /
-- legs / hands, feet, ring.
function T.worn_layout_is_the_rs3_body()
    assert(#L.WORN_LAYOUT == 13)
    local at = {}
    for _, s in ipairs(L.WORN_LAYOUT) do at[s.key] = s.row .. "/" .. s.col end
    assert(at.aura == "1/1" and at.head == "1/2" and at.pocket == "1/3" and at.cape == "2/1" and at.neck == "2/2"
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
function T.demo_applicants_share_except_sedge()
    local Demo = require("data/demo")
    assert(Demo.applicants[1].values.loadout.worn.weapon.id == 4151 and #Demo.applicants[1].values.loadout.pack == L.PACK_SLOTS)
    assert(Demo.applicants[3].values.loadout == nil and Demo.me.loadout ~= nil and Demo.me.items == nil)
end
return T
