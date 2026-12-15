-- Polls.lua: polls the officers put to the guild.
--
-- Polls travel on a channel of their own (ns.P, prefix "SDMPolls"), so a vote
-- never resends a profile. Members on an SDM before 0.5.6 don't listen on it:
-- they neither keep nor pass on any of this, which is the point, because a
-- record section an older SDM doesn't know is dropped on its way through one.
--
-- Each member's record on that channel holds what is theirs:
--   pl  the polls they posted (officers) { { id, t, ex, mu, se, cl, q, o } }:
--       ex when it closes; mu 1: voters may pick more than one answer; se 1:
--       totals only (nobody is shown who voted for what); cl > 0: its author
--       closed it early, then; q the question; o its answers
--   pv  their own votes { { p = poll key ("<author GUID>:<id>"), c, t } }:
--       c the answers picked, as bits (answer i: 2 ^ (i - 1)); 0: taken back
--   px  votes whispered to them for their own polls, by members without SDM
--       { { id = the poll's id, g = the voter's GUID, c, t } }
--   pc  an officer's changes to another officer's poll
--       { { p = poll key, k = 1 closed | 2 removed, t } }
--
-- A seventh answer (0.5.9). An SDM from 0.5.6 to 0.5.8 reads polls of up to
-- six answers and votes for the first six, and raises on a seventh: it would
-- throw away the whole record, with whatever followed it in the same message,
-- at every sync. So what such an SDM can't read never reaches its reader: a
-- poll with seven answers, and a vote that picks a seventh, are written in
-- three sections of their own after the four it knows (it stops reading
-- there). In memory they sit in pl, pv and px with the rest. A member on one
-- of those versions doesn't see a seven-answer poll (they can vote by
-- whisper, like members without SDM); everything else works for them as
-- before. A record with nothing of the kind is written exactly as it was.
--
-- Everyone reads them the same way (Polls.Build):
--   a poll counts while its author is an officer in the guild;
--   one vote per person: a main and its alts are one voter, and the newest
--     vote wins (a vote can be changed or taken back while the poll is open);
--   only votes cast while the poll was open count.
--
-- "Totals only" hides the names on screen. The votes still travel in members'
-- own records, like everything else SDM shares: kept off the screen, not secret.
--
-- Ideas from other guild addons (no code copied): Guild Together Forever (a
-- closing time, totals only, one vote per player, and "!vote" by whisper for
-- members without the addon), GuildDB and Guild Hall (two to a handful of
-- answers, officers close and remove, results kept), Z-Guild Manager (a vote
-- can be changed or taken back before closing).
local _, ns = ...
local Lib = LibGuildSync
local P = ns.P
local Pack, Data = P.Pack, P.Data

local Polls = {}
ns.Polls = Polls

Polls.MAX_POLLS = 8                         -- polls one officer can have up at once
Polls.MIN_OPTIONS, Polls.MAX_OPTIONS = 2, 7
-- What an SDM before 0.5.9 reads (see above): six answers, and votes for them.
Polls.OLD_OPTIONS = 6
Polls.WIDE_SINCE = Lib.VersionNumber("0.5.9")   -- the first SDM that shows a seventh answer
local OLD_MASKS = 2 ^ Polls.OLD_OPTIONS
Polls.QUESTION_MAX, Polls.OPTION_MAX = 120, 50
Polls.DAYS = { 1, 3, 7, 14 }                -- how long a poll can stay open
Polls.DEFAULT_DAYS = 7
Polls.KEEP_DAYS = 30                        -- a closed poll stays readable this long
local MAX_DAYS = 14
local MAX_VOTES, MAX_PROXIES, MAX_CONTROLS = 40, 300, 30
local FORGET_DAYS = 60                      -- our votes and changes on polls this old are dropped
local CLOSE, REMOVE = 1, 2
local FORMAT = 1

local LIM = { guid = 40, key = 60 }
Pack.LIMITS = { text = Polls.QUESTION_MAX, list = 10 }
P.Sync.QUICK_KINDS.P = true
P.Sync.QUICK_KINDS.V = true

-- Answers picked, as bits -------------------------------------------------------------------

local function Has(mask, index)
    return math.floor(mask / 2 ^ (index - 1)) % 2 == 1
end
Polls.Has = Has

local function Picked(mask, count)
    local n = 0
    for index = 1, count do
        if Has(mask, index) then
            n = n + 1
        end
    end
    return n
end

-- A vote the poll can take: answers it has, and only one unless it allows more.
local function ValidMask(mask, poll)
    if type(mask) ~= "number" or mask ~= math.floor(mask) or mask < 0 or mask >= 2 ^ #poll.o then
        return false
    end
    return poll.mu == 1 or Picked(mask, #poll.o) <= 1
end

-- Records ------------------------------------------------------------------------------

local function Section(writer, fill)
    local body = Pack.Writer()
    fill(body)
    writer:Str(body:Result())
end

-- More than an SDM before 0.5.9 reads: a poll with a seventh answer, a vote
-- that picks one.
local function WidePoll(poll)
    return #poll.o > Polls.OLD_OPTIONS
end

local function WideVote(vote)
    return vote.c >= OLD_MASKS
end

-- A list in two, in its order: the entries without, and with, what wide(entry) finds.
local function Split(list, wide)
    local plain, more = {}, {}
    for _, entry in ipairs(list or {}) do
        if wide(entry) then
            more[#more + 1] = entry
        else
            plain[#plain + 1] = entry
        end
    end
    return plain, more
end

-- Two lists that are each in order (before(a, b): a comes first) as one.
local function Merge(first, second, before)
    if #second == 0 then
        return first
    end
    local merged, i, j = {}, 1, 1
    while i <= #first or j <= #second do
        if j > #second or (i <= #first and not before(second[j], first[i])) then
            merged[#merged + 1] = first[i]
            i = i + 1
        else
            merged[#merged + 1] = second[j]
            j = j + 1
        end
    end
    return merged
end

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(FORMAT)

    -- what an older SDM reads, and what only 0.5.9 does (see the top)
    local polls, widePolls = Split(record.pl, WidePoll)
    local votes, wideVotes = Split(record.pv, WideVote)
    local whispered, wideWhispered = Split(record.px, WideVote)

    local function WritePolls(s, list)
        s:UInt(#list)
        for _, poll in ipairs(list) do
            s:UInt(poll.id)
            s:UInt(poll.t)
            s:UInt(poll.ex)
            s:Byte(poll.mu or 0)
            s:Byte(poll.se or 0)
            s:UInt(poll.cl or 0)
            s:Str(poll.q)
            s:Byte(#poll.o)
            for _, option in ipairs(poll.o) do
                s:Str(option)
            end
        end
    end
    local function WriteVotes(s, list)
        s:UInt(#list)
        for _, vote in ipairs(list) do
            s:Str(vote.p)
            s:UInt(vote.c)
            s:UInt(vote.t)
        end
    end
    local function WriteWhispered(s, list)
        s:UInt(#list)
        for _, vote in ipairs(list) do
            s:UInt(vote.id)
            s:Str(vote.g)
            s:UInt(vote.c)
            s:UInt(vote.t)
        end
    end

    Section(w, function(s) -- polls
        WritePolls(s, polls)
    end)
    Section(w, function(s) -- our votes
        WriteVotes(s, votes)
    end)
    Section(w, function(s) -- votes whispered to us
        WriteWhispered(s, whispered)
    end)
    Section(w, function(s) -- our changes to other officers' polls
        local list = record.pc or {}
        s:UInt(#list)
        for _, change in ipairs(list) do
            s:Str(change.p)
            s:Byte(change.k)
            s:UInt(change.t)
        end
    end)
    -- seven answers: only when there is something of the kind, so that any
    -- other record is written as an older SDM writes it
    if #widePolls + #wideVotes + #wideWhispered > 0 then
        Section(w, function(s)
            WritePolls(s, widePolls)
        end)
        Section(w, function(s)
            WriteVotes(s, wideVotes)
        end)
        Section(w, function(s)
            WriteWhispered(s, wideWhispered)
        end)
    end

    writer:Str(w:Result())
end

local function ReadSection(reader, read)
    if reader:AtEnd() then
        return
    end
    read(reader:Sub(reader:UInt()))
end

function Pack.ReadRecord(reader)
    reader = reader:Sub(reader:UInt())
    local guid = reader:Str(LIM.guid)
    local record = { n = reader:Str(48), t = reader:UInt(), av = reader:UInt(), rl = reader:Str() }
    if record.n == "" then
        record.n = nil
    end
    if record.rl == "" then
        record.rl = nil
    end
    if reader:AtEnd() or reader:Byte() < 1 then
        return guid, record
    end

    local function ReadPolls(s)
        local count = s:UInt()
        if count > Polls.MAX_POLLS then
            error("too many polls", 0)
        end
        local list = {}
        for i = 1, count do
            local poll = { id = s:UInt(), t = s:UInt(), ex = s:UInt(), mu = s:Byte(), se = s:Byte(), cl = s:UInt() }
            poll.q = s:Str(Polls.QUESTION_MAX)
            local options = s:Byte()
            if options > Polls.MAX_OPTIONS then
                error("too many answers", 0)
            end
            poll.o = {}
            for j = 1, options do
                poll.o[j] = s:Str(Polls.OPTION_MAX)
            end
            list[i] = poll
        end
        return list
    end
    local function ReadVotes(s)
        local count = s:UInt()
        if count > MAX_VOTES then
            error("too many votes", 0)
        end
        local list = {}
        for i = 1, count do
            list[i] = { p = s:Str(LIM.key), c = s:UInt(), t = s:UInt() }
        end
        return list
    end
    local function ReadWhispered(s)
        local count = s:UInt()
        if count > MAX_PROXIES then
            error("too many whispered votes", 0)
        end
        local list = {}
        for i = 1, count do
            list[i] = { id = s:UInt(), g = s:Str(LIM.guid), c = s:UInt(), t = s:UInt() }
        end
        return list
    end

    ReadSection(reader, function(s)
        record.pl = ReadPolls(s)
    end)
    ReadSection(reader, function(s)
        record.pv = ReadVotes(s)
    end)
    ReadSection(reader, function(s)
        record.px = ReadWhispered(s)
    end)
    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > MAX_CONTROLS then
            error("too many changes", 0)
        end
        record.pc = {}
        for i = 1, count do
            record.pc[i] = { p = s:Str(LIM.key), k = s:Byte(), t = s:UInt() }
        end
    end)
    -- seven answers (0.5.9): back among the rest, in their order (polls
    -- oldest first, votes newest first)
    ReadSection(reader, function(s)
        record.pl = Merge(record.pl or {}, ReadPolls(s), function(a, b)
            return a.id < b.id
        end)
    end)
    ReadSection(reader, function(s)
        record.pv = Merge(record.pv or {}, ReadVotes(s), function(a, b)
            return a.t > b.t
        end)
    end)
    ReadSection(reader, function(s)
        local list = record.px or {}
        for _, vote in ipairs(ReadWhispered(s)) do
            list[#list + 1] = vote
        end
        record.px = list
    end)
    return guid, record
end

-- Checking a copy ----------------------------------------------------------------------------

local function IsGUID(value)
    return type(value) == "string" and #value <= LIM.guid and Lib.IsGUID(value)
end

local function IsTime(value, now)
    return type(value) == "number" and value == math.floor(value) and value >= Lib.MIN_TIME and (not now or value <= now + 300)
end

-- "<author GUID>:<id>", or nil.
local function IsKey(value)
    if type(value) ~= "string" or #value > LIM.key then
        return false
    end
    local guid, id = value:match("^(.+):(%d+)$")
    return guid ~= nil and IsGUID(guid) and tonumber(id) ~= nil
end

local function IsMask(value)
    return type(value) == "number" and value == math.floor(value) and value >= 0 and value < 2 ^ Polls.MAX_OPTIONS
end

-- Text an officer typed, safe to keep, show and say in guild chat: one line,
-- no escape sequences ("|" becomes "/"), trimmed, within its limit.
local function Text(value, max)
    if type(value) ~= "string" then
        return nil
    end
    value = ns.Clip(strtrim((value:gsub("%c", " "))), max)
    value = strtrim(value)
    return value ~= "" and value or nil
end

local function CleanPoll(poll, now)
    if type(poll) ~= "table" or not IsTime(poll.id) or not IsTime(poll.t, now) then
        return nil
    end
    local ex = poll.ex
    if type(ex) ~= "number" or ex ~= math.floor(ex) or ex <= poll.t or ex > poll.t + MAX_DAYS * ns.DAY + 3600 then
        return nil
    end
    local question = Text(poll.q, Polls.QUESTION_MAX)
    if not question or type(poll.o) ~= "table" or #poll.o < Polls.MIN_OPTIONS or #poll.o > Polls.MAX_OPTIONS then
        return nil
    end
    local options = {}
    for i, option in ipairs(poll.o) do
        options[i] = Text(option, Polls.OPTION_MAX)
        if not options[i] then
            return nil
        end
    end
    local closed = poll.cl
    closed = (IsTime(closed, now) and closed >= poll.t) and closed or 0
    return { id = poll.id, t = poll.t, ex = ex, mu = poll.mu == 1 and 1 or 0, se = poll.se == 1 and 1 or 0, cl = closed, q = question, o = options }
end

local function List(value)
    return type(value) == "table" and value or {}
end

function Data.CleanRecord(record, now)
    local clean = Data.CleanBase(record, now)
    if not clean then
        return nil
    end
    clean.pl, clean.pv, clean.px, clean.pc = {}, {}, {}, {}
    local seen = {}
    for _, poll in ipairs(List(record.pl)) do
        local good = CleanPoll(poll, now)
        if good and not seen[good.id] and #clean.pl < Polls.MAX_POLLS then
            seen[good.id] = true
            clean.pl[#clean.pl + 1] = good
        end
    end
    seen = {}
    for _, vote in ipairs(List(record.pv)) do
        if type(vote) == "table" and IsKey(vote.p) and IsMask(vote.c) and IsTime(vote.t, now) and not seen[vote.p] and #clean.pv < MAX_VOTES then
            seen[vote.p] = true
            clean.pv[#clean.pv + 1] = { p = vote.p, c = vote.c, t = vote.t }
        end
    end
    seen = {}
    for _, vote in ipairs(List(record.px)) do
        if type(vote) == "table" and IsTime(vote.id) and IsGUID(vote.g) and IsMask(vote.c) and IsTime(vote.t, now) and #clean.px < MAX_PROXIES then
            local key = vote.id .. ":" .. vote.g
            if not seen[key] then
                seen[key] = true
                clean.px[#clean.px + 1] = { id = vote.id, g = vote.g, c = vote.c, t = vote.t }
            end
        end
    end
    for _, change in ipairs(List(record.pc)) do
        if type(change) == "table" and IsKey(change.p) and (change.k == CLOSE or change.k == REMOVE) and IsTime(change.t, now) and #clean.pc < MAX_CONTROLS then
            clean.pc[#clean.pc + 1] = { p = change.p, k = change.k, t = change.t }
        end
    end
    return clean
end

Data.STATS = 1
function Data.Stats(record)
    return #(record.pl or {}) + #(record.pv or {}) + #(record.px or {}) + #(record.pc or {})
end

function Data.NewOwnRecord()
    return { t = 0, pl = {}, pv = {}, px = {}, pc = {} }
end

-- Our own record from someone else's copy (a reinstall): take what ours lacks.
function Data.AdoptOwn(own, record)
    local took = false
    for _, key in ipairs({ "pl", "pv", "px", "pc" }) do
        if (own[key] == nil or #own[key] == 0) and type(record[key]) == "table" and #record[key] > 0 then
            own[key] = record[key]
            took = true
        end
    end
    return took
end

function P.Sync.OwnReady()
    return ns.ready == true and not ns.outside
end

-- Reading ----------------------------------------------------------------------------------

local function Records()
    local guild = Data.CurrentGuild()
    return guild and guild.members or {}
end

local function KeyOf(author, id)
    return author .. ":" .. id
end

local cache

function Polls.Invalidate()
    cache = nil
end

-- Every poll that counts, with its votes counted: [key] = { key, author, id,
-- poll (as its author's record holds it), q, options, multi, secret, t,
-- closeAt, closedBy (the officer who closed it early), counts = { per
-- answer }, voters = { per answer: the characters who voted for it }, total
-- (people who voted), whispered (how many of them by whisper), mine (this
-- player's answers, as bits; 0: none) }.
function Polls.Build()
    if cache then
        return cache
    end
    local members, records = ns.Members(), Records()
    local polls = {}
    for author, record in pairs(records) do
        if members[author] and ns.IsOfficer(author) then
            for _, poll in ipairs(record.pl or {}) do
                local key = KeyOf(author, poll.id)
                local early = (poll.cl or 0) > 0 and poll.cl < poll.ex
                polls[key] = {
                    key = key, author = author, id = poll.id, poll = poll, q = poll.q, options = poll.o,
                    multi = poll.mu == 1, secret = poll.se == 1, t = poll.t,
                    closeAt = early and poll.cl or poll.ex, closedBy = early and author or nil,
                }
            end
        end
    end
    -- officers' changes to each other's polls: the earliest close counts
    for officer, record in pairs(records) do
        if members[officer] and ns.IsOfficer(officer) then
            for _, change in ipairs(record.pc or {}) do
                local view = polls[change.p]
                if view and change.t >= view.t then
                    if change.k == REMOVE then
                        view.removed = true
                    elseif change.t < view.closeAt then
                        view.closeAt, view.closedBy = change.t, officer
                    end
                end
            end
        end
    end
    for key, view in pairs(polls) do
        if view.removed then
            polls[key] = nil
        end
    end

    -- each person's newest vote: [key] = { [main GUID] = { c, t, by, whisper } }
    local newest = {}
    local function Take(view, voter, mask, t, whisper)
        if not members[voter] or t < view.t or t > view.closeAt or not ValidMask(mask, view.poll) then
            return
        end
        local person = ns.MainOf(voter) or voter
        local votes = newest[view.key]
        if not votes then
            votes = {}
            newest[view.key] = votes
        end
        local have = votes[person]
        -- at the same moment, a vote cast with SDM comes before a whispered one
        local tied = have and t == have.t
        if not have or t > have.t or (tied and have.whisper and not whisper)
                or (tied and (have.whisper or false) == (whisper or false) and voter < have.by) then
            votes[person] = { c = mask, t = t, by = voter, whisper = whisper or nil }
        end
    end
    for holder, record in pairs(records) do
        for _, vote in ipairs(record.pv or {}) do
            local view = polls[vote.p]
            if view then
                Take(view, holder, vote.c, vote.t)
            end
        end
        -- whispered votes count only from the poll's own author
        for _, vote in ipairs(record.px or {}) do
            local view = polls[KeyOf(holder, vote.id)]
            if view then
                Take(view, vote.g, vote.c, vote.t, true)
            end
        end
    end

    local me = ns.MyGUID() and (ns.MainOf(ns.MyGUID()) or ns.MyGUID())
    for key, view in pairs(polls) do
        view.counts, view.voters, view.total, view.whispered, view.mine = {}, {}, 0, 0, 0
        for index = 1, #view.options do
            view.counts[index], view.voters[index] = 0, {}
        end
        for person, vote in pairs(newest[key] or {}) do
            if vote.c > 0 then
                view.total = view.total + 1
                if vote.whisper then
                    view.whispered = view.whispered + 1
                end
                for index = 1, #view.options do
                    if Has(vote.c, index) then
                        view.counts[index] = view.counts[index] + 1
                        table.insert(view.voters[index], vote.by)
                    end
                end
                if person == me then
                    view.mine = vote.c
                end
            end
        end
        for index = 1, #view.options do
            table.sort(view.voters[index], function(a, b)
                return ns.NameOf(a) < ns.NameOf(b)
            end)
        end
    end
    cache = polls
    return cache
end

-- The polls to show: open ones first (newest first), then closed ones (most
-- recently closed first), until KEEP_DAYS after they closed. Each has .open.
function Polls.All()
    local now = Lib.Now()
    local list = {}
    for _, view in pairs(Polls.Build()) do
        view.open = now < view.closeAt
        if view.open or view.closeAt > now - Polls.KEEP_DAYS * ns.DAY then
            list[#list + 1] = view
        end
    end
    table.sort(list, function(a, b)
        if a.open ~= b.open then
            return a.open
        end
        if a.open then
            if a.t ~= b.t then
                return a.t > b.t
            end
        elseif a.closeAt ~= b.closeAt then
            return a.closeAt > b.closeAt
        end
        return a.key < b.key
    end)
    return list
end

function Polls.Find(key)
    local view = key and Polls.Build()[key]
    if view then
        view.open = Lib.Now() < view.closeAt
    end
    return view
end

-- Open polls this player hasn't answered yet.
function Polls.Waiting()
    local list = {}
    for _, view in ipairs(Polls.All()) do
        if view.open and view.mine == 0 then
            list[#list + 1] = view
        end
    end
    return list
end

-- Members who can see polls: the ones whose SDM talks on the polls channel.
-- With a poll: the ones who can see that poll (one with a seventh answer only
-- shows from 0.5.9).
function Polls.Reach(view)
    local wide = view ~= nil and #view.options > Polls.OLD_OPTIONS
    local members, n = ns.Members(), 0
    for guid, record in pairs(Records()) do
        if members[guid] and (record.t or 0) > 0 and (not wide or (record.av or 0) >= Polls.WIDE_SINCE) then
            n = n + 1
        end
    end
    return n
end

-- Members with polls whose SDM is too old to show this one.
function Polls.Behind(view)
    return Polls.Reach() - Polls.Reach(view)
end

-- "3 days", "5 hours", "20 minutes": how long until (or since) a time.
function Polls.Span(seconds)
    seconds = math.max(0, seconds)
    local function Say(n, unit)
        return ("%d %s%s"):format(n, unit, n == 1 and "" or "s")
    end
    if seconds >= 2 * ns.DAY then
        return Say(math.floor(seconds / ns.DAY), "day")
    elseif seconds >= 2 * 3600 then
        return Say(math.floor(seconds / 3600), "hour")
    elseif seconds >= 60 then
        return Say(math.floor(seconds / 60), "minute")
    end
    return "less than a minute"
end

-- The answers of a vote, by name: "Friday", "Friday and Sunday".
function Polls.AnswerText(view, mask)
    local names = {}
    for index, option in ipairs(view.options) do
        if Has(mask, index) then
            names[#names + 1] = option
        end
    end
    if #names == 0 then
        return "nothing"
    elseif #names == 1 then
        return names[1]
    end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Writing --------------------------------------------------------------------------------------

local function Own()
    local record = Data.GetOwnRecord(true)
    if not record then
        return nil, "You aren't in the guild yet."
    end
    for _, key in ipairs({ "pl", "pv", "px", "pc" }) do
        record[key] = record[key] or {}
    end
    return record
end

local function Changed(record, kind)
    Polls.Invalidate()
    Data.TouchOwn(record, kind)
end

-- Posts a poll. options: the answers (empty ones are skipped). settings:
-- { days (1 to 14), multi (voters may pick more than one), secret (totals
-- only) }. Returns true and the poll's key.
function Polls.Create(question, options, settings)
    settings = settings or {}
    if not ns.IsOfficer() then
        return false, "Only officers can post polls."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    question = Text(question, Polls.QUESTION_MAX)
    if not question then
        return false, "A poll needs a question."
    end
    local answers, seen = {}, {}
    for _, option in ipairs(type(options) == "table" and options or {}) do
        local answer = Text(option, Polls.OPTION_MAX)
        if answer then
            if seen[answer:lower()] then
                return false, ("\"%s\" is there twice."):format(answer)
            end
            seen[answer:lower()] = true
            answers[#answers + 1] = answer
        end
    end
    if #answers < Polls.MIN_OPTIONS then
        return false, "A poll needs at least two answers."
    elseif #answers > Polls.MAX_OPTIONS then
        return false, ("A poll can have up to %d answers."):format(Polls.MAX_OPTIONS)
    end
    local days = tonumber(settings.days) or Polls.DEFAULT_DAYS
    days = math.max(1, math.min(MAX_DAYS, math.floor(days)))
    local now = Lib.Now()
    if #record.pl >= Polls.MAX_POLLS then
        -- Old clients can only read eight. Never silently evict a result.
        Polls.Tidy()
        if #record.pl >= Polls.MAX_POLLS then
            return false, "You have 8 polls. Remove one first."
        end
    end
    -- the id is the time it was posted: never used twice, so a vote for a
    -- poll long removed can't land on a new one
    local id = math.max(now, (ns.state.pollSequence[ns.MyGUID()] or 0) + 1)
    for _, poll in ipairs(record.pl) do
        id = math.max(id, poll.id + 1)
    end
    ns.state.pollSequence[ns.MyGUID()] = id
    table.insert(record.pl, {
        id = id, t = now, ex = now + days * ns.DAY, mu = settings.multi and 1 or 0, se = settings.secret and 1 or 0, cl = 0,
        q = question, o = answers,
    })
    local key = KeyOf(ns.MyGUID(), id)
    ns.settings.pollSeen[key] = now -- our own poll never pops up for us
    Changed(record, "P")
    return true, key
end

-- Casts, changes or (mask 0) takes back this player's vote.
function Polls.Vote(key, mask)
    local view = Polls.Find(key)
    if not view then
        return false, "That poll was removed."
    elseif not view.open then
        return false, "That poll is closed."
    elseif not ValidMask(mask, view.poll) then
        return false, view.multi and "Pick from the answers listed." or "Pick one answer."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    local now = Lib.Now()
    if now >= view.closeAt then return false, "That poll is closed." end
    local mine
    for _, vote in ipairs(record.pv) do
        if vote.p == key then
            mine = vote
        end
    end
    if mine then
        -- The record revision already orders successive clicks. A future
        -- timestamp could discard this choice if an officer closes early.
        mine.c, mine.t = mask, now
    else
        table.insert(record.pv, 1, { p = key, c = mask, t = now })
        while #record.pv > MAX_VOTES do
            table.remove(record.pv)
        end
    end
    Changed(record, "V")
    return true
end

-- A click on answer index: picks it, or takes it back when it was picked.
-- Where only one answer is allowed, it replaces the one picked before.
function Polls.Pick(key, index)
    local view = Polls.Find(key)
    if not view or not view.options[index] then
        return false, "That poll was removed."
    end
    local bit = 2 ^ (index - 1)
    local mask
    if Has(view.mine, index) then
        mask = view.mine - bit
    elseif view.multi then
        mask = view.mine + bit
    else
        mask = bit
    end
    return Polls.Vote(key, mask)
end

local function AddControl(record, key, kind)
    table.insert(record.pc, 1, { p = key, k = kind, t = Lib.Now() })
    while #record.pc > MAX_CONTROLS do
        table.remove(record.pc)
    end
    Changed(record, "P")
end

-- Closes a poll now: its author, or any officer. The results stay.
function Polls.Close(key)
    if not ns.IsOfficer() then
        return false, "Only officers can close polls."
    end
    local view = Polls.Find(key)
    if not view then
        return false, "That poll was removed."
    elseif not view.open then
        return false, "That poll is already closed."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    if view.author == ns.MyGUID() then
        for _, poll in ipairs(record.pl) do
            if poll.id == view.id then
                poll.cl = Lib.Now()
            end
        end
        Changed(record, "P")
    else
        AddControl(record, key, CLOSE)
    end
    return true
end

-- Removes a poll and its votes for everyone: its author, or any officer.
function Polls.Remove(key)
    if not ns.IsOfficer() then
        return false, "Only officers can remove polls."
    end
    local view = Polls.Find(key)
    if not view then
        return false, "That poll was already removed."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    if view.author == ns.MyGUID() then
        for i = #record.pl, 1, -1 do
            if record.pl[i].id == view.id then
                table.remove(record.pl, i)
            end
        end
        for i = #record.px, 1, -1 do
            if record.px[i].id == view.id then
                table.remove(record.px, i)
            end
        end
        Changed(record, "P")
    else
        AddControl(record, key, REMOVE)
    end
    return true
end

-- Our own record kept small: our polls closed long ago go, and the ones
-- another officer removed; so do our votes and changes on polls that old.
function Polls.Tidy()
    local record = Data.GetOwnRecord(true)
    if not record then
        return
    end
    local now, changed = Lib.Now(), false
    local me = ns.MyGUID()
    local removed, earlyClose = {}, {}
    for officer, theirs in pairs(Records()) do
        if ns.Members()[officer] and ns.IsOfficer(officer) then
            for _, change in ipairs(theirs.pc or {}) do
                if change.k == REMOVE then
                    removed[change.p] = math.max(removed[change.p] or 0, change.t)
                elseif change.k == CLOSE then
                    earlyClose[change.p] = math.min(earlyClose[change.p] or change.t, change.t)
                end
            end
        end
    end
    local kept = {}
    for i = #(record.pl or {}), 1, -1 do
        local poll = record.pl[i]
        local closed = math.min(poll.ex, (poll.cl or 0) > 0 and poll.cl or poll.ex)
        local key = me and KeyOf(me, poll.id)
        local gone, early = removed[key], earlyClose[key]
        if early and early >= poll.t then closed = math.min(closed, early) end
        if closed <= now - Polls.KEEP_DAYS * ns.DAY or (gone and gone >= poll.t) then
            table.remove(record.pl, i)
            changed = true
        else
            kept[poll.id] = true
        end
    end
    for i = #(record.px or {}), 1, -1 do
        if not kept[record.px[i].id] then
            table.remove(record.px, i)
            changed = true
        end
    end
    for _, key in ipairs({ "pv", "pc" }) do
        local list = record[key] or {}
        for i = #list, 1, -1 do
            if list[i].t < now - FORGET_DAYS * ns.DAY then
                table.remove(list, i)
                changed = true
            end
        end
    end
    if changed then
        Changed(record, "P")
    end
end

-- Guild chat, and votes by whisper ---------------------------------------------------------------

-- The lines that put a poll in guild chat, for members without SDM: the
-- question, the answers numbered, and how to vote. (255 characters a line.)
function Polls.ChatLines(view)
    local lines = { "SDM poll: " .. view.q }
    local line = ""
    for index, option in ipairs(view.options) do
        local piece = ("%d) %s"):format(index, option)
        if line ~= "" and #line + #piece + 3 > 240 then
            lines[#lines + 1] = line
            line = piece
        else
            line = line == "" and piece or (line .. "   " .. piece)
        end
    end
    lines[#lines + 1] = line
    lines[#lines + 1] = view.multi and "To vote: SDM's Polls tab, or whisper me !vote and the numbers you want (like: !vote 1 3)."
        or "To vote: SDM's Polls tab, or whisper me !vote and a number (like: !vote 2)."
    return lines
end

-- Says a poll in guild chat (a click). Its author only: the whispered votes
-- come back to whoever said it, and only the author's count.
function Polls.Announce(key)
    local view = Polls.Find(key)
    if not view then
        return false, "That poll was removed."
    elseif view.author ~= ns.MyGUID() then
        return false, "Only the poll's author can announce it: the whispered votes come to them."
    elseif not view.open then
        return false, "That poll is closed."
    end
    local lines = Polls.ChatLines(view)
    for _, line in ipairs(lines) do
        ns.SendGuildChat(line)
    end
    ns.state.pollAnnounced[ns.MyGUID()] = key
    return true, lines
end

-- A closed poll's results as guild chat lines: "SDM poll closed: ...", then
-- the answers with their votes, most votes first.
function Polls.ResultLines(view)
    local order = {}
    for index in ipairs(view.options) do
        order[#order + 1] = index
    end
    table.sort(order, function(a, b)
        if view.counts[a] ~= view.counts[b] then
            return view.counts[a] > view.counts[b]
        end
        return a < b
    end)
    local lines = { ("SDM poll %s: %s"):format(view.open and "so far" or "closed", view.q) }
    local line = ""
    for _, index in ipairs(order) do
        local piece = ("%s: %d"):format(view.options[index], view.counts[index])
        if line ~= "" and #line + #piece + 3 > 220 then
            lines[#lines + 1] = line
            line = piece
        else
            line = line == "" and piece or (line .. "   " .. piece)
        end
    end
    lines[#lines + 1] = ("%s   (%d voted)"):format(line, view.total)
    return lines
end

-- Says a poll's results in guild chat (a click): any officer.
function Polls.AnnounceResults(key)
    if not ns.IsOfficer() then
        return false, "Only officers can post results."
    end
    local view = Polls.Find(key)
    if not view then
        return false, "That poll was removed."
    end
    local lines = Polls.ResultLines(view)
    for _, line in ipairs(lines) do
        ns.SendGuildChat(line)
    end
    return true, lines
end

-- The poll a whispered vote is for: the one this character last announced
-- in guild chat while it is open, else its newest open poll.
local function WhisperPoll()
    local me = ns.MyGUID()
    local announced = Polls.Find(ns.state.pollAnnounced[me])
    if announced and announced.open and announced.author == me then
        return announced
    end
    for _, view in ipairs(Polls.All()) do
        if view.open and view.author == me then
            return view
        end
    end
    return nil
end

-- "!vote 2", "vote 2", "!vote 1 3": the numbers, or nil when the whisper
-- isn't a vote. (The "!" is optional: people forget it.)
function Polls.ParseWhisper(text)
    if type(text) ~= "string" or #text > 80 then
        return nil
    end
    local rest = text:lower():match("^%s*!?%s*vote%s*[:#]?%s*(%d.-)%s*$")
    if not rest then
        return nil
    end
    -- "1 3", "1, 3", "1 and 3", "1 & 3": numbers and what joins them, nothing else
    rest = rest:gsub("and", " ")
    if rest:find("[^%d%s,&+]") then
        return nil
    end
    local numbers = {}
    for number in rest:gmatch("%d+") do
        numbers[#numbers + 1] = tonumber(number)
    end
    return #numbers > 0 and numbers or nil
end

-- A member whispered us a vote. Returns what happened, for our own chat
-- (nothing is whispered back: the game wants a click for that).
function Polls.Whispered(text, sender, guid)
    local numbers = Polls.ParseWhisper(text)
    if not numbers then
        return nil
    end
    local members = ns.Members()
    -- by GUID; else by name (the game gives "First-Last" for "First Last")
    local voter = guid and members[guid] and guid or nil
    if not voter and sender then
        voter = ns.FindMember((sender:gsub("%-", " "))) or ns.FindMember(ns.Recruit.Clean(sender) or "")
    end
    if not voter or not members[voter] then
        return nil
    end
    local view = WhisperPoll()
    if not view then
        return false, ("%s whispered a vote, but you have no poll open."):format(ns.NameOf(voter))
    end
    local mask = 0
    for _, number in ipairs(numbers) do
        if not view.options[number] then
            return false, ("%s whispered a vote for answer %d: \"%s\" has answers 1 to %d."):format(ns.NameOf(voter), number, view.q, #view.options)
        end
        if not Has(mask, number) then
            mask = mask + 2 ^ (number - 1)
        end
    end
    if not ValidMask(mask, view.poll) then
        return false, ("%s whispered more than one answer: \"%s\" takes one."):format(ns.NameOf(voter), view.q)
    end
    local record = Own()
    if not record then
        return nil
    end
    local now = Lib.Now()
    if now >= view.closeAt then return false, "That poll is closed." end
    local have
    for _, vote in ipairs(record.px) do
        if vote.id == view.id and vote.g == voter then
            have = vote
        end
    end
    if have then
        have.c, have.t = mask, now
    else
        if #record.px >= MAX_PROXIES then
            return false, "Too many whispered votes to keep another."
        end
        table.insert(record.px, { id = view.id, g = voter, c = mask, t = now })
    end
    Changed(record, "V")
    return true, ("%s voted by whisper in \"%s\": %s."):format(ns.ColoredName(voter), view.q, Polls.AnswerText(view, mask))
end

ns.OnGameEvent("CHAT_MSG_WHISPER", function(text, sender, _, _, _, _, _, _, _, _, _, guid)
    text, sender, guid = Lib.Plain(text), Lib.Plain(sender), Lib.Plain(guid)
    if type(text) ~= "string" or not ns.ready or not ns.IsOfficer() then
        return
    end
    local _, said = Polls.Whispered(text, type(sender) == "string" and sender or nil, type(guid) == "string" and guid or nil)
    if said then
        ns.Print(said)
    end
end)

-- Telling members of a new poll --------------------------------------------------------------------

-- A poll as a link (the News tab, and the chat line for a new one): a click
-- opens it in the Polls tab.
Polls.LINK = "addon:SDM:poll:"
function Polls.Link(key, text)
    return ("|H%s%s|h%s|h"):format(Polls.LINK, key, text)
end

-- The poll's key a link points at, or nil.
function Polls.Linked(link)
    if type(link) ~= "string" or link:sub(1, #Polls.LINK) ~= Polls.LINK then
        return nil
    end
    local key = link:sub(#Polls.LINK + 1)
    return IsKey(key) and key or nil
end

function Polls.ChatLine(view)
    local question = ns.Paint("acid", Polls.Link(view.key, "[" .. (view.q:gsub("[%[%]]", "")) .. "]"))
    return ("%s posted a poll: %s"):format(ns.ColoredName(view.author), question)
end

-- Open polls this account hasn't been told of, that this player hasn't
-- answered.
function Polls.Unseen()
    local list = {}
    for _, view in ipairs(Polls.All()) do
        if view.open and view.mine == 0 then
            local seen = ns.settings.pollSeen[view.key]
            if not seen or seen < view.t then
                list[#list + 1] = view
            end
        end
    end
    return list
end

function Polls.MarkSeen(views)
    for _, view in ipairs(views) do
        ns.settings.pollSeen[view.key] = view.t
    end
    -- forget polls long gone
    local live = Polls.Build()
    for key, t in pairs(ns.settings.pollSeen) do
        if not live[key] and t < Lib.Now() - 90 * ns.DAY then
            ns.settings.pollSeen[key] = nil
        end
    end
end

local loginShown = false
local said = {}     -- [poll key] = true once a chat line told of it this session
local offered = {}  -- [poll key] = true once a card showed it this session
local reminded = false

-- A new poll, as the member chose for "Polls" in Options: a pop-up card, a
-- chat line, or nothing more than the Polls tab and the feed. In a dungeon
-- or raid (with "no pop-ups in dungeons and raids" on) the card waits until
-- we are out, and a chat line says so meanwhile. A card comes up once.
function Polls.CheckPopup()
    local settings = ns.settings
    local how = settings.news.show.poll
    local busy = settings.news.quietInstances and Lib.Plain(ns.Try(IsInInstance)) == true
    local card, lines, read = {}, {}, {}
    for _, view in ipairs(Polls.Unseen()) do
        if how == "popup" and ns.UI and ns.UI.ShowPollCard then
            card[#card + 1] = view
            if busy then
                lines[#lines + 1] = view
            end
        elseif how == "feed" then
            read[#read + 1] = view
        else
            lines[#lines + 1] = view
            read[#read + 1] = view
        end
    end
    for _, view in ipairs(lines) do
        if not said[view.key] then
            said[view.key] = true
            ns.Print(Polls.ChatLine(view))
        end
    end
    if #read > 0 then
        Polls.MarkSeen(read)
    end
    if #card > 0 and not busy then
        local fresh = false
        for _, view in ipairs(card) do
            fresh = fresh or not offered[view.key]
        end
        if fresh then
            for _, view in ipairs(card) do
                offered[view.key] = true
            end
            ns.UI.ShowPollCard(card)
            ns.PlaySound("board")
        end
    end
end

-- Once a session, a while after login: the polls still waiting for an answer.
function Polls.Remind()
    if reminded then
        return
    end
    reminded = true
    local waiting = 0
    for _, view in ipairs(Polls.Waiting()) do
        if not said[view.key] and not offered[view.key] then
            waiting = waiting + 1
        end
    end
    if waiting > 0 then
        ns.Print("%s waiting for your vote: %s", waiting == 1 and "1 poll is" or (waiting .. " polls are"), ns.Paint("acid", "/sdm polls"))
    end
end

local function OnChange()
    Polls.Invalidate()
    ns.Fire("PollsChanged")
    if loginShown then
        ns.Debounce("PollsPopup", 2, Polls.CheckPopup)
    end
end
P.On("DataChanged", OnChange)
ns.On("DataChanged", Polls.Invalidate)
ns.On("RosterUpdated", Polls.Invalidate)

ns.On("Ready", function()
    Polls.Tidy()
    -- once the first sync has had time to bring polls in
    C_Timer.After(28, function()
        loginShown = true
        Polls.CheckPopup()
        Polls.Remind()
    end)
end)
ns.OnGameEvent("PLAYER_ENTERING_WORLD", function()
    if loginShown then
        ns.Debounce("PollsPopup", 3, Polls.CheckPopup)
    end
end)
