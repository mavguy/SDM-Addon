-- Calendar.lua: SDM events in the game's calendar, as guild sign-up events,
-- with the answers kept in step both ways.
--   * Saving a new event puts it in the calendar too (any guild member can
--     make a guild sign-up event). Their record notes it (gx), so everyone's
--     addon looks for it.
--   * Editing changes the calendar's copy in the Save click. The game only
--     takes changes to an event it has loaded, which takes a moment, so the
--     copy is loaded when the Edit window opens (Calendar.Preload).
--   * Removing: the game only lets ranks with the guild-event permission
--     (CanEditGuildEvent) delete calendar events, even their own. Anyone else's
--     copy is retitled "Cancelled: ..." instead.
-- Checked in the WoW: Forever client on 2026-12-03 (create, edit after
-- loading, "You don't have permission" on delete without the rank).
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
    if ns.outside or not C_Calendar or not C_Calendar.AddEvent then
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

-- May this character make guild sign-up events? Any guild member can.
function Calendar.CanCreate()
    if Plain(ns.Try(IsInGuild)) ~= true then
        return false
    end
    return not C_Calendar.CanAddEvent or Plain(ns.Try(C_Calendar.CanAddEvent)) ~= false
end

-- May this character delete guild events from the calendar? Only ranks with
-- the guild-event permission.
function Calendar.CanDelete()
    return Plain(ns.Try(CanEditGuildEvent)) == true
end

function Calendar.Short(text, max)
    return ns.Clip(text or "", max or Calendar.TITLE_MAX)
end

-- The title a removed event's copy gets when this rank can't delete it. The
-- game cuts titles at 31 characters, so the cut is tidied: it never ends in a
-- space, an open bracket or a dangling mark ("Cancelled: Raid night (").
function Calendar.CancelledTitle(title)
    local text = Calendar.Short("Cancelled: " .. (title or ""))
    text = text:gsub("[%s%(%[%{%-:,;/]+$", "")
    return text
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
-- key: the event's key, for one of our own whose copy lags behind an edit
-- (state.calCopy remembers what the copy still says).
local function EventID(event)
    local id = Plain(event.eventID)
    if (type(id) == "number" and id > 0) or (type(id) == "string" and id ~= "" and id ~= "0") then
        return tostring(id)
    end
end

local function SameCreator(event, creator)
    local owner = Plain(event.creatorGUID) or Plain(event.creator) or Plain(event.inviter)
    if not creator or not owner or owner == "" then return true end
    if type(owner) ~= "string" then return false end
    if owner == creator then return true end
    if owner:match("^Player%-") then return false end
    -- Forever can give First-Last. Never reduce a mismatched surname to
    -- just a first name when checking a destructive calendar operation.
    local full = strtrim(owner):lower()
    local name = ns.NameOf(creator):lower()
    if full == name or full:gsub("%-", " ") == name then return true end
    if full:find(" ", 1, true) then return full:match("^([^%-]+)") == name end
    return not full:find("-", 1, true) and ns.FindMember(full) == creator
end

-- Never guess between calendar rows. Keep a known copy's ID across edits.
function Calendar.Find(gig, key)
    local known = key and ns.state.calCopy[key]
    local title = known and known.ti or Calendar.Short(gig.ti)
    local when = known and known.at or gig.at
    local creator = key and key:match("^(.+):%d+$")
    local expected = key and ns.state.calendarIDs[key]
    local found, ambiguous
    ForEachEvent(function(event, offset, day, index)
        if GUILD_TYPES[Plain(event.calendarType) or ""] and Plain(event.title) == title then
            local at = Calendar.EventTime(event)
            if at and math.floor(at / 60) == math.floor(when / 60) then
                local id = EventID(event)
                if (not expected or id == expected) and SameCreator(event, creator) then
                    if found then
                        ambiguous = true
                        return true
                    end
                    found = { event = event, offset = offset, day = day, index = index, id = id }
                end
            end
        end
    end)
    if ambiguous or (expected and not found) then return nil, "Check calendar." end
    if key and found and found.id then ns.state.calendarIDs[key] = found.id end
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
    Calendar.Note(gig)
    return true
end

-- Our record says the event is in the calendar, so everyone's addon looks for it.
function Calendar.Note(gig)
    local extra = ns.Events.OwnExtra(gig.id, true)
    if extra and extra.cl ~= 1 then
        extra.cl = 1
        ns.Touch(ns.MyRecord(), "C")
    end
end

-- One of our events that never reached the calendar (made in combat, refused
-- at the time, or made by an older SDM) goes in when its creator next saves
-- it. A copy that is already there is only noted, never doubled.
function Calendar.Ensure(item)
    if not Calendar.On() then
        return false, "The game's calendar is switched off on this server."
    end
    if item.creator ~= ns.MyGUID() then
        return false, "Only the event's creator can put it in the calendar."
    end
    local found, issue = Calendar.Find(item.gig, item.key)
    if issue then return false, issue end
    if found then
        Calendar.Note(item.gig)
        return true
    end
    return Calendar.Add(item)
end

-- Changing the calendar's copy ---------------------------------------------------------------------

-- The game's calendar only takes changes to the event it has loaded
-- (C_Calendar.OpenEvent, which answers a moment later), so the copy is loaded
-- when the Edit window opens and changed when Save or Remove is clicked.
local reading, lastRead = nil, {}
Calendar.editing = nil -- snapshot of the calendar copy requested by Edit
local function Snapshot(item, found)
    return { key = item.key, id = found.id, title = Plain(found.event.title), eventAt = Calendar.EventTime(found.event), at = GetTime() }
end

function Calendar.Preload(item)
    Calendar.editing = nil
    if not Calendar.On() or not ns.Events.InCalendar(item) or item.creator ~= ns.MyGUID() or InCombatLockdown() then
        return false
    end
    local found = Calendar.Find(item.gig, item.key)
    if not found or not C_Calendar.OpenEvent then
        return false
    end
    -- what the copy says now, to tell it apart once loaded and to find it
    -- again if this edit doesn't reach it
    reading = nil
    Calendar.editing = Snapshot(item, found)
    ns.Try(C_Calendar.OpenEvent, found.offset, found.day, found.index)
    return true
end

function Calendar.DoneEditing()
    if Calendar.editing then
        Calendar.editing = nil
        ns.Try(C_Calendar.CloseEvent)
    end
end

-- Is the copy of this event loaded and ours to change?
local function Loaded(item, requested)
    local editing = requested or Calendar.editing
    if not editing or editing.key ~= item.key or not C_Calendar.GetEventInfo then
        return false
    end
    local info = ns.Try(C_Calendar.GetEventInfo)
    if type(info) ~= "table" or Plain(info.title) ~= editing.title then
        return false
    end
    local found = Calendar.Find({ ti = editing.title, at = editing.eventAt }, item.key)
    if not found or (editing.id and found.id ~= editing.id) or not SameCreator(info, item.creator) then
        return false
    end
    local id = EventID(info)
    if id and found.id and id ~= found.id then return false end
    local start = Plain(info.startTime) or Plain(info.time)
    local identified = id and id == found.id
    if not identified and (type(start) ~= "table" or not Plain(start.hour) or not Plain(start.minute)) then return false end
    if type(start) == "table" then
        local expected = date("!*t", editing.eventAt + ns.ServerOffset())
        for field, value in pairs({ year = expected.year, month = expected.month, monthDay = expected.day,
                hour = expected.hour, minute = expected.min }) do
            local actual = Plain(start[field])
            if actual and actual ~= value then return false end
        end
    end
    if not identified and (not Plain(start.year) or not Plain(start.month) or not Plain(start.monthDay)) then
        -- Some clients only expose the clock in GetEventInfo. A second
        -- same-title, same-time run on another day is then indistinguishable.
        local matches = 0
        ForEachEvent(function(event)
            local clock = Plain(event.startTime)
            if Plain(event.title) == editing.title and type(clock) == "table"
                    and Plain(clock.hour) == Plain(start.hour) and Plain(clock.minute) == Plain(start.minute) then
                matches = matches + 1
                return matches > 1
            end
        end)
        if matches ~= 1 then return false end
    end
    return requested ~= nil or not C_Calendar.EventCanEdit or Plain(ns.Try(C_Calendar.EventCanEdit)) == true
end

-- Changes the calendar's copy of an edited event to its new fields (in the
-- Save click). Returns true when done or when there is no copy of ours.
function Calendar.Update(item, after)
    if not Calendar.On() or not ns.Events.InCalendar(item) or item.creator ~= ns.MyGUID() then
        Calendar.DoneEditing()
        return true
    end
    local editing = Calendar.editing
    local function Lagging()
        -- the copy still says what it said: remembered, so the next Edit finds it
        if editing and editing.key == item.key and not ns.state.calCopy[item.key] then
            ns.state.calCopy[item.key] = { ti = editing.title, at = editing.eventAt or after.at }
        end
        Calendar.DoneEditing()
        return false
    end
    if InCombatLockdown() or not C_Calendar.UpdateEvent or not Loaded(item) then
        return Lagging()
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
    if not ok then
        return Lagging()
    end
    ns.state.calCopy[item.key] = nil
    Calendar.DoneEditing()
    return true
end

-- Takes an event out of the game's calendar (in the Remove click). Returns
-- "removed", "cancelled" and the copy's new title (retitled "Cancelled: ...":
-- this rank can't delete calendar events), "none" (no copy there), or nil (it
-- couldn't be changed).
function Calendar.Remove(item, hadCopy)
    if not Calendar.On() or not (hadCopy or ns.Events.InCalendar(item)) then
        Calendar.DoneEditing()
        return "none"
    end
    local found
    if not InCombatLockdown() then found = Calendar.Find(item.gig, item.key) end
    if not found then
        Calendar.DoneEditing()
        return nil
    end
    if Calendar.CanDelete() and C_Calendar.ContextMenuSelectEvent and C_Calendar.ContextMenuEventRemove then
        if Calendar.editing and not Loaded(item) then
            Calendar.DoneEditing()
            return nil
        end
        Calendar.DoneEditing()
        -- Closing the editor can reorder the day's rows.
        found = Calendar.Find(item.gig, item.key)
        if not found then return nil end
        local ok, removed = pcall(function()
            if C_Calendar.ContextMenuSelectEvent(found.offset, found.day, found.index) == false then return false end
            if C_Calendar.ContextMenuEventCanRemove and C_Calendar.ContextMenuEventCanRemove() == false then return false end
            return C_Calendar.ContextMenuEventRemove() ~= false
        end)
        return ok and removed and "removed" or nil
    end
    -- our own copy, loaded for the Edit window: mark it cancelled
    local done
    local title = Calendar.CancelledTitle(item.gig.ti)
    if item.creator == ns.MyGUID() and C_Calendar.UpdateEvent and Loaded(item) then
        done = pcall(function()
            C_Calendar.EventSetTitle(title)
            C_Calendar.UpdateEvent()
        end)
    end
    Calendar.DoneEditing()
    if done then
        return "cancelled", title
    end
    return nil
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
    -- the creator of a calendar event is always "confirmed" there
    if not ns.Events.InCalendar(item) or item.creator == ns.MyGUID() then
        return true
    end
    if InCombatLockdown() then
        return false
    end
    local found = Calendar.Find(item.gig, item.key)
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
    local now, answers, live = Lib.Now(), ns.Events.Mine(), {}
    for _, item in ipairs(ns.Events.All()) do
        live[item.key] = true
        local gig = item.gig
        -- (not our own events: the calendar always shows their creator as confirmed)
        if not gig.cx and gig.at > now - 3 * 3600 and ns.Events.InCalendar(item) and item.creator ~= ns.MyGUID() then
            local found = Calendar.Find(gig, item.key)
            if found then
                -- SDM has no "can't" any more: declining there takes the SDM sign-up back
                local cal = Calendar.StatusOf(found.event.inviteStatus)
                if cal == "no" then
                    cal = nil
                end
                local mine = answers[item.key]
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
    for _, kept in ipairs({ ns.state.calSync, ns.state.calCopy, ns.state.calendarIDs }) do
        for key in pairs(kept) do
            if not live[key] then
                kept[key] = nil
            end
        end
    end
end

-- The creator's addon opens its own events and reads everyone's answers.
local function ReadOpenEvent()
    local requested = reading
    local item = requested and ns.Events.Find(requested.key)
    reading = nil
    if not item or not Loaded(item, requested) or not C_Calendar.GetNumInvites or not C_Calendar.EventGetInvite then
        return
    end
    local answers = {}
    local me = ns.MyGUID()
    local count = Plain(ns.Try(C_Calendar.GetNumInvites)) or 0
    for i = 1, count do
        local invite = ns.Try(C_Calendar.EventGetInvite, i)
        local status = type(invite) == "table" and Calendar.StatusOf(invite.inviteStatus)
        local guid = status and Plain(invite.guid)
        local name = status and Plain(invite.name)
        -- the game always lists an event's creator (us) as confirmed: not an answer
        local own = status and ((guid ~= nil and guid == me) or (type(name) == "string" and ns.FindMember(name) == me))
        if status and not own and #answers < ns.LIMITS.calendarAnswers then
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
    if Calendar.editing and GetTime() - Calendar.editing.at > 300 then
        Calendar.editing = nil -- an Edit window left open
    end
    if not Calendar.On() or reading or Calendar.editing or InCombatLockdown() or (CalendarFrame and CalendarFrame:IsShown()) then
        return
    end
    local now = GetTime()
    for _, item in ipairs(ns.Events.All()) do
        if item.creator == ns.MyGUID() and ns.Events.InCalendar(item) and not item.gig.cx and item.gig.at > Lib.Now() - 3 * 3600
            and now - (lastRead[item.key] or -READ_EVERY) >= READ_EVERY then
            local found = Calendar.Find(item.gig, item.key)
            if found and C_Calendar.OpenEvent then
                lastRead[item.key] = now
                local request = Snapshot(item, found)
                reading = request
                ns.Try(C_Calendar.OpenEvent, found.offset, found.day, found.index)
                -- the answers come with CALENDAR_OPEN_EVENT; give up after a while
                C_Timer.After(10, function()
                    if reading == request then reading = nil end
                end)
                return
            end
        end
    end
end

ns.On("LeftHome", function()
    reading, Calendar.editing = nil, nil
    wipe(lastRead)
end)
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
