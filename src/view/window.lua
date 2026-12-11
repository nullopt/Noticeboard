-- The main window with its three tabs, and the launcher in the Plugins window's content layer.
local Session = require("model/session")
local Theme = require("view/theme")
local BoardView = require("view/board")
local UiLog = require("view/uilog")
local NoticeView = require("view/notice")
local ApplicationsView = require("view/applications")
local GroupView = require("view/group")
local PostView = require("view/post")
local GearView = require("view/gear")
local GateView = require("view/gate")
local Confirm = require("view/confirm")
local Poll = require("model/poll")
local Marquee = require("view/marquee")

local Window = {}

local window, tabs, launcher
local open = false   -- shown, and not closed since
local initialised = false

local TABS = { { text = "Board" }, { text = "My group" }, { text = "My applications" } }

function Window.Parent()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
end

-- The title bar carries my group's name, like the mockups, so the page itself needs no heading row, and says when
-- the server cannot be reached.
local function refreshTitle()
    if not window then return end
    local title = "Noticeboard"
    local group = GroupView.Title()
    if group then title = title .. Theme.SEP .. group end
    if not Session.Online() then title = title .. Theme.SEP .. "No connection, trying again" end
    window:SetTitle(title)
end

-- The view of each tab, by tab number.
local TAB_VIEWS = { BoardView, GroupView, ApplicationsView }
local outOfDate = {}   -- tab number -> true: its view has not drawn the latest change, or its refresh failed

local function refreshTab(index)
    outOfDate[index] = not UiLog.Safely(TAB_VIEWS[index].Refresh) or nil
end

-- A tab that shows refreshes now; one that is hidden waits until it shows (rebuilding stalls the game for a moment).
local function refreshOrMark(index)
    if open and tabs and tabs:GetActiveIndex() == index then
        refreshTab(index)
    else
        outOfDate[index] = true
    end
end

-- what is Session's change: a board answer touches only the board, and the connection only the title.
function Window.Refresh(what)
    if what == "online" then UiLog.Safely(refreshTitle); return end
    if what == "board" then refreshOrMark(1); return end
    UiLog.Safely(refreshTitle)
    for index in ipairs(TAB_VIEWS) do refreshOrMark(index) end
end

function Window.Init()
    if initialised then return end
    initialised = true
    Session.OnChange(Window.Refresh)
end

local function openPost(notice)
    UiLog.Safely(PostView.Open, Window.Parent(), notice)
end

-- "Post a notice": a new notice, my own one to edit while I host, or my party while I am in one.
function Window.Post()
    local role = Session.Role()
    if role == "host" then return openPost(Session.MyNotice()) end
    if role == "member" then return Window.SelectTab(2) end
    openPost()
end

-- Each step runs on its own: one that fails is logged and the others still run.
local function closeAll(steps)
    for _, step in ipairs(steps) do UiLog.Safely(step) end
end

local function build()
    local size = Theme.WINDOW
    window = prettyui.Window.new(Window.Parent(), {
        categoryID = "auto",
        title = "Noticeboard",
        x = -size.width / 2, y = -size.height / 2, xAnchor = 0.5, yAnchor = 0.5,
        width = size.width, height = size.height, minWidth = size.minWidth, minHeight = size.minHeight,
        resizable = true,
        scrollable = false,
        -- The close button, and Window.Close: polling stops, requests are dropped, the marquee pauses, and the
        -- window's dialogs close.
        onClose = function()
            open = false
            closeAll({
                Poll.Stop,
                Session.DropRequests,
                Marquee.Pause,
                NoticeView.Close,
                PostView.Close,
                GearView.Close,
            })
        end,
    })
    UiLog.Write("window created")
    -- PrettyUI calls onChange itself when SetActive changes the tab, so Window.SelectTab needs nothing more.
    tabs = window:AddTabs(TABS, { grow = 1, onChange = function(_, index)
        Poll.SetTab(index)
        if outOfDate[index] then refreshTab(index) end
    end })
    UiLog.Write("tabs added")
    BoardView.Build(tabs:GetPage(1), {
        openNotice = function(notice)
            UiLog.Safely(NoticeView.Open, Window.Parent(), notice, function() Window.SelectTab(2) end)
        end,
        post = function() Window.Post() end,
    })
    UiLog.Write("board built")
    GroupView.Build(tabs:GetPage(2), {
        post = function() Window.Post() end,
        edit = openPost,
        gear = function(notice, applicant) UiLog.Safely(GearView.Open, Window.Parent(), notice, applicant) end,
    })
    UiLog.Write("group built")
    -- The tab label cannot change after creation (tabs.lua has no text setter), so it shows no count.
    ApplicationsView.Build(tabs:GetPage(3), { openParty = function() Window.SelectTab(2) end })
    UiLog.Write("applications built")
end

-- A build that fails is logged and torn down, so the next Open tries again.
function Window.Open()
    if Session.Ready() ~= "ok" then   -- nothing opens until the sharing screen is accepted
        UiLog.Safely(GateView.Open, Window.Parent(), Window.Open)
        return
    end
    UiLog.Write("open")
    UiLog.Safely(Session.RefreshMe)   -- a kill made while the window was shut
    if not window then
        if not UiLog.Safely(build) then
            if window then pcall(window.Destroy, window) end
            window, tabs = nil, nil
            return
        end
        outOfDate = {}   -- every view was built from the latest state
    end
    window:Show()
    Marquee.Resume()
    open = true
    local shown = tabs:GetActiveIndex()
    Poll.SetTab(shown)
    if outOfDate[shown] then refreshTab(shown) end
    Poll.Start()   -- already running: nothing more is sent
end

function Window.Close()
    if window then window:Close() end
end

function Window.IsOpen() return open end

-- PrettyUI hides every window while the world map has focus by setting root.hidden, without calling onClose
-- (prettyui/src/core/world_map.lua): an open window nobody can see is not polled for.
function Window.Visible()
    return open and window ~= nil and window.root.hidden ~= true and window.root.visibleGlobal ~= false
end

function Window.ActiveTab()
    return tabs and tabs:GetActiveIndex() or 1
end

function Window.SelectTab(index)
    if tabs then tabs:SetActive(index) end
end

local function mountLauncher(layer)
    if launcher then launcher:Destroy() end
    launcher = prettyui.SimpleView.new(layer, { categoryID = "auto", width = layer.width, height = layer.height })
    launcher:AddTitle("Noticeboard")
    launcher:AddText("Grouping Reimagined")
    launcher:AddSimpleButton("Open the board", function() Window.Open() end)
    UiLog.Write("launcher mounted")
end

function Window.MountLauncher(layer)
    UiLog.Safely(mountLauncher, layer)
end

function Window.Shutdown()
    open = false
    closeAll({
        Poll.Stop,
        Session.DropRequests,
        NoticeView.Close,
        PostView.Close,
        GearView.Close,
        GateView.Close,
        Confirm.Close,
        function() if window then window:Destroy() end end,
        function() if launcher then launcher:Destroy() end end,
    })
    window, tabs, launcher = nil, nil, nil
end

return Window
