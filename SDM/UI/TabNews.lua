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

local groups = {
    { "posts", "post", 82, "Read the new posts." },
    { "polls", "poll", 80, "Open a new poll. Unanswered polls come first." },
    { "events", "event", 126, "Open the next new or changed event." },
    { "joined", "new", 84, "Open Fresh Monkeys to meet the new Initiates." },
    { "updates", "update", 94, "Show just the new activity. Click again for the full feed." },
}

local function OpenGroup(panel, id)
    -- Recheck visibility if the player's rank or the selected item changed.
    local summary = ns.News.SinceLastVisit()
    local items = summary and summary[id]
    if not items or not items[1] then UI.Refresh() return end
    if id == "posts" then
        UI.ShowBoardCard(items, true)
    elseif id == "polls" then
        for _, poll in ipairs(items) do
            if poll.mine == 0 then return UI.ShowPoll(poll.key) end
        end
        UI.ShowPoll(items[1].key)
    elseif id == "events" then
        UI.ShowEvent(items[1].key)
    elseif id == "joined" then
        UI.Show("monkeys", items[1].guid)
    else
        panel.updatesOnly = not panel.updatesOnly
        panel.list.offset = 0
        UI.Refresh()
    end
end

local function Summary(panel)
    local strip = UI.Panel(panel)
    strip:SetPoint("TOPLEFT", 0, -30)
    strip:SetPoint("TOPRIGHT", 0, -30)
    strip:SetHeight(36)
    local title = UI.Text(strip, "GameFontHighlightSmall", "muted")
    title:SetPoint("LEFT", 10, 0)
    title:SetText("Since last visit")
    strip.buttons = {}
    for _, group in ipairs(groups) do
        local id, width, tip = group[1], group[3], group[4]
        local button = UI.Button(strip, "", width, function() OpenGroup(panel, id) end)
        UI.Tip(button, "Since last visit", function(self) return self.detail or tip end)
        strip.buttons[id] = button
    end
    strip.done = UI.Button(strip, "Done", 58, function()
        ns.state.visit.dismissed = true
        panel.list.offset = 0
        UI.Refresh()
    end)
    strip.done:SetPoint("RIGHT", -6, 0)
    UI.Tip(strip.done, "Hide this summary", "Leaves the full news feed and unread posts alone.")
    return strip
end

local function Build(panel)
    -- No line under the title (few words, 0.5.9): what a click does is in each
    -- row's tooltip, and the feed shows what it holds.
    local header = UI.Header(panel, "Guild News")
    header:SetPoint("TOPLEFT", 4, -2)
    local options = UI.Button(panel, "News options", 120, function()
        UI.Show("options")
    end)
    options:SetPoint("TOPRIGHT", -4, 0)

    panel.summary = Summary(panel)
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
    panel.list:SetPoint("TOPLEFT", 0, -30)
    panel.list:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.list.emptyMessage = "No news yet."
end

local function Refresh(panel)
    local feed = ns.News.Feed()
    local summary, refreshAt = ns.News.SinceLastVisit(feed)
    UI.RefreshAt(panel, refreshAt)
    local strip = panel.summary
    strip:SetShown(summary ~= nil)
    if not summary or #summary.updates == 0 then panel.updatesOnly = false end
    if summary then
        local x = 116
        for _, group in ipairs(groups) do
            local id, label, width, tip = unpack(group)
            local button, items = strip.buttons[id], summary[id]
            button:SetShown(#items > 0)
            if #items > 0 then
                button:ClearAllPoints()
                button:SetPoint("LEFT", x, 0)
                x = x + width + 6
                local text = #items .. " " .. label .. ((#items == 1 or id == "joined") and "" or "s")
                button.detail = tip
                if id == "events" then
                    local gig = items[1].gig
                    if #items == 1 then
                        local clock = ns.Clock(gig.at)
                        text = (ns.EVENT_KINDS[gig.kd] or "Event") .. " · " .. ns.FormatClock(clock.hour, clock.min)
                    end
                    button.detail = gig.ti .. "\n" .. ns.When(gig.at) .. " (" .. ns.TimeZoneLabel() .. ")"
                end
                button:SetText(text)
                button:SetSelected(id == "updates" and panel.updatesOnly)
            end
        end
    end
    local top = summary and -72 or -30
    if panel.listTop ~= top then
        panel.listTop = top
        panel.list:ClearAllPoints()
        panel.list:SetPoint("TOPLEFT", 0, top)
        panel.list:SetPoint("BOTTOMRIGHT", 0, 0)
    end
    panel.list:SetItems(panel.updatesOnly and summary.updates or feed, true)
end

UI.RegisterTab("news", "News", Build, Refresh)
