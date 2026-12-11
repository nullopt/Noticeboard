local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Confirm, Window = require("view/confirm"), require("view/window")
local Fixtures = require("fixtures")
local function ask(title, done)
    return Confirm.Ask({ title = title, body = "It cannot be undone.", label = "Do it", onConfirm = done or function() end })
end
-- PrettyUI's dialog: 328 wide with an 8 px border each side, a 32 px title bar, body lines 18 px apart (about 20 px
-- tall and a 6 px margin for the last), and a button row whose top is 35 px above the bottom edge. A body is taken
-- as 7 px a character, plus one line for words that wrap early.
local function neededHeight(body)
    local lines = math.ceil(#body * 7 / (328 - 16)) + 1
    return 32 + (lines - 1) * 18 + 20 + 6 + 35 + 8
end
local T = {}
-- PrettyUI's confirm dialog, as Settings uses for Delete everything: Cancel and a red button named for the action.
function T.asks_with_a_red_button_named_for_the_action()
    local ran = false; local d = ask("Do it?", function() ran = true end)
    assert(d.kind == "Confirm" and d.options.title == "Do it?" and d.options.body == "It cannot be undone.")
    assert(d.options.cancelLabel == "Cancel" and d.options.confirmLabel == "Do it" and d.options.confirmVariant == "negative")
    assert(not ran); Fake.click(d, "Do it"); assert(ran)
end
-- The dialog is tall enough for the longest body any caller asks with.
function T.is_tall_enough_for_its_body()
    local body = "This removes your notice, your applications and your group from the server, "
        .. "and your key and settings from this computer."
    local d = Confirm.Ask({ title = "Delete everything?", body = body, label = "Delete", onConfirm = function() end })
    assert(d.options.height == Confirm.HEIGHT and d.options.height >= neededHeight(body))
end
-- One question at a time: asking again closes the first.
function T.a_second_question_replaces_the_first()
    local first = ask("First?"); local second = ask("Second?"); assert(first.destroyed and not second.destroyed)
end
-- Closing Noticeboard closes a question still open.
function T.the_window_closing_closes_it()
    Fixtures.start(); Window.Open(); local d = ask("Open?"); Window.Shutdown(); assert(d.destroyed)
end
return T
