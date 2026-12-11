local Fake = require("fake_prettyui").install()
local Mock = require("mock_api").install()
local Fixtures = require("fixtures")
local Session = require("model/session")
local Window = require("view/window")
local T = {}
local function dialogs() local out = {}; for _, r in ipairs(Fake.roots) do if r.kind == "Dialog" and not r.destroyed then out[#out + 1] = r end end; return out end
local function windows() local n = 0; for _, r in ipairs(Fake.roots) do if r.kind == "Window" and not r.destroyed then n = n + 1 end end; return n end
local function fresh(opts) Window.Shutdown(); Fake.install(); Fixtures.start(opts); Window.Init() end
function T.logged_out_says_so()
    fresh(); Mock.player = nil; Window.Open()
    assert(#dialogs() == 1 and Fake.has(dialogs()[1], "Log in to a world to use Noticeboard.") and windows() == 0 and #Mock.requests == 0)
end
function T.the_sharing_screen_says_what_is_sent()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    assert(windows() == 0 and Fake.has(d, "Your display name, so hosts and group members can see who you are."))
    assert(Fake.has(d, "The notices you post and the preset messages you send.") and #Fake.find(d, "CheckboxButton") == 1 and #Mock.requests == 0)
end
-- The world goes to the group now, so the screen says so, and an acceptance of the screen before it asks again.
function T.the_screen_says_the_world_is_sent()
    fresh({ consent = false }); Window.Open()
    assert(Fake.has(dialogs()[1], "The world you are on, while you host a notice or are in a group, so the group can see who has hopped."))
end
function T.a_consent_from_version_1_asks_again()
    fresh(); Mock.db.account_You.consent = 1; Session.Reset(); assert(Session.Ready() == "consent")
end
function T.a_consent_from_version_2_asks_again()
    fresh(); Mock.db.account_You.consent = 2; Session.Reset(); assert(Session.Ready() == "consent")
end
-- Version 4 names Cloudflare and says a posted notice is public, so an acceptance of version 3 asks again.
function T.a_consent_from_version_3_asks_again()
    fresh()
    Mock.db.account_You.consent = 3
    Session.Reset()
    assert(Session.Ready() == "consent")
end
function T.the_sharing_screen_says_a_posted_notice_is_public()
    fresh({ consent = false }); Window.Open()
    local line = "A notice you post is public: anyone, with or without the plugin, "
        .. "can see it with your name and world."
    assert(Fake.has(dialogs()[1], line))
end
function T.the_sharing_screen_names_cloudflare()
    fresh({ consent = false }); Window.Open()
    local first = "Noticeboard finds groups through its own server, noticeboard.nullopt.com, in the UK, reached "
        .. "through Cloudflare (USA). Nothing is sent until you accept."
    assert(Fake.texts(dialogs()[1])[1] == first)
end
-- The address is text to type: the plugin cannot open a browser. Gold, not link blue, so it promises no click.
function T.the_screen_names_the_privacy_notice()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    assert(Fake.has(d, "Full privacy notice, to type into a browser:"))
    local address
    for _, t in ipairs(Fake.find(d, "Text")) do
        if t.options.text == "noticeboard.nullopt.com/privacy" then address = t end
    end
    assert(address, "the address is a line of its own")
    assert(address.options.colour == require("view/theme").GOLD, "the address is gold")
    assert((address.options.x or 0) > 0, "the address is indented")
end
function T.not_now_stores_nothing_and_sends_nothing()
    fresh({ consent = false }); Window.Open(); Fake.click(dialogs()[1], "Not now")
    assert(Session.Ready() == "consent" and Mock.db.account_You == nil and windows() == 0 and #Mock.requests == 0)
end
function T.accepting_stores_consent_and_opens_the_board()
    fresh({ consent = false }); Window.Open(); Fake.click(dialogs()[1], "Accept and open the board")
    assert(Session.Ready() == "ok" and Mock.db.account_You.consent == 5 and windows() == 1 and #dialogs() == 0)
end
-- Another character logs in while the sharing screen shows: the accept is theirs.
function T.accepting_after_a_switch_accepts_for_the_character_playing()
    fresh({ consent = false })
    Window.Open()
    Mock.db.account_Other = { name = "Other", key = "k_other", settings = {} }
    Mock.player.name = "Other"
    Fake.click(dialogs()[1], "Accept and open the board")
    assert(Session.Name() == "Other" and Session.Ready() == "ok")
    assert(Mock.db.account_Other.consent == 5 and Mock.db.account_You == nil and windows() == 1)
end
function T.a_box_unticked_on_the_sharing_screen_is_saved()
    fresh({ consent = false }); Window.Open(); local boxes = Fake.find(dialogs()[1], "CheckboxButton")[1]
    boxes.options.onChange(boxes, { "levels", "kills", "points" }); Fake.click(dialogs()[1], "Accept and open the board")
    assert(Mock.db.account_You.settings.shareGear == false and Mock.db.account_You.settings.shareKills == true)
end
function T.the_screen_lists_what_is_read_sent_and_kept()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    assert(d.args[1].title == "What Noticeboard reads and sends")
    for _, line in ipairs({ "It reads from your game", "It sends to the server", "It keeps on this computer",
                            "It never reads anything about another player from the game.", "Your display name and your skill levels.",
                            "The server keeps an ended notice, application or group for 15 minutes, then removes it." }) do
        assert(Fake.has(d, line), line)
    end
end
function T.opened_again_after_accepting_it_only_closes()
    fresh(); require("view/gate").Open({}); local d = dialogs()[1]
    assert(d.args[1].title == "What Noticeboard reads and sends" and Fake.has(d, "It sends to the server"))
    assert(Fake.has(d, "You accepted this. Change what is shared in Settings.") and #Fake.find(d, "CheckboxButton") == 0)
    assert(not pcall(Fake.click, d, "Accept") and not pcall(Fake.click, d, "Not now"))
    Fake.click(d, "Close"); assert(#dialogs() == 0 and Session.Ready() == "ok" and windows() == 0 and #Mock.requests == 0)
end
function T.accepting_from_settings_does_not_open_the_board()
    fresh({ consent = false }); require("view/gate").Open({}); Fake.click(dialogs()[1], "Accept")
    assert(Session.Ready() == "ok" and windows() == 0 and #dialogs() == 0)
end
function T.another_character_meets_the_sharing_screen_again()
    fresh(); Window.Open(); assert(windows() == 1); Window.Close()
    Mock.player = { name = "Other", levels = {} }; Window.Open(); assert(#dialogs() == 1 and Session.Me().name == "Other")
end
-- A dialog that closed itself through its own button is forgotten, so a later Close does not
-- destroy it again; and the plugin's shutdown takes an open sharing screen with it.
function T.a_screen_closed_by_its_own_button_is_forgotten()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]; Fake.click(d, "Not now"); assert(d.destroyed)
    local again = 0; d.Destroy = function() again = again + 1 end
    require("view/gate").Close(); assert(again == 0)
end
function T.shutdown_closes_the_sharing_screen()
    fresh({ consent = false }); Window.Open(); assert(#dialogs() == 1); Window.Shutdown(); assert(#dialogs() == 0)
end
-- Bug: dialog actions are pinned over the bottom of the content and covered its last line. The buttons are a
-- row at the end of the body instead, after the last line of text.
local function lastTextAndButtons(d)
    local order, last = {}, nil
    local function walk(n)
        if n.kind == "Text" and n.content == "You can change what is shared, or delete everything, in the plugin's settings." then last = #order + 1 end
        order[#order + 1] = n
        for _, c in ipairs(n.children) do walk(c) end
    end
    walk(d.window)
    local firstButton
    for i, n in ipairs(order) do if n.kind == "FancyButton" and not firstButton then firstButton = i end end
    return last, firstButton
end
function T.the_buttons_are_in_the_content_after_the_last_line()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    assert(#d.actions == 0)
    local last, button = lastTextAndButtons(d); assert(last and button and button > last)
    assert(#Fake.find(d, "FancyButton") == 2)
    fresh(); require("view/gate").Open({}); d = dialogs()[1]
    assert(#d.actions == 0 and #Fake.find(d, "FancyButton") == 1)
    fresh(); Mock.player = nil; Window.Open(); d = dialogs()[1]
    assert(#d.actions == 0 and #Fake.find(d, "FancyButton") == 1)
end
function T.the_windows_own_close_forgets_the_screen_too()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    d.args[1].onDismiss(); local again = 0; d.Destroy = function() again = again + 1 end
    require("view/gate").Close(); assert(again == 0)
end
-- Each indented line wraps across the page: a fill-width text straight on the dialog, never one squeezed into a
-- row (a row gave it its one-line width, and the client cut the long lines off at the dialog's edge).
function T.indented_lines_wrap_across_the_page()
    fresh({ consent = false }); Window.Open(); local d = dialogs()[1]
    local long = "When you apply to a group: the levels that notice asks for"
    local found
    for _, t in ipairs(Fake.find(d, "Text")) do
        if (t.options.text or ""):find(long, 1, true) then found = t end
    end
    assert(found, "the long line is on the screen")
    assert(not (found.parent.kind == "Container" and found.parent.options.direction == "row"), "the line is not squeezed into a row")
    assert(found.options.widthAnchor == 1.0 and (found.options.width or 0) < 0, "it fills the width, less its indent")
    assert((found.options.maxLines or 0) == 0, "it may take as many lines as it needs")
end

return T
