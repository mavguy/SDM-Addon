-- UI/TabMonkeys.lua: the Fresh Monkey Board (the Initiates who joined in the
-- last two weeks; alts are never on it) and recruiter stats.
local _, ns = ...
local UI = ns.UI

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"

local function Columns(parent, columns, y)
    for _, column in ipairs(columns) do
        local label = UI.Text(parent, "GameFontHighlightSmall", "muted", column.justify)
        label:SetPoint("TOPLEFT", column.x, y)
        label:SetWidth(column.w)
        label:SetText(column.label)
    end
end

local STATS = {
    { label = "#", x = 4, w = 20 },
    { label = "Recruiter", x = 26, w = 150 },
    { label = "Invited", x = 180, w = 60, justify = "RIGHT" },
    { label = "Joined", x = 245, w = 55, justify = "RIGHT" },
    { label = "Stayed 7d", x = 305, w = 65, justify = "RIGHT" },
    { label = "Stayed 30d", x = 375, w = 70, justify = "RIGHT" },
    { label = "Met them in", x = 460, w = 160 },
}

local function TopPlace(places)
    local best, count = nil, 0
    for place, n in pairs(places or {}) do
        if n > count then
            best, count = place, n
        end
    end
    return best
end

local function Build(panel)
    local header = UI.Header(panel, "Fresh Monkey Board")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "grey")
    hint:SetPoint("TOPLEFT", 4, -26)
    hint:SetText(("Initiates who joined in the last two weeks. Their inviter earns %s when they stay a week."):format(ns.MonkeyCoinsText(ns.Coins.RECRUIT_COINS)))
    panel.scout = UI.Button(panel, "Last group", 100, function()
        ns.Recruit.ShowLastRun()
    end)
    panel.scout:SetPoint("TOPRIGHT", -4, 0)

    panel.pending = UI.Button(panel, "", 150, function()
        if not ns.IsOfficer() then return end
        panel.pendingOnly = not panel.pendingOnly
        panel.fresh.offset = 0
        UI.Refresh()
    end)
    panel.pending:SetPoint("RIGHT", panel.scout, "LEFT", -6, 0)
    UI.Tip(panel.pending, "Officer follow-ups", "Show outstanding welcomes and week-one check-ins. This checklist is private to your account.")

    local start = UI.Panel(panel)
    panel.start = start
    start:SetPoint("TOPLEFT", 0, -44)
    start:SetPoint("TOPRIGHT", 0, -44)
    start:SetHeight(32)
    local title = UI.Text(start, "GameFontHighlight", "acid")
    title:SetPoint("LEFT", 10, 0)
    title:SetText("Getting started")
    start.profile = UI.Button(start, "My profile", 100, function() UI.ShowMember(ns.MyGUID()) end)
    start.profile:SetPoint("LEFT", title, "RIGHT", 16, 0)
    UI.Tip(start.profile, "My profile", "See your gear, professions and guild note.")
    start.events = UI.Button(start, "Find an event", 116, function() UI.Show("events") end)
    start.events:SetPoint("LEFT", start.profile, "RIGHT", 6, 0)
    start.crafters = UI.Button(start, "Find a crafter", 116, function() UI.Show("crafters") end)
    start.crafters:SetPoint("LEFT", start.events, "RIGHT", 6, 0)

    panel.fresh = UI.List(panel, 38, function(row)
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 4, -4)
        row.name:SetWidth(300)
        row.name:SetWordWrap(false)
        row.info = UI.Text(row, "GameFontHighlightSmall", "grey")
        row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row.info:SetWidth(516)
        row.info:SetWordWrap(false)
        row.coins = UI.Text(row, "GameFontHighlightSmall", "green", "RIGHT")
        row.coins:SetPoint("TOPRIGHT", -178, -5)
        row.coins:SetWidth(210)
        row.coins:SetWordWrap(false)
        row.greet = UI.Button(row, "", 86, function()
            if not ns.Recruit.Greet(row.item) then UI.Refresh() end
        end)
        UI.Tip(row.greet, function() return "Whisper " .. row.item.name end,
            "Edit the draft in chat and press Enter to send it. They don't need SDM.")
        row.mark = UI.Button(row, "", 70, function()
            ns.Recruit.MarkFollowUp(row.item)
            UI.Refresh()
        end)
        row.mark:SetPoint("RIGHT", -6, 0)
        UI.Tip(row.mark, function()
            return row.item.task == "welcome" and "Welcome" or "Week-one check-in"
        end, function()
            if row.item.done then
                return "Marked done " .. ns.When(row.item.done) .. " on this account. Click to undo."
            end
            return "Mark this contact complete on your account. No message will be sent."
        end)
        row:SetScript("OnClick", function(self)
            if UI.ShowMember then
                UI.ShowMember(self.item.guid)
            end
        end)
    end, function(row, item)
        local officer = ns.IsOfficer()
        row.greet:ClearAllPoints()
        row.greet:SetPoint("RIGHT", officer and -82 or -6, 0)
        row.greet:SetText(item.task == "welcome" and "Welcome" or "Check in")
        row.greet:SetShown(item.guid ~= ns.MyGUID())
        row.greet:SetEnabled(item.online == true)
        row.mark:SetShown(officer and item.guid ~= ns.MyGUID())
        row.mark:SetText(item.done and "Undo" or "Done")
        row.mark:SetSelected(item.done and true or false)
        local levels = item.l0 and item.level and item.level > item.l0 and ns.Paint("green", (" +%d levels"):format(item.level - item.l0)) or ""
        row.name:SetText(ns.ColoredName(item.guid) .. ns.Paint("grey", item.level and ("  " .. item.level) or "") .. levels)
        local by = item.inviter and ("invited by " .. item.inviter) or "inviter unknown"
        local met = item.w and (" · met in " .. item.w) or ""
        local seen = item.online and ns.Paint("green", "online") or (item.lo and ("seen " .. ns.SeenText(false, item.lo, true)) or "offline")
        row.info:SetText(("%s%s · day %d · %s"):format(by, met, item.days + 1, seen))
        if item.awarded then
            row.coins:SetText(READY .. " coins awarded")
        elseif not item.ig then
            row.coins:SetText(ns.Paint("grey", "no coins (inviter unknown)"))
        else
            row.coins:SetText(item.daysLeft > 0 and ("coins in %d day%s"):format(item.daysLeft, item.daysLeft == 1 and "" or "s") or "coins due")
        end
    end)

    local statsHeader = UI.Header(panel, "Recruiter stats")
    statsHeader:SetPoint("TOPLEFT", panel.fresh, "BOTTOMLEFT", 4, -10)
    panel.top5 = UI.Text(panel, "GameFontHighlightSmall", "white")
    panel.top5:SetPoint("LEFT", statsHeader, "RIGHT", 14, 0)
    panel.top5:SetWidth(420)
    panel.top5:SetWordWrap(false)

    local statsBox = CreateFrame("Frame", nil, panel)
    statsBox:SetPoint("TOPLEFT", panel.fresh, "BOTTOMLEFT", 0, -34)
    statsBox:SetPoint("BOTTOMRIGHT", 0, 0)
    Columns(statsBox, STATS, 0)
    panel.stats = UI.List(statsBox, 20, function(row)
        row.cells = {}
        for i, column in ipairs(STATS) do
            local cell = UI.Text(row, "GameFontHighlightSmall", "white", column.justify)
            cell:SetPoint("LEFT", column.x, 0)
            cell:SetWidth(column.w)
            cell:SetWordWrap(false)
            row.cells[i] = cell
        end
    end, function(row, item, index)
        local c = row.cells
        c[1]:SetText(index)
        c[2]:SetText(ns.ColoredName(item.main))
        c[3]:SetText(item.invited)
        c[4]:SetText(item.joined)
        c[5]:SetText(item.stayed7)
        c[6]:SetText(item.stayed30)
        c[7]:SetText(TopPlace(item.places) or "")
    end)
    panel.stats:SetPoint("TOPLEFT", 0, -16)
    panel.stats:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.stats.emptyMessage = "No invites recorded yet."
end

local function Refresh(panel)
    local starting = ns.Recruit.GettingStarted()
    panel.start:SetShown(starting)
    panel.fresh:ClearAllPoints()
    panel.fresh:SetPoint("TOPLEFT", 0, starting and -82 or -44)
    panel.fresh:SetPoint("RIGHT", 0, 0)
    panel.fresh:SetHeight(starting and 158 or 196)

    local officer = ns.IsOfficer()
    if not officer or panel.selected then panel.pendingOnly = false end
    local all, pending, refreshAt = ns.Recruit.FreshMonkeys(), {}
    for index, item in ipairs(all) do
        local nextDay = item.j + (item.days + 1) * ns.DAY
        if not refreshAt or nextDay < refreshAt then refreshAt = nextDay end
        if officer and not item.done then pending[#pending + 1] = item end
        if item.guid == panel.selected then panel.fresh.offset = index - 1 end
    end
    panel.selected = nil
    UI.RefreshAt(panel, refreshAt)
    panel.pending:SetShown(officer)
    panel.pending:SetSelected(panel.pendingOnly)
    panel.pending:SetText(panel.pendingOnly and ("Show all (%d)"):format(#all) or ("Follow-ups (%d)"):format(#pending))
    panel.fresh.emptyMessage = panel.pendingOnly and "All caught up on this account." or "No new Initiates in the last two weeks."
    panel.fresh:SetItems(panel.pendingOnly and pending or all, true)
    panel.stats:SetItems(ns.Recruit.Stats(), true)
    local top = ns.Recruit.MonthTop5()
    if #top > 0 then
        local names = {}
        for i, entry in ipairs(top) do
            names[#names + 1] = ("%d. %s (%d)"):format(i, ns.ColoredName(entry.main), entry.month)
        end
        panel.top5:SetText(ns.Paint("acid", date("%B"):upper() .. " TOP 5  ") .. table.concat(names, "  "))
    else
        panel.top5:SetText(ns.Paint("muted", date("%B") .. " Top 5: nobody yet"))
    end
    panel.scout:SetShown(ns.CanInviteNow())
end

UI.RegisterTab("monkeys", "Fresh Monkeys", Build, Refresh)
