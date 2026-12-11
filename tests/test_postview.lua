local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Session, PostView = require("model/session"), require("view/post")
local Fixtures = require("fixtures")
local Json = require("net/json")
local function last() return Mock.requests[#Mock.requests] end
local function body() return Json.Decode(last().body) end
-- The server's answer to Pin or Save: the sync in which I host my notice (a copy of n1), changed by edit(sync).
local function answered(edit)
    local sync = Fixtures.hostSync(); sync.cursor = "b.3"; if edit then edit(sync) end; Mock.answer(last(), Fixtures.answer(sync))
end
local function open() Fixtures.start(); Mock.friendsWorld = "World 84"; return PostView.Open({}) end
local T = {}
function T.default_draft() open(); local d = PostView.Draft(); assert(d.boss == "amascut" and #d.seats == 5 and #d.requirements == 2 and d.seats[1].role == "Base tank") end
function T.preview_matches_the_draft() local dlg = open(); assert(Fake.has(dlg, "0m") and Fake.has(dlg, "1 / 5") and Fake.has(dlg, "3 DPS, Any role")) end
-- The world combo box: every world, starting on the one the friends list says you are on.
local function worldCombo(dlg)
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do if #c.options.entries >= 137 then return c end end
end
local function selected(combo) return combo.options.entries[combo.options.selectedID] end
function T.world_list_has_every_world() assert(worldCombo(open())) end
function T.a_beta_world_shows_its_full_line()
    Fixtures.start(); Mock.friendsWorld = "World 205"; local combo = worldCombo(PostView.Open({}))
    assert(selected(combo).label == "205 - UK - Beta")
end
function T.world_starts_on_the_one_you_are_on()
    Fixtures.start(); Mock.friendsWorld = "World 68"; local dlg = PostView.Open({})
    assert(PostView.Draft().world == 68 and selected(worldCombo(dlg)).value == 68)
end
-- The highest combat score in the game is 2,208: a host must not be able to ask for more.
function T.achievement_points_stop_at_the_highest_score()
    local dlg = open(); local kinds, amounts
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do
        for _, e in ipairs(c.options.entries) do if e.label == "Achievement points" then kinds = c end end
    end
    for _, e in ipairs(kinds.options.entries) do if e.label == "Achievement points" then kinds.options.onChange(kinds, e.id) end end
    Mock.fire("Logic", {})   -- the form redraws on the next tick
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do if c.options.entries[1].label == "500" then amounts = c end end
    local last = amounts.options.entries[#amounts.options.entries]
    assert(last.value == 2208 and last.label == "2,208" and #amounts.options.entries == 8, last.label .. " of " .. #amounts.options.entries)
end
function T.you_can_pick_another_world() open(); PostView.Set("world", 68); assert(PostView.Draft().world == 68) end
function T.no_world_read_means_pick_one_before_pinning()
    Fixtures.start(); Mock.friendsWorld = nil; local dlg = PostView.Open({})
    assert(PostView.Draft().world == nil and selected(worldCombo(dlg)).label == "Pick a world")
    assert(not pcall(Fake.click, dlg, "Pin it to the board") and Session.Role() == "none")
    PostView.Set("world", 84); Mock.fire("Logic", {})
    Fake.click(dlg, "Pin it to the board"); assert(last().path == "/notices" and body().world == 84)
    assert(not dlg.destroyed); answered(); assert(dlg.destroyed and Session.Role() == "host" and Session.MyNotice().world == 84)
end
function T.pin()
    local dlg = open(); assert(PostView.Draft().boss == "amascut"); Fake.click(dlg, "Pin it to the board")
    local b = body(); assert(last().path == "/notices" and b.boss == "amascut" and b.startIn == 0 and #b.seats == 5)
    assert(not dlg.destroyed); answered(); assert(dlg.destroyed and Session.Role() == "host" and Session.MyNotice().boss == "amascut")
end
-- The buttons are drawn in the form, not as dialog actions: PrettyUI pins dialog actions to the bottom of
-- the content and its relayout measures them by where they already sit, so every rebuild pushed them lower.
function T.buttons_are_in_the_form_not_dialog_actions()
    local dlg = open(); assert(#dlg.actions == 0, "dialog actions drift down on each rebuild")
    local labels = {}
    for _, b in ipairs(Fake.find(dlg, "FancyButton")) do labels[#labels + 1] = b.content end
    assert(table.concat(labels, "|") == "Cancel|Pin it to the board", table.concat(labels, "|"))
end
function T.buttons_survive_a_rebuild()
    local dlg = open(); PostView.Set("mode", "Hard"); Mock.fire("Logic", {})
    assert(#Fake.find(dlg, "FancyButton") == 2)
    Fake.click(dlg, "Cancel"); assert(dlg.destroyed)
end
function T.cancel_changes_nothing() local dlg = open(); Fake.click(dlg, "Cancel"); assert(Session.Role() == "none" and dlg.destroyed) end
function T.changing_boss_resets_roles_and_requirements()
    open(); PostView.Set("boss", "croesus"); local d = PostView.Draft()
    assert(#d.requirements == 0 and #d.seats == 4 and d.seats[2].role == "Any role" and d.mode == "Normal")
end
function T.group_size() open(); PostView.Set("size", 3); assert(#PostView.Draft().seats == 3); PostView.Set("size", 5); assert(PostView.Draft().seats[5].role == "Any role") end
function T.requirements_stop_at_eight()
    open(); for _ = 1, 10 do PostView.AddRequirement({ type = "kills", min = 5 }) end; assert(#PostView.Draft().requirements == 8)
end
function T.remove_requirement() open(); PostView.RemoveRequirement(1); assert(#PostView.Draft().requirements == 1 and PostView.Draft().requirements[1].type == "kills") end
function T.start_in_fifteen_minutes() open(); PostView.Set("start", "15"); assert(PostView.Draft().startAt == Session.Now() + 15) end
-- An edit sends the seats' roles only, and its start only when the host picked a new one: the server keeps who sits where.
function T.edit_keeps_members()
    local Notice = require("model/notice")
    local function seated(sync) sync.notice.seats[2].member = { id = "p_mossgiant", name = "Mossgiant", status = "Not ready", away = false } end
    Fixtures.start(); Fixtures.host(); Session.Accept(Session.Applicants()[1].id); answered(seated)
    assert(Notice.Filled(Session.MyNotice()) == 2)
    Mock.friendsWorld = "World 68"; local dlg = PostView.Open({}, Session.MyNotice()); Fake.click(dlg, "Save changes")
    local b = body(); assert(last().path == "/notices/n_mine/edit" and b.world == 68 and #b.seats == 5 and b.seats[2] == "DPS" and b.startIn == nil)
    answered(function(sync) seated(sync); sync.notice.world = 68 end)
    assert(Notice.Filled(Session.MyNotice()) == 2 and Session.MyNotice().world == 68)
end
function T.edit_keeps_its_world_when_the_friends_list_is_unreadable()
    Fixtures.start(); Fixtures.host(); local world = Session.MyNotice().world
    Mock.friendsWorld = nil; local dlg = PostView.Open({}, Session.MyNotice()); Fake.click(dlg, "Save changes")
    assert(last().path == "/notices/n_mine/edit" and body().world == world); answered(); assert(Session.MyNotice().world == world)
end
-- One screen, like the mockup: a label column with related controls side by side.
local function rowsWith(dlg, kind, count)
    local found = {}
    for _, c in ipairs(Fake.find(dlg, "Container")) do
        if c.options.direction == "row" then
            local n = 0
            for _, child in ipairs(c.children) do if child.kind == kind then n = n + 1 end end
            if n == count then found[#found + 1] = c end
        end
    end
    return found
end
function T.boss_and_mode_share_a_row()
    local row = rowsWith(open(), "ComboBox", 2)[1]; assert(row and row.children[1].content == "Boss", "Boss row")
end
function T.size_and_world_share_a_row()
    local dlg = open(); local ok = false
    for _, row in ipairs(rowsWith(dlg, "ComboBox", 2)) do if row.children[1].content == "Group size" then ok = true end end
    assert(ok, "Group size and World on one row")
end
function T.roles_fit_in_rows_of_three() local dlg = open(); assert(#rowsWith(dlg, "ComboBox", 3) >= 1 and #rowsWith(dlg, "ComboBox", 4) == 0) end
local DEFAULT_WIDTH = { ComboBox = 240, Container = 0, SimpleButton = 60 }
function T.form_rows_fit_the_form()
    local dlg = open(); local limit = require("view/post").FORM_WIDTH
    for _, c in ipairs(Fake.find(dlg, "Container")) do
        if c.options.direction == "row" and c.options.width == nil and c.parent and c.parent.options.width == limit then
            local total = 8 * (#c.children - 1)
            for _, child in ipairs(c.children) do total = total + (child.options.width or DEFAULT_WIDTH[child.kind] or 0) end
            assert(total <= limit, "a form row needs " .. total .. " of " .. limit)
        end
    end
end
-- Picking redraws the form on the next game tick, never inside the pick itself.
function T.picking_a_boss_redraws_on_the_next_tick()
    local dlg = open(); Fake.choose(dlg, 1, "croesus")
    assert(PostView.Draft().boss == "croesus")
    Mock.fire("Logic", {})
    local found = false
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do
        for _, e in ipairs(c.options.entries) do if e.label == "Hunter (me)" then found = true end end
    end
    assert(found, "roles redrawn for Croesus")
end
-- A pick redraws only what it changed: every combo box builds its whole dropdown up front, so rebuilding the
-- form on each pick stalled the game.
local function liveCombos(dlg)
    local out = {}
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do out[#out + 1] = c end
    return out
end
local function noneDestroyed(list) for _, c in ipairs(list) do if c.destroyed then return false end end; return true end
function T.a_plain_pick_keeps_every_combo_box()
    local dlg = open(); local before = liveCombos(dlg)
    PostView.Set("mode", "Hard"); Mock.fire("Logic", {})
    assert(noneDestroyed(before) and #liveCombos(dlg) == #before)
end
function T.a_new_boss_updates_the_lists_in_place()
    local dlg = open(); local boxes = liveCombos(dlg); local reqs = Fake.find(dlg, "Table")[1]
    Fake.choose(dlg, 1, "croesus"); Mock.fire("Logic", {})
    assert(not boxes[1].destroyed and not boxes[2].destroyed and not reqs.destroyed)
    assert(#boxes[2].options.entries == #require("data/bosses").Get("croesus").modes and #reqs.options.rows == 0)
end
function T.group_size_redraws_only_the_roles()
    local dlg = open(); local world = worldCombo(dlg)
    PostView.Set("size", 3); Mock.fire("Logic", {})
    local roles = 0
    for _, c in ipairs(liveCombos(dlg)) do
        for _, e in ipairs(c.options.entries) do if e.label == "Base tank (me)" then roles = roles + 1 end end
    end
    assert(not world.destroyed and roles == 1 and #rowsWith(dlg, "ComboBox", 2) >= 2)
end
function T.requirements_update_in_place()
    local dlg = open(); local reqs = Fake.find(dlg, "Table")[1]
    PostView.AddRequirement({ type = "kills", min = 5 }); Mock.fire("Logic", {})
    assert(not reqs.destroyed and #reqs.options.rows == 3)
    for _ = 1, 5 do PostView.AddRequirement({ type = "kills", min = 5 }) end; Mock.fire("Logic", {})
    local add; for _, b in ipairs(Fake.find(dlg, "SimpleButton")) do if b.content == "Add" then add = b end end
    assert(add.disabled and #reqs.options.rows == 8)
end
function T.the_preview_follows_each_pick()
    local dlg = open(); PostView.Set("size", 3); Mock.fire("Logic", {}); assert(Fake.has(dlg, "1 / 3"))
end
function T.closing_cancels_a_pending_redraw()
    local dlg = open(); Fake.choose(dlg, 1, "croesus"); Fake.click(dlg, "Cancel")
    local before = #dlg.window.children; Mock.fire("Logic", {}); assert(#dlg.window.children == before and dlg.destroyed)
end
local function comboWith(dlg, label)
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do
        for _, e in ipairs(c.options.entries) do if e.label == label then return c end end
    end
end
local function labels(combo) local out = {}; for i, e in ipairs(combo.options.entries) do out[i] = e.label end; return table.concat(out, ",") end
local function redraw() Mock.fire("Logic", { logicTick = 1 }) end   -- the form redraws on the next tick
local function pinButton(dlg) for _, b in ipairs(Fake.find(dlg, "FancyButton")) do if b.content == "Pin it to the board" then return b end end end
local function created() return Json.Encode({ id = "n_9", sync = Fixtures.sync() }) end
function T.starts_offers_now_15_and_30()
    local dlg = open(); assert(labels(comboWith(dlg, "In 15 minutes")) == "Now,In 15 minutes,In 30 minutes" and PostView.StartIn() == 0)
    PostView.Set("start", "30"); assert(PostView.StartIn() == 30 and PostView.Draft().startAt == Session.Now() + 30)
end
function T.an_edit_keeps_the_start_unless_one_is_picked()
    Fixtures.start(); Fixtures.host(); local dlg = PostView.Open({}, Session.MyNotice()); local was = PostView.Draft().startAt
    assert(labels(comboWith(dlg, "In 15 minutes")) == "Keep the start time,Now,In 15 minutes,In 30 minutes" and PostView.StartIn() == nil)
    PostView.Set("start", "15"); assert(PostView.StartIn() == 15)
    PostView.Set("start", "keep"); assert(PostView.StartIn() == nil and PostView.Draft().startAt == was)
end
function T.only_the_servers_requirement_types_are_offered()
    local dlg = open(); assert(labels(comboWith(dlg, "Level")) == "Level,Kill count,Best time,Achievement points" and comboWith(dlg, "Wearing") == nil)
    assert(#PostView.Draft().requirements == 2 and PostView.Draft().requirements[1].type == "level" and PostView.Draft().requirements[2].type == "kills")
end
function T.unlisted_world_is_not_offered()
    Fixtures.start(); Mock.friendsWorld = "World 999"; local dlg = PostView.Open({})   -- a world neither list has
    assert(PostView.Draft().world == nil and worldCombo(dlg).options.entries[1].label == "Pick a world" and not pcall(Fake.click, dlg, "Pin it to the board"))
    PostView.Set("world", 84); redraw(); local before = #Mock.requests; Fake.click(dlg, "Pin it to the board"); assert(#Mock.requests == before + 1)
end
function T.pinning_sends_the_form_and_closes_when_the_server_agrees()
    local dlg = open(); PostView.Set("start", "15"); redraw(); Fake.click(dlg, "Pin it to the board")
    local r = last(); local b = body()
    assert(r.path == "/notices" and b.world == 84 and b.startIn == 15 and b.hostSeat == 1 and not dlg.destroyed)
    assert(not pcall(Fake.click, dlg, "Pin it to the board"))   -- waiting for the answer
    Mock.answer(r, { status = 201, data = created() }); assert(dlg.destroyed)
end
function T.a_refused_notice_keeps_the_form()
    local dlg = open(); PostView.Set("purpose", "speed"); Fake.click(dlg, "Pin it to the board")
    Mock.answer(last(), { status = 429, data = '{"error":"too_many_notices"}' })
    assert(not dlg.destroyed and PostView.Draft().purpose == "speed"); local before = #Mock.requests
    Fake.click(dlg, "Pin it to the board"); assert(#Mock.requests == before + 1)   -- the button works again
end
function T.an_answer_after_cancel_does_nothing()
    local dlg = open(); Fake.click(dlg, "Pin it to the board"); local r = last(); Fake.click(dlg, "Cancel")
    local dlg2 = open(); Mock.answer(r, { status = 201, data = created() })
    assert(dlg.destroyed and not dlg2.destroyed and not pinButton(dlg2).disabled)
end
function T.a_redraw_while_waiting_keeps_the_button_off()
    local dlg = open(); Fake.click(dlg, "Pin it to the board"); PostView.Set("mode", "Hard"); redraw(); assert(pinButton(dlg).disabled)
end
function T.fifteen_and_thirty_reach_the_server_through_the_form()
    for _, n in ipairs({ 15, 30 }) do
        local dlg = open(); PostView.Set("start", tostring(n)); Fake.click(dlg, "Pin it to the board"); assert(body().startIn == n)
        Mock.answer(last(), { status = 201, data = created() })
    end
end
function T.an_edit_sends_no_start_when_kept()
    Fixtures.start(); Fixtures.host(); local dlg = PostView.Open({}, Session.MyNotice()); Fake.click(dlg, "Save changes")
    assert(last().path == "/notices/n_mine/edit" and body().startIn == nil and not dlg.destroyed)
end
function T.pinning_again_while_the_first_is_in_flight_does_not_hang_the_form()
    local dlg = open(); Fake.click(dlg, "Pin it to the board"); Fake.click(dlg, "Cancel")
    local dlg2 = PostView.Open({}); Fake.click(dlg2, "Pin it to the board")   -- the session is not reset: the first is still in flight
    assert(not pinButton(dlg2).disabled and not dlg2.destroyed)
end
function T.mass_is_offered_and_goes_up_to_the_instance_limit()
    local dlg = open(); PostView.Set("boss", "vorago"); redraw()
    assert(comboWith(dlg, "Mass")); PostView.Set("purpose", "mass"); redraw()
    PostView.Set("size", 50); assert(#PostView.Draft().seats == 50)
    PostView.Set("size", 51); assert(#PostView.Draft().seats == 50)
end
function T.other_purposes_keep_the_usual_size()
    open(); PostView.Set("boss", "vorago"); redraw(); PostView.Set("size", 50); assert(#PostView.Draft().seats == 7)
end
function T.a_mass_shows_six_key_seats_and_counts_the_rest()
    local dlg = open(); PostView.Set("boss", "aod"); PostView.Set("purpose", "mass"); PostView.Set("size", 40); redraw()
    local roleCombos = 0
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do
        if not c.destroyed and c.options.entries[#c.options.entries].label:find("^Any role") then roleCombos = roleCombos + 1 end
    end
    assert(roleCombos == 6, roleCombos); assert(Fake.has(dlg, "+34 more"))
end
-- The count stands in the second row of role boxes, in its label's place: a row of its own made the form outgrow
-- the dialog and scroll, and after the boxes it was cut off at the form's edge.
function T.a_masss_open_seat_count_shares_the_last_role_row()
    local dlg = open(); PostView.Set("boss", "aod"); PostView.Set("purpose", "mass"); PostView.Set("size", 40); redraw()
    local count
    for _, t in ipairs(Fake.find(dlg, "Text")) do if not t.destroyed and t.content == "+34 more" then count = t end end
    local sameRow = 0
    for _, c in ipairs(Fake.find(dlg, "ComboBox")) do if not c.destroyed and c.parent == count.parent then sameRow = sameRow + 1 end end
    assert(sameRow == 3, sameRow)
end
function T.leaving_mass_shrinks_to_the_usual_size()
    open(); PostView.Set("boss", "vorago"); PostView.Set("purpose", "mass"); PostView.Set("size", 50)
    PostView.Set("role", "Bomb tank", 2); PostView.Set("purpose", "speed"); redraw()
    local d = PostView.Draft(); assert(#d.seats == 7 and d.seats[2].role == "Bomb tank" and d.seats[7].role == "Any role")
end
function T.entering_mass_opens_seats_past_the_sixth()
    open(); PostView.Set("boss", "vorago"); PostView.Set("size", 7); PostView.Set("role", "DPS", 7)
    PostView.Set("purpose", "mass"); assert(PostView.Draft().seats[7].role == "Any role")
end
function T.achievements_shows_going_for_with_the_bosses_tasks()
    local dlg = open(); PostView.Set("boss", "vorago"); PostView.Set("purpose", "achievements"); redraw()
    local goal = comboWith(dlg, "Vorago (HM) (perfect)"); assert(goal and #goal.options.entries == 38)
    assert(PostView.Draft().achievement == 3836 and Fake.has(dlg, "Going for"))
    PostView.Set("achievement", 3866); assert(PostView.Draft().achievement == 3866)
    PostView.Set("purpose", "speed"); redraw()
    assert(PostView.Draft().achievement == nil and not Fake.has(dlg, "Going for"))
end
function T.croesus_has_no_achievements_purpose()
    local dlg = open(); PostView.Set("boss", "vorago"); PostView.Set("purpose", "achievements"); redraw()
    PostView.Set("boss", "croesus"); redraw()
    local d = PostView.Draft(); assert(d.purpose == "experienced" and d.achievement == nil and not Fake.has(dlg, "Going for"))
    assert(not labels(comboWith(dlg, "Mass")):find("Achievements", 1, true))
end
function T.edit_hides_purposes_too_small_for_the_members()
    Fixtures.start(); local sync = Fixtures.hostSync(); local n = sync.notice
    n.boss, n.purpose, n.mode = "vorago", "mass", "Normal"
    local seats = { n.seats[1] }
    for i = 2, 20 do
        seats[i] = { role = "Any role", member = i <= 12 and { id = "p_m" .. i, name = "M" .. i, status = "Not ready", away = false } or nil }
    end
    n.seats = seats; Session.TakeSync(sync)
    local dlg = PostView.Open({}, Session.MyNotice())
    assert(labels(comboWith(dlg, "Mass")) == "Mass", labels(comboWith(dlg, "Mass")))
end
function T.a_purpose_pick_keeps_every_other_combo_box()
    local dlg = open(); local before = liveCombos(dlg); PostView.Set("purpose", "speed"); redraw(); assert(noneDestroyed({ before[1] }))
end
function T.pinning_an_achievements_notice_sends_its_goal()
    local dlg = open(); PostView.Set("boss", "vorago"); PostView.Set("purpose", "achievements"); PostView.Set("achievement", 3866); redraw()
    Fake.click(dlg, "Pin it to the board"); assert(body().achievement == 3866 and body().purpose == "achievements")
end
-- My Vorago notice for the purpose, with the seats given and the first `members` of them taken (me in seat 1),
-- opened for editing.
local function editVorago(purpose, seatCount, members, achievement)
    Fixtures.start(); local sync = Fixtures.hostSync(); local n = sync.notice
    n.boss, n.purpose, n.mode, n.achievement = "vorago", purpose, "Normal", achievement
    local seats = { n.seats[1] }
    for i = 2, seatCount do
        seats[i] = { role = "Any role", member = i <= members and { id = "p_m" .. i, name = "M" .. i, status = "Not ready", away = false } or nil }
    end
    n.seats = seats; Session.TakeSync(sync)
    return PostView.Open({}, Session.MyNotice())
end
-- A task this build does not know (the game added it since) opens as the boss's first task, so Save sends the
-- task on screen; a known one is kept.
function T.an_edit_with_an_unknown_task_goes_for_the_first()
    local dlg = editVorago("achievements", 7, 1, 999999)
    local goal = comboWith(dlg, "Vorago (HM) (perfect)")
    assert(PostView.Draft().achievement == 3836 and selected(goal).value == 3836)
    dlg = editVorago("achievements", 7, 1, 3866)
    assert(PostView.Draft().achievement == 3866 and selected(comboWith(dlg, "Vorago (HM) (perfect)")).value == 3866)
end
function T.edit_offers_only_bosses_that_can_hold_the_members()
    local dlg = editVorago("mass", 20, 12)
    assert(labels(comboWith(dlg, "Vorago")) == "Vorago,Angel of Death,Croesus", labels(comboWith(dlg, "Vorago")))
end
function T.a_boss_change_falls_back_to_a_purpose_that_holds_the_members()
    editVorago("achievements", 7, 6, 3866); PostView.Set("boss", "croesus"); redraw()   -- Croesus: no tasks, 4 seats usually
    local d = PostView.Draft(); assert(d.purpose == "mass" and #d.seats == 7 and d.achievement == nil, d.purpose .. " " .. #d.seats)
end
-- A fill-width table stretches its columns into the room: the PrettyUI the game loads does so only when told to.
function T.its_tables_stretch_to_fill()
    local tables = Fake.find(open(), "Table"); assert(#tables > 0)
    for _, t in ipairs(tables) do assert(t.options.fillWidth == true and t.options.stretch == true) end
end
-- A form that fails to build leaves nothing open, so Close and a second Open still work.
function T.a_build_that_fails_leaves_the_dialog_closed()
    local Card = require("view/card")
    local add = Card.Add
    Card.Add = function() error("card failed") end
    Fixtures.start()
    local before = #Fake.roots
    local ok = pcall(PostView.Open, {})
    Card.Add = add
    assert(not ok)
    for index = before + 1, #Fake.roots do
        local root = Fake.roots[index]
        assert(root.kind ~= "Dialog" or root.window.destroyed)
    end
    PostView.Close()
    local dialog = PostView.Open({})
    assert(dialog and not dialog.destroyed)
end
return T
