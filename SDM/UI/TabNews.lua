-- UI/TabNews.lua: the guild news feed. Members' names in it (who the news is
-- about, and who invited a new member) are links: a click opens their Roster
-- profile. An officer's post opens to read on a click anywhere on its row,
-- and a poll opens in the Polls tab.
local _, ns = ...
local UI = ns.UI

local function ShowItem(row)
    local item = row.item
    if item and item.kind == "epic" and GameTooltip.SetItemByID then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(item.a)
        GameTooltip:Show()
    elseif item and item.kind == "post" and item.post then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(item.post.ti, 1, 1, 1, 1, true)
        local body = item.post.b
        if body ~= "" then
            if #body > 240 then
                body = ns.Clip(body, 240) .. "..."
            end
            GameTooltip:AddLine(body, 0.86, 0.86, 0.82, true)
        end
        GameTooltip:AddLine("Click to read it.", 0.72, 0.91, 0.36)
        GameTooltip:Show()
    elseif item and item.kind == "poll" then
        GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
        GameTooltip:SetText(item.s or "A poll", 1, 1, 1, 1, true)
        if item.waiting then
            GameTooltip:AddLine("Click to vote.", 0.72, 0.91, 0.36)
        else
            GameTooltip:AddLine(item.open and "You voted. Click to see how it stands." or "Closed. Click to see how it went.", 0.86, 0.86, 0.82)
        end
        GameTooltip:Show()
    end
end

local function Build(panel)
    local header = UI.Header(panel, "Guild News")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "grey")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    hint:SetText("Officer posts, polls, levels, deaths, epics, first clears, professions, new members. Click a name, a post or a poll to open it.")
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
        -- a click on a member's name opens their Roster profile; a click
        -- anywhere else on an officer's post opens the post
        row:SetHyperlinksEnabled(true)
        row:SetScript("OnHyperlinkClick", function(self, link)
            local guid = ns.News.LinkedMember(link)
            if guid then
                UI.ShowMember(guid)
            elseif ns.News.LinkedPost(link) then
                UI.ShowPost(ns.News.LinkedPost(link))
            elseif ns.Polls.Linked(link) then
                UI.ShowPoll(ns.Polls.Linked(link))
            end
        end)
        row:SetScript("OnClick", function(self)
            if self.item and self.item.kind == "post" then
                UI.ShowPost(self.item.key)
            elseif self.item and self.item.kind == "poll" then
                UI.ShowPoll(self.item.key)
            end
        end)
        row:SetScript("OnHyperlinkEnter", function(self, link)
            local guid = ns.News.LinkedMember(link)
            if guid then
                GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
                GameTooltip:SetText(ns.NameOf(guid), 1, 1, 1)
                GameTooltip:AddLine("Click to open their Roster profile.", 0.8, 0.8, 0.8)
                GameTooltip:Show()
            else
                -- a post's title or an epic's item: the row's own tooltip (the
                -- mouse can land on the link without the row hearing of it;
                -- seen in the WoW: Forever client, 2026-12-04)
                ShowItem(self)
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
        row.text:SetText((item.pinned and ns.Paint("acid", "PINNED  ") or "") .. ns.News.Text(item, true))
        row.when:SetText(ns.Ago(item.t) .. " ago")
    end)
    panel.list:SetPoint("TOPLEFT", 0, -44)
    panel.list:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.list.emptyMessage = "No news yet. Officers' posts, and what guildmates with SDM get up to (level 10s, deaths, epics, first dungeon and raid clears), show up here."
end

local function Refresh(panel)
    panel.list:SetItems(ns.News.Feed(), true)
end

UI.RegisterTab("news", "News", Build, Refresh)
