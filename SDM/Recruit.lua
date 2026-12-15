-- Recruit.lua: recruitment the SDM way. Members+ invite good players met in
-- parties and pug dungeons, so the addon helps right there:
--   Run scout: when a group breaks up or a dungeon run ends, inviters see the
--     unguilded players from it, with Invite and Whisper buttons;
--   invites are noted (who invited whom, and where they met) in the
--     inviter's record, whatever way they invited (button, menu, /ginvite);
--   joins and departures come from chat and the guild event log;
--   the Fresh Monkey Board, recruiter stats, and the 5
--   Monkey Coins an inviter earns when a recruit stays a week.
local _, ns = ...
local Lib = LibGuildSync

local Recruit = {}
ns.Recruit = Recruit

local INVITE_MATCH_BEFORE = 3 * ns.DAY  -- an invite this long before a join counts for it
local LOG_INTERVAL = 600
local FRESH_DAYS = 14

local function Plain(value)
    return Lib.Plain(value)
end

-- Names ------------------------------------------------------------------------------------------

-- "Alice Smith" (WoW Forever names have a surname; no realm).
function Recruit.Clean(name)
    if type(name) ~= "string" then
        return nil
    end
    name = name:match("|h%[(.-)%]|h") or name
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    name = strtrim(name:match("^([^%-]+)") or name)
    if name == "" then
        return nil
    end
    return name
end

local function Key(name)
    name = Recruit.Clean(name)
    return name and name:lower()
end
Recruit.Key = Key

-- A unit's full name: first name and surname on WoW Forever.
function ns.UnitFullName(unit)
    local first, second = ns.Try(UnitName, unit)
    first, second = Plain(first), Plain(second)
    if type(first) ~= "string" or first == "" or first == UNKNOWNOBJECT then
        return nil
    end
    if type(second) == "string" and second ~= "" and C_PlayerInfo and C_PlayerInfo.ShouldDisplaySurname ~= nil then
        return first .. " " .. second
    end
    return first
end

-- Joins and departures ---------------------------------------------------------------------------

function Recruit.Joins()
    return ns.state.joins
end

local function RecordJoin(name, when, source, inviter)
    local key = Key(name)
    if not key or not when then
        return
    end
    local joins = ns.state.joins
    local join = joins[key]
    local departed = ns.state.departures[key]
    if join and departed and departed > join.j and when > departed + 60 then
        join = nil -- came back: a new membership
    end
    if join then
        if math.abs(join.j - when) < 2 * ns.DAY then
            join.j = math.min(join.j, when)
        end
        join.inv = join.inv or inviter
        if source == "log" and join.src ~= "log" then
            join.src = "log"
        end
    else
        join = { n = Recruit.Clean(name), j = when, inv = inviter, src = source }
        joins[key] = join
        ns.Fire("MemberJoined", join)
    end
    return join
end

local function RecordDeparture(name, when)
    local key = Key(name)
    if key then
        ns.state.departures[key] = math.max(ns.state.departures[key] or 0, when)
    end
end

-- Chat: "Alice Smith has joined the guild." and friends.
local function PatternOf(format)
    if type(format) ~= "string" then
        return nil
    end
    -- "%s" and "%1$s" become captures; everything else is matched as is
    local pattern = format:gsub("%%%d?%$?s", "\001")
    pattern = pattern:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pattern = pattern:gsub("\001", "(.-)")
    return "^" .. pattern .. "$"
end

local PATTERNS
local function Patterns()
    if not PATTERNS then
        PATTERNS = {
            join = PatternOf(ERR_GUILD_JOIN_S),
            leave = PatternOf(ERR_GUILD_LEAVE_S),
            remove = PatternOf(ERR_GUILD_REMOVE_SS),
        }
    end
    return PATTERNS
end

local recentInvites = {}  -- [key] = time we invited them, this session

ns.OnGameEvent("CHAT_MSG_SYSTEM", function(message)
    message = Plain(message)
    if type(message) ~= "string" then
        return
    end
    local patterns = Patterns()
    local now = Lib.Now()
    local joined = patterns.join and message:match(patterns.join)
    if joined then
        local join = RecordJoin(joined, now, "chat")
        Recruit.ResolveInviters()
        local key = Key(joined)
        if key and recentInvites[key] and now - recentInvites[key] < 3600 then
            if ns.UI and ns.UI.ShowWelcomeSayHi then
                ns.UI.ShowWelcomeSayHi(Recruit.Clean(joined))
            end
        end
        ns.Fire("RecruitsChanged", join)
        return
    end
    local left = patterns.leave and message:match(patterns.leave)
    if left then
        RecordDeparture(left, now)
        ns.Fire("RecruitsChanged")
        return
    end
    if patterns.remove then
        local removed = message:match(patterns.remove)
        if removed then
            RecordDeparture(removed, now)
            ns.Fire("RecruitsChanged")
        end
    end
end)

-- The guild event log: who invited whom, joins and departures, with how long
-- ago (rounded down to the hour).
local logInvites = {}  -- [key] = { by = name, t }

function Recruit.ReadLog()
    if not ns.ActiveGuild() then return end
    if not GetNumGuildEvents or not GetGuildEventInfo then
        return
    end
    local count = Plain(ns.Try(GetNumGuildEvents))
    if type(count) ~= "number" then
        return
    end
    local now = Lib.Now()
    for index = 1, count do
        local kind, p1, p2, _, years, months, days, hours = ns.Try(GetGuildEventInfo, index)
        kind, p1, p2 = Plain(kind), Plain(p1), Plain(p2)
        local age = (Plain(years) or 0) * 365 * ns.DAY + (Plain(months) or 0) * 30 * ns.DAY + (Plain(days) or 0) * ns.DAY + (Plain(hours) or 0) * 3600
        local when = now - age
        if kind == "invite" and p1 and p2 then
            local key = Key(p2)
            if key and (not logInvites[key] or logInvites[key].t < when) then
                logInvites[key] = { by = Recruit.Clean(p1), t = when }
            end
        elseif kind == "join" and p1 then
            RecordJoin(p1, when, "log")
        elseif kind == "quit" and p1 then
            RecordDeparture(p1, when)
        elseif kind == "remove" and p2 then
            RecordDeparture(p2, when)
        end
    end
    Recruit.ResolveInviters()
    ns.Fire("RecruitsChanged")
end

local logAsked = -LOG_INTERVAL
function Recruit.AskLog()
    if ns.ActiveGuild() and QueryGuildEventLog and GetTime() - logAsked > 60 then
        logAsked = GetTime()
        ns.Try(QueryGuildEventLog)
    end
end
ns.OnGameEvent("GUILD_EVENT_LOG_UPDATE", function()
    ns.Debounce("ReadGuildLog", 1, Recruit.ReadLog)
end)

-- Who invited each recruit: the guild log first, then the invites members'
-- addons noted. Also finds each recruit's GUID and level at joining.
function Recruit.ResolveInviters()
    if not ns.ActiveGuild() then return end
    local records = ns.Records()
    local members = ns.Members()
    -- the invites members' addons noted, by the invited name: built once per
    -- pass, and only when a join still needs its inviter
    local invites
    local function InvitesFor(key)
        if not invites then
            invites = {}
            for guid, record in pairs(records) do
                for _, invite in ipairs(record.ri or {}) do
                    local name = Key(invite.nm)
                    invites[name] = invites[name] or {}
                    table.insert(invites[name], { guid = guid, t = invite.t, w = invite.w })
                end
            end
        end
        return invites[key] or {}
    end
    for key, join in pairs(ns.state.joins) do
        if not join.g then
            local guid = ns.FindMember(join.n)
            if guid then
                join.g = guid
                join.l0 = members[guid] and members[guid].l
                Recruit.ForgetJoinIndex()
            end
        end
        if not join.ig then
            local logged = logInvites[key]
            if logged and logged.t <= join.j + 3600 and logged.t >= join.j - INVITE_MATCH_BEFORE then
                join.inv = logged.by
                join.ig = ns.FindMember(logged.by)
            end
        end
        if not join.ig then
            local best
            for _, invite in ipairs(InvitesFor(key)) do
                if invite.t <= join.j + 3600 and invite.t >= join.j - INVITE_MATCH_BEFORE then
                    if not best or invite.t > best.t then
                        best = invite
                    end
                end
            end
            if best then
                join.ig = best.guid
                join.inv = ns.NameOf(best.guid)
                join.w = join.w or best.w
            end
        elseif not join.w then
            local record = records[join.ig]
            for _, invite in ipairs(record and record.ri or {}) do
                if Key(invite.nm) == key then
                    join.w = invite.w
                end
            end
        end
        -- forget memberships long over
        local departed = ns.state.departures[key]
        if join.j < Lib.Now() - 180 * ns.DAY and (not join.g or not members[join.g]) then
            ns.state.joins[key] = nil
        elseif departed and departed > join.j and departed < Lib.Now() - 180 * ns.DAY then
            ns.state.joins[key] = nil
        end
    end
    for key, t in pairs(ns.state.departures) do
        if t < Lib.Now() - 365 * ns.DAY then
            ns.state.departures[key] = nil
        end
    end
end

-- Noting our invites -------------------------------------------------------------------------------

local run  -- the current group's unguilded players (see the Run scout below)

local function Where()
    if run and run.place then
        return run.place
    end
    if Plain(ns.Try(IsInInstance)) then
        local name = Plain(ns.Try(GetInstanceInfo))
        if type(name) == "string" then
            return name
        end
    end
    local zone = Plain(ns.Try(GetRealZoneText))
    return type(zone) == "string" and zone or nil
end

function Recruit.NoteInvite(name, guid)
    name = Recruit.Clean(name)
    if not name then
        return
    end
    local key = name:lower()
    recentInvites[key] = Lib.Now()
    local record = ns.Data.GetOwnRecord(true)
    if not record then
        return
    end
    record.ri = record.ri or {}
    if not guid and run then
        for runGUID, person in pairs(run.people) do
            if person.n:lower() == key then
                guid = runGUID
            end
        end
    end
    for _, invite in ipairs(record.ri) do
        if invite.nm:lower() == key and Lib.Now() - invite.t < 3600 then
            invite.t = Lib.Now()
            ns.Touch(record, "I")
            return
        end
    end
    table.insert(record.ri, 1, { nm = ns.Clip(name, ns.LIMITS.name), g = guid, t = Lib.Now(), w = Where() and ns.Clip(Where(), ns.LIMITS.where) or nil })
    while #record.ri > ns.LIMITS.invites do
        table.remove(record.ri)
    end
    ns.Touch(record, "I")
end

local function HookInvites()
    if C_GuildInfo and C_GuildInfo.Invite then
        hooksecurefunc(C_GuildInfo, "Invite", function(name)
            Recruit.NoteInvite(Plain(name))
        end)
    end
    if GuildInvite then
        hooksecurefunc("GuildInvite", function(name)
            Recruit.NoteInvite(Plain(name))
        end)
    end
end

-- SDM adds nothing to the game's right-click menus ("Invite to SDM" was there
-- until 0.5.4). Those menus hold the game's protected entries (target markers,
-- set focus), and the game refuses them, naming the addon, once it finds an
-- addon's mark on what they run through. An invite still gets noted when it
-- is typed (/ginvite Name) or made from the scout card.

-- Run scout -------------------------------------------------------------------------------------------

local wasInGroup, wasInInstance = false, false

local function NewRun()
    return { place = nil, people = {}, started = Lib.Now(), instance = false }
end

local function ScanGroup()
    local inGroup = Plain(ns.Try(IsInGroup)) == true
    local inside = Plain(ns.Try(IsInInstance)) == true
    if inGroup then
        run = run or NewRun()
        if inside then
            run.instance = true
            run.place = Where()
        elseif not run.place then
            run.place = Where()
        end
        local raid = Plain(ns.Try(IsInRaid)) == true
        local count = Plain(ns.Try(GetNumGroupMembers)) or 0
        for i = 1, count do
            local unit = raid and ("raid" .. i) or ("party" .. i)
            local guid = Plain(ns.Try(UnitGUID, unit))
            if guid and guid ~= ns.playerGUID and Plain(ns.Try(UnitIsPlayer, unit)) == true then
                local guild = Plain(ns.Try(GetGuildInfo, unit))
                local name = ns.UnitFullName(unit)
                if name and not guild and not ns.Members()[guid] then
                    local _, class = ns.Try(UnitClass, unit)
                    run.people[guid] = run.people[guid] or { n = name, c = Plain(class), t = Lib.Now() }
                    run.people[guid].l = Plain(ns.Try(UnitLevel, unit))
                    run.people[guid].w = run.place
                elseif guild and run.people[guid] then
                    run.people[guid] = nil -- someone guilded them meanwhile
                end
            end
        end
    end

    local endedGroup = wasInGroup and not inGroup
    local leftInstance = wasInInstance and not inside and inGroup
    wasInGroup, wasInInstance = inGroup, inside
    if (endedGroup or leftInstance) and run and next(run.people) then
        Recruit.FinishRun()
    end
    if endedGroup then
        run = nil
    end
end

-- The candidates of the last run: { { guid, n, c, l, w } }.
function Recruit.Candidates(source)
    local list = {}
    for guid, person in pairs((source or {}).people or {}) do
        if not ns.Members()[guid] then
            list[#list + 1] = { guid = guid, n = person.n, c = person.c, l = person.l, w = person.w }
        end
    end
    table.sort(list, function(a, b)
        return a.n < b.n
    end)
    return list
end

function Recruit.FinishRun()
    if not run or run.shown then
        return
    end
    run.shown = true
    local saved = { place = run.place, at = Lib.Now(), people = {} }
    for guid, person in pairs(run.people) do
        saved.people[guid] = person
    end
    ns.state.lastRun = saved
    if ns.settings.scout and ns.CanInviteNow() and ns.UI and ns.UI.ShowScout then
        local list = Recruit.Candidates(saved)
        if #list > 0 then
            ns.UI.ShowScout(list, saved.place)
        end
    end
end

function Recruit.ShowLastRun()
    local saved = ns.state.lastRun
    local list = Recruit.Candidates(saved)
    if #list == 0 then
        ns.Print("No unguilded players from your last group.")
        return
    end
    if ns.UI and ns.UI.ShowScout then
        ns.UI.ShowScout(list, saved.place)
    end
end

for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
    ns.OnGameEvent(event, function()
        ns.Debounce("ScanGroup", 1, ScanGroup)
    end)
end
ns.OnGameEvent("ENCOUNTER_END", function()
    ns.Debounce("ScanGroup", 3, ScanGroup)
end)

-- Join dates and Age --------------------------------------------------------------------------

-- A Fresh Monkey is an Initiate: someone new, still in the Initiate rank.
-- An alt never is one, whenever it joined: not a character in an alt rank,
-- and not one linked to a main.
local function CountsAsFresh(guid)
    return ns.IsInitiate(guid) and ns.IsMain(guid)
end

-- When each member joined (their current membership), from the guild log or
-- chat this account saw, else from what officers' addons share. A member who
-- joined before SDM could see it has no date ("Join date unknown") until an
-- officer sets one by hand.
local joinIndex, joinFixes, joinDetails

function Recruit.ForgetJoinIndex()
    joinIndex, joinFixes, joinDetails = nil, nil, nil
end

local function JoinIndex()
    if joinIndex then
        return joinIndex
    end
    joinIndex, joinDetails = {}, {}
    for owner, record in pairs(ns.Records()) do
        if record.jt and ns.IsOfficer(owner) then
            for _, item in ipairs(record.jt) do
                joinIndex[item.g] = math.max(joinIndex[item.g] or 0, item.j)
            end
        end
    end
    for key, join in pairs(Recruit.Joins()) do
        if join.g and (not joinDetails[join.g] or join.j > joinDetails[join.g].j) then
            -- An officer may have seen a rejoin after our last guild log.
            local left = ns.state.departures[key]
            if not (left and left > join.j and (joinIndex[join.g] or 0) > left) then
                joinIndex[join.g], joinDetails[join.g] = join.j, join
            end
        end
    end
    return joinIndex
end

-- The dates officers set by hand (jm): { [guid] = { j, t, by } }. The newest
-- change wins; j = 0 takes a date back.
local function JoinFixes()
    if joinFixes then
        return joinFixes
    end
    joinFixes = {}
    for owner, record in pairs(ns.Records()) do
        if record.jm and ns.IsOfficer(owner) then
            for _, item in ipairs(record.jm) do
                local known = joinFixes[item.g]
                if not known or item.t > known.t or (item.t == known.t and owner > known.by) then
                    joinFixes[item.g] = { j = item.j, t = item.t, by = owner }
                end
            end
        end
    end
    return joinFixes
end

-- Did SDM see this member join (the guild log or chat, here or at an officer's)?
function Recruit.JoinSeen(guid)
    return guid ~= nil and JoinIndex()[guid] ~= nil
end

-- A join SDM saw always counts; a date set by hand only fills in an unknown one.
function Recruit.JoinedAt(guid)
    if not guid then
        return nil
    end
    local seen = JoinIndex()[guid]
    if seen then
        return seen
    end
    local fix = JoinFixes()[guid]
    return fix and fix.j > 0 and fix.j or nil
end

-- The Fresh Monkey Board ----------------------------------------------------------------------

-- Use the same date as the Roster, including an officer's date for someone
-- who joined before we installed SDM. Never manufacture an invite or award.
local function FreshSince(guid, now, days)
    local joined = Recruit.JoinedAt(guid)
    if not joined or joined > now or joined <= now - days * ns.DAY or not CountsAsFresh(guid) then return end
    local departed = ns.state.departures[Key(ns.NameOf(guid))]
    if not departed or departed <= joined then return joined end
end

function Recruit.IsFresh(guid)
    return FreshSince(guid, Lib.Now(), ns.Coins.RECRUIT_DAYS) ~= nil
end

function Recruit.GettingStarted()
    local me = ns.MyGUID()
    return CountsAsFresh(me) and (not Recruit.JoinedAt(me) or FreshSince(me, Lib.Now(), FRESH_DAYS) ~= nil)
end

-- Officers get a second task after a week, independent of the first greeting.
-- Guild log timestamps can shift slightly on another reading of the same join.
local function Task(joined, now)
    return now - joined >= 7 * ns.DAY and "checkin" or "welcome"
end

local function Checklist(guid, joined)
    local saved = ns.state.followups[guid]
    if not saved or math.abs(saved.j - joined) > 60 then return end
    local left = ns.state.departures[Key(ns.NameOf(guid))]
    if not left or left <= saved.j then return saved end
end

-- The News tab only needs identities and dates. A summary should never have
-- to build the coin ledger or load an officer's private checklist.
function Recruit.RecentInitiates(since, through)
    local list, now = {}, Lib.Now()
    local function Add(guid, joined)
        if since and (joined <= since or joined > through) then return end
        if FreshSince(guid, now, FRESH_DAYS) then
            list[#list + 1] = { guid = guid, name = ns.NameOf(guid), j = joined, expires = joined + FRESH_DAYS * ns.DAY }
        end
    end
    local index = JoinIndex()
    for guid, joined in pairs(index) do Add(guid, joined) end
    for guid, fix in pairs(JoinFixes()) do
        if not index[guid] then Add(guid, fix.j) end
    end
    table.sort(list, function(a, b)
        if a.j ~= b.j then return a.j > b.j end
        return a.guid < b.guid
    end)
    return list
end

function Recruit.FreshMonkeys()
    local list, now, members = Recruit.RecentInitiates(), Lib.Now(), ns.Members()
    local officer = ns.IsOfficer()
    for _, item in ipairs(list) do
        local member, join = members[item.guid], joinDetails[item.guid] or {}
        item.days = ns.Days(now - item.j)
        item.inviter, item.ig, item.w, item.l0 = join.inv, join.ig, join.w, join.l0
        item.level, item.online, item.lo = member.l, member.on, member.lo
        item.daysLeft = math.max(0, ns.Coins.RECRUIT_DAYS - item.days)
        item.awarded = ns.Coins.HasRecruitAward(item.guid)
        item.task = Task(item.j, now)
        local saved = officer and Checklist(item.guid, item.j)
        item.done = saved and saved[item.task]
    end
    return list
end

-- Recheck a recycled row before acting, including a rank change, a rejoin or
-- the start of the second week while the board was open.
local function CurrentTask(item)
    if not item or not ns.ActiveGuild() or item.guid == ns.MyGUID() then return end
    local now = Lib.Now()
    local joined = FreshSince(item.guid, now, FRESH_DAYS)
    if joined and joined == item.j and Task(joined, now) == item.task then
        return ns.Members()[item.guid]
    end
end

function Recruit.Greet(item)
    local member = CurrentTask(item)
    if not member or not member.on then return false end
    local first = member.n:match("^%S+") or member.n
    local text
    if item.task == "checkin" then
        text = "Hey " .. first .. ", how's your first week in Sonic Death Monkey been? Need help finding a group or signing up for events?"
    else
        text = "Welcome to Sonic Death Monkey, " .. first .. "! What do you like to run? I can help you find a group or answer questions about the guild."
    end
    return ns.OpenWhisper(member.n, text)
end

-- Local only. Opening a whisper tells us nothing about whether it was sent.
function Recruit.MarkFollowUp(item)
    if not ns.IsOfficer() or not CurrentTask(item) then return false end
    local saved = Checklist(item.guid, item.j) or { j = item.j }
    if (saved[item.task] or false) ~= (item.done or false) then return false end
    if item.done then
        saved[item.task] = nil
    else
        saved[item.task] = Lib.Now()
    end
    ns.state.followups[item.guid] = (saved.welcome or saved.checkin) and saved or nil
    return true
end

-- Join date corrections -----------------------------------------------------------------------

-- The officer who set this member's join date by hand; nil when SDM saw the
-- join, or nobody set one.
function Recruit.JoinSetBy(guid)
    if not guid or JoinIndex()[guid] then
        return nil
    end
    local fix = JoinFixes()[guid]
    return fix and fix.j > 0 and fix.by or nil
end

Recruit.FIRST_YEAR = 2004 -- the game's first year: nobody joined before it

-- An officer sets the join date of a member whose join SDM never saw (when =
-- nil: takes a date set by hand back). Only Age and the date shown change:
-- recruit rewards and the Fresh Monkey Board go by joins SDM saw.
function Recruit.SetJoinDate(guid, when)
    if not ns.IsOfficer() then
        return false, "Only officers can set a join date."
    end
    if not guid or not ns.Members()[guid] then
        return false, "They aren't in the guild."
    end
    if Recruit.JoinSeen(guid) then
        return false, "SDM saw this member join, so the date is already known."
    end
    local now = Lib.Now()
    if when then
        if type(when) ~= "number" or when > now + 300 then
            return false, "That date is in the future."
        elseif when < ns.UTCTime(Recruit.FIRST_YEAR, 1, 1) then
            return false, ("The year can't be before %d."):format(Recruit.FIRST_YEAR)
        end
    elseif not Recruit.JoinSetBy(guid) then
        return true -- nothing to take back
    end
    local record = ns.MyRecord()
    if not record then
        return false, "You aren't in the guild yet."
    end
    record.jm = record.jm or {}
    local list, members = record.jm, ns.Members()
    -- our earlier date for them goes, and so do dates for members who have left
    for i = #list, 1, -1 do
        if list[i].g == guid or not members[list[i].g] then
            table.remove(list, i)
        end
    end
    while #list >= ns.LIMITS.joinFixes do
        local oldest = 1
        for i, item in ipairs(list) do
            if item.t < list[oldest].t then
                oldest = i
            end
        end
        table.remove(list, oldest)
    end
    list[#list + 1] = { g = guid, j = when and math.min(math.floor(when), now) or 0, t = now }
    table.sort(list, function(a, b)
        return a.g < b.g
    end)
    ns.Touch(record, "J")
    Recruit.ForgetJoinIndex()
    ns.Fire("RecruitsChanged")
    return true
end

-- Days in the guild, or nil when the join was before SDM could see it.
function Recruit.AgeDays(guid)
    local joined = Recruit.JoinedAt(guid)
    return joined and ns.Days(Lib.Now() - joined)
end

-- Officers' addons share the join dates they know, so members who log in
-- later (after the guild log has moved on) still see everyone's Age.
function Recruit.PublishJoinDates()
    if not ns.IsOfficer() then
        return
    end
    local record = ns.MyRecord()
    if not record then
        return
    end
    local list = {}
    for _, join in pairs(ns.state.joins) do
        if join.g and ns.Members()[join.g] and #list < ns.LIMITS.joinDates then
            list[#list + 1] = { g = join.g, j = join.j }
        end
    end
    table.sort(list, function(a, b)
        return a.g < b.g
    end)
    if not Lib.Same(record.jt or {}, list) then
        record.jt = list
        ns.Touch(record, "J")
    end
end

-- Recruiter stats ---------------------------------------------------------------------------------------

-- Per inviter (by main): { { main, invited, joined, stayed7, stayed30, places
-- = { [place] = n }, month } } best first. month: recruits who joined this
-- month and stayed a week.
function Recruit.Stats()
    local now = Lib.Now()
    local stats = {}
    local function For(guid)
        local main = ns.MainOf(guid) or guid
        local entry = stats[main]
        if not entry then
            entry = { main = main, invited = 0, joined = 0, stayed7 = 0, stayed30 = 0, places = {}, month = 0, names = {} }
            stats[main] = entry
        end
        return entry
    end
    for guid, record in pairs(ns.Records()) do
        if ns.Members()[guid] then
            for _, invite in ipairs(record.ri or {}) do
                local entry = For(guid)
                local key = invite.nm:lower()
                if not entry.names[key] then
                    entry.names[key] = true
                    entry.invited = entry.invited + 1
                end
                if invite.w then
                    entry.places[invite.w] = (entry.places[invite.w] or 0) + 1
                end
            end
        end
    end
    local thisMonth = date("%Y-%m", now)
    for _, join in pairs(Recruit.Joins()) do
        if join.ig and ns.Members()[join.ig] then
            local entry = For(join.ig)
            entry.joined = entry.joined + 1
            local key = join.n:lower()
            if not entry.names[key] then
                entry.names[key] = true
                entry.invited = entry.invited + 1
            end
            local here = join.g and ns.Members()[join.g] ~= nil
            local stayed7 = (here and now - join.j >= 7 * ns.DAY) or (join.g and ns.Coins.HasRecruitAward(join.g))
            if stayed7 then
                entry.stayed7 = entry.stayed7 + 1
                if date("%Y-%m", join.j) == thisMonth then
                    entry.month = entry.month + 1
                end
            end
            if here and now - join.j >= 30 * ns.DAY then
                entry.stayed30 = entry.stayed30 + 1
            end
        end
    end
    local list = {}
    for _, entry in pairs(stats) do
        entry.names = nil
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b)
        if a.stayed7 ~= b.stayed7 then
            return a.stayed7 > b.stayed7
        end
        if a.joined ~= b.joined then
            return a.joined > b.joined
        end
        return ns.NameOf(a.main) < ns.NameOf(b.main)
    end)
    return list
end

-- This month's Top 5 recruiters (recruits who joined this month and stayed a week).
function Recruit.MonthTop5()
    local list = {}
    for _, entry in ipairs(Recruit.Stats()) do
        if entry.month > 0 then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b)
        if a.month ~= b.month then
            return a.month > b.month
        end
        return ns.NameOf(a.main) < ns.NameOf(b.main)
    end)
    while #list > 5 do
        table.remove(list)
    end
    return list
end

-- Monkey Coins for recruits ---------------------------------------------------------------------------------

-- A recruit who stayed a week earns their inviter 5 coins. The inviter's own
-- client writes it, or an officer's when the inviter isn't around.
function Recruit.CheckAwards()
    if not ns.IsMemberPlus() then
        return
    end
    local now = Lib.Now()
    local me = ns.playerGUID
    local officer = ns.IsOfficer()
    for key, join in pairs(ns.state.joins) do
        local recruit, inviter = join.g, join.ig
        if recruit and inviter and ns.Members()[recruit] and ns.Members()[inviter] and now - join.j >= ns.Coins.RECRUIT_DAYS * ns.DAY then
            local departed = ns.state.departures[key]
            local rejoined = departed and departed < join.j and departed > join.j - ns.Coins.REJOIN_DAYS * ns.DAY
            local isAlt = not ns.IsMain(recruit)
            if not rejoined and not isAlt and not ns.SameMain(recruit, inviter) and not ns.Coins.HasRecruitAward(recruit) then
                if inviter == me or officer then
                    if ns.Coins.AwardRecruit(recruit, inviter, join.j) and inviter == me then
                        ns.Print("%s stayed a week: you earned %s!", join.n, ns.Paint("green", ns.MonkeyCoinsText(ns.Coins.RECRUIT_COINS)))
                    end
                end
            end
        end
    end
end

-- Starting ----------------------------------------------------------------------------------------------------

ns.On("Ready", function()
    local cutoff = Lib.Now() - FRESH_DAYS * ns.DAY
    for guid, saved in pairs(ns.state.followups) do
        if saved.j <= cutoff then ns.state.followups[guid] = nil end
    end
    C_Timer.After(90, Recruit.PublishJoinDates)
    HookInvites()
    Recruit.AskLog()
    C_Timer.After(60, Recruit.CheckAwards)
    C_Timer.NewTicker(LOG_INTERVAL, Recruit.AskLog)
    C_Timer.NewTicker(1800, Recruit.CheckAwards)
end)
for _, event in ipairs({ "DataChanged", "RosterUpdated", "RecruitsChanged" }) do
    ns.On(event, Recruit.ForgetJoinIndex)
end
ns.On("RecruitsChanged", function()
    ns.Debounce("PublishJoinDates", 60, Recruit.PublishJoinDates)
end)
ns.On("RosterUpdated", function()
    ns.Debounce("ResolveRecruits", 3, function()
        Recruit.ResolveInviters()
        ns.Fire("RecruitsChanged")
    end)
end)
ns.On("DataChanged", function()
    ns.Debounce("ResolveRecruitsData", 5, Recruit.ResolveInviters)
end)
