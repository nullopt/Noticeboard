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

local Window = {}

local window, tabs, launcher
local initialised = false

local TABS = { { text = "Board" }, { text = "My group" }, { text = "My applications" } }

function Window.Parent()
    return ui.Interfaces:GetComponent(id.Component.TOPLEVEL_V2__GAME_AREA)
end

-- The title bar carries my group's name, like the mockups, so the page itself needs no heading row.
local function refreshTitle()
    if not window then return end
    local group = GroupView.Title()
    window:SetTitle(group and ("Noticeboard" .. Theme.SEP .. group) or "Noticeboard")
end

-- what is Session's change: a board answer touches only the board, and the connection only the title, so the
-- other tabs are left as they are (rebuilding stalls the game for a moment). Anything else refreshes all four.
function Window.Refresh(what)
    if what == "board" then UiLog.Safely(BoardView.Refresh); return end
    if what == "online" then UiLog.Safely(refreshTitle); return end
    UiLog.Safely(refreshTitle)
    UiLog.Safely(BoardView.Refresh)
    UiLog.Safely(ApplicationsView.Refresh)
    UiLog.Safely(GroupView.Refresh, what)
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

local function build()
    local size = Theme.WINDOW
    window = prettyui.Window.new(Window.Parent(), {
        categoryID = "auto",
        title = "Noticeboard",
        x = -size.width / 2, y = -size.height / 2, xAnchor = 0.5, yAnchor = 0.5,
        width = size.width, height = size.height, minWidth = size.minWidth, minHeight = size.minHeight,
        resizable = true,
        scrollable = false,
    })
    UiLog.Write("window created")
    tabs = window:AddTabs(TABS, { grow = 1 })
    UiLog.Write("tabs added")
    BoardView.Build(tabs:GetPage(1), {
        openNotice = function(notice) UiLog.Safely(NoticeView.Open, Window.Parent(), notice) end,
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
    if not window and not UiLog.Safely(build) then
        if window then pcall(window.Destroy, window) end
        window, tabs = nil, nil
        return
    end
    window:Show()
end

function Window.Close()
    if window then window:Close() end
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
    NoticeView.Close()
    PostView.Close()
    GearView.Close()
    GateView.Close()
    if window then window:Destroy() end
    if launcher then launcher:Destroy() end
    window, tabs, launcher = nil, nil, nil
end

return Window
