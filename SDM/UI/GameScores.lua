-- Monkeying Around. All games use the same 352 x 438 side panel and
-- five-row, scrollable standings. Each owns its period, results and offset.
local _, ns = ...
local UI = ns.UI

function UI.GameLine(side, y)
    local line = UI.Line(side)
    line:SetPoint("TOPLEFT", 9, -y)
    line:SetPoint("TOPRIGHT", -9, -y)
end

function UI.GameSide(parent, title)
    local side = UI.Panel(parent)
    side:SetPoint("TOPLEFT", 364, 0)
    side:SetPoint("BOTTOMRIGHT")
    side.banner = side:CreateTexture(nil, "ARTWORK")
    side.banner:SetTexture(ns.MEDIA .. title)
    side.banner:SetPoint("TOPLEFT", 1, -1)
    side.banner:SetPoint("TOPRIGHT", -1, -1)
    side.banner:SetHeight(89)
    UI.GameLine(side, 126)
    side.help = UI.FlatButton(side, "?", 30, 26)
    side.help:SetPoint("TOPRIGHT", -9, -96)
    return side
end

local function Result(item, period, units)
    if item.wpm then return ("%.1f WPM"):format(item.wpm) end
    if item.w then return ("%d W  ·  %d L"):format(item.w,item.l) end
    if item.score then
        return ("%.0f"):format(item.score) .. (units and " pts" or "")
    end
    local tries = item.n == 1 and "1 try" or (item.n .. " tries")
    if period == "day" then return tries end
    local wins = item.wins == 1 and "1 win" or (item.wins .. " wins")
    return wins .. " · " .. tries
end

local function MakeRow(row)
    row.place = UI.Text(row, "GameFontNormal", "gold", "RIGHT")
    row.place:SetPoint("LEFT", 0, 0)
    row.place:SetWidth(29)
    row.points = UI.Text(row, "GameFontHighlight", "white", "RIGHT")
    row.points:SetPoint("RIGHT", -3, 0)
    row.points:SetWordWrap(false)
    row.name = UI.Text(row)
    row.name:SetPoint("LEFT", 37, 0)
    row.name:SetPoint("RIGHT", row.points, "LEFT", -9, 0)
    if row.name.SetNonSpaceWrap then row.name:SetNonSpaceWrap(true) end
    if row.name.SetMaxLines then row.name:SetMaxLines(2) end
    UI.Tip(row, function(self) return ns.NameOf(self.item.person) end, function(self)
        if self.item.wpm then
            local item = self.item
            return ("%.1f WPM  ·  %d%% accuracy\n%.2fs  ·  %s"):format(item.wpm,
                ns.Punch.Accuracy(ns.Punch.LENGTH,item.errors), item.ms/1000, date("!%b %d",item.d*ns.DAY))
        end
        if self.item.score then
            return ("%.0f points\nBest finish across linked characters. Ties share a place."):format(self.item.score)
        end
        return self.points:GetText()
    end)
end

local function DrawRow(row, item, index, panel)
    local rank = item.place or index
    row.place:SetText(rank <= 5 and rank or ns.Paint("muted", tostring(rank)))
    local points = Result(item, panel.period)
    row.points:SetFontObject(#points > 9 and "GameFontHighlightSmall" or "GameFontHighlight")
    row.points:SetText(points)
    -- The value gets its natural width first. Wide surnames can use the
    -- smaller two-line style. A recycled row always starts at normal size.
    row.name:SetText(ns.ColoredName(item.person))
    row.name:SetWordWrap(false)
    row.name:SetFontObject("GameFontHighlight")
    if row.name.IsTruncated and row.name:IsTruncated() then row.name:SetFontObject("GameFontHighlightSmall") end
    row.name:SetWordWrap(true)
    UI.Shade(row, item == panel.mine)
end

local periods = {
    { "day", "Daily", "Today on the realm" },
    { "week", "Weekly", "Since Monday" },
    { "month", "Monthly", "Since the first of the month" },
}

function UI.GameScores(panel, side, refresh, tip, empty, heading)
    UI.GameLine(side, 248)
    local title = UI.Text(side, "GameFontNormal", "gold")
    title:SetPoint("TOPLEFT", 10, -253)
    title:SetText(heading or "High scores")
    panel.place = UI.Text(side, "GameFontHighlightSmall", "acid", "RIGHT")
    panel.place:SetPoint("TOPRIGHT", -10, -254)
    panel.period, panel.periods = "day", {}
    for i, spec in ipairs(periods) do
        local id, label, range = unpack(spec)
        local button = UI.FlatButton(side, label, 108, 22, function()
            panel.period = id
            for key, other in pairs(panel.periods) do other:SetSelected(key == id) end
            refresh(panel)
        end)
        button:SetPoint("TOPLEFT", 9 + (i - 1) * 113, -270)
        button:SetSelected(id == panel.period)
        panel.periods[id] = button
        UI.Tip(button, range, tip(id))
    end
    panel.list = UI.List(side, 27, MakeRow, function(row, item, index)
        DrawRow(row, item, index, panel)
    end)
    panel.list:SetPoint("TOPLEFT", 7, -296)
    panel.list:SetPoint("BOTTOMRIGHT", -7, 6)
    panel.list.emptyMessage = empty
end

-- Do this only when the active standings change. Keep the local result
-- visible in the heading even when its row has scrolled offscreen.
function UI.ShowGameScores(panel, rows, mine, rank, keep)
    panel.mine = mine
    panel.place:SetText(mine and ("You  #" .. rank .. "  ·  " .. Result(mine, panel.period, true)) or "")
    panel.list:SetItems(rows, keep)
end
