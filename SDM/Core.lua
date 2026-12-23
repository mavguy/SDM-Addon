-- Core.lua: SDM's namespace on LibGuildSync, its colours, settings,
-- guild-rank permissions, mains and alts, and the helpers every part uses.
--
-- Data model: every member owns one record (Record.lua) that LibGuildSync
-- keeps the same for everyone. Profiles, news, board posts, Events, sign-ups
-- and the invites a member sent all live in their owner's record. Monkey
-- Coins travel on a second channel of their own (Coins.lua), so a ding
-- never resends the ledger and a ledger change never resends profiles.
local ADDON_NAME, ns = ...
ns.ADDON_NAME = ADDON_NAME

local Lib = LibGuildSync

Lib.Attach(ns, {
    title = "SDM",
    tag = "SDM",
    prefix = "SDMGuild",
    trialPrefix = "SDMGuildDev",
    trial = false,
    protocol = "1",
    savedVariable = "SDMDB",
})

-- Monkey Coins were called Flea Points until 0.5.6. The prefix and the saved
-- variable keep that name: older versions talk on that prefix, and every
-- member's copy of the ledger is saved under that variable.
local F = { ADDON_NAME = ADDON_NAME }
ns.F = F
Lib.Attach(F, {
    title = "SDM Monkey Coins",
    tag = "SDMCoins",
    prefix = "SDMFleas",
    trialPrefix = "SDMFleasDev",
    trial = false,
    protocol = "1",
    savedVariable = "SDMFleasDB",
})

-- Polls travel on a third channel (Polls.lua), new in 0.5.6. Members on an
-- older SDM don't listen on it, so they neither keep nor pass on poll data
-- (a record section they didn't know would be dropped on its way through
-- them), and a vote never resends a profile.
local P = { ADDON_NAME = ADDON_NAME }
ns.P = P
Lib.Attach(P, {
    title = "SDM Polls",
    tag = "SDMPolls",
    prefix = "SDMPolls",
    trialPrefix = "SDMPollsDev",
    trial = false,
    protocol = "1",
    savedVariable = "SDMPollsDB",
})

-- Mini-game results travel on a fourth channel (Games.lua), new in 0.5.9: an
-- older SDM doesn't listen on it, and a result never resends anything else.
local G = { ADDON_NAME = ADDON_NAME }
ns.G = G
Lib.Attach(G, {
    title = "SDM Games",
    tag = "SDMGames",
    prefix = "SDMGames",
    trialPrefix = "SDMGamesDev",
    trial = false,
    protocol = "1",
    savedVariable = "SDMGamesDB",
})

ns.WEBSITE = "https://www.sdmguild.com"
ns.MEDIA = "Interface\\AddOns\\SDM\\Media\\"
ns.DAY = 86400

-- Colours, from sdmguild.com: charcoal backgrounds, bone-white text, one
-- acid-green accent, bronze and gold for framed things. The tabard keeps its
-- own crimson and gold.
local function RGB(hex)
    return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
end
ns.COLORS = {
    bg = RGB("10120f"),
    surface = RGB("181c15"),
    raised = RGB("252d1f"),
    line = RGB("34392e"),
    lineHover = RGB("4a543f"),
    white = RGB("e9eae4"),
    muted = RGB("a0a69a"),
    dim = RGB("7e8874"),
    acid = RGB("b7e75b"),
    acidLight = RGB("d0f493"),
    bronze = RGB("8b7551"),
    gold = RGB("ceb579"),
    red = RGB("e0705f"),
}
-- the names the rest of the addon paints with
ns.COLORS.green = ns.COLORS.acid
ns.COLORS.grey = ns.COLORS.muted
ns.COLORS.panel = ns.COLORS.surface

function ns.Hex(color)
    return ("|cff%02x%02x%02x"):format(color[1] * 255, color[2] * 255, color[3] * 255)
end

function ns.Paint(color, text)
    return ns.Hex(ns.COLORS[color] or color) .. tostring(text) .. "|r"
end

-- Helpers ---------------------------------------------------------------------------

function ns.Clip(text, maxLength)
    if type(text) ~= "string" then
        return ""
    end
    text = text:gsub("|", "/")
    if maxLength and #text > maxLength then
        text = text:sub(1, maxLength)
        -- never end in the middle of a UTF-8 character
        while #text > 0 do
            local last = text:byte(#text)
            if last < 0x80 then
                break
            elseif last >= 0xC0 then
                text = text:sub(1, #text - 1)
                break
            else
                text = text:sub(1, #text - 1)
            end
        end
    end
    return text
end

function ns.Count(tbl)
    local count = 0
    for _ in pairs(tbl or {}) do
        count = count + 1
    end
    return count
end

function ns.CopyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            ns.CopyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

-- Times ---------------------------------------------------------------------------------
--
-- Times are stored as server timestamps (GetServerTime) and shown on a
-- 12-hour clock in server (realm) time, or the player's own time if they
-- chose that in Options. date("!...") formats a timestamp as UTC, so
-- shifting it by a zone's offset first shows that zone's time.

-- Days since 1970-01-01 of a calendar date (any year, no time zone).
local function DaysFromCivil(y, m, d)
    y = m <= 2 and y - 1 or y
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = (m + 9) % 12
    local doy = math.floor((153 * mp + 2) / 5) + d - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
    return era * 146097 + doe - 719468
end

-- The timestamp of a date and time read as UTC.
function ns.UTCTime(y, m, d, hour, minute)
    return DaysFromCivil(y, m, d) * ns.DAY + (hour or 0) * 3600 + (minute or 0) * 60
end

function ns.DaysInMonth(y, m)
    local nextY, nextM = y, m + 1
    if nextM > 12 then
        nextY, nextM = y + 1, 1
    end
    return DaysFromCivil(nextY, nextM, 1) - DaysFromCivil(y, m, 1)
end

-- 1 = Sunday ... 7 = Saturday
function ns.Weekday(y, m, d)
    return (DaysFromCivil(y, m, d) + 4) % 7 + 1
end

local function Round(seconds)
    return math.floor(seconds / 900 + 0.5) * 900
end

function ns.LocalOffset(timestamp)
    timestamp = timestamp or Lib.Now()
    local t = date("*t", timestamp)
    return Round(ns.UTCTime(t.year, t.month, t.day, t.hour, t.min) - timestamp)
end

-- The realm's offset from UTC, from the game's calendar clock.
local serverOffset, serverOffsetAt
function ns.ServerOffset()
    local now = Lib.Now()
    if serverOffset and math.abs(now - serverOffsetAt) < 600 then
        return serverOffset
    end
    local offset
    local calendar = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and ns.Try(C_DateAndTime.GetCurrentCalendarTime)
    if type(calendar) == "table" and type(Lib.Plain(calendar.year)) == "number" and calendar.monthDay then
        offset = Round(ns.UTCTime(calendar.year, calendar.month, calendar.monthDay, calendar.hour, calendar.minute) - now)
    end
    -- The calendar clock may not be set while the game is still loading. Use
    -- the computer's time zone until it answers, and don't remember either
    -- before login: a wrong offset moves results to another day.
    if not offset or offset < -12 * 3600 or offset > 14 * 3600 then
        return ns.LocalOffset(now)
    end
    if ns.loginServerTime then
        serverOffset, serverOffsetAt = offset, now
    end
    return offset
end

function ns.TimeOffset(timestamp)
    if ns.settings and ns.settings.timeMode == "local" then
        return ns.LocalOffset(timestamp)
    end
    return ns.ServerOffset()
end

function ns.TimeZoneLabel()
    return ns.settings and ns.settings.timeMode == "local" and "your time" or "server time"
end

-- A timestamp's date and time as shown: { year, month, day, hour, min, wday }.
function ns.Clock(timestamp)
    return date("!*t", timestamp + ns.TimeOffset(timestamp))
end

-- The timestamp of a date and time as shown (server time, or the player's).
function ns.MakeTime(y, m, d, hour, minute)
    local utc = ns.UTCTime(y, m, d, hour, minute)
    if ns.settings and ns.settings.timeMode == "local" then
        return utc - ns.LocalOffset(utc - ns.LocalOffset(utc))
    end
    return utc - ns.ServerOffset()
end

-- "8:30 PM"
function ns.FormatClock(hour, minute)
    local h12 = hour % 12
    if h12 == 0 then
        h12 = 12
    end
    return ("%d:%02d %s"):format(h12, minute, hour < 12 and "AM" or "PM")
end

-- "Fri 5 Dec"
function ns.FormatDay(timestamp)
    local text = date("!%a %d %b", timestamp + ns.TimeOffset(timestamp))
    return (text:gsub(" 0(%d)", " %1"))
end

-- "5 Dec 2019" (join dates can be years back)
function ns.FormatDate(timestamp)
    local text = date("!%d %b %Y", timestamp + ns.TimeOffset(timestamp))
    return (text:gsub("^0", ""))
end

-- "Fri 5 Dec, 8:30 PM"
function ns.When(timestamp)
    if type(timestamp) ~= "number" then
        return "?"
    end
    local clock = ns.Clock(timestamp)
    return ns.FormatDay(timestamp) .. ", " .. ns.FormatClock(clock.hour, clock.min)
end

function ns.Days(seconds)
    return math.floor(math.max(seconds, 0) / ns.DAY)
end

-- "In SDM 30 days", "In SDM 1 day"
function ns.InGuildText(days)
    return ("In SDM %d day%s"):format(days, days == 1 and "" or "s")
end

-- An amount of Monkey Coins in running text: "1 coin", "5 coins", "-3 coins".
function ns.CoinsText(amount)
    return ("%d coin%s"):format(amount, math.abs(amount) == 1 and "" or "s")
end

-- The same by its full name: "1 Monkey Coin", "5 Monkey Coins".
function ns.MonkeyCoinsText(amount)
    return ("%d Monkey Coin%s"):format(amount, math.abs(amount) == 1 and "" or "s")
end

-- Days since a member was last online, from the roster's lo (the time they
-- were last on; nil: unknown).
function ns.DaysSince(time)
    if type(time) ~= "number" then
        return nil
    end
    return ns.Days(math.max(0, Lib.Now() - time))
end

-- "online", "today", "1 day ago", "12 days ago" (short: "12d ago").
function ns.SeenText(online, lastOnline, short)
    if online then
        return "online"
    end
    local days = ns.DaysSince(lastOnline)
    if not days then
        return "offline"
    elseif days == 0 then
        return "today"
    elseif short then
        return ("%dd ago"):format(days)
    end
    return ("%d day%s ago"):format(days, days == 1 and "" or "s")
end

-- SDM is Sonic Death Monkey's addon: it only works for characters in the
-- guild. On any other character (another guild, or none) it stays switched
-- off: nothing is tracked, shared or shown (ns.outside, set in Main.lua).
ns.HOME_GUILD = "Sonic Death Monkey"

-- Is this character in the guild? nil while the game hasn't said yet.
function ns.InHomeGuild()
    local name = Lib.Plain((ns.Try(GetGuildInfo, "player")))
    if type(name) == "string" and name ~= "" then
        return strtrim(name):lower() == ns.HOME_GUILD:lower()
    end
    if Lib.Plain(ns.Try(IsInGuild)) == false then
        return false
    end
    return nil
end

-- Game events: several parts can listen to one event; an unknown event (a
-- client without it) is skipped instead of raising. Nothing listens while
-- the character is outside the guild.
local eventFrame = CreateFrame("Frame")
local gameHandlers = {}
function ns.OnGameEvent(event, handler)
    if not gameHandlers[event] then
        gameHandlers[event] = {}
        pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
    table.insert(gameHandlers[event], handler)
end
eventFrame:SetScript("OnEvent", function(_, event, ...)
    if ns.outside ~= false then
        return
    end
    for _, handler in ipairs(gameHandlers[event] or {}) do
        Lib.SafeCall(handler, ...)
    end
end)

-- Settings (SDMSettings: this account's choices) and state (SDMState: what
-- this account has seen; never shared). Both are ready at ADDON_LOADED.
ns.NEWS_KINDS = { "post", "poll", "ding", "death", "epic", "boss", "prof", "join" }
local DEFAULTS = {
    news = {
        -- Show me: "popup", "chat", "feed" or "off" (post: officers' posts in
        -- Guild News; poll: officers' polls; neither can be "off")
        show = { post = "popup", poll = "popup", ding = "chat", death = "chat", epic = "feed", boss = "chat", prof = "feed", join = "chat" },
        -- Share mine
        share = { ding = true, death = false, epic = true, boss = true, prof = true },
        sound = true,
        quietInstances = true,
    },
    map = { share = "guild", worldmap = true, minimap = true, badges = true, hideOpenMapDupes = true },
    scout = true,
    board = { popups = true },
    gigs = { reminders = true },
    minimap = { angle = 205, hide = false },
    export = false,
    timeMode = "server", -- times shown in "server" time or the player's "local" time
    window = {},
    boardSeen = {},
    pollSeen = {},    -- [poll key] = the poll's time, once this account was told of it
}
local STATE = {
    visit = {},       -- last guild logout and the current News summary window
    followups = {},   -- officer's own checklist by member GUID and join date
    joins = {},       -- [lower name] = { n, j, inv, g, l0, src }
    departures = {},  -- [lower name] = time
    seenEpics = {},   -- [character GUID] = { [itemID] = true }
    kills = {},       -- [character GUID] = { [encounterID] = time }
    eventSequence = {}, -- last event ID issued, by creator
    calendarIDs = {},  -- game event IDs for known SDM copies
    calSync = {},     -- [Event key] = { cal, sdm }: our answer last seen in the calendar and SDM
    characters = {},  -- [GUID] = name: this account's characters that have run SDM
    lastRole = {},    -- [character GUID] = the role last signed up as (1-3)
    claimsSeen = {},  -- ["alt>main"] = true: a main's link to this character, already answered
    calCopy = {},     -- [Event key] = { ti, at }: our event's copy in the game's calendar, while it lags behind an edit
    newestSeen = nil, -- the newest SDM version seen in the guild, while it is newer than this one
    recipeItems = {}, -- [recipe ID] = item it makes (0: none), for item tooltips
    lastRun = nil,    -- the last group's unguilded players, for /sdm scout
    pollSequence = {}, -- last poll ID by author
    pollAnnounced = {}, -- [character GUID] = the poll it last announced in guild chat (whispered votes go there)
    blocked = {},     -- actions the game stopped and blamed on SDM, newest first (Blocked.lua)
    refused = nil,    -- { build, invite, note }: what this game build refuses SDM's own calls
    fruit = { best = 0 }, -- saved basket and best finished run
    daily = {},       -- [game] = { d, g, owner, won, by }: guesses stay on the account
}

function ns.LoadSettings()
    SDMSettings = type(SDMSettings) == "table" and SDMSettings or {}
    SDMState = type(SDMState) == "table" and SDMState or {}
    ns.settings = ns.CopyDefaults(SDMSettings, DEFAULTS)
    ns.state = ns.CopyDefaults(SDMState, STATE)
    ns.state.welcomed = nil -- retired in 0.5.10
    ns.state.barrel = nil -- retired local preview
    -- 0.2.0 changed some defaults: dings as a chat line, epics in the feed
    -- only, deaths not shared unless chosen
    if (ns.settings.version or 1) < 2 then
        ns.settings.news.show.ding = "chat"
        ns.settings.news.show.epic = "feed"
        ns.settings.news.share.death = false
    end
    ns.settings.version = 2
end

-- Session-only timings. Never collect names, contents or chat.
local Perf = { enabled = false, samples = {} }
ns.Perf = Perf

function Perf.Start()
    if Perf.enabled then
        return debugprofilestop and debugprofilestop() or GetTime() * 1000
    end
end

function Perf.Finish(label, start)
    if not start or not Perf.enabled then return end
    local elapsed = math.max(0, Perf.Start() - start)
    local sample = Perf.samples[label] or { calls = 0, total = 0, worst = 0 }
    sample.calls = sample.calls + 1
    sample.total = sample.total + elapsed
    sample.worst = math.max(sample.worst, elapsed)
    Perf.samples[label] = sample
end

function Perf.Command(action)
    if action == "on" or action == "reset" then wipe(Perf.samples) end
    if action == "on" or action == "off" then Perf.enabled = action == "on" end
    ns.Print("Performance %s. /sdm perf on | off | reset", Perf.enabled and "on" or "off")
    local names = {}
    for name in pairs(Perf.samples) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local s = Perf.samples[name]
        ns.Print("%s · %d calls · %.2f ms avg · %.2f ms worst", name, s.calls, s.total / s.calls, s.worst)
    end
end

-- Members and records --------------------------------------------------------------

-- The roster: [GUID] = { n, c, l, rk, ri, nt, on, lo } (see LibGuildSync).
function ns.Members()
    return ns.Roster.members
end

-- Every member's SDM record in the current guild: [GUID] = record.
function ns.Records()
    local guild = ns.Data.CurrentGuild()
    return guild and guild.members or {}
end

function ns.MyGUID()
    return ns.playerGUID
end

function ns.MyRecord()
    return ns.Data.GetOwnRecord(true)
end

-- Stamps a change to our own record. kind: what changed (see Record.lua).
function ns.Touch(record, kind)
    ns.Data.TouchOwn(record, kind)
end

function ns.NameOf(guid)
    local member = ns.Members()[guid]
    if member and member.n then
        return member.n
    end
    local record = ns.Records()[guid]
    return record and record.n or "?"
end

function ns.ClassOf(guid)
    local member = ns.Members()[guid]
    return member and member.c
end

function ns.ClassColor(class)
    local color = class and ((C_ClassColor and ns.Try(C_ClassColor.GetClassColor, class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if color and color.r then
        return { color.r, color.g, color.b }
    end
    return ns.COLORS.white
end

function ns.ColoredName(guid)
    return ns.Paint(ns.ClassColor(ns.ClassOf(guid)), ns.NameOf(guid))
end

-- A member by what was typed: "Alice Smith", "alice smith", or "Alice"
-- when one member's name starts with it.
-- Names in the roster, for FindMember: built once per roster change.
local nameIndex
local function Names()
    if nameIndex then
        return nameIndex
    end
    nameIndex = { exact = {}, first = {} }
    for guid, member in pairs(ns.Members()) do
        local name = member.n and member.n:lower()
        if name then
            nameIndex.exact[name] = guid
            local first = name:match("^(%S+)%s")
            if first then
                local entry = nameIndex.first[first]
                if entry then
                    entry.count = entry.count + 1
                else
                    nameIndex.first[first] = { guid = guid, count = 1 }
                end
            end
        end
    end
    return nameIndex
end

-- A member by full name ("First Last"), or by first name when only one
-- member has it.
function ns.FindMember(text)
    if type(text) ~= "string" then
        return nil
    end
    local wanted = strtrim(text:match("^([^%-]+)") or text):lower()
    if wanted == "" then
        return nil
    end
    local names = Names()
    local exact = names.exact[wanted]
    if exact then
        return exact
    end
    local first = names.first[wanted]
    if first and first.count == 1 then
        return first.guid
    end
end

-- Alt links officers set, newest per alt: [alt GUID] = { a, m, t }. m is the
-- main, the alt itself (an officer says it is a main), or "" (an officer took
-- the officers' links back: the other signs decide again).
local officerLinks
function ns.OfficerLinks()
    if officerLinks then
        return officerLinks
    end
    officerLinks = {}
    for owner, record in pairs(ns.Records()) do
        if record.al and ns.IsOfficer(owner) then
            for _, link in ipairs(record.al) do
                local old = officerLinks[link.a]
                if not old or link.t > old.t then
                    officerLinks[link.a] = link
                end
            end
        end
    end
    return officerLinks
end

-- Alts that mains linked themselves (Roster > Link alts), the earliest link
-- per alt: [alt GUID] = { m = main, t }.
local claims
function ns.Claims()
    if claims then
        return claims
    end
    claims = {}
    local members = ns.Members()
    for owner, record in pairs(ns.Records()) do
        if record.ma and members[owner] then
            for _, alt in ipairs(record.ma) do
                local old = claims[alt.a]
                if alt.a ~= owner and (not old or alt.t < old.t) then
                    claims[alt.a] = { m = owner, t = alt.t }
                end
            end
        end
    end
    return claims
end

-- [GUID] = main, until the roster or anyone's record changes.
local mainCache = {}

function ns.ForgetLinks()
    officerLinks, claims = nil, nil
    mainCache, nameIndex = {}, nil
end

-- A guild names its own ranks, so SDM goes by the words in a rank's name.
-- Whole words only: "Officer (Alt)" has "alt" and "officer" in it; "Exalted"
-- and "Altoholic" don't have "alt".
local function RankWord(name, word)
    return type(name) == "string" and name:lower():find("%f[%a]" .. word .. "s?%f[%A]") ~= nil
end

-- A rank for alts: "Alt", "Alts", "Officer (Alt)", "Officer Alt".
function ns.RankNameIsAlt(name)
    return RankWord(name, "alt")
end

-- A rank named for officers: "Officer", "Officer (Alt)".
function ns.RankNameIsOfficer(name)
    return RankWord(name, "officer")
end

-- A character in an alt rank. Every other rank can be a main (Guild Master,
-- Officer, Veteran, Member, Initiate, ...); a character in an alt rank never
-- is one.
function ns.IsAltRank(guid)
    local member = guid and ns.Members()[guid]
    return member ~= nil and ns.RankNameIsAlt(member.rk)
end

-- What a character's owner chose for it: its own GUID (it is a main), its
-- main's GUID, or nil (nothing chosen). "I am a main" from a character in an
-- alt rank doesn't count: it can't be one.
function ns.OwnMainChoice(guid)
    local record = guid and ns.Records()[guid]
    local choice = record and record.mn
    if type(choice) ~= "string" or choice == "" then
        return nil
    end
    if choice == guid and ns.IsAltRank(guid) then
        return nil
    end
    return choice
end

-- Has the owner set this character as a main?
function ns.IsSetMain(guid)
    return guid ~= nil and ns.OwnMainChoice(guid) == guid
end

-- The main of a character, first that applies:
--   1. an officer linked it (to a main, or as a main);
--   2. its owner set it as a main, or picked its main;
--   3. a main linked it as their alt (Link alts), when it doesn't run SDM
--      (one that does agrees first: by itself on the same account, or when
--      asked; that sets 2);
--   4. its public note names its main ("alt of Name", "Name's alt");
--   5. itself.
-- An alt of an alt counts as an alt of that alt's main.
local function ResolveMain(guid, depth)
    local record = ns.Records()[guid]
    local link = ns.OfficerLinks()[guid]
    local choice = ns.OwnMainChoice(guid)
    local main
    if link and link.m ~= "" then
        if link.m == guid then
            return guid
        end
        main = link.m
    elseif choice == guid then
        return guid
    elseif choice then
        main = choice
    elseif not record then
        local claim = ns.Claims()[guid]
        main = claim and claim.m
    end
    if not (main and main ~= "" and main ~= guid) then
        main = nil
        local member = ns.Members()[guid]
        local note = member and member.nt
        if type(note) == "string" and note ~= "" then
            local who = note:match("^%s*[Aa][Ll][Tt]%s+[Oo][Ff]%s+(.-)%s*$") or note:match("^%s*[Aa][Ll][Tt]%s*[:%-]%s*(.-)%s*$")
                or note:match("^%s*(.-)'s%s+[Aa][Ll][Tt]%s*$")
            local found = who and ns.FindMember(who)
            if found and found ~= guid then
                main = found
            end
        end
    end
    if not main then
        return guid
    end
    local top = main
    if (depth or 0) < 2 then
        local further = ns.MainOf(main, (depth or 0) + 1)
        if further ~= guid then
            top = further
        end
    end
    -- a character in the Alt rank is nobody's main
    if ns.IsAltRank(top) then
        return guid
    end
    return top
end

function ns.MainOf(guid, depth)
    if not guid then
        return nil
    end
    if depth then
        return ResolveMain(guid, depth)
    end
    local main = mainCache[guid]
    if not main then
        main = ResolveMain(guid)
        mainCache[guid] = main
    end
    return main
end

function ns.AltsOf(main)
    local alts = {}
    for guid in pairs(ns.Members()) do
        if guid ~= main and ns.MainOf(guid) == main then
            alts[#alts + 1] = guid
        end
    end
    table.sort(alts, function(a, b)
        return ns.NameOf(a) < ns.NameOf(b)
    end)
    return alts
end

-- A main as Monkey Coins count them: not linked to another character, and not
-- in an alt rank.
function ns.IsMain(guid)
    return guid ~= nil and ns.MainOf(guid) == guid and not ns.IsAltRank(guid)
end

function ns.SameMain(a, b)
    return a ~= nil and b ~= nil and ns.MainOf(a) == ns.MainOf(b)
end

for _, event in ipairs({ "DataChanged", "RosterUpdated" }) do
    ns.On(event, function()
        ns.ForgetLinks()
    end)
end


-- Ranks and permissions ---------------------------------------------------------------

-- Officer: the Guild Master, every rank named for officers ("Officer",
-- "Officer (Alt)") and every rank the game lets read officer chat.
-- Member+: every rank that can invite to the guild (Initiates cannot).
-- When the game does not say, the two highest ranks count as officers and
-- every rank but the lowest as Members+.
local flagCache = {}
local officerFloor -- see OfficerFloor
local rankNames -- [rank index] = its name, or false: see RankName
local initiateNamed -- see ns.IsInitiate

local function RankFlags(rankIndex)
    local cached = flagCache[rankIndex]
    if cached == nil then
        local read = C_GuildInfo and C_GuildInfo.GuildControlGetRankFlags
        local flags = read and ns.Try(read, rankIndex + 1)
        cached = type(flags) == "table" and flags or false
        flagCache[rankIndex] = cached
    end
    return cached or nil
end

-- Kept until the roster changes: it is asked for every member in a list.
local lowestRank
local function LowestRank()
    if lowestRank then
        return lowestRank
    end
    local count = ns.Try(GuildControlGetNumRanks)
    if type(count) == "number" and count > 1 then
        lowestRank = count - 1
        return lowestRank
    end
    local lowest = 0
    for _, member in pairs(ns.Members()) do
        if type(member.ri) == "number" and member.ri > lowest then
            lowest = member.ri
        end
    end
    lowestRank = lowest
    return lowest
end

function ns.ForgetRankFlags()
    wipe(flagCache)
    officerFloor, lowestRank = nil, nil
    rankNames, initiateNamed = nil, nil
end

-- What a rank is called: from the roster, or from the game for a rank nobody
-- is in. Kept until the roster changes.
local function RankName(rankIndex)
    if not rankNames then
        rankNames = {}
        for _, member in pairs(ns.Members()) do
            if type(member.ri) == "number" and type(member.rk) == "string" and member.rk ~= "" then
                rankNames[member.ri] = member.rk
            end
        end
    end
    local name = rankNames[rankIndex]
    if name == nil then
        name = ns.Try(GuildControlGetRankName, rankIndex + 1)
        name = type(name) == "string" and name ~= "" and name or false
        rankNames[rankIndex] = name
    end
    return name or nil
end

-- The lowest rank (highest index) that counts as an officer: Officer+ means
-- every rank that can read officer chat and every rank above one that can.
local function OfficerFloor()
    if officerFloor == nil then
        officerFloor = false
        for index = 1, LowestRank() do
            local flags = RankFlags(index)
            if flags == nil then
                officerFloor = false
                break
            end
            if flags[3] == true then
                officerFloor = index
            end
        end
    end
    return officerFloor
end

function ns.RankIsOfficer(rankIndex)
    if type(rankIndex) ~= "number" then
        return false
    end
    if rankIndex == 0 then
        return true
    end
    -- a rank called an officer rank is one, wherever it sits: "Officer (Alt)"
    if ns.RankNameIsOfficer(RankName(rankIndex)) then
        return true
    end
    local flags = RankFlags(rankIndex)
    if flags then
        if flags[3] == true then
            return true
        end
        local floor = OfficerFloor()
        return floor and rankIndex <= floor or false
    end
    return rankIndex <= 1
end

function ns.RankCanInvite(rankIndex)
    if type(rankIndex) ~= "number" then
        return false
    end
    if rankIndex == 0 then
        return true
    end
    local flags = RankFlags(rankIndex)
    if flags then
        return flags[7] == true
    end
    return rankIndex < LowestRank()
end

function ns.IsOfficer(guid)
    guid = guid or ns.MyGUID()
    local member = ns.Members()[guid]
    return member ~= nil and ns.RankIsOfficer(member.ri)
end

function ns.IsMemberPlus(guid)
    guid = guid or ns.MyGUID()
    if guid == ns.playerGUID and ns.Try(CanGuildInvite) == true then
        return true
    end
    local member = ns.Members()[guid]
    return member ~= nil and (ns.RankIsOfficer(member.ri) or ns.RankCanInvite(member.ri))
end

-- In the Initiate rank: a rank with "initiate" in its name, else (a guild
-- with no rank by that name) the lowest rank, which can't invite.
function ns.IsInitiate(guid)
    local member = guid and ns.Members()[guid]
    if not member then
        return false
    end
    if initiateNamed == nil then
        initiateNamed = false
        for index = 0, LowestRank() do
            local name = RankName(index)
            if name and name:lower():find("initiate", 1, true) then
                initiateNamed = true
                break
            end
        end
    end
    if initiateNamed then
        return type(member.rk) == "string" and member.rk:lower():find("initiate", 1, true) ~= nil
    end
    return not ns.IsMemberPlus(guid) and not ns.IsAltRank(guid)
end

function ns.CanInviteNow()
    return ns.Try(CanGuildInvite) == true
end

-- Chat helpers ------------------------------------------------------------------------

-- Opens the chat box with a whisper to name ready (a click always comes first).
function ns.OpenWhisper(name, draft)
    if type(name) ~= "string" or name == "" or name:find("[%c|]") then return false end
    local prefix = "/w " .. name .. " "
    local text = prefix .. ns.Clip((draft or ""):gsub("%c", " "), math.max(0, 255 - #prefix))
    local open = ChatFrameUtil and ChatFrameUtil.OpenChat or ChatFrame_OpenChat
    if open then
        local ok, result = pcall(open, text)
        if ok and result ~= false then return true end
    end
    if draft then
        ns.Blocked.OfferLine(text, "Whisper " .. name, "Copy this draft into chat.")
    end
    return false
end

function ns.InviteToGroup(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        ns.Try(C_PartyInfo.InviteUnit, name)
    elseif InviteUnit then
        ns.Try(InviteUnit, name)
    end
end

-- WoW: Forever refuses an addon's guild invite, even from a click: the game
-- stops it and shows its "SDM has been blocked" window. (Found in game by the
-- authors of GuildOS on build 1.60.1.70790, 2026-11-04, along with three
-- other ways of sending one for the player: all refused. Only an invite the
-- player types goes through.) So SDM doesn't ask the game: it shows the line
-- to type. Set this to true to have SDM try the game's invite again; a
-- refusal is then remembered for that game build (Blocked.lua).
ns.ADDON_MAY_INVITE = false

-- A guild invite, from a click. True when the game took it; otherwise the
-- line to type is shown.
function ns.InviteToGuild(name)
    local invite = (C_GuildInfo and C_GuildInfo.Invite) or GuildInvite
    if ns.ADDON_MAY_INVITE and type(invite) == "function" and not ns.Blocked.Refused("invite") then
        if ns.Blocked.During("invite", invite, name) then
            return true
        end
        if not ns.Blocked.Refused("invite") then
            return false -- it raised an error: nothing to type instead
        end
    end
    ns.Blocked.OfferLine("/ginvite " .. name, "Invite " .. name, "The game only takes a guild invite you type yourself:")
    return false
end

function ns.SendGuildChat(text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if send then
        ns.Try(send, text, "GUILD")
    end
end

function ns.PlaySound(kind)
    if not ns.settings.news.sound or not PlaySound or not SOUNDKIT then
        return
    end
    local sound = ({
        epic = SOUNDKIT.UI_EPICLOOT_TOAST,
        ding = SOUNDKIT.UI_GARRISON_MISSION_COMPLETE_ENCOUNTER_CHANCE or SOUNDKIT.IG_QUEST_LIST_COMPLETE,
        board = SOUNDKIT.TELL_MESSAGE,
    })[kind] or SOUNDKIT.IG_QUEST_LIST_COMPLETE
    if sound then
        ns.Try(PlaySound, sound)
    end
end
