-- Going Bananas. The simulation has no UI, chat, guild or clock dependencies.
-- Coordinates run from the top of the chute to the bottom of the basket.
local _, ns = ...
local F = {}
ns.Fruit = F
F.WIDTH, F.HEIGHT, F.SPAWN, F.LINE = 304, 360, 35, 84
F.R = { 17, 22, 27, 34, 45, 56, 74, 77 }
F.NAMES = {
    "Windblossom Berries", "Shiny Red Apple", "Tel'Abim Banana", "Heaven Peach",
    "Goldenbark Apple", "Moon Harvest Pumpkin", "Snapvine Watermelon", "Blessed Sunfruit",
}
F.HZ, F.GRACE = 90, 180
local R, W, H, RATE = F.R, F.WIDTH, F.HEIGHT, F.HZ
local max, min, sqrt, abs, floor = math.max, math.min, math.sqrt, math.abs, math.floor

local function finite(x)
    return type(x) == "number" and x > -math.huge and x < math.huge
end

-- Every eight drops have the same mix. The first two bunches let a new
-- player discover Shake. The other fruit are shuffled with a private seed.
-- Cache the current and following bags outside the account save.
local bags = { {}, {} }
local function Bag(seed, index)
    local bag = bags[1 + index % 2]
    if bag.seed == seed and bag.index == index then return bag end
    bag.seed, bag.index = seed, index
    bag[1], bag[2], bag[3], bag[4] = 3, 3, 1, 2
    bag[5], bag[6], bag[7], bag[8] = 1, 3, 4, 2
    local s = (seed * 7919 + index * 104729) % 2147483646 + 1
    local start = index == 0 and 3 or 1
    for i = 8, start + 1, -1 do
        s = (s * 48271) % 2147483647
        local j = start + s % (i - start + 1)
        bag[i], bag[j] = bag[j], bag[i]
    end
    return bag
end

function F.New(seed)
    return {
        seed = seed, balls = {}, drops = 0, score = 0,
        shakes = 0, harvests = 0, chain = 0, bestChain = 0, t = 0, delay = 0,
        hot = 0, rest = 0, danger = 0, partial = 0, idle = true,
    }
end

function F.Next(g, offset)
    local n = g.drops + (offset or 0)
    if g.over then return end
    return Bag(g.seed, floor(n / 8))[1 + n % 8]
end

function F.Multiplier(g)
    return g.harvests + 1
end

-- Clamp only the fruit held above the rim.
function F.Aim(g, x)
    local k = F.Next(g)
    if not k or not finite(x) then return end
    return max(R[k], min(W - R[k], x))
end

function F.CanDrop(g, x)
    local k = F.Next(g)
    if not k or g.delay > 0 or not finite(x) then return false end
    for _, b in ipairs(g.balls) do
        local r, dx, dy = R[b.k] + R[k], b.x - x, b.y - F.SPAWN
        if dx * dx + dy * dy < r * r then return false end
    end
    return true
end

local function Wake(g, delay)
    g.idle, g.rest, g.chain = false, 0, 0
    g.delay, g.hot = delay, g.t
end

function F.Drop(g, x)
    x = F.Aim(g, x)
    if not F.CanDrop(g, x) then return false end
    local k = F.Next(g)
    g.balls[#g.balls + 1] = { k = k, x = x, y = F.SPAWN, vx = 0, vy = 30, angle = 0, spin = 0, born = g.t }
    g.drops = g.drops + 1
    Wake(g, 33)
    return true
end

function F.CanShake(g)
    return not g.over and g.shakes > 0 and #g.balls > 0 and g.delay == 0
end

function F.Shake(g)
    if not F.CanShake(g) then return false end
    g.shakes = g.shakes - 1
    -- Lift the bottom first. Neighbours get different sideways kicks, and
    -- a little inward bias lets stacks at the edges fall back into play.
    for i, b in ipairs(g.balls) do
        local phase = (i * 37 + g.drops * 13 + b.k * 29 + g.shakes * 3) % 101
        b.vy = -185 - 0.58 * b.y - phase * 0.65
        b.vx = (phase - 50) * 4.4 + (W / 2 - b.x) * 0.85
    end
    g.danger = 0
    Wake(g, 50)
    return true
end

-- A harvest removes just the watermelons. Pay this match at the current
-- rate and raise the multiplier for the next match, even in the same chain.
-- A chain bonus goes to every additional merge caused by one drop or shake.
local function Merge(g, i, j, notify)
    local a, b = g.balls[i], g.balls[j]
    local k = a.k + 1
    local x, y = (a.x + b.x) / 2, (a.y + b.y) / 2
    local bonus = (k - 1) * 10 + (g.chain > 0 and 10 or 0) + (k == 8 and 250 or 0)
    bonus = bonus * F.Multiplier(g)
    g.chain = g.chain + 1
    g.bestChain = max(g.bestChain, g.chain)
    g.score = g.score + bonus
    if k == 4 then g.shakes = min(2, g.shakes + 1) end
    table.remove(g.balls, j)
    if k == 8 then
        table.remove(g.balls, i)
        g.harvests = g.harvests + 1
    else
        a.x, a.y = x, y
        a.vx, a.vy = (a.vx + b.vx) * 0.4, min(0, (a.vy + b.vy) * 0.4) - 62
        a.k, a.born, a.angle = k, g.t, (a.angle + b.angle) * 0.5
        a.spin = (a.spin + b.spin) * 0.4
    end
    g.hot = g.t
    if notify then notify(x, y, k, bonus, g.chain, F.Multiplier(g)) end
end

-- Positive spin is clockwise rim speed in pixels/sec. For a disc with
-- inertia m*r^2/2, a friction impulse changes rim speed twice as much as
-- centre speed. Cancel slip where possible, limited by the normal impulse.
local function Friction(slip, limit)
    return max(-limit, min(limit, slip / 3))
end

-- The bunch and peach sit slightly off centre. On a firm landing a small
-- part of the impact turns into roll. Resting contacts never get a kick.
local bias = { [3] = 0.118, [4] = -0.096 }
local function Walls(a)
    local r = R[a.k]
    if a.x < r or a.x > W - r then
        local side = a.x < r and -1 or 1
        a.x = side < 0 and r or W - r
        local speed = a.vx * side
        if speed > 0 then
            local f = Friction(a.spin + side * a.vy, speed * 0.16)
            a.vy, a.spin = a.vy - side * f, a.spin - 2 * f
            a.vx = speed > 42 and -a.vx * 0.29 or 0
        end
    end
    if a.y > H - r then
        a.y = H - r
        if a.vy > 0 then
            if a.vy > 145 and bias[a.k] then
                a.spin = a.spin + a.vy * bias[a.k] * math.cos(a.angle)
            end
            local f = Friction(a.spin - a.vx, a.vy * 0.36)
            a.vx, a.spin = a.vx + f, a.spin - 2 * f
            a.vy = a.vy > 48 and -a.vy * 0.22 or 0
        end
    elseif a.y < r then
        a.y, a.vy = r, abs(a.vy) * 0.15
    end
end

-- Split separation and impulse by inverse mass (mass scales with area).
-- Surface friction trades a little sideways speed for rotation on both
-- fruit. A glancing impact can roll a neighbour into a new match.
local function Collide(a, b, dx, dy, distance2, r)
    local d = sqrt(distance2)
    local nx, ny = 0, 1
    if d > 0.00001 then nx, ny = dx / d, dy / d end
    local ra, rb = R[a.k], R[b.k]
    local share = rb * rb / (ra * ra + rb * rb)
    local other, push = 1 - share, r - d
    a.x, a.y = a.x - nx * share * push, a.y - ny * share * push
    b.x, b.y = b.x + nx * other * push, b.y + ny * other * push
    local vx, vy = a.vx - b.vx, a.vy - b.vy
    local closing = vx * nx + vy * ny
    if closing > 0 then
        local impulse = closing > 55 and closing * 1.19 or closing
        -- At the crown of another fruit the slightly uneven contact
        -- lets a bunch or peach tip off even a nearly centred landing.
        if closing > 145 and abs(nx) < 0.12 then
            local top = ny > 0 and a or b
            local lean = bias[top.k]
            if lean then
                if nx ~= 0 then lean = nx * ny < 0 and abs(lean) or -abs(lean) end
                top.spin = top.spin + closing * lean * (1 - abs(nx) / 0.12)
            end
        end
        local f = Friction(vy * nx - vx * ny + a.spin + b.spin, 0.24 * impulse)
        local ix, iy = nx * impulse - ny * f, ny * impulse + nx * f
        a.vx, a.vy = a.vx - share * ix, a.vy - share * iy
        b.vx, b.vy = b.vx + other * ix, b.vy + other * iy
        a.spin, b.spin = a.spin - 2 * share * f, b.spin - 2 * other * f
    end
end

local function Contacts(g, notify)
    local list = g.balls
    local i = 1
    while i <= #list do
        local a = list[i]
        local j = i + 1
        while j <= #list do
            local b = list[j]
            local dx, r = b.x - a.x, R[a.k] + R[b.k]
            local consumed = false
            if dx < r and dx > -r then
                local dy = b.y - a.y
                if dy < r and dy > -r then
                    local d2 = dx * dx + dy * dy
                    if d2 <= r * r then
                        if a.k == b.k then
                            Merge(g, i, j, notify)
                            if list[i] ~= a then break end
                            consumed = true
                        else
                            Collide(a, b, dx, dy, d2, r)
                        end
                    end
                end
            end
            if not consumed then j = j + 1 end
        end
        if list[i] == a then
            Walls(a)
            i = i + 1
        end
    end
end

local function Step(g, notify)
    g.t = g.t + 1
    if g.delay > 0 then g.delay = g.delay - 1 end
    for _, b in ipairs(g.balls) do
        b.px, b.py = b.x, b.y
        b.vx, b.spin = b.vx * 0.999, b.spin * 0.997
        b.vy = min(700, b.vy + 1130 / RATE)
        b.x, b.y = b.x + b.vx / RATE, b.y + b.vy / RATE
        Walls(b)
    end
    for _ = 1, 3 do Contacts(g, notify) end
    local above, high, moving = false, false, false
    for _, b in ipairs(g.balls) do
        -- A new drop may cross the line safely on its way down. Keep the
        -- basket awake even if it comes to rest during this short window.
        if b.y - R[b.k] < F.LINE then
            above = true
            if g.t - b.born > 42 then high = true end
        end
        -- Apply rolling resistance once per tick, independent of how many
        -- times the solver revisits a contact. Airborne fruit keep spinning.
        if b.y >= H - R[b.k] - 0.01 and b.vy > -20 then
            local loss = 109 / RATE
            b.vx = b.vx > 0 and max(0, b.vx - loss) or min(0, b.vx + loss)
            b.spin = b.spin > 0 and max(0, b.spin - loss) or min(0, b.spin + loss)
        end
        -- A pile can support a load with several opposing contacts.
        -- Ignore tiny residual impulses when the centre is pinned in place.
        local dx, dy = abs(b.x - b.px), abs(b.y - b.py)
        if dx < 0.065 and dy < 0.10 then
            if abs(b.spin) < 42 then b.spin = 0 end
            if dx < 0.02 then b.vx = b.vx * 0.65 end
            b.vy = b.vy * 0.55
        else
            moving = true
        end
        b.angle = b.angle - b.spin / (R[b.k] * RATE)
        if b.angle > math.pi then b.angle = b.angle - 2 * math.pi
        elseif b.angle < -math.pi then b.angle = b.angle + 2 * math.pi end
        if abs(b.spin) > 42 then moving = true end
    end
    g.danger = high and g.danger + 1 or 0
    g.rest = moving and 0 or g.rest + 1
    if g.danger >= F.GRACE then
        g.over = "full"
    elseif not above and g.delay == 0 and (g.rest > 24 or g.t - g.hot > 6 * RATE) then
        g.idle = true
    end
    if g.idle or g.over then
        for _, b in ipairs(g.balls) do b.vx, b.vy, b.spin = 0, 0, 0 end
        g.idle, g.partial = true, 0
    end
end

-- Integrate fixed steps even when the frame rate varies. Bound any catch-up
-- after a long loading stall. The host pauses on combat or a hidden frame.
function F.Update(g, elapsed, notify)
    if g.idle or g.over or not finite(elapsed) or elapsed <= 0 then return end
    g.partial = g.partial + min(elapsed, 0.25) * RATE
    while g.partial >= 0.99999999 and not g.idle do
        g.partial = max(0, g.partial - 1)
        Step(g, notify)
    end
end
