-- UI/TabBoard.lua: the Officer Board, for officers only (the last tab, shown
-- to Officer+ ranks): posts (for officers, or also sent to Guild News for
-- everyone), the welcome kit editor, and a list of the Initiates and how long
-- they've been in SDM, to review for promotion.
local _, ns = ...
local UI = ns.UI

local EXPIRY = { { 0, "Until removed" }, { 1, "1 day" }, { 3, "3 days" }, { 7, "1 week" }, { 14, "2 weeks" }, { 30, "1 month" } }

local AUDIENCE = {
    { false, "Officers only", "On this board" },
    { true, "Everyone", "Also in Guild News" },
}

-- post: one of our own to edit (public: it is in Guild News now), or nil for a new one.
local function EditPost(post, public)
    UI.Dialog(post and "Edit post" or "New post", {
        { key = "title", label = "Title", width = 330, max = ns.LIMITS.title, default = post and post.ti },
        { key = "body", label = "Message", kind = "multi", width = 350, height = 120, max = ns.LIMITS.body, default = post and post.b },
        { key = "public", label = "Who sees it", kind = "segment", width = 350, options = AUDIENCE, default = public == true },
        { key = "pin", label = "Pinned", kind = "check", text = "Pin to the top", default = post and post.pn },
        { key = "expire", label = "Show it for", kind = "choice", options = EXPIRY, default = 0 },
    }, function(values)
        return ns.Board.Save(post and post.id, values.title, values.body, values.pin, values.expire, values.public == true)
    end)
end

local function EditWelcome()
    local kit = ns.Board.WelcomeKit()
    UI.Dialog("Welcome kit", {
        { key = "text", label = "What new members see when they join", kind = "multi", width = 350, height = 140, max = ns.LIMITS.welcome, default = kit.text },
    }, function(values)
        return ns.Board.SetWelcomeKit(values.text)
    end)
end

local INITIATE_COLUMNS = {
    { key = "name", label = "Initiate", x = 4, w = 168 },
    { key = "level", label = "Level", x = 176, w = 40, justify = "RIGHT" },
    { key = "age", label = "Age (days)", x = 224, w = 70, justify = "RIGHT" },
    { label = "Invited by", x = 306, w = 150 },
    { key = "seen", label = "Last seen", x = 462, w = 90 },
}

local function SortInitiates(list, sort)
    local function Value(item)
        if sort.key == "level" then
            return item.level or 0
        elseif sort.key == "age" then
            return item.age or -1
        elseif sort.key == "seen" then
            return item.online and -1 or (ns.DaysSince(item.lo) or 9999)
        end
    end
    table.sort(list, function(a, b)
        local x, y = Value(a), Value(b)
        if x ~= y and x ~= nil then
            if sort.desc then
                return x > y
            end
            return x < y
        end
        if sort.key == "name" and sort.desc then
            return a.name > b.name
        end
        return a.name < b.name
    end)
end

local function Build(panel)
    local header = UI.Header(panel, "Officer Board")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "grey")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    panel.hint = hint

    -- officers: the posts, or the Initiates to review
    panel.view = "posts"
    panel.showPosts = UI.FlatButton(panel, "Posts", 64, 20, function()
        panel.view = "posts"
        UI.Refresh()
    end)
    panel.showPosts:SetPoint("LEFT", header, "RIGHT", 14, 0)
    panel.showInitiates = UI.FlatButton(panel, "Initiates", 100, 20, function()
        panel.view = "initiates"
        UI.Refresh()
    end)
    panel.showInitiates:SetPoint("LEFT", panel.showPosts, "RIGHT", 4, 0)

    panel.isort = { key = "age", desc = true }
    panel.icolumns = UI.ColumnHeaders(panel, INITIATE_COLUMNS, panel.isort, function(key)
        if panel.isort.key == key then
            panel.isort.desc = not panel.isort.desc
        else
            panel.isort.key, panel.isort.desc = key, key == "age" or key == "level"
        end
        panel.icolumns:Refresh()
        UI.Refresh()
    end)
    panel.icolumns:SetPoint("TOPLEFT", 0, -44)
    panel.icolumns:SetPoint("RIGHT", 0, 0)
    panel.initiates = UI.List(panel, 24, function(row)
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", INITIATE_COLUMNS[1].x, 0)
        row.name:SetWidth(INITIATE_COLUMNS[1].w)
        row.name:SetWordWrap(false)
        row.level = UI.Text(row, "GameFontHighlightSmall", "white", "RIGHT")
        row.level:SetPoint("LEFT", INITIATE_COLUMNS[2].x, 0)
        row.level:SetWidth(INITIATE_COLUMNS[2].w)
        row.age = UI.Text(row, "GameFontHighlight", "acid", "RIGHT")
        row.age:SetPoint("LEFT", INITIATE_COLUMNS[3].x, 0)
        row.age:SetWidth(INITIATE_COLUMNS[3].w)
        row.by = UI.Text(row, "GameFontHighlightSmall", "muted")
        row.by:SetPoint("LEFT", INITIATE_COLUMNS[4].x, 0)
        row.by:SetWidth(INITIATE_COLUMNS[4].w)
        row.by:SetWordWrap(false)
        row.seen = UI.Text(row, "GameFontHighlightSmall", "muted")
        row.seen:SetPoint("LEFT", INITIATE_COLUMNS[5].x, 0)
        row.seen:SetWidth(INITIATE_COLUMNS[5].w)
        row.whisper = UI.WhisperButton(row, 20)
        row.whisper:SetPoint("RIGHT", -4, 0)
        row:SetScript("OnClick", function(self)
            if UI.ShowMember then
                UI.ShowMember(self.item.guid)
            end
        end)
        -- what a click does, and what a "?" age means: in the tooltip
        row:SetScript("OnEnter", function(self)
            local item = self.item
            if not item then
                return
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(item.name or ns.NameOf(item.guid), 1, 1, 1)
            if not item.age then
                GameTooltip:AddLine("Join date unknown.", 0.8, 0.8, 0.8)
            end
            GameTooltip:AddLine(item.age and "Click to open their Roster profile." or "Click to set it on their Roster profile.", 0.72, 0.91, 0.36)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
    end, function(row, item)
        row.name:SetText(ns.ColoredName(item.guid) .. (item.altOf and ns.Paint("dim", " (alt)") or ""))
        row.level:SetText(item.level or "?")
        row.age:SetText(item.age and tostring(item.age) or ns.Paint("dim", "?"))
        row.by:SetText(item.inviter or ns.Paint("dim", "-"))
        local seen = ns.SeenText(item.online, item.lo, true)
        row.seen:SetText(item.online and ns.Paint("green", seen) or seen)
        row.whisper:SetName(item.name)
    end)
    panel.initiates:SetPoint("TOPLEFT", 0, -64)
    panel.initiates:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.initiates.emptyMessage = "No Initiates right now."

    panel.new = UI.Button(panel, "New post", 100, function()
        EditPost(nil)
    end)
    panel.new:SetPoint("TOPRIGHT", -4, 0)
    panel.kit = UI.Button(panel, "Welcome kit", 110, EditWelcome)
    panel.kit:SetPoint("RIGHT", panel.new, "LEFT", -6, 0)
    panel.preview = UI.Button(panel, "Preview welcome", 130, function()
        UI.ShowWelcome(nil)
    end)
    panel.preview:SetPoint("RIGHT", panel.kit, "LEFT", -6, 0)

    panel.list = UI.List(panel, 46, function(row)
        row.title = UI.Text(row, "GameFontNormal")
        row.title:SetPoint("TOPLEFT", 6, -6)
        row.title:SetPoint("RIGHT", -6, 0)
        row.title:SetWordWrap(false)
        -- second line: who and when on the left (cut short if it must be),
        -- and on the right whether the post is in Guild News
        row.line = CreateFrame("Frame", nil, row)
        row.line:SetPoint("TOPLEFT", 6, -23)
        row.line:SetPoint("TOPRIGHT", -6, -23)
        row.line:SetHeight(12)
        row.tag = UI.Text(row.line, "GameFontHighlightSmall", "acid", "RIGHT")
        row.tag:SetPoint("RIGHT")
        row.by = UI.Text(row.line, "GameFontHighlightSmall", "grey")
        row.by:SetPoint("LEFT")
        row.by:SetPoint("RIGHT", row.tag, "LEFT", -6, 0)
        row.by:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            panel.selected = self.item.key
            UI.Refresh()
        end)
    end, function(row, item)
        row.title:SetText((item.post.pn and ns.Paint("acid", "PINNED  ") or "") .. item.post.ti)
        row.by:SetText(("%s · %s"):format(ns.NameOf(item.author), ns.Ago(item.post.t) .. " ago"))
        row.tag:SetText(item.public and "Guild News" or "")
        UI.Shade(row, panel.selected == item.key)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -44)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    -- wide enough for "Name Surname · 29 Minutes ago" beside the Guild News mark
    panel.list:SetWidth(280)
    panel.list.emptyMessage = "Nothing on the board."

    local detail = UI.Panel(panel)
    detail:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 0)
    detail:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.detail = detail
    local scroll = CreateFrame("ScrollFrame", nil, detail, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -10)
    scroll:SetPoint("BOTTOMRIGHT", -30, 40)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(320, 10)
    scroll:SetScrollChild(body)
    detail.body = body
    detail.title = UI.Text(body, "GameFontNormalLarge", "white")
    detail.title:SetPoint("TOPLEFT")
    detail.title:SetWidth(320)
    detail.meta = UI.Text(body, "GameFontHighlightSmall", "grey")
    detail.meta:SetPoint("TOPLEFT", detail.title, "BOTTOMLEFT", 0, -4)
    detail.meta:SetSpacing(3)
    detail.text = UI.Text(body, "GameFontHighlight")
    detail.text:SetPoint("TOPLEFT", detail.meta, "BOTTOMLEFT", 0, -10)
    detail.text:SetWidth(320)
    detail.text:SetSpacing(3)
    detail.edit = UI.Button(detail, "Edit", 80)
    detail.edit:SetPoint("BOTTOMRIGHT", -10, 10)
    detail.remove = UI.Button(detail, "Remove", 80)
    detail.remove:SetPoint("RIGHT", detail.edit, "LEFT", -6, 0)
end

local function Refresh(panel)
    local officer = ns.IsOfficer()
    if not officer then
        panel.view = "posts"
    end
    local initiates = panel.view == "initiates"
    panel.showPosts:SetShown(officer)
    panel.showInitiates:SetShown(officer)
    panel.showPosts:SetSelected(not initiates)
    panel.showInitiates:SetSelected(initiates)
    panel.list:SetShown(not initiates)
    -- the reading pane only when there is a post to read
    panel.detail:SetShown(not initiates and #ns.Board.Posts() > 0)
    panel.initiates:SetShown(initiates)
    panel.icolumns:SetShown(initiates)
    if officer then
        local list = ns.Board.Initiates()
        panel.showInitiates:SetText(("Initiates (%d)"):format(#list))
        if initiates then
            SortInitiates(list, panel.isort)
            panel.icolumns:Refresh()
            panel.initiates:SetItems(list, true)
            panel.hint:SetText("")
            panel.new:Hide()
            panel.kit:Hide()
            panel.preview:Hide()
            return
        end
    end
    panel.hint:SetText("Only officers see this tab.")
    local posts = ns.Board.Posts()
    panel.list:SetItems(posts, true)
    panel.new:SetShown(officer)
    panel.kit:SetShown(officer)
    panel.preview:SetShown(officer)
    local selected
    for _, item in ipairs(posts) do
        if item.key == panel.selected then
            selected = item
        end
    end
    selected = selected or posts[1]
    panel.selected = selected and selected.key
    local detail = panel.detail
    if not selected then
        detail.title:SetText("")
        detail.meta:SetText("")
        detail.text:SetText("")
        detail.edit:Hide()
        detail.remove:Hide()
        return
    end
    local post = selected.post
    detail.title:SetText(post.ti)
    local expires = (post.ex or 0) > 0 and (" · until " .. ns.When(post.ex)) or ""
    local audience = selected.public and ns.Paint("acid", "In Guild News") or "Officers only"
    detail.meta:SetText(("%s · %s%s\n%s"):format(ns.ColoredName(selected.author), ns.When(post.t), expires, audience))
    detail.text:SetText(post.b)
    detail.body:SetHeight(detail.title:GetStringHeight() + detail.text:GetStringHeight() + 40)
    local mine = selected.author == ns.MyGUID()
    detail.edit:SetShown(mine)
    detail.remove:SetShown(mine)
    detail.edit:SetScript("OnClick", function()
        EditPost(post, selected.public)
    end)
    detail.remove:SetScript("OnClick", function()
        UI.Confirm("Remove this post?", function()
            ns.Board.Remove(post.id)
        end)
    end)
end

UI.RegisterTab("board", "Officer Board", Build, Refresh, { order = 1000, visible = function()
    return ns.IsOfficer()
end })
