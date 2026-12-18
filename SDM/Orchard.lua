-- One account basket. A run has no day boundary. Only an overflow can
-- set the personal best or improve the guild scores for the finish date.
local _, ns = ...
local F, Games, Daily = ns.Fruit, ns.Games, ns.Daily
local O = {}
ns.Orchard = O
local Lib = LibGuildSync

local function Number(v, low, high)
    return type(v) == "number" and v >= low and v <= high
end
local function Whole(v, low, high)
    return Number(v, low, high) and math.floor(v) == v
end
local function Score(v)
    return Whole(v, 0, Games.MAX_FRUIT_SCORE) and v % 10 == 0
end

local function Valid(g, legacy)
    if type(g) ~= "table" or not Whole(g.seed, 0, 2147483647)
            or not Whole(g.drops, 0, 10000000) or not Score(g.score)
            or not Whole(g.shakes, 0, 2) or not Whole(g.harvests, 0, g.drops / 16)
            or not Whole(g.chain, 0, g.drops) or not Whole(g.bestChain, g.chain, g.drops)
            or not Whole(g.t, 0, 1e12) or not Whole(g.hot, 0, g.t)
            or not Whole(g.delay, 0, 50) or not Whole(g.rest, 0, 1e12)
            or not Whole(g.danger, 0, F.GRACE) or not Number(g.partial, 0, 1)
            or type(g.idle) ~= "boolean" or type(g.balls) ~= "table"
            or #g.balls > math.min(128, g.drops)
            or (g.over ~= nil and (g.over ~= "full" or not g.idle))
            or (g.idle and not g.over and g.delay > 0) then
        return false
    end
    for key in pairs(g.balls) do
        if not Whole(key, 1, #g.balls) then return false end
    end
    for i = 1, #g.balls do
        local b = g.balls[i]
        if type(b) ~= "table" then return false end
        if legacy and b.spin == nil then b.spin = 0 end
        if not Whole(b.k, 1, 7) or not Number(b.x, 0, F.WIDTH) or not Number(b.y, 0, F.HEIGHT)
                or not Number(b.vx, -3000, 3000) or not Number(b.vy, -3000, 3000)
                or not Number(b.angle, -100, 100) or not Number(b.spin, -3000, 3000)
                or not Whole(b.born, 0, g.t) then
            return false
        end
    end
    return true
end

ns.On("Ready", function()
    local save = ns.state.fruit
    -- Earlier previews raised best during play, including abandoned games.
    -- Carry forward the open basket or its known final score, never a guess.
    if not save.game and (save.free or save.daily) then
        local old = save.free
        save.best = 0
        if type(old) == "table" then old.harvests, old.stars = old.stars, nil end
        if Valid(old, true) and not old.daily then
            old.daily, save.game = nil, old
            if old.over then
                save.best = old.score
            elseif #old.balls > 0 then
                -- Resume explicitly and re-settle the larger fruit.
                old.idle, old.rest, old.hot = false, 0, old.t
            end
        end
    end
    save.free, save.daily = nil, nil
    if not Score(save.best) then save.best = 0 end
    if not Valid(save.game) then save.game = nil end
end)

function O.Get()
    local save = ns.state.fruit
    if not save.game then save.game = F.New(Lib.Now() % 2147483646) end
    return save.game
end

function O.Reset()
    if InCombatLockdown() or not ns.ActiveGuild() then return false end
    ns.state.fruit.game = F.New((O.Get().seed + 104729) % 2147483646)
    return true
end

function O.Block(g)
    if not ns.ActiveGuild() then return "Waiting for the guild roster" end
    if InCombatLockdown() then return "Paused in combat" end
    if g.over then return "Finished" end
end

function O.Drop(x)
    local g = O.Get()
    if O.Block(g) then return false end
    return F.Drop(g, x)
end

function O.Shake()
    local g = O.Get()
    if O.Block(g) then return false end
    return F.Shake(g)
end

function O.Tick(dt, notify)
    local g = O.Get()
    if g.idle or O.Block(g) then return false end
    F.Update(g, dt, notify)
    if g.over == "full" then
        local save = ns.state.fruit
        g.record = g.score > save.best
        if g.record then save.best = g.score end
        -- A new daily high can be lower than a standing week or month high.
        local mine = O.Board("day").mine
        if (not mine or g.score > mine.score) and Games.PublishFruit(g.score) then
            ns.G.Sync.BroadcastOwn()
            ns.Fire("GamesChanged")
        end
    end
    return true
end

-- Keep the strongest finished run across a main and all linked characters.
local boards = {}
function O.Board(period)
    if period ~= "week" and period ~= "month" then period = "day" end
    local now = Lib.Now()
    local today = Daily.Today(now)
    if boards.dayNumber ~= today or boards.rev ~= Games.revision then
        boards = { dayNumber = today, rev = Games.revision }
    end
    if boards[period] then return boards[period] end
    local start = Games.PeriodStart(period, today)
    local groups, records = Games.GroupedResults()
    local offset = ns.ServerOffset()
    local mine = ns.MainOf(ns.MyGUID()) or ns.MyGUID()
    local rows = {}
    local board = { period = period, today = today, start = start, rows = rows }
    for person, group in pairs(groups) do
        local best, when
        for _, guid in ipairs(group) do
            local score, stamp = Games.FruitScore(records[guid].sc, start, today, offset, now)
            if score and (not best or score > best or (score == best and stamp < when)) then
                best, when = score, stamp
            end
        end
        if best then
            local row = { person = person, score = best, t = when }
            rows[#rows + 1] = row
            if person == mine then board.mine = row end
        end
    end
    table.sort(rows, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.t ~= b.t then return a.t < b.t end
        return a.person < b.person
    end)
    for i, row in ipairs(rows) do
        local prev = rows[i - 1]
        row.place = prev and prev.score == row.score and prev.place or i
    end
    boards[period] = board
    return board
end
