-- UI/Window.lua: the main SDM window: the tabard and title on top, the tabs
-- down the left, the open tab on the right. Styled after sdmguild.com.
local _, ns = ...
local UI = ns.UI
local C = ns.COLORS

local WIDTH, HEIGHT, NAV = 900, 560, 150

UI.tabs = {}      -- { { id, label, build, refresh, panel, button } } in order
local frame, current

-- A tab: build(panel) once, refresh(panel) when shown and when data changes.
-- options: { order (lower first; default: the order registered), visible =
-- function() (default: always), count = function() (a number shown after
-- the label while it is above 0: "Polls (2)") }.
function UI.RegisterTab(id, label, build, refresh, options)
    options = options or {}
    table.insert(UI.tabs, {
        id = id, label = label, build = build, refresh = refresh,
        order = options.order or #UI.tabs * 10, visible = options.visible, count = options.count,
    })
    table.sort(UI.tabs, function(a, b)
        return a.order < b.order
    end)
end

local function Visible(tab)
    return tab ~= nil and (not tab.visible or tab.visible() == true)
end
UI.TabVisible = Visible

-- The nav buttons of the tabs this character may see, top to bottom.
local function LayoutTabs()
    local y = 0
    for _, tab in ipairs(UI.tabs) do
        if tab.button then
            local shown = Visible(tab)
            tab.button:SetShown(shown)
            if tab.count then
                local n = shown and tab.count() or 0
                tab.button:SetText(n > 0 and ("%s (%d)"):format(tab.label, n) or tab.label)
            end
            if shown then
                tab.button:ClearAllPoints()
                tab.button:SetPoint("TOPLEFT", 0, y)
                y = y - 32
            end
        end
    end
end

local function TabByID(id)
    for _, tab in ipairs(UI.tabs) do
        if tab.id == id then
            return tab
        end
    end
end

local function Build()
    frame = CreateFrame("Frame", "SDMMainFrame", UIParent, "BackdropTemplate")
    UI.Backdrop(frame, C.bg, C.line)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.settings.window = { point = point, relative = relative, x = x, y = y }
    end)
    local saved = ns.settings.window
    if saved and saved.point then
        frame:SetPoint(saved.point, UIParent, saved.relative or saved.point, saved.x or 0, saved.y or 0)
    else
        frame:SetPoint("CENTER")
    end
    tinsert(UISpecialFrames, "SDMMainFrame")

    -- header: the tabard, the name, the line from the website
    local tabard = UI.Icon(frame, 56, ns.MEDIA .. "Tabard128")
    tabard:SetPoint("TOPLEFT", 12, -6)
    local title = UI.Text(frame, "GameFontNormalHuge", "white")
    title:SetPoint("TOPLEFT", tabard, "TOPRIGHT", 10, -12)
    title:SetText("Sonic Death Monkey")
    local subtitle = UI.Text(frame, "GameFontHighlightSmall", "muted")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
    subtitle:SetText("Est. 2006 · sdmguild.com")
    frame.status = UI.Text(frame, "GameFontHighlightSmall", "muted", "RIGHT")
    frame.status:SetPoint("TOPRIGHT", -36, -16)
    frame.coins = UI.Text(frame, "GameFontNormal", "acid", "RIGHT")
    frame.coins:SetPoint("TOPRIGHT", frame.status, "BOTTOMRIGHT", 0, -6)
    -- shown while a newer SDM is in use in the guild
    frame.update = UI.FlatButton(frame, "", 190, 22, function()
        ns.Update.Show()
    end)
    frame.update:SetPoint("TOPRIGHT", -290, -22)
    frame.update:SetSelected(true)
    frame.update:Hide()
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 0, 0)
    close:SetScript("OnClick", function()
        frame:Hide()
    end)
    local line = UI.Line(frame)
    line:SetPoint("TOPLEFT", 1, -68)
    line:SetPoint("TOPRIGHT", -1, -68)

    -- the tabs
    local nav = CreateFrame("Frame", nil, frame)
    nav:SetPoint("TOPLEFT", 10, -78)
    nav:SetPoint("BOTTOMLEFT", 10, 10)
    nav:SetWidth(NAV)
    for i, tab in ipairs(UI.tabs) do
        local button = UI.FlatButton(nav, tab.label, NAV, 28, function()
            UI.Show(tab.id)
        end)
        button.text:ClearAllPoints()
        button.text:SetPoint("LEFT", 14, 0)
        button:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
        tab.button = button
    end
    LayoutTabs()

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", nav, "TOPRIGHT", 12, 0)
    content:SetPoint("BOTTOMRIGHT", -12, 10)
    frame.content = content

    frame:Hide()
end

function UI.Hide()
    if frame then
        frame:Hide()
    end
end

function UI.Show(id, selected)
    -- only for characters in the guild (Main.lua)
    if ns.outside ~= false then
        return
    end
    if not frame then
        Build()
    end
    local tab = TabByID(id)
    -- a tab this character can't see (the Officer Board for non-officers)
    if not Visible(tab) then
        tab = TabByID("news") or UI.tabs[1]
    end
    for _, other in ipairs(UI.tabs) do
        if other.panel then
            other.panel:Hide()
        end
        other.button:SetSelected(other == tab)
    end
    if not tab.panel then
        tab.panel = CreateFrame("Frame", nil, frame.content)
        tab.panel:SetAllPoints()
        tab.build(tab.panel)
    end
    if selected ~= nil and tab.id == id then tab.panel.selected = selected end
    tab.panel:Show()
    current = tab
    frame:Show()
    UI.Refresh()
end

function UI.Open(id)
    UI.Show(id or (current and current.id) or "news")
end

function UI.Toggle(id)
    if frame and frame:IsShown() and (not id or (current and current.id == id)) then
        frame:Hide()
    else
        UI.Open(id)
    end
end

function UI.IsOpen()
    return frame ~= nil and frame:IsShown()
end

function UI.Refresh()
    if not frame or not frame:IsShown() then
        return
    end
    local started = ns.Perf.Start()
    local members, online, withAddon = 0, 0, 0
    local records = ns.Records()
    for guid, member in pairs(ns.Members()) do
        members = members + 1
        if member.on then
            online = online + 1
        end
        if records[guid] and (records[guid].t or 0) > 0 then
            withAddon = withAddon + 1
        end
    end
    frame.status:SetText(("%d members · %d online · %d with SDM"):format(members, online, withAddon))
    if ns.IsMemberPlus() then
        frame.coins:SetText(("Your Monkey Coins: %d"):format(ns.Coins.Balance(ns.MyGUID())))
    else
        frame.coins:SetText("")
    end
    local available = ns.Update.Available()
    frame.update:SetShown(available ~= nil)
    if available then
        frame.update:SetText("Update available: " .. LibGuildSync.VersionString(available))
    end
    LayoutTabs()
    -- lost access (rank changed): back to the news
    if current and not Visible(current) then
        UI.Show("news")
        return
    end
    if current and current.refresh and current.panel then
        LibGuildSync.SafeCall(current.refresh, current.panel)
        if started then ns.Perf.Finish("Tab " .. current.id, started) end
    end
end

local function RefreshSoon()
    if UI.IsOpen() then
        ns.Debounce("UIRefresh", 0.3, UI.Refresh)
    end
end
ns.On("DataChanged", RefreshSoon)
ns.TradeSpecs.On("DataChanged", RefreshSoon)
ns.On("RosterUpdated", RefreshSoon)
ns.On("CoinsChanged", RefreshSoon)
ns.On("RecruitsChanged", RefreshSoon)
ns.On("ItemsLoaded", RefreshSoon)
ns.On("PollsChanged", RefreshSoon)
ns.On("GamesChanged", RefreshSoon)
ns.On("RecipesReady", function()
    if current and current.id == "crafters" then RefreshSoon() end
end)
