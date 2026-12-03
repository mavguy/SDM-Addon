-- Calendar.lua: SDM events in the game's calendar, as guild sign-up events,
-- with the answers kept in step both ways.
--   * Saving a new event puts it in the calendar too, when the creator's rank
--     has "Edit guild events". Their record notes it (gx), so everyone's addon
--     looks for it. Editing or removing the event changes the calendar's copy
--     in the same click.
--   * Signing up in SDM answers the calendar event too, in the same click (the
--     game only lets a click change the calendar).
--   * Answering in the calendar changes the SDM sign-up to match (each
--     member's own addon reads their own answer).
--   * The creator's addon reads everyone's answers from the event, so members
--     without SDM show up in the event's lineup too.
-- After Guild Together Forever's Guild/Calendar.lua (MIT): the calendar keeps
-- realm time, can be switched off on WoW Forever, and only changes on a click.
local _, ns = ...
local Lib = LibGuildSync

local Calendar = {}
ns.Calendar = Calendar

Calendar.TITLE_MAX, Calendar.DESC_MAX = 31, 255
local GUILD_TYPES = { GUILD_EVENT = true, GUILD_ANNOUNCEMENT = true }
local READ_EVERY = 60

local function Plain(value)
    return Lib.Plain(value)
end

-- Is the game's calendar there? Forever's servers may switch it off.
function Calendar.On()
    if not C_Calendar or not C_Calendar.AddEvent then
        return false
    end
    local rule = Enum and Enum.GameRule and Enum.GameRule.IngameCalendarDisabled
    if rule and C_GameRules and C_GameRules.IsGameRuleActive then
        local ok, off = pcall(C_GameRules.IsGameRuleActive, rule)
        if ok and off == true then
            return false
        end
    end
    return true
end

-- May this character make guild events? (Guild Control's "Edit guild events".)
function Calendar.CanCreate()
    return Plain(ns.Try(IsInGuild)) == true and Plain(ns.Try(CanEditGuildEvent)) == true
end

function Calendar.Short(text, max)
    return ns.Clip(text or "", max or Calendar.TITLE_MAX)
end

local loaded = false
function Calendar.Load()
    if Calendar.On() and C_Calendar.OpenCalendar and not loaded then
        loaded = true
        ns.Try(C_Calendar.OpenCalendar)
    end
end

-- The calendar's months around the one it shows (it is never moved here).
local function ForEachEvent(visit)
    if not Calendar.On() or not C_Calendar.GetMonthInfo or not C_Calendar.GetNumDayEvents then
        return
    end
    for offset = -1, 1 do
        local month = ns.Try(C_Calendar.GetMonthInfo, offset)
        local days = type(month) == "table" and Plain(month.numDays)
        if type(days) == "number" then
            for day = 1, days do
                local count = Plain(ns.Try(C_Calendar.GetNumDayEvents, offset, day)) or 0
                for index = 1, count do
                    local event = ns.Try(C_Calendar.GetDayEvent, offset, day, index)
                    if type(event) == "table" and visit(event, offset, day, index) then
                        return
                    end
                end
            end
        end
    end
end

-- An event's start as a server timestamp (the calendar keeps realm time).
function Calendar.EventTime(event)
    local start = event.startTime
    if type(start) ~= "table" then
        return nil
    end
    local year, month, day, hour, minute = Plain(start.year), Plain(start.month), Plain(start.monthDay), Plain(start.hour), Plain(start.minute)
    if not (year and month and day and hour and minute) then
        return nil
    end
    return ns.UTCTime(year, month, day, hour, minute) - ns.ServerOffset()
end

-- The calendar event of an SDM event: { event, offset, day, index } or nil.
function Calendar.Find(gig)
    local title = Calendar.Short(gig.ti)
    local found
    ForEachEvent(function(event, offset, day, index)
        if GUILD_TYPES[Plain(event.calendarType) or ""] and Plain(event.title) == title then
            local at = Calendar.EventTime(event)
            if at and math.abs(at - gig.at) <= 120 then
                found = { event = event, offset = offset, day = day, index = index }
                return true
            end
        end
    end)
    return found
end

-- A calendar answer as SDM's: "yes", "maybe", "no" or nil (no answer).
function Calendar.StatusOf(inviteStatus)
    local E = Enum and Enum.CalendarStatus
    inviteStatus = Plain(inviteStatus)
    if not E or inviteStatus == nil then
        return nil
    end
    if inviteStatus == E.Signedup or inviteStatus == E.Available or inviteStatus == E.Confirmed then
        return "yes"
    elseif inviteStatus == E.Tentative or inviteStatus == E.Standby then
        return "maybe"
    elseif inviteStatus == E.Declined or inviteStatus == E.Out then
        return "no"
    end
    return nil
end

local STATUS_NAME = { [1] = "yes", [2] = "maybe", [3] = "no" }

-- Putting an event in the calendar (the creator, from a click) --------------------------------

local function KindType(kind)
    local types = Enum and Enum.CalendarEventType
    if not types then
        return nil
    end
    if kind == 1 then
        return types.Raid
    elseif kind == 2 then
        return types.Dungeon
    elseif kind == 4 then
        return types.PvP
    end
    return types.Other
end

function Calendar.Add(item)
    if not Calendar.On() then
        return false, "The game's calendar is switched off on this server."
    end
    if InCombatLockdown() then
        return false, "Not in combat."
    end
    if item.creator ~= ns.MyGUID() then
        return false, "Only the event's creator can put it in the calendar."
    end
    if not Calendar.CanCreate() then
        return false, "Your rank can't make guild events in the calendar."
    end
    if C_Calendar.CanAddEvent and ns.Try(C_Calendar.CanAddEvent) == false then
        return false, "The calendar can't take a new event right now."
    end
    local gig = item.gig
    local realm = date("!*t", gig.at + ns.ServerOffset())
    local ok = pcall(function()
        C_Calendar.CloseEvent()
        C_Calendar.CreateGuildSignUpEvent()
        C_Calendar.EventSetTitle(Calendar.Short(gig.ti))
        local details = gig.d ~= "" and (gig.d .. "\n") or ""
        C_Calendar.EventSetDescription(Calendar.Short(details .. "Sign up here or in SDM (/sdm events).", Calendar.DESC_MAX))
        local kind = KindType(gig.kd)
        if kind and C_Calendar.EventSetType then
            C_Calendar.EventSetType(kind)
        end
        C_Calendar.EventSetDate(realm.month, realm.day, realm.year)
        C_Calendar.EventSetTime(realm.hour, realm.min)
        C_Calendar.AddEvent()
    end)
    if not ok then
        return false, "The calendar refused the event."
    end
    local extra = ns.Events.OwnExtra(gig.id, true)
    if extra then
        extra.cl = 1
        ns.Touch(ns.MyRecord(), "C")
    end
    return true
end

-- The event's calendar copy, opened for changes (in the click), or nil.
local function OpenForChange(gig)
    local found = Calendar.Find(gig)
    if not found or not C_Calendar.OpenEvent then
        return nil
    end
    local ok, opened = pcall(C_Calendar.OpenEvent, found.offset, found.day, found.index)
    if not ok or opened == false then
        return nil
    end
    if C_Calendar.EventCanEdit and Plain(ns.Try(C_Calendar.EventCanEdit)) == false then
        ns.Try(C_Calendar.CloseEvent)
        return nil
    end
    return found
end

-- Changes the calendar's copy of an edited event: before (the event as it
-- was), after (its new fields). In the Save click. Returns true when done or
-- when there is no copy.
function Calendar.Update(item, before, after)
    if not Calendar.On() or not ns.Events.InCalendar(item) or InCombatLockdown() or not C_Calendar.UpdateEvent then
        return true
    end
    if not OpenForChange(before) then
        return false
    end
    local realm = date("!*t", after.at + ns.ServerOffset())
    local ok = pcall(function()
        C_Calendar.EventSetTitle(Calendar.Short(after.ti))
        local details = (after.d or "") ~= "" and (after.d .. "\n") or ""
        C_Calendar.EventSetDescription(Calendar.Short(details .. "Sign up here or in SDM (/sdm events).", Calendar.DESC_MAX))
        local kind = KindType(after.kd)
        if kind and C_Calendar.EventSetType then
            C_Calendar.EventSetType(kind)
        end
        C_Calendar.EventSetDate(realm.month, realm.day, realm.year)
        C_Calendar.EventSetTime(realm.hour, realm.min)
        C_Calendar.UpdateEvent()
    end)
    ns.Try(C_Calendar.CloseEvent)
    return ok
end

-- Removes the calendar's copy of an event (in the Remove click).
function Calendar.Remove(item)
    if not Calendar.On() or not ns.Events.InCalendar(item) or InCombatLockdown() then
        return true
    end
    local found = Calendar.Find(item.gig)
    if not found then
        return true
    end
    if C_Calendar.ContextMenuEventCanRemove
        and Plain(ns.Try(C_Calendar.ContextMenuEventCanRemove, found.offset, found.day, found.index)) == false then
        return false
    end
    if C_Calendar.ContextMenuSelectEvent and C_Calendar.ContextMenuEventRemove then
        return (pcall(function()
            C_Calendar.ContextMenuSelectEvent(found.offset, found.day, found.index)
            C_Calendar.ContextMenuEventRemove()
        end))
    end
    return false
end

-- Answering (from the click that signs up in SDM) ------------------------------------------------

local CONTEXT = {
    yes = { "ContextMenuEventSignUp", "ContextMenuInviteAvailable" },
    maybe = { "ContextMenuInviteTentative" },
    no = { "ContextMenuInviteDecline" },
    none = { "ContextMenuInviteRemove", "ContextMenuInviteDecline" },
}

-- status: ns.STATUS value, or nil to take the sign-up back. Returns true when
-- the calendar was answered (or the event isn't in it).
function Calendar.Answer(item, status)
    if not ns.Events.InCalendar(item) then
        return true
    end
    if InCombatLockdown() then
        return false
    end
    local found = Calendar.Find(item.gig)
    if not found then
        return false
    end
    local name = status and STATUS_NAME[status] or "none"
    local done = false
    if C_Calendar.ContextMenuSelectEvent and pcall(C_Calendar.ContextMenuSelectEvent, found.offset, found.day, found.index) then
        for _, method in ipairs(CONTEXT[name]) do
            local fn = C_Calendar[method]
            if not done and fn and pcall(fn) then
                done = true
            end
        end
    end
    if done then
        ns.state.calSync[item.key] = { cal = status and name or nil, sdm = status and name or nil }
    end
    return done
end

-- The calendar's answers into SDM ------------------------------------------------------------------

-- Our own answer in the calendar wins when it changed there since the last look.
function Calendar.SyncMine()
    if not Calendar.On() then
        return
    end
    local now = Lib.Now()
    for _, item in ipairs(ns.Events.All()) do
        local gig = item.gig
        if not gig.cx and gig.at > now - 3 * 3600 and ns.Events.InCalendar(item) then
            local found = Calendar.Find(gig)
            if found then
                -- SDM has no "can't" any more: declining there takes the SDM sign-up back
                local cal = Calendar.StatusOf(found.event.inviteStatus)
                if cal == "no" then
                    cal = nil
                end
                local lineup = ns.Events.Lineup(item)
                local mine = lineup.mine
                local sdm = mine and STATUS_NAME[mine.status] or nil
                local last = ns.state.calSync[item.key]
                if cal ~= (last and last.cal) and cal ~= sdm then
                    if cal then
                        ns.Events.SignUp(item.key, mine and mine.role or ns.Events.RoleGuess(), ns.STATUS[cal])
                        sdm = cal
                    elseif last and last.cal and mine then
                        ns.Events.SignUp(item.key, mine.role, nil)
                        sdm = nil
                    end
                end
                ns.state.calSync[item.key] = { cal = cal, sdm = sdm }
            end
        end
    end
    for key in pairs(ns.state.calSync) do
        if not ns.Events.Find(key) then
            ns.state.calSync[key] = nil
        end
    end
end

-- The creator's addon opens its own events and reads everyone's answers.
local reading, lastRead = nil, {}

local function ReadOpenEvent()
    local item = reading and ns.Events.Find(reading)
    reading = nil
    if not item or not C_Calendar.GetNumInvites or not C_Calendar.EventGetInvite then
        ns.Try(C_Calendar.CloseEvent)
        return
    end
    local answers = {}
    local count = Plain(ns.Try(C_Calendar.GetNumInvites)) or 0
    for i = 1, count do
        local invite = ns.Try(C_Calendar.EventGetInvite, i)
        local status = type(invite) == "table" and Calendar.StatusOf(invite.inviteStatus)
        if status and #answers < ns.LIMITS.calendarAnswers then
            local guid = Plain(invite.guid)
            local name = Plain(invite.name)
            answers[#answers + 1] = {
                g = type(guid) == "string" and guid ~= "" and guid or nil,
                n = type(name) == "string" and ns.Clip(name, ns.LIMITS.name) or nil,
                s = ns.STATUS[status],
            }
        end
    end
    ns.Try(C_Calendar.CloseEvent)
    local extra = ns.Events.OwnExtra(item.gig.id, true)
    if extra and not Lib.Same(extra.cv or {}, answers) then
        extra.cv = answers
        ns.Touch(ns.MyRecord(), "C")
    end
end

function Calendar.ReadAnswers()
    if not Calendar.On() or reading or InCombatLockdown() or (CalendarFrame and CalendarFrame:IsShown()) then
        return
    end
    local now = GetTime()
    for _, item in ipairs(ns.Events.All()) do
        if item.creator == ns.MyGUID() and ns.Events.InCalendar(item) and not item.gig.cx and item.gig.at > Lib.Now() - 3 * 3600
            and now - (lastRead[item.key] or -READ_EVERY) >= READ_EVERY then
            local found = Calendar.Find(item.gig)
            if found and C_Calendar.OpenEvent then
                lastRead[item.key] = now
                reading = item.key
                ns.Try(C_Calendar.OpenEvent, found.offset, found.day, found.index)
                -- the answers come with CALENDAR_OPEN_EVENT; give up after a while
                C_Timer.After(10, function()
                    reading = nil
                end)
                return
            end
        end
    end
end

ns.OnGameEvent("CALENDAR_OPEN_EVENT", function()
    if reading then
        ReadOpenEvent()
    end
end)
for _, event in ipairs({ "CALENDAR_UPDATE_EVENT_LIST", "CALENDAR_UPDATE_INVITE_LIST", "CALENDAR_NEW_EVENT" }) do
    ns.OnGameEvent(event, function()
        ns.Debounce("CalendarSync", 3, function()
            Calendar.SyncMine()
            Calendar.ReadAnswers()
        end)
    end)
end
ns.On("Ready", function()
    C_Timer.After(20, Calendar.Load)
    C_Timer.NewTicker(300, function()
        Calendar.SyncMine()
        Calendar.ReadAnswers()
    end)
end)
