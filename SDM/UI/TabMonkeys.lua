-- UI/TabMonkeys.lua: the Fresh Monkey Board (recruits of the last two weeks)
-- and recruiter stats.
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
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    hint:SetText(("New members of the last two weeks. Their inviter earns %d Flea Points when they stay a week."):format(ns.Fleas.RECRUIT_POINTS))
    panel.scout = UI.Button(panel, "Last group", 100, function()
        ns.Recruit.ShowLastRun()
    end)
    panel.scout:SetPoint("TOPRIGHT", -4, 0)

    panel.fresh = UI.List(panel, 34, function(row)
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 4, -4)
        row.name:SetWidth(220)
        row.name:SetWordWrap(false)
        row.info = UI.Text(row, "GameFontHighlightSmall", "grey")
        row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row.info:SetWidth(380)
        row.info:SetWordWrap(false)
        row.fp = UI.Text(row, "GameFontHighlightSmall", "green", "RIGHT")
        row.fp:SetPoint("RIGHT", -6, 0)
        row.fp:SetWidth(230)
        row.fp:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            if UI.ShowMember then
                UI.ShowMember(self.item.guid)
            end
        end)
    end, function(row, item)
        local levels = item.l0 and item.level and item.level > item.l0 and ns.Paint("green", (" +%d levels"):format(item.level - item.l0)) or ""
        row.name:SetText(ns.ColoredName(item.guid) .. ns.Paint("grey", item.level and ("  " .. item.level) or "") .. levels)
        local by = item.inviter and ("invited by " .. item.inviter) or "inviter unknown"
        local met = item.w and (" · met in " .. item.w) or ""
        local seen = item.online and ns.Paint("green", "online") or (item.lo and ("seen " .. ns.SeenText(false, item.lo, true)) or "offline")
        row.info:SetText(("%s%s · day %d · %s"):format(by, met, item.days + 1, seen))
        if item.awarded then
            row.fp:SetText(READY .. " FP awarded")
        elseif item.alt then
            -- alts are welcome on the board, but earn their inviter nothing
            row.fp:SetText(ns.Paint("grey", item.altOf and ("alt of %s · no FP"):format(ns.NameOf(item.altOf)) or "alt · no FP"))
        elseif not item.ig then
            row.fp:SetText(ns.Paint("grey", "no FP (inviter unknown)"))
        else
            row.fp:SetText(item.daysLeft > 0 and ("FP in %d day%s"):format(item.daysLeft, item.daysLeft == 1 and "" or "s") or "FP due")
        end
    end)
    panel.fresh:SetPoint("TOPLEFT", 0, -40)
    panel.fresh:SetPoint("RIGHT", 0, 0)
    panel.fresh:SetHeight(200)
    panel.fresh.emptyMessage = "No new members in the last two weeks. Go invite someone great from your next pug!"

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
    panel.fresh:SetItems(ns.Recruit.FreshMonkeys(), true)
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
