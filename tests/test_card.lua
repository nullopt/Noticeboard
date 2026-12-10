local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Fixtures, Wire = require("fixtures"), require("net/wire")
-- The demo board, as the views see it: the fixtures' board notices through Wire, and the fixtures' player.
local Demo = { notices = {}, me = Fixtures.me(), now = Fixtures.NOW }
for i, n in ipairs(Fixtures.board().notices) do Demo.notices[i] = Wire.Notice(n) end
local Card, Theme = require("view/card"), require("view/theme")
local function host() return prettyui.SimpleView.new({}, { categoryID = "auto", width = 220, height = 200 }) end
-- The column the card's rows go in: inside the parchment's inset, or the Panel itself in the fallback.
local function bodyOf(card)
    if card.kind == "Panel" then return card end
    for _, c in ipairs(card.children) do if c.options.direction == "row" then return c.children[2] end end
end
local function spriteOf(node, image) for _, s in ipairs(Fake.find(node, "Sprite")) do if s.sprite == image then return s end end end
-- Runs fn with only the named resources loaded, as when the client started before the others existed.
local function withResources(list, fn)
    local saved = Plugin.resources; Plugin.resources = {}
    for _, k in ipairs(list) do Plugin.resources[k] = saved[k] end
    local ok, err = pcall(fn); Plugin.resources = saved; assert(ok, err)
end
local T = {}
function T.lines()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local t = Fake.texts(h)
    assert(table.concat(t, "|") == "Amascut|2m|Experienced - Enrage 1000%|Seats|3 / 5|Needs|DPS, Any role|World|84 - UK|Starts|Now|You qualify", table.concat(t, "|"))
end
-- Amascut's modes: Normal and the six enrage levels. The mode shows beside the purpose only when it is not Normal.
function T.amascut_enrage_modes()
    local modes = table.concat(require("data/bosses").Get("amascut").modes, ",")
    assert(modes == "Normal,Enrage 100%,Enrage 500%,Enrage 750%,Enrage 1000%,Enrage 2000%,Enrage 4000%", modes)
end
function T.normal_mode_is_not_shown()
    local h = host(); Card.Add(h, Demo.notices[2], Demo.me, Demo.now); assert(Fake.texts(h)[3] == "Learner", Fake.texts(h)[3])
end
function T.verdict_colour()
    local h = host(); Card.Add(h, Demo.notices[5], Demo.me, Demo.now)
    local texts = Fake.find(h, "Text"); assert(texts[#texts].options.colour == Theme.PAPER.tone.bad)
end
function T.view_button_opens_the_notice()
    local h, opened = host(), nil; Card.Add(h, Demo.notices[3], Demo.me, Demo.now, function(n) opened = n end)
    Fake.click(h, "View"); assert(opened.id == "n3")
end
function T.no_button_without_a_handler() local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now); assert(#Fake.find(h, "SimpleButton") == 0) end
function T.unknown_boss_and_world_do_not_error()
    local h = host(); Card.Add(h, { id = "x", boss = "mystery", purpose = "learner", seats = {}, world = 999, requirements = {}, postedAt = Demo.now }, Demo.me, Demo.now)
    assert(Fake.has(h, "mystery") and Fake.has(h, "0m") and Fake.has(h, "999"))
end
function T.fake_rejects_unknown_methods() local ok = pcall(function() host():AddSpiner() end); assert(not ok) end
function T.view_strings_are_ascii()
    local h = host(); for _, n in ipairs(Demo.notices) do Card.Add(h, n, Demo.me, Demo.now) end
    for _, s in ipairs(Fake.texts(h)) do assert(not s:find("[\128-\255]"), s) end
end
-- Like the mockup: label on the left, value right-aligned, each pair on one row.
function T.values_are_right_aligned_beside_their_labels()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local rows = 0
    for _, c in ipairs(Fake.find(h, "Container")) do
        local label, value = c.children[1], c.children[2]
        if label and label.content == "Seats" then
            rows = rows + 1
            assert(value.content == "3 / 5" and value.options.grow == 1 and value.options.alignHorizontal == ui.AlignMode.BOTTOMRIGHT)
        end
    end
    assert(rows == 1)
end
-- A long list of open roles scrolls like a long boss name, right-aligned when it fits, and hovering it
-- shows the whole list.
function T.needs_scrolls_and_shows_the_whole_list_on_hover()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    for _, c in ipairs(Fake.find(h, "Container")) do
        local label, box = c.children[1], c.children[2]
        if label and label.content == "Needs" then
            local value = Fake.find(box, "Text")[1]
            assert(box.kind == "Container" and box.options.grow == 1 and value.content == "DPS, Any role")
            assert(value.tooltip == "DPS, Any role" and value.font == id.Font.MUSEO_SANS_15PT_REGULAR)
            box.root.width = 150; require("mock_api").fire("Logic", {})
            assert(value.pos[1] == 150 - value.size[1], "fits, so it sits at the right edge")
            return
        end
    end
    error("no Needs row")
end
function T.boss_name_is_ink_and_bold()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local name = Fake.find(h, "Text")[1]; assert(name.content == "Amascut" and name.rgba == Theme.PAPER.name and name.font == id.Font.MUSEO_SANS_15PT_BOLD)
end
-- Like the mockup: a thin line under the header and another above the verdict.
function T.lines_under_the_header_and_above_the_verdict()
    local h = host(); local panel = bodyOf(Card.Add(h, Demo.notices[1], Demo.me, Demo.now))
    local kinds = {}
    for i, child in ipairs(panel.children) do
        if #Fake.find(child, "Rectangle") == 1 then kinds[i] = "line"
        elseif child.kind == "Text" then kinds[i] = child.content
        else local t = Fake.find(child, "Text")[1]; kinds[i] = t and t.content or "?" end
    end
    local text = table.concat(kinds, "|")
    assert(text == "Amascut|line|Experienced - Enrage 1000%|Seats|Needs|World|Starts|line|You qualify", text)
    for _, r in ipairs(Fake.find(panel, "Rectangle")) do assert(r.rgba == Theme.PAPER.rule and r.fill == true) end
end
-- The line under the header runs edge to edge: its container starts at x = 0 and spans the panel's full
-- inner width (a native rectangle is clipped by its parent, so the container itself has to be that wide).
function T.top_line_runs_edge_to_edge()
    local h = host(); local panel = bodyOf(Card.Add(h, Demo.notices[1], Demo.me, Demo.now))
    local lines = Fake.find(panel, "Rectangle")
    local top, bottom = lines[1].parent.options, lines[2].parent.options
    assert(top.x == 0 and top.width == 0 and top.widthAnchor == 1.0)
    assert(bottom.x == nil and bottom.widthAnchor == nil)
    assert(lines[1].size[1] == 0 and lines[1].size[3] == 1.0)
end
-- The notice of the group I am in is greyed out, and says so in place of the verdict.
function T.my_group_is_greyed_out()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now, function() end, nil, "Your group")
    local texts = Fake.find(h, "Text")
    for _, t in ipairs(texts) do assert((t.rgba or t.options.colour) == Theme.PAPER.muted, t.content) end
    assert(texts[#texts].content == "Your group" and #Fake.find(h, "SimpleButton") == 1)
    -- The parchment stays opaque: faded over the cork, the muted ink would fall below WCAG AA contrast.
    assert(spriteOf(h, Plugin.resources.parchment).alpha == nil)
    for _, name in ipairs({ "pin", "boss_amascut" }) do assert(spriteOf(h, Plugin.resources[name]).alpha == 0.5, name) end
end
-- The group I am in has a green border: four filled bars along the card's inner edges (an unfilled rectangle
-- drew nothing on Beta). Other cards have none.
local function borderBars(node)
    local out = {}
    for _, r in ipairs(Fake.find(node, "Rectangle")) do if r.rgba == Theme.MINE then out[#out + 1] = r end end
    return out
end
function T.my_group_has_a_green_border()
    -- On parchment, and in the fallback panel (the boss picture stays loaded: its absence is logged once).
    for _, resources in ipairs({ { "parchment", "pin", "boss_amascut" }, { "boss_amascut" } }) do
        withResources(resources, function()
            local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now, function() end, nil, "Your notice")
            local bars = borderBars(h); assert(#bars == 4)
            for _, r in ipairs(bars) do assert(r.fill == true and r.clickthrough == true) end
            local other = host(); Card.Add(other, Demo.notices[1], Demo.me, Demo.now, function() end)
            assert(#borderBars(other) == 0)
        end)
    end
end
-- Each boss has its picture before its name: the plugin's own resources/boss_<id>.png (from the wiki's
-- Bosses page, cropped by tools/make-boss-icons.py), drawn at the icon's size.
function T.boss_picture_before_the_name()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local icon = spriteOf(h, Plugin.resources.boss_amascut)
    assert(icon and icon.sprite == Plugin.resources.boss_amascut and icon.size[1] == 28 and icon.size[2] == 28)
    local header = icon.parent.parent; assert(header.children[1] == icon.parent and Fake.find(header.children[2], "Text")[1].content == "Amascut")
end
-- Every boss has a picture file, and a trophy item for when the client has not loaded it.
function T.every_boss_has_a_picture_and_a_trophy()
    for _, b in ipairs(require("data/bosses").list) do
        local f = io.open("src/resources/boss_" .. b.id .. ".png", "rb"); assert(f, "boss_" .. b.id .. ".png missing"); f:close()
        assert(type(b.icon) == "number", b.id)
    end
end
-- The client only sees resource files present when it started: without the picture, the trophy shows.
function T.trophy_when_the_picture_is_not_loaded()
    local saved = Plugin.resources; Plugin.resources = { ribbon = {} }
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now); Plugin.resources = saved
    local icon = Fake.find(h, "Sprite")[1]
    assert(icon.sprite == nil and icon.object == require("data/bosses").Get("amascut").icon and icon.size[1] == 28)
    -- The log says which resources the client does see, so a report shows why the picture is missing.
    assert(PersistentDB:Get("ui_report"):find("no picture boss_amascut; resources: ribbon", 1, true))
end
function T.no_head_models()
    local h = host(); for _, notice in ipairs(Demo.notices) do Card.Add(h, notice, Demo.me, Demo.now) end
    assert(#Fake.find(h, "Model") == 0)
end
function T.unknown_boss_has_no_icon()
    local h = host(); Card.Add(h, { id = "x", boss = "mystery", purpose = "learner", seats = {}, world = 999, requirements = {}, postedAt = Demo.now }, Demo.me, Demo.now)
    assert(#Fake.find(h, "Sprite") == 2 and #Fake.find(h, "Model") == 0)   -- parchment and pin only
end
-- A long boss name scrolls in its own box; the age keeps its own width, so it always fits. That width is the widest
-- age ("59m"; 28 when the font cannot be measured), so an age set in place as the clock moves fits too.
function T.long_names_scroll_and_the_age_still_fits()
    local h = host(); Card.Add(h, Demo.notices[8], Demo.me, Demo.now)
    local name = Fake.find(h, "Text")[1]; local box = name.parent; local header = box.parent
    assert(name.content == "Sanctum of Rebirth" and box.options.grow == 1)
    local age = header.children[#header.children - 1]; assert(age.content == "26m" and age.options.grow == nil and age.options.width == 28)
end
-- Final review 8: the clock moving sets the age and the start in place.
function T.set_now_moves_the_age_and_the_start()
    local h = host(); local notice = { id = "x", boss = "solak", purpose = "learner", seats = {}, world = 84, requirements = {},
                                       postedAt = Demo.now - 2, startAt = Demo.now + 3 }
    local card, times = Card.Add(h, notice, Demo.me, Demo.now); local count = #Fake.find(h, "Text")
    assert(Fake.has(card, "2m") and not Fake.has(card, "Now"))
    Card.SetNow(times, Demo.now + 3); assert(Fake.has(card, "5m") and Fake.has(card, "Now") and #Fake.find(h, "Text") == count)
end
function T.board_art_files_exist()
    for _, name in ipairs({ "parchment", "cork", "pin", "shade_top", "shade_left", "shadow" }) do
        local f = io.open("src/resources/" .. name .. ".png", "rb"); assert(f, name .. ".png missing"); f:close()
    end
end
-- The notice is a parchment sheet: a 3 x 3 sliced picture under the rows, letting clicks through to View.
function T.notice_is_drawn_on_parchment()
    local h = host(); local card = Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local paper = card.children[1]
    assert(card.kind == "Container" and #Fake.find(h, "Panel") == 0)
    assert(paper.sprite == Plugin.resources.parchment and paper.visualMargins == nil and paper.clickthrough)
    assert(card.options.height == Theme.CARD_HEIGHT)
end
-- The parchment fills the card (the board casts its shadow); the rows sit 14 in from its sides, 16 from the top.
function T.rows_sit_inside_the_sheet()
    local card = Card.Add(host(), Demo.notices[1], Demo.me, Demo.now)
    local inset = bodyOf(card).parent
    assert(inset.children[1].options.width == 14 and inset.children[3].options.width == 14 and inset.options.marginTop == 16)
end
function T.pin_is_tinted_with_the_purpose()
    local card = Card.Add(host(), Demo.notices[1], Demo.me, Demo.now)   -- n1 is experienced
    local pin = spriteOf(card, Plugin.resources.pin)
    assert(pin and pin.rgba == Theme.PAPER.purpose.experienced and pin.size[1] == 16 and pin.clickthrough)
end
function T.unknown_purpose_uses_ink()
    local card = Card.Add(host(), { id = "x", boss = "vorago", purpose = "mystery", seats = {}, world = 84, requirements = {}, postedAt = Demo.now }, Demo.me, Demo.now)
    assert(spriteOf(card, Plugin.resources.pin).rgba == Theme.PAPER.text)
end
-- The client only sees files present when it started: a missing pin leaves the card without one.
function T.no_pin_when_it_is_not_loaded()
    withResources({ "parchment", "boss_amascut" }, function()
        local card = Card.Add(host(), Demo.notices[1], Demo.me, Demo.now)
        assert(card.kind == "Container" and #Fake.find(card, "Sprite") == 2)   -- parchment and boss icon
    end)
end
-- Without the parchment, the card is drawn as before: a panel in the window's own colours.
function T.panel_when_parchment_is_not_loaded()
    withResources({ "pin", "boss_amascut" }, function()
        local h = host(); local card = Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
        assert(card.kind == "Panel" and Fake.find(h, "Text")[1].rgba == Theme.PANEL.name)
    end)
end
-- WCAG 2.2 AA (1.4.3): text needs a contrast ratio of at least 4.5:1 with what is behind it. The worst case is
-- the darkest pixel of src/resources/parchment.png, which tools/make-board-art.py prints.
local PARCHMENT_DARKEST = 0xD9C18AFF
local function luminance(rgba)
    local function channel(shift)
        local v = math.floor(rgba / 2 ^ shift) % 256 / 255
        if v <= 0.03928 then return v / 12.92 end
        return ((v + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * channel(24) + 0.7152 * channel(16) + 0.0722 * channel(8)
end
local function contrast(a, b)
    local la, lb = luminance(a), luminance(b)
    if la < lb then la, lb = lb, la end
    return (la + 0.05) / (lb + 0.05)
end
function T.paper_ink_passes_wcag_aa_on_the_darkest_parchment()
    local p = Theme.PAPER
    local colours = { text = p.text, muted = p.muted, name = p.name }
    for k, v in pairs(p.tone) do colours["tone." .. k] = v end
    for k, v in pairs(p.purpose) do colours["purpose." .. k] = v end
    for name, colour in pairs(colours) do
        local ratio = contrast(colour, PARCHMENT_DARKEST)
        assert(ratio >= 4.5, string.format("%s is %.2f:1", name, ratio))
    end
end
-- The client's default black text shadow smudges dark ink on light paper.
function T.text_on_parchment_has_no_shadow()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    for _, t in ipairs(Fake.find(h, "Text")) do
        assert(t.options.shadowed == false or t.isShadowed == false, tostring(t.content))
    end
end
function T.panel_text_keeps_its_shadow()
    withResources({ "boss_amascut" }, function()
        local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
        for _, t in ipairs(Fake.find(h, "Text")) do assert(t.options.shadowed ~= false and t.isShadowed ~= false, tostring(t.content)) end
    end)
end
-- A row is a native layer, which clips what it holds: a right-aligned value's last letter ("East", "Now")
-- reaches a little past its measured width, so every row ends with a spacer that leaves it room.
function T.right_edge_leaves_room_for_the_last_letter()
    local card = Card.Add(host(), Demo.notices[1], Demo.me, Demo.now, function() end)
    local rows = 0
    for _, r in ipairs(bodyOf(card).children) do
        if r.options.direction == "row" then
            rows = rows + 1
            local last = r.children[#r.children]
            assert(last.kind == "Container" and last.options.width == 1 and #last.children == 0, "row " .. rows)
        end
    end
    assert(rows == 7, rows .. " rows")   -- header, purpose, four facts, footer
end
-- The purpose line: the row in the card's body whose marquee shows text starting with the purpose's name.
local function purposeRow(card, prefix)
    for _, c in ipairs(bodyOf(card).children) do
        for _, t in ipairs(Fake.find(c, "Text")) do
            if type(t.content) == "string" and t.content:sub(1, #prefix) == prefix then return c, t end
        end
    end
end
local function withGoal(achievement)
    local n = {}; for k, v in pairs(Demo.notices[1]) do n[k] = v end
    n.boss, n.purpose, n.mode, n.achievement = "vorago", "achievements", "Normal", achievement
    return n
end
function T.a_long_goal_scrolls_and_keeps_the_card_height()
    local plain = Card.Add(host(), withGoal(nil), Demo.me, Demo.now)
    local goal = Card.Add(host(), withGoal(3844), Demo.me, Demo.now)   -- "There's Always Something Behind the Waterfall"
    local text = "Achievements - There's Always Something Behind the Waterfall"
    local goalRow, label = purposeRow(goal, "Achievements")
    local plainRow = purposeRow(plain, "Achievements")
    assert(label and label.content == text and label.tooltip == text, label and label.content)
    assert(#bodyOf(goal).children == #bodyOf(plain).children)
    assert(goalRow.options.direction == "row" and plainRow.options.direction == "row", "the same kind of line either way")
end
function T.an_unknown_goal_shows_the_purpose_alone()
    local card = Card.Add(host(), withGoal(999999), Demo.me, Demo.now)
    local _, label = purposeRow(card, "Achievements"); assert(label and label.content == "Achievements", label and label.content)
end
-- A bare purpose always fits the card, so hovering it shows nothing: the tooltip would only repeat it.
function T.a_bare_purpose_has_no_tooltip()
    local _, label = purposeRow(Card.Add(host(), withGoal(999999), Demo.me, Demo.now), "Achievements")
    assert(label.tooltip == nil)
    local hard = withGoal(nil); hard.purpose, hard.mode = "experienced", "Enrage 1000%"
    _, label = purposeRow(Card.Add(host(), hard, Demo.me, Demo.now), "Experienced")
    assert(label.content == "Experienced - Enrage 1000%" and label.tooltip == label.content)
end
return T
