-- UI/TabNews.lua: the guild news feed. Members' names in it (who the news is
-- about, and who invited a new member) are links: a click opens their Roster
-- profile.
local _, ns = ...
local UI = ns.UI

local function ShowItem(row)
    local item = row.item
    if item and item.kind == "epic" and GameTooltip.SetItemByID then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(item.a)
        GameTooltip:Show()
    end
end

local function Build(panel)
    local header = UI.Header(panel, "Guild News")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "grey")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    hint:SetText("Dings, deaths, epics, first boss kills, professions and new members. Click a name to open their profile.")
    local options = UI.Button(panel, "News options", 120, function()
        UI.Show("options")
    end)
    options:SetPoint("TOPRIGHT", -4, 0)

    panel.list = UI.List(panel, 34, function(row)
        row.icon = UI.Icon(row, 26)
        row.icon:SetPoint("LEFT", 4, 0)
        row.text = UI.Text(row, "GameFontHighlight")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.text:SetPoint("RIGHT", -90, 0)
        row.text:SetWordWrap(false)
        row.when = UI.Text(row, "GameFontHighlightSmall", "grey", "RIGHT")
        row.when:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnEnter", ShowItem)
        row:SetScript("OnLeave", GameTooltip_Hide)
        -- a click on a member's name opens their Roster profile
        row:SetHyperlinksEnabled(true)
        row:SetScript("OnHyperlinkClick", function(_, link)
            local guid = ns.News.LinkedMember(link)
            if guid then
                UI.ShowMember(guid)
            end
        end)
        row:SetScript("OnHyperlinkEnter", function(self, link)
            local guid = ns.News.LinkedMember(link)
            if guid then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetText(ns.NameOf(guid), 1, 1, 1)
                GameTooltip:AddLine("Click to open their Roster profile.", 0.8, 0.8, 0.8)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnHyperlinkLeave", function(self)
            GameTooltip:Hide()
            if self.IsMouseOver and self:IsMouseOver() then
                ShowItem(self) -- back to the epic's own tooltip
            end
        end)
    end, function(row, item)
        row.icon:SetTexture(ns.News.ICONS[item.kind])
        row.text:SetText(ns.News.Text(item, true))
        row.when:SetText(ns.Ago(item.t) .. " ago")
    end)
    panel.list:SetPoint("TOPLEFT", 0, -44)
    panel.list:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.list.emptyMessage = "No news yet. When guildmates with SDM ding, die, loot epics or kill bosses, it shows up here."
end

local function Refresh(panel)
    panel.list:SetItems(ns.News.Feed(), true)
end

UI.RegisterTab("news", "News", Build, Refresh)
