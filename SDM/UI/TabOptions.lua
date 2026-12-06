-- UI/TabOptions.lua: each member's own choices: what news shows and what of
-- theirs is shared, times, the map, pop-ups, and the website export.
local _, ns = ...
local UI = ns.UI

local SHOW = { { "popup", "Pop-up card" }, { "chat", "Chat line" }, { "feed", "Feed only" }, { "off", "Hidden" } }
-- officers' posts in Guild News and their polls can be quiet, but not hidden
local SHOW_POSTS = { SHOW[1], SHOW[2], SHOW[3] }
local NEVER_HIDDEN = { post = true, poll = true }
local KIND_LABELS = {
    post = "Officer posts", poll = "Polls", ding = "Levels (10, 20, 30...)", death = "Deaths", epic = "Epics", boss = "Dungeon and raid clears", prof = "Profession milestones", join = "New members",
}
-- A label has 180 across before its dropdown: about 26 letters. A longer one
-- is cut off with dots ("First dungeon and raid cle...", as 0.5.5 and 0.5.6
-- showed it).
UI.NEWS_LABELS = KIND_LABELS
-- kinds a member's own addon notes, so sharing them is theirs to choose
local SHARED = { ding = true, death = true, epic = true, boss = true, prof = true }
local MAP_SHARE = { { "guild", "With the guild" }, { "group", "With my group only" }, { "off", "Nobody" } }
local TIME_MODE = { { "server", "Server time" }, { "local", "My local time" } }

local ROW = 28

local function Build(panel)
    local settings = ns.settings
    local widgets = {}
    panel.widgets = widgets

    local header = UI.Header(panel, "Options")
    header:SetPoint("TOPLEFT", 4, -4)
    local site = UI.Text(panel, "GameFontHighlightSmall", "muted", "RIGHT")
    site:SetPoint("TOPRIGHT", -6, -8)
    site:SetText("SDM " .. ns.VERSION .. " · sdmguild.com · discord.gg/R2hFDhE")
    local sync = UI.Button(panel, "Sync now", 84, function()
        ns.Sync.SendHello(true)
        ns.F.Sync.SendHello(true)
        ns.P.Sync.SendHello(true)
        ns.Print("Asked the guild for anything you're missing.")
    end)
    sync:SetPoint("RIGHT", site, "LEFT", -12, 0)
    local welcome = UI.Button(panel, "Welcome kit", 100, function()
        UI.ShowWelcome(ns.Recruit.MyJoin())
    end)
    welcome:SetPoint("RIGHT", sync, "LEFT", -6, 0)
    local line = UI.Line(panel)
    line:SetPoint("TOPLEFT", 0, -32)
    line:SetPoint("TOPRIGHT", 0, -32)

    local holder = CreateFrame("Frame", nil, panel)
    holder:SetPoint("TOPLEFT", 0, -40)
    holder:SetPoint("BOTTOMRIGHT", 0, 0)
    local page = UI.ScrollArea(holder)
    local y = -4

    local function Section(title)
        local label = UI.Eyebrow(page, title)
        label:SetPoint("TOPLEFT", 6, y)
        y = y - 22
    end
    local function Label(text, x)
        local label = UI.Text(page, "GameFontHighlight", "white")
        label:SetPoint("TOPLEFT", x or 10, y - 5)
        label:SetWidth(180)
        label:SetWordWrap(false)
        label:SetText(text)
        return label
    end
    local function Check(text, get, set)
        local box = UI.Check(page, text, get, set)
        box:SetPoint("TOPLEFT", 6, y)
        widgets[#widgets + 1] = box
        y = y - ROW
        return box
    end
    local function Choice(text, width, options, get, set)
        Label(text)
        local choice = UI.Choice(page, width, options, get, set)
        choice:SetPoint("TOPLEFT", 196, y)
        widgets[#widgets + 1] = choice
        y = y - ROW
        return choice
    end
    local function Note(text)
        local note = UI.Text(page, "GameFontHighlightSmall", "muted")
        note:SetPoint("TOPLEFT", 10, y + 4)
        note:SetWidth(560)
        note:SetText(text)
        y = y - 18
    end

    -- News: Show me and Share mine for each kind
    Section("News")
    local showLabel = UI.Text(page, "GameFontHighlightSmall", "muted")
    showLabel:SetPoint("TOPLEFT", 200, y + 18)
    showLabel:SetText("Show me")
    local shareLabel = UI.Text(page, "GameFontHighlightSmall", "muted")
    shareLabel:SetPoint("TOPLEFT", 372, y + 18)
    shareLabel:SetText("Share mine")
    for _, kind in ipairs(ns.NEWS_KINDS) do
        Label(KIND_LABELS[kind])
        local show = UI.Choice(page, 150, NEVER_HIDDEN[kind] and SHOW_POSTS or SHOW, function()
            return settings.news.show[kind]
        end, function(value)
            settings.news.show[kind] = value
            UI.Refresh()
        end)
        show:SetPoint("TOPLEFT", 196, y)
        widgets[#widgets + 1] = show
        if SHARED[kind] then
            local share = UI.Check(page, "", function()
                return settings.news.share[kind]
            end, function(value)
                settings.news.share[kind] = value
            end)
            share:SetPoint("TOPLEFT", 382, y + 1)
            widgets[#widgets + 1] = share
        end
        y = y - ROW
    end
    Check("Play a sound with pop-ups", function()
        return settings.news.sound
    end, function(value)
        settings.news.sound = value
    end)
    Check("No pop-ups in dungeons and raids (a chat line instead)", function()
        return settings.news.quietInstances
    end, function(value)
        settings.news.quietInstances = value
    end)
    y = y - 8

    Section("Times")
    Choice("Show times in", 150, TIME_MODE, function()
        return settings.timeMode
    end, function(value)
        settings.timeMode = value
        UI.Refresh()
    end)
    Note("Events, the board and Monkey Coins show times on a 12-hour clock in this time.")
    y = y - 8

    Section(ns.Map.available and "Map" or "Map (off: HereBeDragons didn't load)")
    Choice("Share where I am", 170, MAP_SHARE, function()
        return settings.map.share
    end, function(value)
        settings.map.share = value
    end)
    Note("Never from dungeons, raids or battlegrounds.")
    for _, item in ipairs({
        { "worldmap", "Monkey dots on the world map" },
        { "minimap", "Monkey dots on the minimap" },
        { "badges", "Zone badges for members without SDM" },
        { "hideOpenMapDupes", "Leave guildmates OpenMap already shows to OpenMap" },
    }) do
        Check(item[2], function()
            return settings.map[item[1]]
        end, function(value)
            settings.map[item[1]] = value
            ns.Map.Refresh()
        end)
    end
    Note("Alt+click the world map to set a rally point for the guild.")
    y = y - 8

    Section("Other")
    Check("Run scout after groups (unguilded players to invite)", function()
        return settings.scout
    end, function(value)
        settings.scout = value
    end)
    Check("Pop-ups for officers-only posts on the Officer Board (officers)", function()
        return settings.board.popups
    end, function(value)
        settings.board.popups = value
    end)
    Check("Event reminders", function()
        return settings.gigs.reminders
    end, function(value)
        settings.gigs.reminders = value
    end)
    Check("Minimap button", function()
        return not settings.minimap.hide
    end, function(value)
        settings.minimap.hide = not value
        if UI.UpdateMinimapButton then
            UI.UpdateMinimapButton()
        end
    end)
    Check("Website export (for the optional SDM Uploader to send to sdmguild.com)", function()
        return settings.export
    end, function(value)
        settings.export = value
    end)
    page:SetHeight(-y + 10)
end

local function Refresh(panel)
    for _, widget in ipairs(panel.widgets) do
        if widget.Refresh then
            widget:Refresh()
        end
    end
end

UI.RegisterTab("options", "Options", Build, Refresh)
