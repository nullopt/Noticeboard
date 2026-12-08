local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Session, BoardView = require("model/session"), require("view/board")
local function build()
    Session.Reset(); local page = prettyui.SimpleView.new({}, { categoryID = "auto" })
    local seen = {}; BoardView.Build(page, { openNotice = function(n) seen.notice = n end, post = function() seen.post = true end })
    return page, seen
end
local T = {}
function T.eight_cards_in_two_rows() local page = build(); assert(#Fake.find(page, "Panel") == 8) end
function T.best_match_first() local page = build(); assert(Fake.texts(Fake.find(page, "Panel")[1])[1] == "Amascut - 2m") end
function T.filtering_rebuilds_the_grid()
    local page = build(); Fake.choose(page, 1, "vorago")
    assert(#Fake.find(page, "Panel") == 2); Fake.choose(page, 1, "any"); assert(#Fake.find(page, "Panel") == 8)
end
function T.part_filled_last_row() local page = build(); Fake.choose(page, 2, "learner"); assert(#Fake.find(page, "Panel") == 2) end
function T.empty_state()
    local page = build(); Fake.choose(page, 1, "croesus"); Fake.choose(page, 2, "speed")
    assert(#Fake.find(page, "Panel") == 0 and Fake.has(page, "No notices match these filters."))
end
function T.view_and_post_call_back()
    local page, seen = build(); Fake.click(Fake.find(page, "Panel")[1], "View"); Fake.click(page, "Post a notice")
    assert(seen.notice.id == "n1" and seen.post)
end
function T.refresh_shows_a_new_notice() local page = build(); Session.Pin(Session.FindNotice("n4")); BoardView.Refresh(); assert(#Fake.find(page, "Panel") == 9) end
return T
