-- UI/TabGames.lua: the Monkeying Around tab: the day's game on the left, the
-- daily, weekly and monthly standings on the right.
--
-- The game (Games.lua): six rows of five tiles. A row fills as you type in
-- the box under them; Enter or Guess plays it, and its tiles take their
-- colours: in place, elsewhere, not there. The letters under the box keep
-- what the tries have told so far. After six misses the day's letters show
-- where the box was.
--
-- Few words on purpose: the board, a box and a button say how it is played.
-- The game picker keeps the word grid and its draft when changing games.
-- GoingBananas.lua builds the arcade once, on first use.
local _, ns = ...
local UI = ns.UI
local C = ns.COLORS
local Games

local TILE, GAP = 46, 6
local SIDE = 366 -- leaves room for a full Forever name above the score

-- A tile by its mark (2 in place, 1 elsewhere, 0 not there): its fill, the
-- fill's strength, its border and its letter. The two bright fills carry a
-- dark letter (bone-white on them is hard to read); a letter that isn't there
-- goes dark and quiet.
local LOOK = {
    [2] = { C.acid, 0.85, C.acid, C.bg },
    [1] = { C.gold, 0.85, C.gold, C.bg },
    [0] = { C.line, 0.95, C.line, C.muted },
}

local function Paint(tile, letter, mark, typing)
    tile.letter:SetText(letter or "")
    local look = mark and LOOK[mark]
    if look then
        tile:SetBackdropColor(look[1][1], look[1][2], look[1][3], look[2])
        tile:SetBackdropBorderColor(look[3][1], look[3][2], look[3][3], 1)
    else
        local border = typing and C.muted or C.line
        tile:SetBackdropColor(C.bg[1], C.bg[2], C.bg[3], 0.97)
        tile:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    end
    local color = look and look[4] or C.white
    tile.letter:SetTextColor(color[1], color[2], color[3])
    tile.mark = mark
end

-- "A B C ...": each letter in the colour of what is known of it.
local KEY_COLOR = { [2] = "acid", [1] = "gold", [0] = "dim" }
local function Keys(known, from, to)
    local parts = {}
    for code = from, to do
        local letter = string.char(code)
        parts[#parts + 1] = ns.Paint(KEY_COLOR[known[letter]] or "white", letter)
    end
    return table.concat(parts, " ")
end

local function Refresh(panel)
    -- The first build can happen while the parent window is already visible.
    if not panel.clock then panel.clock = C_Timer.NewTicker(5, panel.checkDay) end
    if panel.selected == "fruit" then
        panel.showFruit, panel.selected = true, nil
    end
    local arcade = panel.showFruit == true
    panel.pickFruit:SetSelected(arcade)
    panel.pickWord:SetSelected(not arcade)
    panel.word:SetShown(not arcade)
    panel.side:SetShown(not arcade)
    if arcade then
        if panel.box:HasFocus() then panel.box:ClearFocus() end
        if not panel.fruit then panel.fruit = UI.BuildFruit(panel) end
        panel.fruit:Show()
        UI.RefreshFruit(panel.fruit)
        return
    elseif panel.fruit and panel.fruit:IsShown() then
        UI.PauseFruit(panel.fruit)
        panel.fruit:Hide()
    end
    local state = Games.State()
    if panel.lastDay and panel.lastDay ~= state.d and panel.box:GetText() ~= "" then
        panel.box:SetText("")
    end
    local reason = Games.LockReason(state)
    panel.reason = reason
    local over = reason ~= nil or state.won or #state.g >= Games.TRIES
    local rows = Games.Rows(state)
    local typed = over and "" or Games.Clean(panel.box:GetText())
    for r = 1, Games.TRIES do
        local row = rows[r]
        for c = 1, Games.LETTERS do
            local tile = panel.tiles[r][c]
            if row then
                Paint(tile, row.try:sub(c, c), row.marks[c])
            elseif r == #rows + 1 and c <= #typed then
                Paint(tile, typed:sub(c, c), nil, true)
            else
                Paint(tile, "", nil)
            end
        end
    end
    panel.box:SetShown(not over)
    panel.guess:SetShown(not over)
    panel.guess:SetEnabled(#typed == Games.LETTERS)
    if panel.answer.SetFontObject then
        panel.answer:SetFontObject(reason and "GameFontHighlight" or "GameFontNormalLarge")
    end
    panel.answer:SetText(reason or (over and not state.won and Games.Reveal(state) or ""))
    local known = Games.Letters(state)
    panel.keys:SetText(Keys(known, 65, 77) .. "\n" .. Keys(known, 78, 90))
    local board = Games.Board(nil, state.d, panel.period)
    if board ~= panel.list.items then
        local start = Games.PeriodStart(panel.period, state.d)
        local last = date("!%b %d", state.d * ns.DAY)
        local range = start == state.d and last or (date("!%b %d", start * ns.DAY) .. " - " .. last)
        panel.range:SetText(range .. " · Realm time")
        panel.list:SetItems(board, panel.lastPeriod == panel.period and panel.lastDay == state.d)
        panel.lastPeriod, panel.lastDay = panel.period, state.d
    end
end

local function Build(panel)
    Games = ns.Games

    local header = UI.Header(panel, "Monkeying Around")
    header:SetPoint("TOPLEFT", 4, -2)

    panel.pickFruit = UI.FlatButton(panel, "Going Bananas", 132, 24, function()
        panel.showFruit = true
        Refresh(panel)
    end)
    panel.pickFruit:SetPoint("TOPRIGHT", 0, 0)
    UI.Tip(panel.pickFruit, "Going Bananas", "Drop fruit. Merge pairs. Shake the basket.")
    panel.pickWord = UI.FlatButton(panel, "Daily Word", 115, 24, function()
        panel.showFruit = false
        Refresh(panel)
    end)
    panel.pickWord:SetPoint("RIGHT", panel.pickFruit, "LEFT", -5, 0)
    UI.Tip(panel.pickWord, "Daily Word", "Five letters. Six tries. One word each day.")

    -- the game: centred in what the leaderboard leaves
    local game = CreateFrame("Frame", nil, panel)
    panel.word = game
    game:SetPoint("TOPLEFT", 0, -30)
    game:SetPoint("BOTTOMRIGHT", -(SIDE + 8), 0)
    local width = Games.LETTERS * TILE + (Games.LETTERS - 1) * GAP
    local height = Games.TRIES * TILE + (Games.TRIES - 1) * GAP
    local board = CreateFrame("Button", nil, game)
    board:SetSize(width, height)
    board:SetPoint("TOP", 0, -22)
    local title = UI.Eyebrow(game, "Daily Word")
    title:SetPoint("BOTTOMLEFT", board, "TOPLEFT", 0, 6)
    panel.title = title

    panel.tiles = {}
    for r = 1, Games.TRIES do
        panel.tiles[r] = {}
        for c = 1, Games.LETTERS do
            local tile = CreateFrame("Frame", nil, board, "BackdropTemplate")
            UI.Backdrop(tile, C.bg, C.line)
            tile:SetSize(TILE, TILE)
            tile:SetPoint("TOPLEFT", (c - 1) * (TILE + GAP), -(r - 1) * (TILE + GAP))
            tile.letter = UI.Text(tile, "GameFontNormalHuge", "white", "CENTER")
            tile.letter:SetPoint("CENTER", 0, 0)
            panel.tiles[r][c] = tile
        end
    end

    local box = UI.Input(game, 96, Games.LETTERS)
    box:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 44, -14)
    panel.box = box
    local function Play()
        if panel.lastDay ~= ns.Daily.Today() or Games.Try(box:GetText()) then
            box:SetText("")
        end
        UI.Refresh()
        -- on with the next try (a click on Guess took the cursor out of the box)
        if Games.Over(Games.State()) then
            box:ClearFocus()
        else
            box:SetFocus()
        end
    end
    panel.guess = UI.Button(game, "Guess", 70, Play)
    panel.guess:SetPoint("LEFT", box, "RIGHT", 8, 0)
    box:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        local clean = Games.Clean(text)
        if text ~= clean then
            self:SetText(clean) -- comes back here with the clean text
            return
        end
        Refresh(panel)
    end)
    box:SetScript("OnEnterPressed", Play)
    -- a click on the tiles puts the cursor in the box
    board:SetScript("OnClick", function()
        if box:IsShown() then
            box:SetFocus()
        end
    end)
    -- after six misses: the day's letters, where the box was
    panel.answer = UI.Text(game, "GameFontNormalLarge", "gold", "CENTER")
    panel.answer:SetPoint("TOP", board, "BOTTOM", 0, -16)
    panel.answer:SetWidth(320)
    -- the alphabet, each letter in the colour of what the tries have told
    panel.keys = UI.Text(game, "GameFontNormalLarge", "white", "CENTER")
    panel.keys:SetPoint("TOP", board, "BOTTOM", 0, -50)
    panel.keys:SetSpacing(6)

    -- Leaderboards share the same rows and never interrupt a guess.
    local side = UI.Panel(panel)
    side:SetPoint("TOPRIGHT", 0, -44)
    side:SetPoint("BOTTOMRIGHT", 0, 0)
    side:SetWidth(SIDE)
    panel.side = side
    panel.period, panel.periods = "day", {}
    for i, spec in ipairs({
        { "day", "Daily", "Fewest tries, then earliest win." },
        { "week", "Weekly", "Since Monday" },
        { "month", "Monthly", "Since the first of the month" },
    }) do
        local id, label, tip = unpack(spec)
        local width = math.floor((SIDE - 30) / 3)
        local button = UI.FlatButton(side, label, width, 24, function()
            panel.period = id
            for key, other in pairs(panel.periods) do
                other:SetSelected(key == id)
            end
            Refresh(panel)
        end)
        panel.periods[id] = button
        button:SetPoint("TOPLEFT", 10 + (i - 1) * (width + 5), -10)
        button:SetSelected(id == panel.period)
        button:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tip)
            if id ~= "day" then
                GameTooltip:AddLine("Most wins, then fewest total tries, then earliest finish.", nil, nil, nil, true)
            end
            GameTooltip:AddLine("One game a day across linked accounts. Scores use your main's name.", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave", GameTooltip_Hide)
    end
    panel.range = UI.Text(side, "GameFontHighlightSmall", "muted", "CENTER")
    panel.range:SetPoint("TOP", 0, -40)
    panel.list = UI.List(side, 42, function(row)
        row.place = UI.Text(row, "GameFontHighlightSmall", "muted", "RIGHT")
        row.place:SetPoint("LEFT", 2, 0)
        row.place:SetWidth(28)
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 38, -4)
        row.name:SetPoint("TOPRIGHT", -4, -4)
        if row.name.SetMaxLines then row.name:SetMaxLines(2) end
        if row.name.SetNonSpaceWrap then row.name:SetNonSpaceWrap(true) end
        row.tries = UI.Text(row, "GameFontHighlightSmall", "muted")
        row.tries:SetPoint("BOTTOMLEFT", 38, 3)
        row.tries:SetPoint("BOTTOMRIGHT", -4, 3)
        row.tries:SetWordWrap(false)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(ns.NameOf(self.item.person), 1, 1, 1, 1, true)
            GameTooltip:AddLine(self.tries:GetText())
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
    end, function(row, entry, index)
        row.place:SetText(index)
        -- Try the full-size font first, even on a recycled row. Very wide
        -- first names and surnames can use both lines above the score.
        row.name:SetText(ns.ColoredName(entry.person))
        if row.name.IsTruncated then
            row.name:SetWordWrap(false)
            row.name:SetFontObject("GameFontHighlight")
            if row.name:IsTruncated() then row.name:SetFontObject("GameFontHighlightSmall") end
        end
        row.name:SetWordWrap(true)
        local tries = entry.n == 1 and "1 try" or (entry.n .. " tries")
        local wins = entry.wins == 1 and "1 win" or (entry.wins .. " wins")
        row.tries:SetText(panel.period == "day" and tries or (wins .. " · " .. tries))
        local me = ns.MyGUID()
        UI.Shade(row, me ~= nil and entry.person == (ns.MainOf(me) or me))
    end)
    panel.list:SetPoint("TOPLEFT", 6, -60)
    panel.list:SetPoint("BOTTOMRIGHT", -6, 6)
    panel.list.emptyMessage = "Nobody yet."
    panel.checkDay = function()
        if not panel:IsVisible() or not UI.IsOpen() then return end
        if panel.showFruit then
            UI.CheckFruit(panel.fruit)
        elseif panel.lastDay ~= ns.Daily.Today() or panel.reason ~= Games.LockReason(Games.State()) then
            Refresh(panel)
        end
    end
    panel:SetScript("OnHide", function()
        if panel.fruit then UI.PauseFruit(panel.fruit) end
        if panel.clock then panel.clock:Cancel() end
        panel.clock = nil
    end)
end

UI.RegisterTab("games", "Monkeying Around", Build, Refresh, { order = 75 })
