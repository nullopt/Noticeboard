local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, GearView, Theme, Loadout = require("model/session"), require("view/gear"), require("view/theme"), require("model/loadout")
local Check = require("model/check")
local Fixtures = require("fixtures")
local T = {}
-- My notice is a copy of n1 with a Tier 100 weapon requirement added after taking the sync, since a sync that
-- carries a gear requirement is refused; the applicants are the fixtures' three. A sync applicant carries no
-- loadout, so the two who share their gear get the card's loadout, as the server's card answer gives it.
local function host(noticeId)
    Fixtures.start(); Fixtures.host(noticeId)
    if noticeId == nil then
        table.insert(Session.MyNotice().requirements, 2, { type = "gear", slot = "Weapon", tier = 100 })
    end
    for _, a in ipairs(Session.Applicants()) do
        if a.hasLoadout then a.values.loadout = Fixtures.loadout() end
    end
end
local function open(i, noticeId) host(noticeId); return GearView.Open({}, Session.MyNotice(), Session.Applicants()[i]) end
local function last() return Mock.requests[#Mock.requests] end
-- The server's answer to Accept or Decline: the host sync without that applicant, changed further by edit(sync).
local function answered(applicantId, edit)
    local sync = Fixtures.hostSync(); sync.cursor = "b.3"
    for i, a in ipairs(sync.applicants) do if a.id == applicantId then table.remove(sync.applicants, i); break end end
    if edit then edit(sync) end
    Mock.answer(last(), Fixtures.answer(sync))
end
-- Slots sit 2 units in from the worn box's edge, so an outline 2 units larger is not clipped by the box.
local function cell(n) return 2 + (n - 1) * (40 + GearView.SLOT_GAP) end
local function slotAt(window, row, col)
    for _, s in ipairs(Fake.find(window, "ItemSlot")) do
        if s.options.x == cell(col) and s.options.y == cell(row) then return s end
    end
end

function T.title_snapshot_line_and_both_sections()
    local d = open(1); assert(d.options.title == "Mossgiant - DPS", d.options.title)
    assert(Fake.has(d.window, "Gear at 20:24, when they applied") and Fake.has(d.window, "Backpack") and Fake.has(d.window, "Worn"))
end
function T.requirement_results_are_shown()
    local d = open(1); local tbl = Fake.find(d.window, "Table")[1]
    assert(tbl and #tbl.options.columns == 4 and tbl.options.columns[2].label == "Tier 100 weapon" and tbl.options.rows[1].r2 == "not checked")
end
-- Each result is marked like the notice dialog's: a tick before a met value, a cross before a missed one,
-- which is also red. A value they did not share has no mark and is dimmed.
local function drawCell(column, row)
    local host = prettyui.SimpleView.new({}, { categoryID = "auto" })
    column.render(host.content, row, column.width, 30)
    return host
end
function T.requirement_results_are_ticked_or_crossed()
    host(); local notice = Session.MyNotice(); local a = Session.Applicants()[2]   -- Quillon: 4 kills
    notice.requirements = { { type = "kills", min = 200 }, { type = "gear", slot = "Weapon", tier = 100 }, { type = "points", min = 1 } }
    a.values.points = nil; a.values.gear = { Weapon = 100 }   -- the server sends no gear values, so the test sets them
    local tbl = Fake.find(GearView.Open({}, notice, a).window, "Table")[1]; local cols, row = tbl.options.columns, tbl.options.rows[1]
    local function cellOf(i) local h = drawCell(cols[i], row); return Fake.find(h, "Sprite")[1], Fake.find(h, "Text")[1] end
    local mark, text = cellOf(1); assert(mark.spriteID == "TRH190_ICON_CROSS" and text.content == "4" and text.rgba == Theme.RESULT.missed, "missed")
    mark, text = cellOf(2); assert(mark.spriteID == "MAD_MAY_16_ICON_CASE_COMPLETE" and text.content == "Tier 100" and text.rgba == Theme.TEXT, "met")
    mark, text = cellOf(3); assert(mark == nil and text.content == "not checked" and text.rgba == Theme.MUTED, "unchecked")
    -- the value starts after the mark, so the two never overlap
    local m1, t1 = cellOf(1); assert(t1.pos[1] >= m1.pos[1] + m1.size[1])
end
function T.backpack_is_seven_by_four_with_counts()
    local g = Fake.find(open(1).window, "ItemGrid")[1]; assert(g.options.columns == 7 and g.options.rows == 4)
    local found; for _, e in pairs(g.args[1]) do if e.quantity == 100 then found = true end end; assert(found)
end
function T.worn_has_twelve_slots_in_the_body_layout()
    local w = open(1).window; assert(#Fake.find(w, "ItemSlot") == 12 and slotAt(w, 1, 1) == nil, "no aura slot")
    -- a preset as logged on Beta
    local weapon, legs, body, head, pocket = slotAt(w, 3, 1), slotAt(w, 4, 2), slotAt(w, 3, 2), slotAt(w, 1, 2), slotAt(w, 1, 3)
    assert(weapon.args[1].id == 53426 and legs.args[1].id == 56136 and body.args[1].id == 56118 and head.args[1].id == 56130
        and pocket.args[1].id == 52494)
end
function T.an_empty_worn_slot_is_still_drawn_without_a_tooltip()
    host(); local a = Session.Applicants()[1]; a.values.loadout.worn.head = nil
    local w = GearView.Open({}, Session.MyNotice(), a).window
    assert(#Fake.find(w, "ItemSlot") == 12 and slotAt(w, 1, 2).args[1] == nil and slotAt(w, 1, 2).options.tooltip == nil)
end
-- Item icons are 36 x 32 in the game (seen on Beta). PrettyUI's ItemSlot draws them 32 x 32, which squashes
-- them, so every icon is redrawn at its own shape. The art sits about a unit up and left in its 36 x 32 box
-- (measured on a Beta screenshot), so the box is placed one unit right and down of the slot's centre.
local function unsquished(sprite) return sprite.size[1] == 36 and sprite.size[2] == 32 and sprite.pos[1] == 3 and sprite.pos[2] == 5 end
function T.worn_icons_keep_their_shape()
    local filled = 0   -- the preset's bow is two-handed, so the off-hand slot is empty and has no icon
    for _, s in ipairs(Fake.find(open(1).window, "ItemSlot")) do
        if s.item then filled = filled + 1; assert(unsquished(s.item), "worn icon squashed") end
    end
    assert(filled == 11)
end
function T.backpack_icons_keep_their_shape()
    local grid = Fake.find(open(1).window, "ItemGrid")[1]; local filled = 0
    for i = 1, 28 do
        local slot = grid:GetSlot(i)
        if slot.item then filled = filled + 1; assert(unsquished(slot.item), "backpack icon squashed in slot " .. i) end
    end
    assert(filled == 28)
end
function T.worn_slot_tooltip_is_the_item_name()
    assert(slotAt(open(1).window, 3, 1).options.tooltip == "obj 53426")
end
function T.required_slot_is_outlined()
    local rects = Fake.find(open(1).window, "Rectangle"); assert(#rects == 1 and rects[1].rgba == Theme.OUTLINE and rects[1].fill == true)
    -- around the weapon slot (row 3, column 1), 2 units larger on each side
    assert(rects[1].pos[1] == cell(1) - 2 and rects[1].pos[2] == cell(3) - 2 and rects[1].size[1] == 44 and rects[1].size[2] == 44)
end
function T.required_slot_is_outlined_even_when_empty()
    host(); local a = Session.Applicants()[1]; a.values.loadout.worn.weapon = nil
    local w = GearView.Open({}, Session.MyNotice(), a).window
    assert(#Fake.find(w, "Rectangle") == 1 and slotAt(w, 3, 1).args[1] == nil)
end
function T.no_outline_without_gear_requirements() assert(#Fake.find(open(1, "n4").window, "Rectangle") == 0) end
function T.no_requirements_no_table() assert(#Fake.find(open(1, "n4").window, "Table") == 0) end
function T.no_share_shows_the_line_instead_of_grids()
    local w = open(3).window
    assert(Fake.has(w, "They chose not to share their gear.") and #Fake.find(w, "ItemGrid") == 0 and #Fake.find(w, "ItemSlot") == 0)
end
function T.accept_seats_them_and_closes()
    local d = open(1); assert(#Session.Applicants() == 3); Fake.click(d, "Accept")
    assert(d.destroyed and GearView.Showing() == nil and last().path == "/applications/a_1/accept")
    answered("a_1", function(sync) sync.notice.seats[2].member = { id = "p_mossgiant", name = "Mossgiant", status = "Not ready", away = false } end)
    assert(#Session.Applicants() == 2 and Session.MyNotice().seats[2].member == "Mossgiant")
end
function T.decline_removes_them_and_closes()
    local d = open(2); assert(#Session.Applicants() == 3); Fake.click(d, "Decline"); assert(d.destroyed and GearView.Showing() == nil)
    assert(last().path == "/applications/a_2/decline"); answered("a_2"); assert(#Session.Applicants() == 2)
end
-- A failing action is logged, not raised, and the window still closes.
function T.a_failing_decline_is_logged()
    local d = open(1); local decline = Session.Decline
    Session.Decline = function() error("decline failed") end
    local ok = pcall(Fake.click, d, "Decline"); Session.Decline = decline
    assert(ok and d.destroyed and tostring(require("mock_api").db.ui_report):find("decline failed", 1, true))
end
-- Up to 8 requirements (the most Post allows) all show: four to a row, so none run off the window's edge.
function T.eight_requirements_all_show()
    host(); local notice = Session.MyNotice(); notice.requirements = {}
    for i = 1, 8 do notice.requirements[i] = { type = "level", skill = "Magic", min = 90 + i } end
    local tables = Fake.find(GearView.Open({}, notice, Session.Applicants()[1]).window, "Table")
    assert(#tables == 2 and #tables[1].options.columns == 4 and #tables[2].options.columns == 4)
    assert(tables[2].options.columns[4].label == Check.Label(notice.requirements[8]) and tables[2].options.rows[1].r8 ~= nil)
end
function T.showing_names_the_applicant() open(2); assert(GearView.Showing() == "a_2"); GearView.Close(); assert(GearView.Showing() == nil) end
function T.opening_another_closes_the_first()
    local first = open(1); local second = GearView.Open({}, Session.MyNotice(), Session.Applicants()[2])
    assert(first.destroyed and not second.destroyed and GearView.Showing() == "a_2")
end
function T.sources_are_worded_without_verified()
    assert(GearView.SourcesLine({ levels = { Ranged = 99 }, levelSources = { Ranged = "hiscores" } }) == "Levels are from the hiscores.")
    assert(GearView.SourcesLine({ levels = { Ranged = 99 }, levelSources = { Ranged = "plugin" } }) == "Levels were checked by their plugin.")
    assert(GearView.SourcesLine({ levels = { Ranged = 99, Magic = 90 }, levelSources = { Ranged = "plugin", Magic = "hiscores" } })
        == "Magic from the hiscores. Ranged checked by their plugin.")
    assert(GearView.SourcesLine({}) == "")
end
-- Kill counts, times and points always come from the applicant's plugin, and the window says so.
function T.kills_time_and_points_are_worded_as_checked_by_their_plugin()
    local line = "Kill count, best time and points were checked by their plugin."
    assert(GearView.SourcesLine({ kills = { amascut = 412 } }) == line and GearView.SourcesLine({ points = 10 }) == line)
    assert(GearView.SourcesLine({ levels = { Ranged = 99 }, levelSources = { Ranged = "hiscores" }, times = { amascut = 292 } })
        == "Levels are from the hiscores. " .. line)
    assert(not GearView.SourcesLine({ levels = { Ranged = 99 }, kills = { amascut = 1 } }):lower():find("verified", 1, true))
end
function T.the_window_shows_the_sources_line()
    local d = open(1); assert(Fake.has(d.window, "Levels were checked by their plugin. Kill count, best time and points were checked by their plugin."))
    assert(not Fake.has(d.window, "Checked by their plugin."))
end
function T.a_shared_name_is_warned_about()
    Fixtures.start(); Fixtures.host(); local a = Session.Applicants()[3]; a.nameShared = true   -- Sedge shares no gear, so no card is fetched
    local d = GearView.Open({}, Session.MyNotice(), a); assert(Fake.has(d.window, "Another account is using this name. Check who you invite."))
    assert(d.window.children[1].content == "Another account is using this name. Check who you invite.")
end
-- A fill-width table stretches its columns into the room: the PrettyUI the game loads does so only when told to.
function T.its_tables_stretch_to_fill()
    local tables = Fake.find(open(1).window, "Table"); assert(#tables > 0)
    for _, t in ipairs(tables) do assert(t.options.fillWidth == true and t.options.stretch == true) end
end
return T
