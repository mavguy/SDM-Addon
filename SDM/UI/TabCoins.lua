-- UI/TabCoins.lua: Monkey Coins: standings (sortable, filterable), each
-- member's history with every undo kept visible, officer adjustments, and
-- what Monkey Coins are for.
local _, ns = ...
local UI = ns.UI
local Coins

local ABOUT = "Monkey Coins will be used to spend on future raid content when the raid is specified as a Monkey Coin raid. "
    .. "More ways to earn Monkey Coins will be coming in the near future, currently focused on recruitment. "
    .. "Note: Alts do not count towards Monkey Coins."

local COLUMNS = {
    { label = "#", x = 0, w = 22, justify = "RIGHT" },
    { key = "name", label = "Name", x = 28, w = 140 },
    { key = "rank", label = "Rank", x = 172, w = 90 },
    { key = "coins", label = "Coins", x = 266, w = 56, justify = "RIGHT" },
}

local function AdjustDialog(target)
    UI.Dialog("Add or remove Monkey Coins", {
        { key = "name", label = "Member", width = 220, default = target and ns.NameOf(target) },
        { key = "amount", label = "Coins (negative to remove)", kind = "number", width = 70, default = 5, hint = "whole numbers only" },
        { key = "reason", label = "Reason (everyone can see it)", width = 330, max = 80 },
    }, function(values)
        local guid = ns.FindMember(values.name or "")
        if not guid then
            return false, "Nobody in the guild by that name."
        end
        return Coins.Adjust(guid, values.amount, values.reason)
    end)
end

local function UndoDialog(entry)
    UI.Dialog("Undo this entry?", {
        { key = "reason", label = "Reason (required; everyone can see it)", width = 330, max = 80 },
    }, function(values)
        return Coins.Reverse(entry.id, values.reason)
    end)
end

local function Standings(panel)
    local filter, sort = panel.filter, panel.sort
    local text = strtrim(panel.searchText or ""):lower()
    local list = {}
    for _, item in ipairs(Coins.StandingRows()) do
        local member = ns.Members()[item.main]
        item.rank = member and member.ri or 99
        item.rankName = member and member.rk or (item.gone and "Left the guild" or "")
        local keep = true
        if filter.hideZero and item.coins == 0 then
            keep = false
        elseif filter.rank ~= -1 and item.rank ~= filter.rank then
            keep = false
        elseif text ~= "" and not item.name:lower():find(text, 1, true) then
            keep = false
        end
        if keep then
            list[#list + 1] = item
        end
    end
    local function Value(item)
        if sort.key == "name" then
            return item.name:lower()
        elseif sort.key == "rank" then
            return item.rank
        end
        return item.coins
    end
    for _, item in ipairs(list) do item.sortValue = Value(item) end
    table.sort(list, function(a, b)
        local va, vb = a.sortValue, b.sortValue
        if va ~= vb then
            if sort.desc then
                return va > vb
            end
            return va < vb
        end
        return a.name < b.name
    end)
    return list
end

local function RankOptions()
    local ranks, seen = {}, {}
    for _, member in pairs(ns.Members()) do
        -- alt ranks have no row of their own: their coins count for their mains
        if member.ri and not seen[member.ri] and ns.RankCanInvite(member.ri) and not ns.RankNameIsAlt(member.rk) then
            seen[member.ri] = true
            ranks[#ranks + 1] = { member.ri, member.rk or ("Rank " .. member.ri) }
        end
    end
    table.sort(ranks, function(a, b)
        return a[1] < b[1]
    end)
    table.insert(ranks, 1, { -1, "All ranks" })
    return ranks
end

local function EntryTooltip(row)
    local entry = row.item
    local ledger = Coins.Build()
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(Coins.Describe(entry), 1, 1, 1, true)
    local author = Coins.AuthorOf(entry)
    GameTooltip:AddLine(("%s%s"):format(ns.When(entry.t), author and (" · by " .. ns.NameOf(author)) or ""), 0.63, 0.65, 0.6)
    local undo = ledger.voided[entry.id]
    if undo then
        local by = Coins.AuthorOf(undo)
        GameTooltip:AddLine(("Undone %s%s"):format(ns.When(undo.t), by and (" by " .. ns.NameOf(by)) or ""), 0.88, 0.44, 0.37)
        GameTooltip:AddLine("Reason: " .. (undo.r or "none given"), 0.88, 0.44, 0.37, true)
    end
    GameTooltip:Show()
end

local function Build(panel)
    Coins = ns.Coins
    panel.sort = { key = "coins", desc = true }
    panel.filter = { hideZero = false, rank = -1 }

    local header = UI.Header(panel, "Monkey Coins")
    header:SetPoint("TOPLEFT", 4, -4)
    panel.adjust = UI.Button(panel, "Add / remove", 110, function()
        AdjustDialog(panel.selected)
    end)
    panel.adjust:SetPoint("TOPRIGHT", 0, 0)
    panel.raids = UI.Button(panel, "Raid bidding", 112, function() UI.OpenRaid() end)
    UI.Tip(panel.raids, "Monkey Coin raids", "Practice, bid on loot or review raid receipts.  /sdm dkp")
    panel.unlinked = UI.Text(panel, "GameFontHighlightSmall", "gold")
    panel.unlinked:SetPoint("LEFT", header, "RIGHT", 14, 0)
    panel.unlinked:SetPoint("RIGHT", panel.raids, "LEFT", -10, 0)
    panel.unlinked:SetWordWrap(false)

    panel.search = UI.Search(panel, 120, "Search names", function(text)
        panel.searchText = text
        UI.Refresh()
    end)
    panel.search:SetPoint("TOPLEFT", 6, -32)
    panel.rankFilter = UI.Choice(panel, 110, RankOptions(), function()
        return panel.filter.rank
    end, function(value)
        panel.filter.rank = value
        UI.Refresh()
    end)
    panel.rankFilter:SetPoint("LEFT", panel.search, "RIGHT", 8, 0)
    panel.hideZero = UI.Check(panel, "Hide 0", function()
        return panel.filter.hideZero
    end, function(value)
        panel.filter.hideZero = value
        UI.Refresh()
    end)
    panel.hideZero:SetPoint("LEFT", panel.rankFilter, "RIGHT", 6, 0)

    panel.columns = UI.ColumnHeaders(panel, COLUMNS, panel.sort, function(key)
        if panel.sort.key == key then
            panel.sort.desc = not panel.sort.desc
        else
            panel.sort.key, panel.sort.desc = key, key == "coins"
        end
        panel.columns:Refresh()
        UI.Refresh()
    end)
    panel.columns:SetPoint("TOPLEFT", 0, -60)
    panel.columns:SetWidth(340)

    panel.list = UI.List(panel, 22, function(row)
        row.cells = {}
        for i, column in ipairs(COLUMNS) do
            local cell = UI.Text(row, i == 2 and "GameFontHighlight" or "GameFontHighlightSmall", i == 4 and "acid" or "white", column.justify)
            cell:SetPoint("LEFT", column.x, 0)
            cell:SetWidth(column.w)
            cell:SetWordWrap(false)
            row.cells[i] = cell
        end
        row:SetScript("OnClick", function(self)
            panel.selected = self.item.main
            UI.Refresh()
        end)
    end, function(row, item, index)
        local c = row.cells
        c[1]:SetText(index)
        c[2]:SetText(item.gone and ns.Paint("dim", ns.NameOf(item.main)) or ns.ColoredName(item.main))
        c[3]:SetText(item.rankName)
        c[4]:SetText(item.coins)
        UI.Shade(row, panel.selected == item.main)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -78)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    panel.list:SetWidth(340)
    panel.list.emptyMessage = "Nobody matches these filters."

    local d = UI.Panel(panel)
    d:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 50)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.detail = d
    d.title = UI.Text(d, "GameFontNormalLarge")
    d.title:SetPoint("TOPLEFT", 10, -10)
    d.balance = UI.Text(d, "GameFontNormalLarge", "acid", "RIGHT")
    d.balance:SetPoint("TOPRIGHT", -10, -10)
    d.history = UI.List(d, 34, function(row)
        row.amount = UI.Text(row, "GameFontNormal", "acid", "RIGHT")
        row.amount:SetPoint("LEFT", 0, 0)
        row.amount:SetWidth(40)
        row.text = UI.Text(row, "GameFontHighlightSmall", "white")
        row.text:SetPoint("TOPLEFT", 48, -3)
        row.text:SetPoint("RIGHT", -60, 0)
        row.text:SetWordWrap(false)
        row.meta = UI.Text(row, "GameFontHighlightSmall", "muted")
        row.meta:SetPoint("TOPLEFT", row.text, "BOTTOMLEFT", 0, -2)
        row.meta:SetPoint("RIGHT", -60, 0)
        row.meta:SetWordWrap(false)
        row.undo = UI.Button(row, "Undo", 52)
        row.undo:SetHeight(18)
        row.undo:SetPoint("RIGHT", -2, 0)
        row:SetScript("OnEnter", EntryTooltip)
        row:SetScript("OnLeave", GameTooltip_Hide)
    end, function(row, entry)
        local ledger = Coins.Build()
        local undo = ledger.voided[entry.id]
        local isUndo = entry.k == Coins.KIND.reversal
        local amount = isUndo and "" or ((entry.a > 0 and "+" or "") .. entry.a)
        row.amount:SetText(undo and ns.Paint("dim", amount) or amount)
        row.text:SetText(undo and ns.Paint("dim", Coins.Describe(entry)) or (isUndo and ns.Paint("red", Coins.Describe(entry)) or Coins.Describe(entry)))
        local author = Coins.AuthorOf(entry)
        local meta = ("%s%s"):format(ns.When(entry.t), author and (" · by " .. ns.NameOf(author)) or "")
        if undo then
            local by = Coins.AuthorOf(undo)
            meta = meta .. ns.Paint("red", (" · undone%s: %s"):format(by and (" by " .. ns.NameOf(by)) or "", undo.r or "no reason"))
        end
        row.meta:SetText(meta)
        row.undo:SetShown(ns.IsOfficer() and not undo and not isUndo and entry.k ~= Coins.KIND.opening
            and LibGuildSync.Now() - entry.t <= Coins.UNDO_DAYS * ns.DAY)
        row.undo:SetScript("OnClick", function()
            UndoDialog(entry)
        end)
    end)
    d.history:SetPoint("TOPLEFT", 8, -40)
    d.history:SetPoint("BOTTOMRIGHT", -8, 92)
    d.history.emptyMessage = "No Monkey Coins yet."
    local line = UI.Line(d)
    line:SetPoint("BOTTOMLEFT", 8, 84)
    line:SetPoint("BOTTOMRIGHT", -8, 84)
    d.about = UI.Text(d, "GameFontHighlightSmall", "muted")
    d.about:SetPoint("BOTTOMLEFT", 10, 10)
    d.about:SetPoint("RIGHT", -10, 0)
    d.about:SetSpacing(2)
    d.about:SetText(ABOUT)
end

local function Refresh(panel)
    panel.rankFilter:SetOptions(RankOptions())
    panel.list:SetItems(Standings(panel), true)
    panel.adjust:SetShown(ns.IsOfficer())
    panel.raids:ClearAllPoints()
    panel.raids:SetPoint("TOPRIGHT", ns.IsOfficer() and -118 or 0, 0)
    local unlinked = ns.IsOfficer() and Coins.UnlinkedAlts() or {}
    panel.unlinked:SetText(#unlinked > 0 and ("%d in an alt rank not linked to a main: link them in the Roster"):format(#unlinked) or "")
    if not panel.selected then
        panel.selected = ns.MainOf(ns.MyGUID())
    end
    local main = panel.selected
    local d = panel.detail
    local ledger = Coins.Build()
    d.title:SetText(main and ns.ColoredName(main) or "")
    d.balance:SetText(main and ns.CoinsText(ledger.balances[main] or 0) or "")
    d.history:SetItems(main and ledger.history[main] or {}, true)
end

UI.RegisterTab("coins", "Monkey Coins", Build, Refresh)
