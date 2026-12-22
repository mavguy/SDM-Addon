-- Monkeying Around. Build the extra games on first use. Preserve each
-- game's state and release keyboard focus when the player switches tabs.
local _, ns = ...
local UI, Games, C = ns.UI, ns.Games, ns.COLORS
local WORD_TITLE = "Monkey Word"
local TILE, STEP = 46, 50
local SHEET = ns.MEDIA .. "WordTiles"
local EMPTY, NEXT, DRAFT, ABSENT, MOVED, EXACT, UNUSED, BOOK = 0, 1, 2, 3, 4, 5, 6, 7
local colors = {
    [ABSENT] = C.muted, [MOVED] = C.bg, [EXACT] = C.bg,
}

-- The board, keyboard and key to the colours use one texture. Letters are
-- real font strings, so the board has no per-letter textures or font files.
local function Face(parent, size, width)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetTexture(SHEET)
    tex:SetSize(width or size, size)
    return tex
end

local function Cell(tex, style)
    local x, y = style % 4, math.floor(style / 4)
    tex:SetTexCoord(x / 4, (x + 1) / 4, y / 2, (y + 1) / 2)
end

local function Paint(tile, letter, mark, style)
    style = mark and ABSENT + mark or style
    if tile.style ~= style then
        Cell(tile.face, style)
        local color = colors[style] or C.white
        tile.letter:SetTextColor(color[1], color[2], color[3])
        tile.style, tile.mark = style, mark
    end
    if tile.value ~= letter then
        tile.value = letter
        tile.letter:SetText(letter)
    end
end

local function Standings(panel, day)
    local board = Games.Board(nil, day, panel.period)
    if board == panel.list.items then return end
    local start = Games.PeriodStart(panel.period, day)
    local last = date("!%b %d", day * ns.DAY)
    local range = start == day and last or (date("!%b %d", start * ns.DAY) .. " - " .. last)
    panel.range:SetText(range .. " · Realm time")
    local me = ns.MyGUID()
    local main = me and (ns.MainOf(me) or me)
    local mine, rank
    for i, entry in ipairs(board) do
        if entry.person == main then mine, rank = entry, i break end
    end
    local keep = panel.lastPeriod == panel.period and panel.lastDay == day
    UI.ShowGameScores(panel, board, mine, rank, keep)
    panel.lastPeriod, panel.lastDay = panel.period, day
end

-- During typing only the active row and the input buttons can change.
-- Never resolve guild standings or re-mark completed guesses on a keystroke.
local function Draft(panel)
    local typed = panel.activeRow and panel.box:GetText() or ""
    local full = #typed == Games.LETTERS
    local ready = full and panel.reason == nil
    if panel.activeRow then
        for i, tile in ipairs(panel.activeRow) do
            Paint(tile, typed:sub(i,i), nil, i <= #typed and DRAFT or NEXT)
        end
    end
    panel.hint:SetShown(#typed == 0 and not panel.box:HasFocus())
    panel.guess:SetEnabled(ready)
    panel.guess:SetSelected(ready)
    panel.erase:SetEnabled(#typed > 0)
    local enabled = panel.activeRow ~= nil and not full
    if panel.canType ~= enabled then
        panel.canType = enabled
        for _, key in pairs(panel.keys) do key:SetEnabled(enabled) end
    end
end

local function Refresh(panel)
    if not panel.clock then panel.clock = C_Timer.NewTicker(5, panel.checkDay) end
    if panel.selected == "fruit" or panel.selected == "keg" or panel.selected == "punch" then
        panel.showFruit, panel.showKeg = panel.selected == "fruit", panel.selected == "keg"
        panel.showPunch, panel.selected = panel.selected == "punch", nil
    end
    local arcade, keg, punch = panel.showFruit == true, panel.showKeg == true, panel.showPunch == true
    local word = not arcade and not keg and not punch
    panel.pickFruit:SetSelected(arcade)
    if panel.pickKeg then panel.pickKeg:SetSelected(keg) end
    if panel.pickPunch then panel.pickPunch:SetSelected(punch) end
    panel.pickWord:SetSelected(word)
    if not word and panel.box:HasFocus() then panel.box:ClearFocus() end
    panel.word:SetShown(word)
    if not punch and panel.punch and panel.punch:IsShown() then
        UI.HidePunch(panel.punch)
        panel.punch:Hide()
    end
    if not arcade and panel.fruit and panel.fruit:IsShown() then
        UI.PauseFruit(panel.fruit)
        panel.fruit:Hide()
    end
    if not keg and panel.keg and panel.keg:IsShown() then
        UI.PauseKeg(panel.keg)
        panel.keg:Hide()
    end
    if arcade then
        if not panel.fruit then panel.fruit = UI.BuildFruit(panel) end
        panel.fruit:Show()
        UI.RefreshFruit(panel.fruit)
        return
    elseif keg then
        if not panel.keg then panel.keg = UI.BuildKeg(panel) end
        panel.keg:Show()
        UI.RefreshKeg(panel.keg)
        return
    elseif punch then
        if not panel.punch then panel.punch = UI.BuildPunch(panel) end
        panel.punch:Show()
        UI.RefreshPunch(panel.punch)
        return
    end

    local state = Games.State()
    local reason, waiting = Games.LockReason(state)
    local tries = #state.g
    local over = state.won or tries >= Games.TRIES or (reason ~= nil and not waiting)
    panel.reason, panel.activeRow = reason, nil
    -- Keep a private draft across sync and game switches, never across days.
    if panel.lastDay and panel.lastDay ~= state.d and panel.box:GetText() ~= "" then
        panel.box:SetText("")
    end
    if over and panel.box:HasFocus() then panel.box:ClearFocus() end
    if not over then panel.activeRow = panel.tiles[tries + 1] end
    local rows = Games.Rows(state)
    for r, tiles in ipairs(panel.tiles) do
        if tiles ~= panel.activeRow then
            local row = rows[r]
            for i, tile in ipairs(tiles) do
                Paint(tile, row and row.try:sub(i,i) or "", row and row.marks[i], EMPTY)
            end
        end
    end
    local known = Games.Letters(state, rows)
    for letter, key in pairs(panel.keys) do Paint(key, letter, known[letter], UNUSED) end
    panel.box:SetShown(not over)
    panel.guess:SetShown(not over)
    panel.result:SetShown(over)
    panel.range:SetShown(not waiting)
    panel.wait:SetShown(waiting == true)
    if waiting then panel.wait:SetText(reason) end
    panel.count:SetText(over and reason and "" or (tries .. " / " .. Games.TRIES .. " tries"))
    panel.answer:SetFontObject(reason and "GameFontHighlight" or "GameFontNormalLarge")
    if state.won then
        panel.answer:SetText("Solved in " .. tries .. (tries == 1 and " try!" or " tries!"))
    else
        panel.answer:SetText(over and (reason or Games.Reveal(state)) or "")
    end
    Draft(panel)
    Standings(panel, state.d)
end

local function BuildBoard(panel, game)
    local board = CreateFrame("Button", nil, game)
    board:SetPoint("TOPLEFT")
    board:SetSize(356, 394)
    local wood = board:CreateTexture(nil, "BACKGROUND")
    wood:SetTexture(ns.MEDIA .. "WordBoard")
    wood:SetAllPoints()
    panel.tablet = wood
    panel.tiles = {}
    for r = 1, Games.TRIES do
        panel.tiles[r] = {}
        for c = 1, Games.LETTERS do
            local tile = { face = Face(board, TILE), letter = UI.Text(board, "GameFontNormalHuge", "white", "CENTER") }
            tile.face:SetPoint("TOPLEFT", 55 + (c - 1) * STEP, -43 - (r - 1) * STEP)
            tile.letter:SetPoint("CENTER", tile.face, "CENTER", 0, 1)
            panel.tiles[r][c] = tile
        end
    end
    board:SetScript("OnClick", function()
        if panel.box:IsShown() then panel.box:SetFocus() end
    end)
end

local function BuildEntry(panel, game)
    local box = CreateFrame("EditBox", nil, game, "BackdropTemplate")
    UI.Backdrop(box, C.surface, C.gold)
    box:EnableMouse(true)
    box:SetSize(240, 36)
    box:SetPoint("BOTTOMLEFT")
    box:SetText("")
    box:SetAutoFocus(false)
    box:SetMaxLetters(Games.LETTERS)
    box:SetTextInsets(12, 12, 0, 0)
    box:SetFontObject("GameFontHighlightLarge")
    panel.box = box
    panel.hint = UI.Text(box, "GameFontHighlight", "gold")
    panel.hint:SetPoint("LEFT", 12, 0)
    panel.hint:SetText("Click here to type 5 letters")

    local function Play()
        -- Enter must respect the same lock as the Guess button. A draft
        -- never submits itself when a pending guild check completes.
        if panel.lastDay ~= ns.Daily.Today() then
            box:SetText("")
        elseif panel.guess:IsEnabled() and Games.Try(box:GetText()) then
            box:SetText("")
        end
        UI.Refresh()
        if box:IsShown() and panel.word:IsShown() then box:SetFocus() else box:ClearFocus() end
    end
    panel.guess = UI.FlatButton(game, "Guess", 108, 36, Play)
    panel.guess:SetPoint("LEFT", box, "RIGHT", 8, 0)
    box:SetScript("OnEnterPressed", Play)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self)
        panel.hint:Hide()
        self:SetBackdropBorderColor(C.acid[1], C.acid[2], C.acid[3], 1)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        panel.hint:SetShown(self:GetText() == "")
        self:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
    end)
    box:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        local clean = Games.Clean(text)
        if text ~= clean then self:SetText(clean) return end
        if panel.activeRow and panel.lastDay ~= ns.Daily.Today() then Refresh(panel) return end
        Draft(panel)
    end)
    local result = UI.Panel(game, C.surface, C.bronze)
    result:SetSize(356, 36)
    result:SetPoint("BOTTOMLEFT")
    panel.result = result
    panel.answer = UI.Text(result, "GameFontNormalLarge", "gold", "CENTER")
    panel.answer:SetPoint("CENTER")
    panel.answer:SetWidth(340)
end

local function BuildKeyboard(panel, side)
    local function Edit(key)
        if not panel.activeRow or not panel.word:IsShown() then return end
        local box = panel.box
        local text = box:GetText()
        local pos = math.min(box:GetCursorPosition(), #text)
        if key.char then
            if #text >= Games.LETTERS then return end
            box:SetText(text:sub(1,pos) .. key.char .. text:sub(pos+1))
            pos = pos + 1
        else
            if pos == 0 then return end
            box:SetText(text:sub(1,pos-1) .. text:sub(pos+1))
            pos = pos - 1
        end
        if box:IsShown() then
            box:SetFocus()
            box:SetCursorPosition(math.min(pos, #box:GetText()))
        end
    end

    panel.keys = {}
    for r, letters in ipairs({ "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM" }) do
        local left, top = r == 1 and 13 or 29, -132 - (r-1) * 29
        for i = 1, #letters do
            local key = CreateFrame("Button", nil, side)
            key:SetSize(30, 26)
            key:SetPoint("TOPLEFT", left + (i-1)*33, top)
            key.char = letters:sub(i,i)
            key.face = Face(key, 26, 30)
            key.face:SetPoint("CENTER")
            key.letter = UI.Text(key, "GameFontHighlight", "white", "CENTER")
            key.letter:SetPoint("CENTER", 0, 1)
            local hover = key:CreateTexture(nil, "HIGHLIGHT")
            hover:SetTexture(UI.WHITE)
            hover:SetVertexColor(1, 0.93, 0.7, 0.18)
            hover:SetAllPoints()
            key:SetScript("OnClick", Edit)
            panel.keys[key.char] = key
        end
    end
    panel.erase = UI.FlatButton(side, "Erase", 63, 26, Edit)
    panel.erase:SetPoint("TOPLEFT", 260, -190)
    for _, spec in ipairs({
        { 18, EXACT, "Right spot" }, { 131, MOVED, "Elsewhere" }, { 246, ABSENT, "Absent" },
    }) do
        local chip = Face(side, 16)
        chip:SetPoint("TOPLEFT", spec[1], -224)
        Cell(chip, spec[2])
        local name = UI.Text(side, "GameFontHighlight")
        name:SetPoint("LEFT", chip, "RIGHT", 6, 0)
        name:SetText(spec[3])
    end
end

local function WordTip(period)
    local order = period == "day" and "Fewest tries, then earliest win."
        or "Most wins, then fewest total tries, then earliest finish."
    return order .. "\nOne game a day across linked accounts. Scores use your main's name."
end

local function BuildWord(panel)
    local game = CreateFrame("Frame", nil, panel)
    panel.word = game
    game:SetPoint("TOPLEFT", 0, -34)
    game:SetPoint("BOTTOMRIGHT")
    BuildBoard(panel, game)
    BuildEntry(panel, game)
    local side = UI.GameSide(game, "WordTitle")
    panel.side = side
    local book = Face(side, 32)
    book:SetPoint("CENTER", side, "TOPLEFT", 25, -108)
    Cell(book, BOOK)
    panel.range = UI.Text(side, "GameFontHighlightSmall", "white")
    panel.range:SetPoint("LEFT", book, "RIGHT", 5, 0)
    panel.wait = UI.Text(side, "GameFontHighlight", "gold")
    panel.wait:SetPoint("LEFT", book, "RIGHT", 5, 0)
    panel.count = UI.Text(side, "GameFontHighlight", "acidLight", "RIGHT")
    panel.count:SetPoint("RIGHT", side.help, "LEFT", -14, 0)
    UI.Tip(side.help, WORD_TITLE, "Find the five-letter word in six tries. Click the board to type or use the letter buttons. You can type during the guild check. Once Guess lights up, press Enter or click Guess.\n\nGreen is in the right spot. Gold belongs elsewhere. Gray is absent or already accounted for.\n\nOne puzzle per main each realm day. Your guesses stay private. The next word arrives at midnight.")
    BuildKeyboard(panel, side)
    UI.GameScores(panel, side, Refresh, WordTip, "Nobody yet.")
end

local function Build(panel)
    local header = UI.Header(panel, "Monkeying Around")
    header:SetPoint("TOPLEFT", 4, -2)

    local last
    local function pick(label, width, id, tip)
        local button = UI.FlatButton(panel, label, width, 24, function()
            panel.showFruit, panel.showKeg, panel.showPunch = id == "fruit", id == "keg", id == "punch"
            Refresh(panel)
        end)
        if last then button:SetPoint("RIGHT", last, "LEFT", -5, 0)
        else button:SetPoint("TOPRIGHT", 0, 0) end
        UI.Tip(button, label, tip)
        last = button
        return button
    end
    if UI.BuildPunch then
        panel.pickPunch = pick("Monkey Punching", 146, "punch", "Type today's guild story and land a punch.")
    end
    if UI.BuildKeg then
        panel.pickKeg = pick("Keg Wars", 96, "keg", "Challenge a guildmate or practice with Captain Flint.")
    end
    panel.pickFruit = pick("Going Bananas", 126, "fruit", "Drop fruit. Merge pairs. Shake the basket.")
    panel.pickWord = pick(WORD_TITLE, 116, "word", "Five letters. Six tries. One word each day.")

    BuildWord(panel)
    panel.checkDay = function()
        if not panel:IsVisible() or not UI.IsOpen() then return end
        if panel.showFruit then
            UI.CheckFruit(panel.fruit)
        elseif panel.showKeg then
            UI.CheckKeg(panel.keg)
        elseif panel.showPunch then
            UI.CheckPunch(panel.punch)
        elseif panel.lastDay ~= ns.Daily.Today() or panel.reason ~= Games.LockReason(Games.State()) then
            Refresh(panel)
        end
    end
    panel:SetScript("OnHide", function()
        if panel.fruit then UI.PauseFruit(panel.fruit) end
        if panel.keg then UI.PauseKeg(panel.keg) end
        if panel.punch then UI.HidePunch(panel.punch) end
        if panel.clock then panel.clock:Cancel() end
        panel.clock = nil
    end)
end

UI.RegisterTab("games", "Monkeying Around", Build, Refresh, { order = 75 })
