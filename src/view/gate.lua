-- The sharing screen: what Noticeboard reads, sends and keeps. The board does not open until it is accepted.
local Session = require("model/session")
local Sharing = require("view/sharing")
local Theme = require("view/theme")
local Parts = require("view/parts")

local GateView = {}

local TITLE = "What Noticeboard reads and sends"

local open   -- the dialog on screen, if any; forgotten when it closes itself, so Close never destroys it twice

local function forget() open = nil end

-- A button that forgets the dialog before it destroys it, so a later Close never destroys it twice.
local function closing(fn)
    return function()
        local dialog = open
        forget()
        if fn then fn() end
        if dialog then dialog:Destroy() end
    end
end

-- An indented line is a fill-width text straight on the dialog, moved in by INDENT. It is not put in a row: a text
-- in a row keeps its one-line width and the client cuts long lines off at the dialog's edge.
local PAGE_PADDING, INDENT = 14, 12   -- PrettyUI's default page padding either side; the indent within it
local function bullet(parent, text)
    parent:AddText({
        text = text, x = PAGE_PADDING + INDENT, width = -(PAGE_PADDING + INDENT + PAGE_PADDING), widthAnchor = 1.0,
    })
end

local function addBody(window, tickBoxes)
    window:AddText("Noticeboard finds groups through its own server, noticeboard.nullopt.com, in the UK, reached "
        .. "through Cloudflare (USA). Nothing is sent until you accept.")
    -- The plugin cannot open a browser, so the address is text to type: gold, not link blue, so it promises no click.
    window:AddText("Full privacy notice, to type into a browser:")
    window:AddText({
        text = "noticeboard.nullopt.com/privacy", colour = Theme.GOLD, x = PAGE_PADDING + INDENT, maxLines = 1,
    })
    Parts.Heading(window, "It reads from your game")
    bullet(window, "Your display name and your skill levels.")
    bullet(window, "Your kill count and best kill time at each boss, and your combat achievement points.")
    bullet(window, "What you are wearing and carrying, at the moment you apply to a group.")
    bullet(window, "The world you are on, to fill in the form when you post a notice and to show your group.")
    window:AddText("It never reads anything about another player from the game.")
    Parts.Heading(window, "It sends to the server")
    bullet(window, "Your display name, so hosts and group members can see who you are.")
    bullet(window, "A notice you post is public: anyone, with or without the plugin, "
        .. "can see it with your name and world.")
    bullet(window, "The world you are on, while you host a notice or are in a group, "
        .. "so the group can see who has hopped.")
    bullet(window, "The notices you post and the preset messages you send.")
    bullet(window, "When you apply to a group: the levels that notice asks for, and what you leave ticked below. "
        .. "A kill count, a best time or your points go only when that notice asks for them.")
    tickBoxes(window)
    window:AddText(
        "Your levels are also checked against the public hiscores. A host you apply to sees what you sent.")
    window:AddText("The server keeps an ended notice, application or group for 15 minutes, then removes it.")
    Parts.Heading(window, "It keeps on this computer")
    bullet(window, "The key the server gave you, and your settings.")
    window:AddText("You can change what is shared, or delete everything, in the plugin's settings.")
end

function GateView.Close()
    if open then open:Destroy() end
    open = nil
end

-- onReady: called after the player accepts (the board's Open, from the launcher).
function GateView.Open(parent, onReady)
    GateView.Close()
    local ready = Session.Ready()
    if ready == "logged_out" then
        open = prettyui.Dialog.new(parent, {
            categoryID = "auto", title = "Noticeboard", width = 600, height = 620, modal = true,
            onDismiss = forget,
            content = function(window)
                window:AddText("Log in to a world to use Noticeboard.")
                Parts.ButtonRow(window, { { text = "Close", onClick = closing() } })
            end,
        })
        return open
    end
    local values = {}
    for _, c in ipairs(Sharing.Choices()) do
        if c.selected then values[#values + 1] = c.value end
    end
    local buttons
    local function tickBoxes(window)
        if ready == "ok" then
            window:AddText({ text = "You accepted this. Change what is shared in Settings.", colour = Theme.MUTED })
            return
        end
        window:AddCheckboxButton(Sharing.Choices(), {
            maxLines = 0,
            onChange = function(_, ticked) values = ticked end,
        })
    end
    if ready == "ok" then
        buttons = { { text = "Close", onClick = closing() } }
    else
        buttons = {
            { text = "Not now", onClick = closing() },
            { text = onReady and "Accept and open the board" or "Accept", variant = "positive",
              onClick = closing(function()
                  Session.CheckIdentity()   -- after a switch, the ticks on screen apply to the character playing
                  Sharing.Apply(values)
                  Session.SaveSettings()
                  Session.AcceptSharing()
                  if onReady then onReady() end
              end) },
        }
    end
    open = prettyui.Dialog.new(parent, {
        categoryID = "auto", title = TITLE, width = 600, height = 620, modal = true,
        onDismiss = forget,
        content = function(window)
            addBody(window, tickBoxes)
            Parts.ButtonRow(window, buttons)
        end,
    })
    return open
end

return GateView
