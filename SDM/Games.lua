-- Games.lua: the mini-games of the Monkeying Around tab, and their results.
--
-- Results travel on a channel of their own (ns.G, prefix "SDMGames"), new in
-- 0.5.9: an older SDM doesn't listen on it, and a result never resends
-- anything else. A member's record holds their own results, newest first:
--   sc  { { g = game, d = the day (Daily.Today), n = tries, t = when } }
-- one per game number per day. Neither guesses nor dropped fruit are shared.
-- Going Bananas keeps the best finishes for today, this week and this month:
-- SDM 1.0.0 and older still show daily and weekly boards.
--
-- Game 1: five letters, six tries, the same for the whole guild on a day
-- (Daily.Deal). A try is marked letter by letter: 2 in its place, 1 elsewhere,
-- 0 not there (a letter counts as often as it is there). Any five letters are
-- a try. Progress is private to this account (ns.state.daily). An attempt
-- marker locks linked accounts once it arrives through guild sync. A win
-- goes into the record of the character that finished it.
--
-- The first finish of a main or linked alt counts each realm day. The board
-- scores each solved puzzle from six points in one try down to one in six.
local _, ns = ...
local Lib = LibGuildSync
local G = ns.G
local Pack, Data = G.Pack, G.Data
local Daily = ns.Daily

local Games = {}
ns.Games = Games

Games.FIVE, Games.FRUIT = 1, 5  -- 2 to 4 were retired with earlier previews
Games.revision = 0
Games.TRIES, Games.LETTERS = 6, 5
local MAX_GAME = 31      -- the game numbers a record may hold (room for games to come)
local MAX_TRIES = 250
local MAX_RESULTS = 60
local KEEP_DAYS = 31     -- a full calendar month, within the 0.5.9 record limit
-- 0.5.9 and 0.5.10 preserve these values while relaying a game record,
-- but exclude anything over six tries from their Monkey Word boards.
local STARTED, FINISHED = 249, 250
Games.STARTED = STARTED
local FORMAT = 1

Pack.LIMITS = { text = 48, list = 10 }
G.Sync.QUICK_KINDS.S = true

-- Records ------------------------------------------------------------------------------

local function Section(writer, fill)
    local body = Pack.Writer()
    fill(body)
    writer:Str(body:Result())
end

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(FORMAT)
    Section(w, function(s) -- results
        local list = record.sc or {}
        s:UInt(#list)
        for _, result in ipairs(list) do
            s:Byte(result.g)
            s:UInt(result.d)
            s:Byte(result.n)
            s:UInt(result.t)
        end
    end)
    writer:Str(w:Result())
end

function Pack.ReadRecord(reader)
    reader = reader:Sub(reader:UInt())
    local guid = reader:Str(40)
    local record = { n = reader:Str(48), t = reader:UInt(), av = reader:UInt(), rl = reader:Str() }
    if record.n == "" then
        record.n = nil
    end
    if record.rl == "" then
        record.rl = nil
    end
    if reader:AtEnd() or reader:Byte() < 1 or reader:AtEnd() then
        return guid, record
    end
    local s = reader:Sub(reader:UInt())
    local count = s:UInt()
    if count > MAX_RESULTS then
        error("too many results", 0)
    end
    record.sc = {}
    for i = 1, count do
        record.sc[i] = { g = s:Byte(), d = s:UInt(), n = s:Byte(), t = s:UInt() }
    end
    return guid, record
end

local function Whole(value, min, max)
    return type(value) == "number" and value == math.floor(value) and value >= min and value <= max
end

function Data.CleanRecord(record, now)
    local clean = Data.CleanBase(record, now)
    if not clean then
        return nil
    end
    clean.sc = {}
    local seen = {}
    for _, result in ipairs(type(record.sc) == "table" and record.sc or {}) do
        if type(result) == "table" and Whole(result.g, 1, MAX_GAME) and Whole(result.d, 10000, 99999) and Whole(result.n, 1, MAX_TRIES)
                and Whole(result.t, Lib.MIN_TIME, now and now + 300 or 1e12) and #clean.sc < MAX_RESULTS then
            local key = result.g .. ":" .. result.d
            if not seen[key] then
                seen[key] = true
                clean.sc[#clean.sc + 1] = { g = result.g, d = result.d, n = result.n, t = result.t }
            end
        end
    end
    return clean
end

Data.STATS = 1
function Data.Stats(record)
    return #(record.sc or {})
end

function Data.NewOwnRecord()
    return { t = 0, sc = {} }
end

-- Our own record from someone else's copy (a reinstall): take what ours lacks.
function Data.AdoptOwn(own, record)
    if (own.sc == nil or #own.sc == 0) and type(record.sc) == "table" and #record.sc > 0 then
        own.sc = record.sc
        return true
    end
    return false
end

function G.Sync.OwnReady()
    return ns.ready == true and not ns.outside
end

local function Records()
    local guild = Data.CurrentGuild()
    return guild and guild.members or {}
end

-- The game ---------------------------------------------------------------------------------

-- What was typed, as a try: its letters, upper case, five at most.
function Games.Clean(text)
    if type(text) ~= "string" then
        return ""
    end
    return (text:upper():gsub("[^A-Z]", "")):sub(1, Games.LETTERS)
end

-- A try against the day's letters: { 2 | 1 | 0, ... }.
function Games.Marks(try, target)
    local marks, left = {}, {}
    for i = 1, Games.LETTERS do
        local letter = target:sub(i, i)
        if try:sub(i, i) == letter then
            marks[i] = 2
        else
            left[letter] = (left[letter] or 0) + 1
        end
    end
    for i = 1, Games.LETTERS do
        if not marks[i] then
            local letter = try:sub(i, i)
            if (left[letter] or 0) > 0 then
                left[letter] = left[letter] - 1
                marks[i] = 1
            else
                marks[i] = 0
            end
        end
    end
    return marks
end

-- Today's game for this account: { d = the day, g = { the tries so far },
-- owner = starter, won, by = finisher }. A new day starts a new one.
function Games.State()
    local day = Daily.Today()
    local all = ns.state.daily
    local state = all[Games.FIVE]
    if type(state) ~= "table" or state.d ~= day or type(state.g) ~= "table" then
        state = { d = day, g = {} }
        all[Games.FIVE] = state
    end
    return state
end

local function FinishedHere(state)
    return state.won == true or #state.g >= Games.TRIES
end

-- Only share that a game has started or finished. Guesses stay in the
-- account's saved state. A local character switch can resume that state.
local plays = {}
function Games.LinkedPlay(game, day)
    local me = ns.MyGUID()
    local person = ns.MainOf(me)
    local play = plays[game]
    if play and play.d == day and play.person == person then return play end
    local members = ns.Members()
    play = { d = day, person = person }
    plays[game] = play
    for guid, record in pairs(Records()) do
        if members[guid] and record.sc and #record.sc > 0 and ns.MainOf(guid) == person then
            for _, result in ipairs(record.sc) do
                local n = result.n
                if result.g == Games.FIVE and game == Games.FIVE and result.d == day
                        and (n <= Games.TRIES or n == STARTED or n == FINISHED) then
                    -- A finished game always closes the day. If starts cross
                    -- in flight, only the first character may keep playing.
                    local done = n ~= STARTED
                    if not play.guid or (done and not play.done) or (done == play.done and
                            (result.t < play.t or (result.t == play.t and guid < play.guid))) then
                        play.guid, play.t, play.done, play.n = guid, result.t, done, n
                    end
                end
            end
        end
    end
    return play
end

-- LibGuildSync staggers its first hello (2 seconds plus 8-15 seconds).
-- Once it has started, wait out the initial transfers of both character
-- links and game results. Later syncs must not interrupt normal play.
local checkingLinks, checkingScores
local function CheckLogin()
    if not ns.ready then return end
    if checkingLinks and ns.Sync.Describe() == Lib.TextsFor(ns)["idle"] then checkingLinks = false end
    if checkingScores and G.Sync.Describe() == Lib.TextsFor(G)["idle"] then checkingScores = false end
    if checkingLinks or checkingScores then
        ns.Debounce("CheckDailySync", 2, CheckLogin)
    else
        ns.Fire("GamesChanged")
    end
end

ns.On("HomeReady", function()
    checkingLinks, checkingScores = true, true
    ns.Debounce("CheckDailySync", 18, CheckLogin)
end)

function Games.SyncReason()
    if G.Comm.IsPaused() or ns.Try(C_ChatInfo.InChatMessagingLockdown) then
        return "Waiting for guild sync"
    end
    if checkingLinks or checkingScores then return "Checking today's game" end
end

-- A second return value of true allows a private draft while we wait.
-- Any reason still blocks Games.Try, including a temporary check.
function Games.LockReason(state)
    if FinishedHere(state) then return nil end
    if not ns.ActiveGuild() then return "Waiting for the guild roster", true end
    local found = Games.LinkedPlay(Games.FIVE, state.d)
    if found.guid then
        if found.done then return "Already played today" end
        if #state.g == 0 or state.owner ~= found.guid then
            return "Started on " .. ns.NameOf(found.guid)
        end
    end
    if #state.g == 0 then
        local reason = Games.SyncReason()
        if reason then return reason, true end
    end
end

function Games.Over(state)
    return FinishedHere(state) or Games.LockReason(state) ~= nil
end

-- The tries so far with their marks: { { try = "ABCDE", marks = { ... } } }.
function Games.Rows(state)
    local target = Daily.Deal(Games.FIVE, state.d)
    local rows = {}
    for i, try in ipairs(state.g) do
        rows[i] = { try = try, marks = Games.Marks(try, target) }
    end
    return rows
end

-- What the tries so far say of each letter: [letter] = its best mark.
function Games.Letters(state, rows)
    local known = {}
    for _, row in ipairs(rows or Games.Rows(state)) do
        for i = 1, Games.LETTERS do
            local letter = row.try:sub(i, i)
            known[letter] = math.max(known[letter] or 0, row.marks[i])
        end
    end
    return known
end

-- The day's letters, once the game is over (to show after six misses).
function Games.Reveal(state)
    return FinishedHere(state) and Daily.Deal(Games.FIVE, state.d) or nil
end

local cache

function Games.Invalidate()
    cache = nil
    wipe(plays)
    Games.revision = Games.revision + 1
end

-- Scores are in tens. A result holds one base-125 digit. Values 126..250
-- mean another digit follows. Older clients can relay the whole block.
-- Its day and timestamp belong to the finish, even if play began earlier.
local BASE, PARTS = 125, 7
local LAST_FRUIT = Games.FRUIT + PARTS - 1
Games.MAX_FRUIT_SCORE = (BASE ^ PARTS - 1) * 10

local function ReadFruit(list, index, offset, now)
    local first = list[index]
    local stamp, day = first.t, first.d
    if not Whole(stamp, Lib.MIN_TIME, now + 300) then return end
    -- The realm offset can change by an hour between finishing and reading.
    local age = stamp + offset - day * ns.DAY
    if age < -3600 or age >= ns.DAY + 3600 then return end
    local total, scale = 0, 10
    for part = 0, PARTS - 1 do
        local r = list[index + part]
        if not r or r.g ~= Games.FRUIT + part or r.d ~= day or r.t ~= stamp
                or not Whole(r.n, 1, 2 * BASE) then return end
        total = total + (r.n - 1) % BASE * scale
        if r.n <= BASE then
            if part > 0 and r.n == 1 then return end
            return total, index + part
        end
        scale = scale * BASE
    end
end

function Games.FruitScore(list, start, today, offset, now)
    local best, stamp, head, tail
    for i, r in ipairs(list) do
        if r.g == Games.FRUIT and r.d >= start and r.d <= today then
            local score, last = ReadFruit(list, i, offset, now)
            if score and (not best or score > best or (score == best and r.t < stamp)) then
                best, stamp, head, tail = score, r.t, i, last
            end
        end
    end
    return best, stamp, head, tail
end

-- Keep only the distinct winners for the three open periods. The week can
-- start in the previous month, so neither window can replace the other.
-- At most 3 * 7 fruit entries and 31 words fit under the old 60-entry cap.
local function Prune(list, today)
    local before, keep = #list, nil
    for i = before, 1, -1 do
        local r = list[i]
        if r.g >= Games.FRUIT and r.g <= LAST_FRUIT then
            if not keep then
                keep = {}
                local offset, now = ns.ServerOffset(), Lib.Now()
                for _, period in ipairs({"day", "week", "month"}) do
                    local start = Games.PeriodStart(period, today)
                    local _, _, head, tail = Games.FruitScore(list, start, today, offset, now)
                    if head then
                        for j = head, tail do keep[j] = true end
                    end
                end
            end
            if not keep[i] then table.remove(list, i) end
        elseif (r.g >= 2 and r.g < Games.FRUIT) or r.d <= today - KEEP_DAYS then
            table.remove(list, i)
        end
    end
    return before ~= #list
end

local function Changed(record)
    while #record.sc > MAX_RESULTS do table.remove(record.sc) end
    Games.Invalidate()
    Data.TouchOwn(record, "S")
    return true
end

function Games.PublishFruit(score)
    if not Whole(score, 0, Games.MAX_FRUIT_SCORE) or score % 10 ~= 0 then return false end
    local record = Data.GetOwnRecord(true)
    if not record then return false end
    local now = Lib.Now()
    local today = Daily.Today(now)
    local list = record.sc or {}
    local prev = Games.FruitScore(list, today, today, ns.ServerOffset(), now)
    if prev and prev >= score then return false end
    record.sc = list
    local left, i = score / 10, 1
    repeat
        local digit = left % BASE
        left = math.floor(left / BASE)
        local n = digit + 1 + (left > 0 and BASE or 0)
        table.insert(list, i, {g = Games.FRUIT + i - 1, d = today, n = n, t = now})
        i = i + 1
    until left == 0
    Prune(list, today)
    return Changed(record)
end

-- Writes a result into our record: one for a game on a day.
function Games.Publish(game, day, tries)
    if game >= 2 and game <= LAST_FRUIT then return false end
    local record = Data.GetOwnRecord(true)
    if not record then
        return false
    end
    record.sc = record.sc or {}
    for i, result in ipairs(record.sc) do
        if result.g == game and result.d == day then
            -- Only a reservation can turn into a result.
            if game ~= Games.FIVE or result.n ~= STARTED or tries == STARTED then
                return false
            end
            table.remove(record.sc, i)
            break
        end
    end
    Prune(record.sc, Daily.Today())
    table.insert(record.sc, 1, { g = game, d = day, n = tries, t = Lib.Now() })
    return Changed(record)
end

-- A try at today's game. True when it was taken (five letters, game not over).
function Games.Try(text)
    local state = Games.State()
    local try = Games.Clean(text)
    if Games.Over(state) or #try ~= Games.LETTERS then
        return false
    end
    state.owner = state.owner or ns.MyGUID()
    state.g[#state.g + 1] = try
    local score
    if try == Daily.Deal(Games.FIVE, state.d) then
        state.won, state.by = true, ns.MyGUID()
        score = #state.g
    elseif #state.g == Games.TRIES then
        state.by, score = ns.MyGUID(), FINISHED
    elseif #state.g == 1 then
        score = STARTED
    end
    if score and Games.Publish(Games.FIVE, state.d, score) then
        -- Send the marker or result immediately. Never send the letters.
        G.Sync.BroadcastOwn()
    end
    ns.Fire("GamesChanged")
    return true
end

-- Realm days are Unix days. Day zero was a Thursday.
function Games.PeriodStart(period, day)
    if period == "week" then
        return day - (day + 3) % 7
    elseif period == "month" then
        return day - date("!*t", day * ns.DAY).day + 1
    end
    return day
end

-- Group once per character, not once per winning day. Processing lower
-- GUIDs first gives both games the same answer on same-second ties.
function Games.GroupedResults()
    local members, records, groups = ns.Members(), Records(), {}
    for guid, record in pairs(records) do
        if members[guid] and record.sc and #record.sc > 0 then
            local person = ns.MainOf(guid) or guid
            local group = groups[person] or {}
            groups[person] = group
            group[#group + 1] = guid
        end
    end
    for _, group in pairs(groups) do
        if #group > 1 then table.sort(group) end
    end
    return groups, records
end

-- Pick one finish per main and realm day. If two accounts played before
-- their first sync, a later win cannot replace an earlier loss.
function Games.Board(game, day, period)
    game, day, period = game or Games.FIVE, day or Daily.Today(), period or "day"
    local key = game .. ":" .. day .. ":" .. period
    if cache and cache[key] then
        return cache[key]
    end
    local start = Games.PeriodStart(period, day)
    local groups, records = Games.GroupedResults()
    local list, first = {}, {}
    for person, group in pairs(groups) do
        for _, guid in ipairs(group) do
            for _, result in ipairs(records[guid].sc) do
                local d = result.d
                if result.g == game and d >= start and d <= day
                        and (game ~= Games.FIVE or result.n <= Games.TRIES or result.n == FINISHED)
                        and (not first[d] or result.t < first[d].t) then
                    first[d] = result
                end
            end
        end
        if next(first) then
            local wins, points, best = 0, 0, nil
            for _, result in pairs(first) do
                if game ~= Games.FIVE or result.n <= Games.TRIES then
                    wins = wins + 1
                    points = points + (game == Games.FIVE and Games.TRIES + 1 - result.n or 0)
                    if not best or result.n < best.n or (result.n == best.n and result.t < best.t) then
                        best = result
                    end
                end
            end
            if best then
                list[#list + 1] = { guid = person, person = person, wins = wins, points = points, n = best.n, t = best.t, d = best.d }
            end
            wipe(first)
        end
    end
    table.sort(list, function(a, b)
        if a.points ~= b.points then
            return a.points > b.points
        elseif a.t ~= b.t then
            return a.t < b.t
        end
        return a.guid < b.guid
    end)
    for i, row in ipairs(list) do
        local prev = list[i - 1]
        row.place = prev and prev.points == row.points and prev.place or i
    end
    cache = cache or {}
    cache[key] = list
    return list
end

-- Our record kept small, and a win of ours that isn't in it yet (made before
-- the guild was known) written now.
function Games.Tidy()
    local record = Data.GetOwnRecord(true)
    if not record then
        return
    end
    record.sc = record.sc or {}
    if Prune(record.sc, Daily.Today()) then
        Games.Invalidate()
        Data.TouchOwn(record, "S")
    end
    local state = Games.State()
    if state.won and state.by == ns.MyGUID() then
        Games.Publish(Games.FIVE, state.d, #state.g)
    elseif not state.won and #state.g > 0 then
        -- Pick up an unfinished game or loss saved by an older SDM.
        state.owner = state.owner or ns.MyGUID()
        if (state.by or state.owner) == ns.MyGUID() then
            Games.Publish(Games.FIVE, state.d, FinishedHere(state) and FINISHED or STARTED)
        end
    end
end

G.On("RecordChanged", Games.Invalidate)
ns.On("LeftHome", Games.Invalidate)
G.On("DataChanged", function()
    Games.Invalidate()
    ns.Fire("GamesChanged")
end)
ns.On("DataChanged", Games.Invalidate)
ns.On("RosterUpdated", Games.Invalidate)
ns.On("Ready", Games.Tidy)
