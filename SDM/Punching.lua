-- Punching.lua. Shared attempts, daily races and best finishes of the month by main.
local _, ns = ...
local P, Data = ns.Punch, ns.Punch.Data
P.Clock = GetTimePreciseSec or GetTime
local race, cache

local function invalidate() cache = nil end
local function state(day)
    if not cache or cache.date ~= day then cache = { date=day, boards={} } end
    return cache
end

-- If two linked accounts started before receiving each other's markers,
-- both peers honor the earliest three starts. Break same-second ties by GUID.
local function insert(list, guid, v)
    local i = #list + 1
    while i > 1 do
        local prev = list[i-1]
        if prev.t < v.t or (prev.t == v.t and prev.guid < guid) then break end
        i = i-1
    end
    if i > P.LIMIT then return end
    table.insert(list, i, { guid=guid, t=v.t, d=v.d, ms=v.ms, errors=v.e })
    list[P.LIMIT+1] = nil
end

local function records()
    local guild = Data.CurrentGuild()
    return guild and guild.members or {}
end

function P.History()
    local day = ns.Daily.Today()
    local c = state(day)
    if not c.mine then
        local me, members = ns.MainOf(ns.MyGUID()), ns.Members()
        c.mine = {}
        for guid, record in pairs(records()) do
            if members[guid] and ns.MainOf(guid) == me then
                for _, v in ipairs(record.runs) do
                    if v.d == day then insert(c.mine, guid, v) end
                end
            end
        end
    end
    return c.mine
end

local function better(a, b)
    if a.wpm ~= b.wpm then return a.wpm > b.wpm end
    return a.person < b.person
end

-- The common case is a single character. Only build and sort a GUID list
-- when more than one character with runs belongs to the same person.
local function groupByMain(all)
    local groups, members = {}, ns.Members()
    for guid, record in pairs(all) do
        if members[guid] and #record.runs > 0 then
            local person = ns.MainOf(guid)
            local group = groups[person]
            if not group then
                groups[person] = guid
            elseif type(group) == "string" then
                groups[person] = {group, guid}
            else
                group[#group+1] = guid
            end
        end
    end
    for _, group in pairs(groups) do
        if type(group) == "table" then table.sort(group) end
    end
    return groups
end

local function faster(v, best)
    return v.ms > 0 and (not best or v.ms < best.ms or (v.ms == best.ms and
        (v.e < best.e or (v.e == best.e and v.t < best.t))))
end

-- The store already bounds each character to three starts per day, sorted
-- oldest first. Walk backwards and stop before the selected period.
local EMPTY = {}
local function bestRun(group, all, first, day, slots)
    local best
    if type(group) == "string" then
        local runs = all[group] and all[group].runs or EMPTY
        for i = #runs, 1, -1 do
            local v = runs[i]
            if v.d < first then break end
            if v.d <= day and faster(v,best) then best = v end
        end
        return best
    end
    -- One reusable array of up to 93 references, including unfinished
    -- starts. Visiting GUIDs in order breaks same-second ties as in History.
    for _, guid in ipairs(group) do
        local runs = all[guid] and all[guid].runs or EMPTY
        for i = #runs, 1, -1 do
            local v = runs[i]
            if v.d < first then break end
            if v.d <= day then
                local last = (v.d-first+1)*P.LIMIT
                local pos = last-P.LIMIT+1
                while pos <= last and slots[pos] and slots[pos].t <= v.t do pos = pos+1 end
                if pos <= last then
                    for j = last, pos+1, -1 do slots[j] = slots[j-1] end
                    slots[pos] = v
                end
            end
        end
    end
    for _, v in pairs(slots) do if faster(v,best) then best = v end end
    wipe(slots)
    return best
end

function P.Board(period)
    if period ~= "week" and period ~= "month" then period = "day" end
    local day = ns.Daily.Today()
    local c = state(day)
    if not c.boards[period] then
        local start, all = ns.Games.PeriodStart(period, day), records()
        local rows, slots = {}, {}
        c.groups = c.groups or groupByMain(all)
        for person, group in pairs(c.groups) do
            local best = bestRun(group, all, start, day, slots)
            if best then
                rows[#rows+1] = { person=person, wpm=P.Speed(best.ms), ms=best.ms,
                    errors=best.e, t=best.t, d=best.d }
            end
        end
        table.sort(rows, better)
        local me, mine = ns.MainOf(ns.MyGUID())
        for i, item in ipairs(rows) do
            item.place = i > 1 and item.wpm == rows[i-1].wpm and rows[i-1].place or i
            if item.person == me then mine = item end
        end
        c.boards[period] = { rows=rows, mine=mine }
    end
    local result = c.boards[period]
    return result.rows, result.mine, result.mine and result.mine.place
end

local function eligible(r)
    for _, v in ipairs(P.History()) do
        if v.t == r.stamp and v.guid == ns.MyGUID() then return true end
    end
end

function P.Current()
    local day = ns.Daily.Today()
    if not race or race.day ~= day then
        race = P.New(day)
    elseif race.stamp and not race.invalid and not eligible(race) then
        race.invalid = #P.History() >= P.LIMIT and "Three earlier attempts already counted."
            or "Start could not be verified."
        race.ms = nil
    end
    return race
end

-- Use the local history immediately. Guild sync continues in the background.
-- Current and Board enforce the earliest three starts as records arrive.
function P.StartBlock()
    if not ns.ActiveGuild() then return "Waiting for the guild roster" end
    if InCombatLockdown() then return "In combat" end
    if #P.History() >= P.LIMIT then return "No attempts left today" end
end

function P.Restart()
    local r = P.Current()
    if (r.ms or r.invalid) and not P.StartBlock() then
        race = P.New(r.day)
        return true
    end
end

function P.Type(c, expected)
    if not P.Printable(c) then return "ignored" end
    local now, r = P.Clock(), P.Current()
    if expected and expected ~= r then return "blocked" end
    if r.ms or r.invalid then return "ignored" end
    if not r.start then
        if P.StartBlock() then return "blocked" end
        r.stamp = P.WriteStart(r.day)
        if not r.stamp then return "blocked" end
    elseif not ns.ActiveGuild() or InCombatLockdown() then
        return "blocked"
    end
    local action = P.Key(r, c, now)
    if action == "finished" and not P.WriteFinish(r) then
        r.invalid, r.ms = "Start could not be verified.", nil
        return "invalid"
    end
    return action
end

ns.On("HomeReady", invalidate)
ns.On("LeftHome", function() race, cache = nil, nil end)
P.On("RecordChanged", invalidate)
P.On("DataChanged", function()
    invalidate()
    ns.Fire("GamesChanged")
end)
ns.On("DataChanged", invalidate)
ns.On("RosterUpdated", invalidate)
