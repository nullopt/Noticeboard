local Fake = require("fake_prettyui").install()
require("mock_api").install()
local Confirm, Window = require("view/confirm"), require("view/window")
local Fixtures = require("fixtures")
local function ask(title, done)
    return Confirm.Ask({ title = title, body = "It cannot be undone.", label = "Do it", onConfirm = done or function() end })
end
local T = {}
-- PrettyUI's confirm dialog, as Settings uses for Delete everything: Cancel and a red button named for the action.
function T.asks_with_a_red_button_named_for_the_action()
    local ran = false; local d = ask("Do it?", function() ran = true end)
    assert(d.kind == "Confirm" and d.options.title == "Do it?" and d.options.body == "It cannot be undone.")
    assert(d.options.cancelLabel == "Cancel" and d.options.confirmLabel == "Do it" and d.options.confirmVariant == "negative")
    assert(not ran); Fake.click(d, "Do it"); assert(ran)
end
-- The dialog is taller than PrettyUI's default, so a long body fits.
function T.asks_with_its_own_height()
    assert(type(Confirm.HEIGHT) == "number")
    local d = ask("Delete everything?")
    assert(d.options.height == Confirm.HEIGHT)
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
