-- A fixed-size playfield inside the Monkeying Around tab. The simulation uses
-- basket coordinates. All drawing and cursor conversion use the same margins.
local _, ns = ...
local UI, F = ns.UI, ns.Fruit
local X, Y = 26, 10
local sin, cos, min, max = math.sin, math.cos, math.min, math.max
local pictures = {}
for k = 1, 8 do pictures[k] = ns.MEDIA .. "Fruit" .. k end

local function Move(tex, field, x, y)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", field, "TOPLEFT", X + x, -Y - y)
end

function UI.FruitIcon(tex, k, size)
    if tex.fruit ~= k then
        tex.fruit = k
        if k then tex:SetTexture(pictures[k]) end
        tex:SetShown(k ~= nil)
    end
    if k and tex.diameter ~= size then
        tex.diameter = size
        tex:SetSize(size, size)
    end
end

function UI.FruitPointer(field, g)
    local left = field:GetLeft()
    if not left then return F.WIDTH / 2 end
    local scale = field:GetEffectiveScale()
    local cursor = GetCursorPosition()
    return F.Aim(g, cursor / scale - left - X) or F.WIDTH / 2
end

function UI.FruitBasket(parent)
    local field = CreateFrame("Button", nil, parent)
    field:SetPoint("TOPLEFT")
    field:SetSize(356, 394)
    field:RegisterForClicks("LeftButtonDown")
    local scene = field:CreateTexture(nil, "BACKGROUND")
    scene:SetTexture(ns.MEDIA .. "FruitBasket")
    scene:SetAllPoints()
    field.pool, field.effects, field.line = {}, {}, {}
    for i = 1, 25 do
        local dash = field:CreateTexture(nil, "BORDER")
        dash:SetTexture(UI.WHITE)
        dash:SetSize(7.7, 1.4)
        Move(dash, field, (i - 0.5) * F.WIDTH / 25, F.LINE)
        field.line[i] = dash
    end
    field.held = field:CreateTexture(nil, "OVERLAY")
    local fx = CreateFrame("Frame", nil, field)
    fx:SetAllPoints()
    fx:SetFrameLevel(field:GetFrameLevel() + 1)
    field.fx = fx
    return field
end

-- Maintain a short pool for score popups. One large sunfruit appears for
-- each harvest. The other merges get a shower of sparks around the new fruit.
function UI.FruitBurst(field, x, y, k, points, chain, multiplier)
    local index = ((field.last or 0) % 5) + 1
    field.last = index
    local fx = field.effects[index]
    if not fx then
        fx = { text = UI.Text(field.fx, "GameFontNormalLarge", "acidLight", "CENTER") }
        for i = 1, 7 do
            fx[i] = field.fx:CreateTexture(nil, "ARTWORK")
            fx[i]:SetTexture(ns.MEDIA .. "FruitSpark")
        end
        fx.sun = field.fx:CreateTexture(nil, "ARTWORK")
        fx.sun:SetTexture(pictures[8])
        field.effects[index] = fx
    end
    fx.x, fx.y, fx.k, fx.age = x, y, k, 0
    local suffix = k == 8 and ("  " .. multiplier .. "× now") or chain > 1 and ("  Chain " .. chain) or ""
    fx.text:SetText("+" .. points .. suffix)
    field.burst = true
end

function UI.FruitEffects(field, dt)
    field.burst = false
    for _, fx in ipairs(field.effects) do
        if fx.age then
            fx.age = fx.age + dt
            local t = fx.age / (fx.k == 8 and 1.15 or 0.72)
            local visible = t < 1
            fx.text:SetShown(visible)
            fx.sun:SetShown(visible and fx.k == 8)
            local alpha = min(1, (1 - t) * 4)
            if visible then
                field.burst = true
                fx.text:SetAlpha(alpha)
                Move(fx.text, field, max(62, min(F.WIDTH - 62, fx.x)), max(8, fx.y - F.R[fx.k] - t * 33))
                if fx.k == 8 then
                    local size = 95 + 35 * sin(t * math.pi)
                    fx.sun:SetSize(size, size)
                    fx.sun:SetAlpha(alpha)
                    Move(fx.sun, field, fx.x, fx.y - 18 * t)
                end
            else
                fx.age = nil
            end
            for i = 1, 7 do
                local part = fx[i]
                part:SetShown(visible)
                if visible then
                    local a = i * 6.283185 / 7 + t * 0.35
                    local radius = (0.45 + t) * F.R[fx.k] + t * 10
                    local x, y = fx.x + cos(a) * radius, fx.y + sin(a) * radius
                    part:SetAlpha(alpha)
                    local size = 6 + (i % 3 + 1) * (1 - t) * 4
                    part:SetSize(size, size)
                    Move(part, field, min(F.WIDTH + 8, max(-8, x)), min(F.HEIGHT + 6, max(4, y)))
                end
            end
        end
    end
end

function UI.HeldFruit(field, g, aim, active)
    local k = active and F.Next(g) or nil
    UI.FruitIcon(field.held, k, k and F.R[k] * 2.42)
    if k then
        local x = F.Aim(g, aim)
        Move(field.held, field, x, F.SPAWN)
        field.held:SetAlpha(F.CanDrop(g, x) and 1 or 0.32)
    end
end

function UI.DrawBasket(field, g)
    local warning = g.danger > 0
    if field.warning ~= warning then
        field.warning = warning
        for _, dash in ipairs(field.line) do
            if warning then dash:SetVertexColor(1, 0.18, 0.16, 1)
            else dash:SetVertexColor(1, 0.81, 0.48, 0.72) end
        end
    end
    for i, b in ipairs(g.balls) do
        local tex = field.pool[i]
        if not tex then
            tex = field:CreateTexture(nil, "ARTWORK")
            field.pool[i] = tex
        end
        local age = (g.t - b.born) / F.HZ
        local size = F.R[b.k] * 2.42
        if age < 0.2 then size = size * (1 + 0.11 * sin(age * math.pi * 5)) end
        UI.FruitIcon(tex, b.k, size)
        if tex.SetRotation and tex.rotation ~= b.angle then
            tex:SetRotation(b.angle)
            tex.rotation = b.angle
        end
        Move(tex, field, b.x, b.y)
    end
    for i = #g.balls + 1, #field.pool do UI.FruitIcon(field.pool[i], nil) end
end
