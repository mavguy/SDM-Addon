-- MonkeyPunching.lua. A standard game side panel, with a live race on the left.
local _, ns = ...
local P, UI, C = ns.Punch, ns.UI, ns.COLORS
local replies = {
    "Violet calls for a rematch!",
    "Violet wants a word with Bezine.",
    "Violet asks who gave him the gloves.",
    "Violet blames the healing meters.",
    "Violet rolls need on a bigger shield.",
    "Violet requests a ready check.",
    "Violet says the sun was in her eyes.",
    "Violet asks the monkey for a high five.",
    "Violet nominates Bezine to go next.",
}

local function tint(tex, c)
    tex:SetVertexColor(c[1],c[2],c[3],1)
end

local function label(parent, x, y, font, color, align)
    local f = UI.Text(parent, font, color, align)
    f:SetPoint(align=="RIGHT" and "TOPRIGHT" or align=="CENTER" and "TOP" or "TOPLEFT", x, -y)
    return f
end

-- Lay out each word once. Coloring the next letter (or a space) never
-- reflows a line under the player's eyes. No frame per character.
local function wrap(g, text, font)
    local probe, spans, first = g.probe, {}, 1
    probe:SetFontObject(font)
    for i, after in text:gmatch("()%S+()") do
        probe:SetText(text:sub(first,after-1))
        if i > first and probe:GetStringWidth() > 310 then
            spans[#spans+1] = {first,i-1}
            first = i
        end
    end
    spans[#spans+1] = {first,#text}
    return spans
end

local function layout(g, r)
    local font = "GameFontHighlightLarge"
    local spans = wrap(g,r.text,font)
    if #spans > 6 then
        font = "GameFontHighlight"
        spans = wrap(g,r.text,font)
    end
    g.spans, g.lastLine = spans, nil
    local step = math.min(25, math.floor(135/#spans))
    for i, pair in ipairs(spans) do
        local f = g.lines[i]
        if not f then
            f = UI.Text(g.paper,font)
            f:SetWordWrap(false)
            g.lines[i] = f
        end
        f:SetPoint("LEFT",g.paper,"TOPLEFT",19,-(34+(i-.5)*step))
        f:SetFontObject(font)
        f:SetText(r.text:sub(pair[1],pair[2]))
        f:Show()
    end
    for i=#spans+1,#g.lines do g.lines[i]:Hide() end
    g.theme:SetText(r.theme)
end

local function passage(g)
    local r, active = g.race
    for i, pair in ipairs(g.spans) do
        local first, last = pair[1], pair[2]
        if r.pos >= last then
            if not g.lastLine or i >= g.lastLine then
                g.lines[i]:SetText(ns.Paint("acidLight",r.text:sub(first,last)))
            end
        elseif r.pos+1 >= first then
            local before = r.pos >= first and ns.Paint("acidLight",r.text:sub(first,r.pos)) or ""
            if not g.box:IsShown() then
                g.lines[i]:SetText(before..r.text:sub(r.pos+1,last))
                break
            end
            active = i
            local c = r.text:sub(r.pos+1,r.pos+1)
            local glyph = c==" " and "·" or c
            local line = g.lines[i]
            line:SetText(before..ns.Paint("bg",glyph)..r.text:sub(r.pos+2,last))
            -- Measure through the active glyph so a trailing space isn't lost.
            g.probe:SetText(glyph)
            local width = math.max(3,g.probe:GetStringWidth())
            g.probe:SetText(r.text:sub(first,r.pos)..glyph)
            g.caret:SetPoint("LEFT",line,"LEFT",g.probe:GetStringWidth()-width-.5,0)
            g.caret:SetWidth(width+1)
            tint(g.caret,g.miss and C.red or C.gold)
            g.marker:SetPoint("RIGHT",g.lines[i],"LEFT",-7,0)
            tint(g.marker, g.miss and C.red or C.gold)
            break
        end
    end
    g.lastLine = active
    g.marker:SetShown(active ~= nil)
    g.caret:SetShown(active ~= nil)
    g.distance:SetText(("%d / %d"):format(r.pos,#r.text))
    g.progress:SetWidth(math.max(1,356*r.pos/#r.text))
    g.progress:SetShown(r.pos>0)
end

local function hint(g)
    local r = g.race
    if not r or not g.box:IsShown() then return end
    local focus = g.box:HasFocus()
    local border = g.miss and C.red or focus and C.acid or C.gold
    g.box:SetBackdropBorderColor(border[1],border[2],border[3],1)
    local c = r.text:sub(r.pos+1,r.pos+1)
    local key = c==" " and "Space" or c=="." and "Period" or c=="," and "Comma" or c:upper()
    local left, right
    if g.block then
        left, right = g.block, ""
    elseif not focus then
        left, right = r.start and "Click to continue" or "Click here to type", r.start and "Clock running" or "First key starts the clock"
    elseif g.paste then
        left, right = "Type one character at a time", ""
    elseif g.miss then
        left, right = ns.Paint("red","Try that key again"), "Type  "..key
    else
        local before = r.text:sub(1,r.pos):match("%S*$")
        local after = r.text:sub(r.pos+1):match("^%S*")
        left = ns.Paint("acidLight",before)..ns.Paint("white",after)
        right = "Next  "..key
    end
    g.hint:SetText(left)
    g.nextKey:SetText(right)
end

local function stats(g, now)
    local r = g.race
    if r.invalid then
        g.speed:SetText("—")
        g.accuracy:SetText("—")
        g.timer:SetText("—")
        return
    end
    local ms = r.ms or (r.start and math.max(0,(now-r.start)*1000) or 0)
    local speed = (r.ms or (ms >= 1000 and r.pos>0)) and P.Speed(ms,r.pos)
    g.speed:SetText(speed and ("%.1f"):format(speed) or "—")
    g.accuracy:SetText(P.Accuracy(r.pos,r.errors).."%")
    local tenths = math.floor(ms/100)
    g.timer:SetText(("%d:%02d.%d"):format(math.floor(tenths/600),math.floor(tenths/10)%60,tenths%10))
end

local function update(g)
    local now = P.Clock()
    if now < g.tickAt then return end
    local r = g.race
    if g.impact then
        if UI.DrawPunchRing(g,now) then g:SetScript("OnUpdate",nil) end
        g.tickAt = now+1/60
    elseif r.start and not r.invalid then
        UI.DrawPunchRing(g,now)
        if now >= g.statAt then
            stats(g,now)
            g.statAt = now+.1
        end
        g.tickAt = now+((g.moved and now-g.moved < .25) and .032 or .1)
    else
        g:SetScript("OnUpdate",nil)
    end
end

local function animate(g)
    g.tickAt, g.statAt = 0, 0
    local r = g.race
    local running = r.start and not r.ms and not r.invalid
    local active = running or g.impact and P.Clock()-g.impact < 1.62
    g:SetScript("OnUpdate", active and update or nil)
end

local function standings(g)
    local rows, mine, place = P.Board("month")
    if g.list.items ~= rows then
        UI.ShowGameScores(g,rows,mine,place,g.race.day)
    end
end

local function fastest(history)
    local best
    for i, v in ipairs(history) do
        if v.ms > 0 and (not best or v.ms < history[best].ms) then best = i end
    end
    return best
end

local function attempts(g, history)
    local r = g.race
    g.count:SetText(("%d / %d attempts"):format(#history,P.LIMIT))
    local best = fastest(history)
    for i, item in ipairs(g.tries) do
        local v = history[i]
        local current = v and v.guid == ns.MyGUID() and v.t == r.stamp
        local value = v and (v.ms > 0 and ("%.1f WPM"):format(P.Speed(v.ms)) or current and not r.invalid and "Live" or "Spent")
        item.value:SetText(value or "—")
        item.num:SetText("TRY "..i..(best == i and ns.Paint("acidLight","  ·  Best") or ""))
        local color = current and C.acid or C.line
        item:SetBackdropBorderColor(color[1],color[2],color[3],1)
    end
end

function UI.RefreshPunch(g)
    local r, now = P.Current(), P.Clock()
    if r ~= g.race then
        if g.race and r.day ~= g.race.day and g.box:HasFocus() then g.box:ClearFocus() end
        g.race, g.miss, g.moved, g.paste, g.impact = r, nil, nil, nil, nil
        layout(g,r)
        g.date:SetText(date("!%b %d",r.day*ns.DAY).."  ·  Realm time")
    end
    local history = P.History()
    local live = r.start and not r.ms and not r.invalid
    local full = #history >= P.LIMIT
    local over = not live and (r.ms or r.invalid or full)
    g.block = nil
    if not live then g.block = P.StartBlock() elseif InCombatLockdown() then g.block = "In combat" end
    -- The punch to replay: this run's, or else today's best one, so it stays
    -- after a reload or an unfinished last attempt.
    local best = fastest(history)
    local punch = r.ms or best and history[best].ms
    if punch ~= g.punch and not r.ms then g.impact = nil end
    g.punch = punch
    if (over or InCombatLockdown()) and g.box:HasFocus() then g.box:ClearFocus() end
    g.box:SetShown(not over)
    g.replay:SetShown(not not (over and punch))
    g.again:SetShown(not not over)
    g.again:SetEnabled(not full and not g.block)
    g.again:SetSelected(not full and not g.block)
    g.again:SetText(full and "Back tomorrow" or "Next attempt")
    g.done:SetShown(not not over and not punch)
    g.done:SetText(r.invalid and "No score" or "All attempts used")
    local sub = "Ignore case  ·  Include spaces and punctuation"
    if r.ms then
        sub = ns.Paint("gold",replies[(r.day+#history-1)%#replies+1])
    elseif r.invalid then
        sub = type(r.invalid)=="string" and r.invalid or "Finish time could not be verified."
    elseif over then
        sub = "A new story arrives at realm midnight."
    end
    g.sub:SetText(sub)
    passage(g)
    hint(g)
    attempts(g,history)
    stats(g,now)
    standings(g)
    UI.DrawPunchRing(g,now)
    animate(g)
end

function UI.CheckPunch(g)
    local r = P.Current()
    if r ~= g.race or r.invalid or ((not r.start or r.ms) and g.block ~= P.StartBlock()) then
        UI.RefreshPunch(g)
    end
end

function UI.HidePunch(g)
    if g.box:HasFocus() then g.box:ClearFocus() end
    g:SetScript("OnUpdate",nil)
end

local function typeKey(g,c)
    local r = g.race
    if not P.Printable(c) then
        g.paste = true
        hint(g)
        return
    end
    local first = not r.start
    local action = P.Type(c,r)
    local now = P.Clock()
    g.paste, g.miss = nil, action=="miss"
    if action=="correct" then g.moved = now end
    if action=="finished" then g.impact = now end
    if first or action~="correct" and action~="miss" then
        UI.RefreshPunch(g)
    else
        passage(g)
        hint(g)
        stats(g,now)
    end
end

local function entry(g)
    local box = CreateFrame("EditBox",nil,g,"BackdropTemplate")
    g.box = box
    UI.Backdrop(box,C.surface,C.gold)
    box:SetPoint("BOTTOMLEFT")
    box:SetSize(356,39)
    box:SetAutoFocus(false)
    box:EnableMouse(true)
    -- Do not truncate a whole paste to one valid keystroke.
    box:SetMaxLetters(256)
    box:SetTextInsets(7,7,0,0)
    box:SetFontObject("GameFontHighlight")
    box:SetText("")
    g.hint = UI.Text(box,"GameFontHighlight","gold")
    g.hint:SetPoint("LEFT",16,0)
    g.nextKey = UI.Text(box,"GameFontHighlightSmall","muted","RIGHT")
    g.nextKey:SetPoint("RIGHT",-12,0)
    box:SetScript("OnEditFocusGained",function(self)
        if InCombatLockdown() or not g:IsVisible() or not UI.IsOpen() then
            self:ClearFocus()
            return
        end
        hint(g)
    end)
    box:SetScript("OnEditFocusLost",function() hint(g) end)
    box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    box:SetScript("OnTextChanged",function(self,user)
        local c = self:GetText()
        if c == "" then return end
        self:SetText("")
        if user and self:HasFocus() and self:IsVisible() and g:IsVisible() and UI.IsOpen() then typeKey(g,c) end
    end)
    g.paper:SetScript("OnClick",function()
        if box:IsShown() and not InCombatLockdown() then box:SetFocus() end
    end)
    g.replay = UI.FlatButton(g,"Replay punch",174,39,function()
        if not g.punch then return end
        g.impact = P.Clock()
        UI.DrawPunchRing(g,g.impact)
        animate(g)
    end)
    g.replay:SetPoint("BOTTOMLEFT")
    g.done = UI.Text(g,"GameFontHighlight","gold","CENTER")
    g.done:SetPoint("BOTTOMLEFT",0,12)
    g.done:SetWidth(174)
    g.again = UI.FlatButton(g,"Next attempt",174,39,function()
        if P.Restart() then
            UI.RefreshPunch(g)
            if box:IsShown() then box:SetFocus() end
        end
    end)
    g.again:SetPoint("BOTTOMLEFT",182,0)
end

local function paper(g)
    local track = UI.Line(g)
    track:SetSize(356,5)
    track:SetPoint("TOPLEFT",0,-178)
    g.progress = UI.Line(g)
    tint(g.progress,C.acid)
    g.progress:SetHeight(5)
    g.progress:SetPoint("TOPLEFT",0,-178)
    local f = CreateFrame("Button",nil,g,"BackdropTemplate")
    g.paper = f
    UI.Backdrop(f,C.surface,C.line)
    f:SetPoint("TOPLEFT",0,-189)
    f:SetSize(356,203)
    g.theme = label(f,12,9,"GameFontNormal","gold")
    g.distance = label(f,-12,10,"GameFontHighlightSmall","muted","RIGHT")
    UI.GameLine(f,28)
    g.caret = UI.Line(f)
    g.caret:SetHeight(18)
    g.marker = UI.Line(f)
    g.marker:SetSize(3,16)
    g.probe = UI.Text(f)
    g.probe:SetWordWrap(false)
    g.probe:Hide()
    g.lines = {}
    UI.GameLine(f,174)
    g.sub = label(f,0,183,"GameFontHighlightSmall","muted","CENTER")
end

local function sidePanel(g)
    local side = UI.GameSide(g,"PunchTitle")
    g.side = side
    g.date = label(side,11,103,"GameFontHighlightSmall","white")
    g.count = UI.Text(side,"GameFontHighlight","acidLight","RIGHT")
    g.count:SetPoint("RIGHT",side.help,"LEFT",-12,0)
    UI.Tip(side.help,"Monkey Punching","Three attempts per main each realm day. Everyone types the same three sentences.\n\nClick the passage or the field below it. The first key spends one attempt. Type the highlighted letter, including spaces and punctuation. Case is ignored. A miss costs time.\n\nThe clock keeps running if you leave the tab. Logging out or reloading spends an unfinished attempt. Finish before realm midnight.\n\nFive characters count as one word. Only your best completed speed of the month counts.")
    g.tries = {}
    for i, name in ipairs({"WPM","ACCURACY","TIME"}) do
        local x = (i-2)*113
        label(side,x,136,"GameFontHighlightSmall","muted","CENTER"):SetText(name)
        local value = label(side,x,153,"GameFontNormalLarge",i==1 and "acidLight" or "white","CENTER")
        if i==1 then g.speed=value elseif i==2 then g.accuracy=value else g.timer=value end
        local card = UI.Panel(side,C.bg,C.line)
        card:SetSize(108,48)
        card:SetPoint("TOPLEFT",9+(i-1)*113,-188)
        card.num = label(card,0,7,"GameFontHighlightSmall","muted","CENTER")
        card.value = label(card,0,25,"GameFontHighlight","gold","CENTER")
        g.tries[i] = card
    end
    UI.GameScores(g,side,"Highest completed WPM of the month. One row per main, including linked alts. Ties share a place.","No finishes yet.","Top speed")
end

function UI.BuildPunch(parent)
    local g = CreateFrame("Frame",nil,parent)
    g:SetPoint("TOPLEFT",0,-34)
    g:SetPoint("BOTTOMRIGHT")
    g.ring = UI.BuildPunchRing(g)
    paper(g)
    entry(g)
    sidePanel(g)
    g:SetScript("OnHide",UI.HidePunch)
    local function combat()
        if g:IsVisible() and UI.IsOpen() then UI.RefreshPunch(g) end
    end
    ns.OnGameEvent("PLAYER_REGEN_DISABLED",combat)
    ns.OnGameEvent("PLAYER_REGEN_ENABLED",combat)
    return g
end
