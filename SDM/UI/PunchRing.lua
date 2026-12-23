-- PunchRing.lua. The moving parts share one sheet. Feet and shadow position
-- are independent, so the jump and the recoil rise off the wooden floor.
local _, ns = ...
local P, UI, C = ns.Punch, ns.UI, ns.COLORS
local SHEET = ns.MEDIA .. "PunchCrew"
local stride = { 2, 3, 4, 3 }
local function clamp(x) return math.min(1, math.max(0, x)) end
local function arc(x) return 4*x*(1-x) end

-- Reuse one pose. The glove reaches Violet just as the flash appears.
function P.Pose(s, fraction, running, elapsed)
    s.x, s.y, s.vx, s.lift, s.flash = 47+176*fraction, 0, 296, 0, 0
    s.m, s.v = 1, 9
    if not elapsed then
        if running then
            s.m = stride[math.floor(running*11)%4+1]
            s.y = 4*arc((running*5.5)%1)
        end
        return false
    end
    local t = elapsed
    if t < .18 then
        s.m, s.x = 5, 223-8*clamp(t/.18)
    elseif t < .29 then
        local f = (t-.18)/.11
        s.m, s.x, s.y = f < .58 and 5 or 6, 215+36*f, 36*(1-(1-f)^2)
    elseif t < .43 then
        s.m, s.x, s.y = 6, 251, 36
    elseif t < .84 then
        local f = (t-.43)/.41
        s.m, s.x, s.y = f < .26 and 6 or 1, 251-38*f, 36*(1-f*f)
    else
        local f = clamp((t-.84)/.49)
        s.m, s.x, s.y = 7, 213, 20*arc(f)
    end
    if t >= .29 and t < .49 then
        s.flash = 1-clamp((t-.35)/.14)
        s.v, s.vx = 10, 298+6*clamp((t-.29)/.15)
    elseif t >= .49 and t < 1.29 then
        local f = clamp((t-.49)/.51)
        s.v, s.vx, s.lift = 11, 304+4*f, 27*arc(f)
        if t > 1 then s.lift = 5*arc(clamp((t-1)/.21)) end
    elseif t >= 1.29 then
        s.v, s.vx, s.lift = 12, 301, 8*arc(clamp((t-1.29)/.33))
    end
    return t >= 1.62
end

local function part(frame, layer, sub)
    local tex = frame:CreateTexture(nil, layer, nil, sub)
    tex:SetTexture(SHEET)
    return tex
end

local function shadow(frame)
    local tex = part(frame, "BORDER", 0)
    tex:SetTexCoord(392/512,504/512,176/512,198/512)
    tex:SetSize(64,12)
    return tex
end

local function badge(frame, name, anchor, x, w)
    local bg = UI.Panel(frame, C.bg, C.bronze)
    bg:SetSize(w,20)
    bg:SetPoint(anchor,x,-6)
    local label = UI.Text(bg, "GameFontHighlightSmall", "gold", "CENTER")
    label:SetText(name)
    label:SetPoint("CENTER")
    return bg, label
end

function UI.BuildPunchRing(parent)
    local frame = CreateFrame("Frame",nil,parent)
    frame:SetPoint("TOPLEFT")
    frame:SetSize(356,178)
    frame.scenery = frame:CreateTexture(nil,"BACKGROUND")
    frame.scenery:SetAllPoints()
    frame.scenery:SetTexture(ns.MEDIA.."PunchRing")
    frame.pose = {}
    frame.left, frame.right = shadow(frame), shadow(frame)
    frame.violet = part(frame,"ARTWORK",0)
    frame.monkey = part(frame,"ARTWORK",1)
    frame.flash = part(frame,"ARTWORK",2)
    frame.flash:SetTexCoord(384/512,1,210/512,336/512)
    frame.flash:SetPoint("CENTER",frame,"TOPLEFT",289,-72)
    frame.flash:Hide()
    badge(frame,"You","TOPLEFT",6,46)
    badge(frame,"Violet Sorrengail","TOPRIGHT",-6,112)
    frame.medal,frame.speed = badge(frame,"","TOP",0,109)
    frame.medal:Hide()
    return frame
end

local function actor(frame, sprite, shade, index, x, lift)
    if sprite.pose ~= index then
        local u,v = (index-1)%4*128, math.floor((index-1)/4)*168
        sprite:SetTexCoord(u/512,(u+128)/512,v/512,(v+168)/512)
        sprite:SetSize(102,134)
        sprite.pose = index
    end
    x,lift = math.floor(x+.5),math.floor(lift+.5)
    if sprite.x ~= x or sprite.lift ~= lift then
        sprite:SetPoint("BOTTOM",frame,"TOPLEFT",x,-155+lift)
        if sprite.x ~= x then shade:SetPoint("CENTER",frame,"TOPLEFT",x,-152) end
        shade:SetAlpha(1-.013*lift)
        sprite.x,sprite.lift = x,lift
    end
end

function UI.DrawPunchRing(g, now)
    local f, r = g.ring, g.race
    local s = f.pose
    local elapsed = g.impact and now-g.impact
    local running = g.moved and now-g.moved < .25 and now-r.start
    local done = P.Pose(s,r.pos/#r.text,running,elapsed)
    actor(f,f.monkey,f.left,s.m,s.x,s.y)
    actor(f,f.violet,f.right,s.v,s.vx,s.lift)
    if s.flash > 0 then
        local size = 49+26*(1-s.flash)
        f.flash:SetSize(size,size)
        f.flash:SetAlpha(s.flash)
        f.flash:Show()
    elseif f.flash:IsShown() then
        f.flash:Hide()
    end
    local win = elapsed and elapsed >= .29
    if win and not f.medal:IsShown() then
        f.speed:SetText(("%.1f WPM!"):format(P.Speed(g.punch)))
        f.medal:Show()
    elseif not win and f.medal:IsShown() then
        f.medal:Hide()
    end
    return done
end
