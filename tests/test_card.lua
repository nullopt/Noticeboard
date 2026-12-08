local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Card, Demo, Theme = require("view/card"), require("data/demo"), require("view/theme")
local function host() return prettyui.SimpleView.new({}, { categoryID = "auto", width = 220, height = 200 }) end
local T = {}
function T.lines()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local t = Fake.texts(h)
    assert(table.concat(t, "|") == "Amascut|2m|Experienced|Seats|3 / 5|Needs|DPS, Any role|World|84 - UK|Starts|Now|You qualify", table.concat(t, "|"))
end
function T.verdict_colour()
    local h = host(); Card.Add(h, Demo.notices[5], Demo.me, Demo.now)
    local texts = Fake.find(h, "Text"); assert(texts[#texts].options.colour == Theme.TONE.bad)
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
function T.boss_name_is_gold_and_bold()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local name = Fake.find(h, "Text")[1]; assert(name.content == "Amascut" and name.rgba == Theme.GOLD and name.font == id.Font.MUSEO_SANS_15PT_BOLD)
end
-- Like the mockup: a thin line under the header and another above the verdict.
function T.lines_under_the_header_and_above_the_verdict()
    local h = host(); local panel = Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local kinds = {}
    for i, child in ipairs(panel.children) do
        if #Fake.find(child, "Rectangle") == 1 then kinds[i] = "line"
        elseif child.kind == "Text" then kinds[i] = child.content
        else local t = Fake.find(child, "Text")[1]; kinds[i] = t and t.content or "?" end
    end
    local text = table.concat(kinds, "|")
    assert(text == "Amascut|line|Experienced|Seats|Needs|World|Starts|line|You qualify", text)
    for _, r in ipairs(Fake.find(panel, "Rectangle")) do assert(r.rgba == Theme.RULE and r.fill == true) end
end
-- The line under the header runs edge to edge: its container starts at x = 0 and spans the panel's full
-- inner width (a native rectangle is clipped by its parent, so the container itself has to be that wide).
function T.top_line_runs_edge_to_edge()
    local h = host(); local panel = Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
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
    for _, t in ipairs(texts) do assert((t.rgba or t.options.colour) == Theme.MUTED, t.content) end
    assert(texts[#texts].content == "Your group" and #Fake.find(h, "SimpleButton") == 1)
end
-- Each boss has its chat head before its name, drawn as the NPC's head model.
function T.boss_head_before_the_name()
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now)
    local icon = Fake.find(h, "Model")[1]
    assert(icon and icon.modelType == ui.ModelType.NPC_HEAD and icon.modelId == require("data/bosses").Get("amascut").head)
    local boss = require("data/bosses").Get("amascut")
    assert(type(Theme.HEAD_VIEW_DISTANCE) == "number" and icon.viewDistance == (boss.headDistance or Theme.HEAD_VIEW_DISTANCE), "the head needs a camera distance to be visible")
    local header = icon.parent.parent; assert(header.children[1] == icon.parent and Fake.find(header.children[2], "Text")[1].content == "Amascut")
end
-- Every boss has a face: a chat head, a framed body, or at least its trophy icon.
function T.every_boss_has_a_face()
    for _, b in ipairs(require("data/bosses").list) do assert(type(b.icon) == "number", b.id) end
end
-- Sanctum of Rebirth: no NPC of it has a chat head (Beta), so it shows Roar of Awakening, Nakatra's wand.
function T.sanctum_shows_roar_of_awakening()
    local h = host(); Card.Add(h, Demo.notices[8], Demo.me, Demo.now)
    assert(#Fake.find(h, "Model") == 0 and Fake.find(h, "Sprite")[1].object == 57162)
end
-- An item icon can be drawn larger than its box, centred: the wand reads small at the box's size.
function T.sanctum_icon_is_drawn_a_little_larger()
    local scale = require("data/bosses").Get("sanctum").iconScale; assert(type(scale) == "number" and scale > 1)
    local h = host(); Card.Add(h, Demo.notices[8], Demo.me, Demo.now)
    local sprite = Fake.find(h, "Sprite")[1]; local size = sprite.size[1]
    assert(size > 28 and sprite.pos[1] == -math.floor((size - 28) / 2))
end
function T.solak_and_vorago_have_their_own_heads()
    local B = require("data/bosses"); assert(B.Get("solak").head == 25511 and B.Get("vorago").head == 23864)
end
function T.trophy_when_no_head()
    local Bosses = require("data/bosses"); local b = Bosses.Get("amascut"); local head = b.head; b.head = nil
    local h = host(); Card.Add(h, Demo.notices[1], Demo.me, Demo.now); b.head = head
    assert(#Fake.find(h, "Model") == 0 and Fake.find(h, "Sprite")[1].object == b.icon)
end
function T.unknown_boss_has_no_icon()
    local h = host(); Card.Add(h, { id = "x", boss = "mystery", purpose = "learner", seats = {}, world = 999, requirements = {}, postedAt = Demo.now }, Demo.me, Demo.now)
    assert(#Fake.find(h, "Sprite") == 0 and #Fake.find(h, "Model") == 0)
end
-- A boss whose head model is small gets its own, closer camera (Solak looked tiny at the default).
function T.a_boss_can_have_its_own_camera_distance()
    local B = require("data/bosses"); local solak = B.Get("solak")
    assert(type(solak.headDistance) == "number" and solak.headDistance < Theme.HEAD_VIEW_DISTANCE)
    local h = host(); Card.Add(h, Demo.notices[3], Demo.me, Demo.now)
    assert(Fake.find(h, "Model")[1].viewDistance == solak.headDistance)
end
-- Heads are not animated: no animation is set (animID = -1 did not stop an NPC's own idle on Beta, so a
-- head whose NPC animates is swapped for another NPC instead).
function T.heads_are_not_animated()
    local h = host(); for _, notice in ipairs(Demo.notices) do Card.Add(h, notice, Demo.me, Demo.now) end
    for _, m in ipairs(Fake.find(h, "Model")) do assert(m.animID == nil, m.modelId) end
    assert(Theme.HEAD_ANIM == nil)
end
function T.amascut_uses_her_quest_avatar() assert(require("data/bosses").Get("amascut").head == 25317) end
-- A long boss name scrolls in its own box; the age keeps its own width, so it always fits.
function T.long_names_scroll_and_the_age_still_fits()
    local h = host(); Card.Add(h, Demo.notices[8], Demo.me, Demo.now)
    local name = Fake.find(h, "Text")[1]; local box = name.parent; local header = box.parent
    assert(name.content == "Sanctum of Rebirth" and box.options.grow == 1)
    local age = header.children[#header.children]; assert(age.content == "26m" and age.options.grow == nil and age.options.width == nil)
end
return T
