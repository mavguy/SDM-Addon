-- Going Bananas. One endless basket. Only the playfield handles drops.
local _, ns = ...
local UI, F, O = ns.UI, ns.Fruit, ns.Orchard
local function Label(parent, font, color, anchor, x, y, align)
    local text = UI.Text(parent, font, color, align)
    text:SetPoint(anchor, x, -y)
    return text
end

local function Line(parent, y)
    local line = UI.Line(parent)
    line:SetPoint("TOPLEFT", 9, -y)
    line:SetPoint("TOPRIGHT", -9, -y)
end

local function Board(p)
    local board = O.Board(p.period)
    if p.board == board then return end
    local keep = p.board and p.board.period == board.period and p.board.start == board.start
    p.board = board
    local mine = board.mine
    p.place:SetText(mine and ("You  #" .. mine.place .. "  ·  " .. ("%.0f"):format(mine.score) .. " pts") or "")
    p.list:SetItems(board.rows, keep)
end

local function Scores(p, side)
    Line(side, 248)
    local title = Label(side, "GameFontNormal", "gold", "TOPLEFT", 10, 253)
    title:SetText("High scores")
    p.place = Label(side, "GameFontHighlightSmall", "acid", "TOPRIGHT", -10, 254, "RIGHT")
    p.period, p.periods = "day", {}
    for i, spec in ipairs({
        { "day", "Daily", "Today on the realm" },
        { "week", "Weekly", "Since Monday" },
        { "month", "Monthly", "Since the first of the month" },
    }) do
        local id, label, range = unpack(spec)
        local button = UI.FlatButton(side, label, 108, 22, function()
            p.period = id
            for key, other in pairs(p.periods) do other:SetSelected(key == id) end
            Board(p)
        end)
        button:SetPoint("TOPLEFT", 9 + (i - 1) * 113, -270)
        button:SetSelected(id == p.period)
        p.periods[id] = button
        UI.Tip(button, range, "Play on any character. Only the highest finished score counts under your main's name.")
    end
    p.list = UI.List(side, 27, function(row)
        row.place = UI.Text(row, "GameFontNormal", "gold", "RIGHT")
        row.place:SetPoint("LEFT", 0, 0)
        row.place:SetWidth(29)
        row.name = UI.Text(row)
        row.name:SetPoint("LEFT", 37, 0)
        if row.name.SetNonSpaceWrap then row.name:SetNonSpaceWrap(true) end
        if row.name.SetMaxLines then row.name:SetMaxLines(2) end
        row.points = UI.Text(row, "GameFontHighlight", "white", "RIGHT")
        row.points:SetPoint("RIGHT", -3, 0)
        row.name:SetPoint("RIGHT", row.points, "LEFT", -9, 0)
        UI.Tip(row, function(self) return ns.NameOf(self.item.person) end, function(self)
            local r = self.item
            return ("%.0f points\nBest finish across linked characters. Ties share a place."):format(r.score)
        end)
    end, function(row, item)
        row.place:SetText(item.place <= 5 and item.place or ns.Paint("muted", tostring(item.place)))
        row.points:SetFontObject(item.score > 999999999 and "GameFontHighlightSmall" or "GameFontHighlight")
        row.points:SetText(("%.0f"):format(item.score))
        row.name:SetText(ns.ColoredName(item.person))
        row.name:SetWordWrap(false)
        row.name:SetFontObject("GameFontHighlight")
        if row.name.IsTruncated and row.name:IsTruncated() then row.name:SetFontObject("GameFontHighlightSmall") end
        row.name:SetWordWrap(true)
        UI.Shade(row, item == p.board.mine)
    end)
    p.list:SetPoint("TOPLEFT", 7, -296)
    p.list:SetPoint("BOTTOMRIGHT", -7, 6)
    p.list.emptyMessage = "Finish a game to take the first spot."
end

local function BuildSide(p)
    local side = UI.Panel(p)
    side:SetPoint("TOPLEFT", 364, 0)
    side:SetPoint("BOTTOMRIGHT")
    local title = side:CreateTexture(nil, "ARTWORK")
    title:SetTexture(ns.MEDIA .. "FruitTitle")
    title:SetPoint("TOPLEFT", 1, -1)
    title:SetPoint("TOPRIGHT", -1, -1)
    title:SetHeight(89)
    local sun = side:CreateTexture(nil, "ARTWORK")
    sun:SetPoint("CENTER", side, "TOPLEFT", 25, -108)
    UI.FruitIcon(sun, 8, 33)
    p.multiplier = Label(side, "GameFontNormalLarge", "acidLight", "TOPLEFT", 46, 100)
    local label = Label(side, "GameFontHighlight", "muted", "TOPLEFT", 95, 102)
    label:SetText("Multiplier")
    p.count = Label(side, "GameFontHighlight", "white", "TOPRIGHT", -58, 102, "RIGHT")
    Line(side, 126)
    p.help = UI.FlatButton(side, "?", 30, 26)
    p.help:SetPoint("TOPRIGHT", -9, -96)
    UI.Tip(p.help, "Going Bananas", "Move the mouse to aim. Left-click to drop. Matching fruit merge on contact. Each extra merge in a chain adds 10 points.\n\nMerge two banana bunches to earn a Shake. Click the Shake button to use it.\n\nTwo Snapvine Watermelons earn a Blessed Sunfruit and 250 bonus points. Only the pair disappears. Each harvest adds 1× for the rest of the run.\n\nTwo seconds above the rim ends the game. Your highest finished score counts once per period under your main's name. Combat and leaving the tab pause play.")
    local points = UI.Eyebrow(side, "Score")
    points:SetPoint("TOPLEFT", 13, -134)
    p.score = Label(side, "GameFontNormalLarge", "white", "TOPLEFT", 13, 150)
    local best = UI.Eyebrow(side, "Your best")
    best:SetPoint("TOPLEFT", 125, -134)
    p.value = Label(side, "GameFontNormalLarge", "gold", "TOPLEFT", 125, 150)
    local upcoming = UI.Eyebrow(side, "Next")
    upcoming:SetPoint("TOPLEFT", 226, -146)
    p.next1 = side:CreateTexture(nil, "ARTWORK")
    p.next1:SetPoint("CENTER", side, "TOPLEFT", 283, -151)
    p.next2 = side:CreateTexture(nil, "ARTWORK")
    p.next2:SetPoint("CENTER", side, "TOPLEFT", 323, -151)
    p.hint = Label(side, "GameFontHighlightSmall", "muted", "TOP", 0, 180, "CENTER")
    p.hint:SetWidth(334)
    p.hint:SetWordWrap(false)
    Line(side, 199)
    p.steps = {}
    for i = 1, #F.NAMES do
        local btn = CreateFrame("Button", nil, side)
        btn:SetSize(37, 41)
        btn:SetPoint("TOPLEFT", 7 + (i - 1) * 43, -203)
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER")
        UI.FruitIcon(icon, i, i == 7 and 45 or 29 + i * 1.42)
        if i < #F.NAMES then
            local arrow = UI.Text(btn, "GameFontHighlightSmall", "dim")
            arrow:SetPoint("LEFT", btn, "RIGHT", 0, 0)
            arrow:SetText(">")
        end
        local tip = i == 8 and "Each Blessed Sunfruit adds 1× to your multiplier until the basket fills."
            or ("Match two for " .. F.NAMES[i + 1] .. ".  +" .. i * 10)
        if i == 3 then tip = tip .. "\nEarn one Shake. Hold up to two." end
        if i == 7 then tip = tip .. "\n+250 bonus and +1× on future merges." end
        UI.Tip(btn, F.NAMES[i], tip)
        p.steps[i] = btn
    end
    Scores(p, side)
end

local function SetPoints(label, points)
    local value = ("%.0f"):format(points)
    label:SetFontObject(#value > 12 and "GameFontHighlightSmall" or #value > 9 and "GameFontHighlight" or "GameFontNormalLarge")
    label:SetText(value)
end

local function Hud(p)
    local g = p.game
    if g.score ~= p.points or g.drops ~= p.drops then
        p.points, p.drops = g.score, g.drops
        SetPoints(p.score, g.score)
        SetPoints(p.value, ns.state.fruit.best)
        p.multiplier:SetText(F.Multiplier(g) .. "×")
        p.count:SetText(g.drops .. (g.drops == 1 and " drop" or " drops"))
        UI.FruitIcon(p.next1, F.Next(g, 1), 42)
        UI.FruitIcon(p.next2, F.Next(g, 2), 33)
    end
    local ready = not p.locked and F.CanShake(g)
    if p.ready ~= ready or p.charges ~= g.shakes then
        p.ready, p.charges = ready, g.shakes
        p.shake:SetText("Shake  " .. g.shakes .. "/2")
        p.shake:SetEnabled(ready)
        p.shake:SetSelected(ready)
    end
    local warning = math.ceil((F.GRACE - g.danger) / F.HZ)
    local hint
    if p.confirm then hint = "Click Restart again to clear this basket."
    elseif p.result then hint = "Play again for a new basket."
    elseif p.reason then hint = p.reason
    elseif p.paused then hint = "Resume when you're ready."
    elseif g.danger > 0 then hint = ns.Paint("red", "Above the line!  " .. warning .. " s")
    elseif g.drops == 0 then hint = "Aim and click. Merge the two bananas."
    elseif g.harvests > 0 and #g.balls == 0 then hint = "Sunfruit!  " .. F.Multiplier(g) .. "× on every merge."
    elseif ready then hint = "Click Shake to toss the pile."
    elseif g.chain > 1 then hint = g.chain .. " merges in one chain!"
    else hint = "Match fruit. Keep the pile below the rim." end
    if hint ~= p.lastHint then
        p.hint:SetText(hint)
        p.lastHint = hint
    end
end

local OnUpdate
local function Schedule(p)
    local active = not p.locked and (p.hover or not p.game.idle or p.field.burst)
    if p.ticking ~= active then
        p.ticking = active
        p:SetScript("OnUpdate", active and OnUpdate or nil)
    end
end

function UI.PauseFruit(p)
    if p.game and not p.game.over and p.game.drops > 0 then p.paused = true end
    p.hover, p.ticking, p.confirm = false, false, nil
    p:SetScript("OnUpdate", nil)
end

local function ClearBasket(p)
    if O.Reset() then
        p.confirm, p.paused = nil, false
        UI.RefreshFruit(p)
    end
end

local function Restart(p)
    if p.game.over or p.game.drops == 0 or p.confirm then ClearBasket(p) return end
    UI.PauseFruit(p)
    local token = {}
    p.confirm = token
    UI.RefreshFruit(p)
    C_Timer.After(4, function()
        if p.confirm == token then
            p.confirm = nil
            if p:IsVisible() and p.tab:IsVisible() and UI.IsOpen() then UI.RefreshFruit(p) end
        end
    end)
end

local function Resume(p)
    if p.result then
        ClearBasket(p)
        return
    end
    if not O.Block(p.game) then
        p.paused, p.confirm = false, nil
        UI.RefreshFruit(p)
    end
end

local function Overlay(p)
    local g = p.game
    p.overlay:SetShown(p.locked)
    p.crest:SetShown(p.paused or p.result ~= nil)
    p.field:SetEnabled(not p.locked)
    p.pause:SetText(p.paused and "Resume" or "Pause")
    p.pause:SetEnabled(not p.reason and not p.result and g.drops > 0)
    p.restart:SetText(p.result and "Play again" or p.confirm and "Restart?" or "Restart")
    p.restart:SetEnabled(not InCombatLockdown() and ns.ActiveGuild())
    if not p.locked then return end
    local title, info, action
    if p.result then
        title = g.record and "New high score!" or "Basket full"
        info = g.score .. " points  ·  " .. g.drops .. " drops  ·  " .. F.Multiplier(g) .. "×"
        action = "Play again"
    elseif p.reason then
        title = p.paused and "Paused" or "Going Bananas"
        info, action = p.reason, "Resume"
    else
        title = p.confirm and "Clear this basket?" or "Paused"
        info = p.confirm and "Click Restart again to confirm." or (g.score .. " points  ·  " .. g.drops .. " drops")
        action = p.confirm and "Keep playing" or "Resume"
    end
    p.title:SetText(title)
    p.message:SetText(info)
    p.action:SetText(action)
    p.action:SetEnabled(not InCombatLockdown() and ns.ActiveGuild() and (not p.reason or p.result ~= nil))
end

function UI.RefreshFruit(p)
    local g = O.Get()
    if p.game ~= g then
        p.paused = not g.idle and not g.over
        p.game, p.confirm, p.aim = g, nil, F.WIDTH / 2
        UI.FruitEffects(p.field, 2)
    end
    p.result, p.reason = g.over and g.score, O.Block(g)
    p.locked = p.paused or p.result ~= nil or p.reason ~= nil
    if p.result and p.field.burst then UI.FruitEffects(p.field, 2) end
    p.points, p.ready = nil, nil
    p.elapsed = 0
    Board(p)
    Overlay(p)
    Hud(p)
    UI.DrawBasket(p.field, g)
    UI.HeldFruit(p.field, g, p.aim, not p.locked)
    Schedule(p)
end

function UI.CheckFruit(p)
    if p.game ~= O.Get() or p.board ~= O.Board(p.period) or p.reason ~= O.Block(p.game) then
        UI.RefreshFruit(p)
    end
end

OnUpdate = function(p, dt)
    if not UI.IsOpen() or not p.tab:IsVisible() or not p:IsVisible() then
        UI.PauseFruit(p)
        return
    end
    local g = p.game
    if dt > 1 or InCombatLockdown() then
        UI.PauseFruit(p)
        UI.RefreshFruit(p)
        return
    end
    p.elapsed = p.elapsed + dt
    if p.elapsed < 1 / 60 then return end
    dt, p.elapsed = p.elapsed, 0
    local moving = not g.idle
    if moving then
        if not O.Tick(dt, p.burst) or g.over then
            UI.RefreshFruit(p)
            return
        end
        UI.DrawBasket(p.field, g)
        Hud(p)
    end
    local x = p.hover and UI.FruitPointer(p.field, g) or p.aim
    if moving or x ~= p.aim then
        p.aim = x
        UI.HeldFruit(p.field, g, x, true)
    end
    if p.field.burst then UI.FruitEffects(p.field, dt) end
    Schedule(p)
end

local function Shoot(p, shake)
    if p.locked or p.game ~= O.Get() then UI.RefreshFruit(p) return end
    if shake then
        if not O.Shake() then return end
    else
        p.aim = UI.FruitPointer(p.field, p.game)
        if not O.Drop(p.aim) then return end
    end
    UI.RefreshFruit(p)
end

function UI.BuildFruit(tab)
    local p = CreateFrame("Frame", nil, tab)
    p.tab, p.hover = tab, false
    p:SetPoint("TOPLEFT", 0, -34)
    p:SetPoint("BOTTOMRIGHT")
    p.field = UI.FruitBasket(p)
    p.burst = function(...) UI.FruitBurst(p.field, ...) end
    p.field:SetScript("OnEnter", function()
        p.hover = true
        if p.game then Schedule(p) end
    end)
    p.field:SetScript("OnLeave", function()
        p.hover = false
        if p.game then Schedule(p) end
    end)
    p.field:SetScript("OnClick", function(_, mouse)
        if mouse == "LeftButton" then Shoot(p, false) end
    end)
    p.pause = UI.FlatButton(p, "Pause", 97, 36, function()
        if p.paused then Resume(p) else UI.PauseFruit(p) UI.RefreshFruit(p) end
    end)
    p.pause:SetPoint("BOTTOMLEFT")
    UI.Tip(p.pause, "Pause", "Freezes falling fruit. Combat and closing this tab also pause play.")
    p.shake = UI.FlatButton(p, "Shake", 146, 36, function(_, mouse)
        if mouse == "LeftButton" then Shoot(p, true) end
    end)
    p.shake:SetPoint("LEFT", p.pause, "RIGHT", 7, 0)
    UI.Tip(p.shake, "Shake the basket", "Merge two banana bunches to earn one. Hold up to two. Click to lift and scatter the pile.")
    p.restart = UI.FlatButton(p, "Restart", 99, 36, function() Restart(p) end)
    p.restart:SetPoint("LEFT", p.shake, "RIGHT", 7, 0)
    UI.Tip(p.restart, function() return p.restart:GetText() end, function()
        return "Only a full basket counts. Restarting discards the current run and keeps your best."
    end)
    p.overlay = UI.Panel(p, ns.COLORS.bg, ns.COLORS.bronze)
    p.overlay:SetSize(272, 114)
    p.overlay:SetPoint("CENTER", p.field, "CENTER", 0, -14)
    p.overlay:SetFrameLevel(p.field:GetFrameLevel() + 3)
    p.crest = p.overlay:CreateTexture(nil, "ARTWORK")
    p.crest:SetTexture(ns.MEDIA .. "FruitCrest")
    p.crest:SetSize(112, 112)
    p.crest:SetPoint("BOTTOM", p.overlay, "TOP", 0, -11)
    p.title = Label(p.overlay, "GameFontNormalLarge", "gold", "TOP", 0, 14, "CENTER")
    p.message = Label(p.overlay, "GameFontHighlight", "white", "TOP", 0, 40, "CENTER")
    p.message:SetWidth(256)
    p.action = UI.FlatButton(p.overlay, "Resume", 154, 28, function() Resume(p) end)
    p.action:SetPoint("BOTTOM", 0, 11)
    p.action:SetSelected(true)
    BuildSide(p)
    p:SetScript("OnHide", function() UI.PauseFruit(p) end)
    local function Combat(event)
        if not tab.showFruit or not tab:IsVisible() or not UI.IsOpen() then return end
        if InCombatLockdown() then UI.PauseFruit(p) end
        UI.RefreshFruit(p)
    end
    ns.OnGameEvent("PLAYER_REGEN_DISABLED", Combat)
    ns.OnGameEvent("PLAYER_REGEN_ENABLED", Combat)
    ns.OnGameEvent("PLAYER_LEAVING_WORLD", function() UI.PauseFruit(p) end)
    ns.OnGameEvent("PLAYER_ENTERING_WORLD", Combat)
    return p
end
