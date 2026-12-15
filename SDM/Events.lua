-- Events.lua: guild events with tank, healer and DPS slots, and sign-ups
-- (Will attend or Maybe).
--
-- An event lives in its creator's record (record.gg; each one is called a
-- "gig" in the code, its old name); each sign-up in the signer's record,
-- keyed by the event ("<creator GUID>:<id>"). Sign-ups for a full role wait in
-- line by the time they signed up, so when someone drops out the next one
-- moves up by itself. Officers can edit or remove anyone's event: their
-- change sits in their own record (eo) and wins while it is the newest.
-- Times are server time.
local _, ns = ...
local Lib = LibGuildSync

local Events = {}
ns.Events = Events

local KEEP_AFTER = 3 * ns.DAY          -- a past event stays this long
local KEEP_ATTENDED = 14 * ns.DAY      -- one with attendance taken stays longer
local REMIND_BEFORE = 15 * 60

Events.ROLE_NAMES = { "Tank", "Healer", "DPS" }
Events.STATUS_NAMES = { "Will attend", "Maybe", "Can't make it" }

function Events.Key(creator, gig)
    return creator .. ":" .. gig.id
end

-- Officers' changes to events, the newest per event: [key] = change (with
-- .by, the officer).
function Events.OfficerChanges()
    local changes = {}
    for owner, record in pairs(ns.Records()) do
        if record.eo and ns.IsOfficer(owner) then
            for _, change in ipairs(record.eo) do
                local old = changes[change.g]
                if not old or change.t > old.t or (change.t == old.t and owner < old.by) then
                    changes[change.g] = setmetatable({ by = owner }, { __index = change })
                end
            end
        end
    end
    return changes
end

local EDITABLE = { "ti", "at", "kd", "T", "H", "D", "d" }

-- An event as everyone sees it: the creator's, or an officer's newer change
-- (nil: an officer removed it).
local function Effective(key, gig, changes)
    local change = changes[key]
    if not change or change.t <= gig.t then
        return gig
    end
    if change.x then
        return nil
    end
    local copy = {}
    for field, value in pairs(gig) do
        copy[field] = value
    end
    for _, field in ipairs(EDITABLE) do
        copy[field] = change[field]
    end
    copy.t, copy.editedBy = change.t, change.by
    return copy
end

-- Every event: { { key, creator, gig } } by start time (past ones last).
function Events.All()
    local list = {}
    local now = Lib.Now()
    local members = ns.Members()
    local changes = Events.OfficerChanges()
    for guid, record in pairs(ns.Records()) do
        if members[guid] then
            for _, raw in ipairs(record.gg or {}) do
                local key = Events.Key(guid, raw)
                local gig = not raw.cx and Effective(key, raw, changes)
                if gig and (gig.at + KEEP_AFTER > now or (#(gig.ad or {}) > 0 and gig.at + KEEP_ATTENDED > now)) then
                    list[#list + 1] = { key = key, creator = guid, gig = gig }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        local pastA, pastB = a.gig.at < now - 3 * 3600, b.gig.at < now - 3 * 3600
        if pastA ~= pastB then
            return pastB
        end
        if pastA then
            return a.gig.at > b.gig.at
        end
        return a.gig.at < b.gig.at
    end)
    return list
end

function Events.Find(key)
    for _, item in ipairs(Events.All()) do
        if item.key == key then
            return item
        end
    end
end

-- The calendar side of an event (its creator's record): { id, cl, cv } or nil.
function Events.Extra(item)
    local record = ns.Records()[item.creator]
    for _, extra in ipairs(record and record.gx or {}) do
        if extra.id == item.gig.id then
            return extra
        end
    end
end

function Events.InCalendar(item)
    local extra = Events.Extra(item)
    return extra ~= nil and extra.cl == 1
end

-- Our own calendar side of one of our events (create: make it when missing).
function Events.OwnExtra(id, create)
    local record = ns.MyRecord()
    if not record then
        return nil
    end
    record.gx = record.gx or {}
    for _, extra in ipairs(record.gx) do
        if extra.id == id then
            return extra
        end
    end
    if create then
        local extra = { id = id, cl = 0, cv = {} }
        table.insert(record.gx, extra)
        return extra
    end
end

-- A short code for an event, for chat links: the end of its creator's GUID and
-- its number ("0ABCDEF0-3").
function Events.Code(item)
    local tail = item.creator:match("%-(%x+)$") or item.creator
    return ("%s-%d"):format(tail, item.gig.id)
end

function Events.FindByCode(tail, id)
    tail, id = (tail or ""):upper(), tonumber(id)
    for _, item in ipairs(Events.All()) do
        if item.gig.id == id and (item.creator:match("%-(%x+)$") or ""):upper() == tail then
            return item
        end
    end
end

-- The role our spec suggests: 1 tank, 2 healer, 3 DPS.
local TANKS = { ["Protection"] = true, ["Feral Tank"] = true }
local HEALERS = { ["Holy"] = true, ["Discipline"] = true, ["Restoration"] = true }
function Events.RoleGuess(guid)
    guid = guid or ns.MyGUID()
    local spec = ns.Profile.SpecName(ns.Records()[guid], ns.ClassOf(guid))
    if spec and TANKS[spec] then
        return 1
    elseif spec and HEALERS[spec] then
        return 2
    end
    return 3
end

local function Entry(guid, signup)
    return { guid = guid, role = signup.r, status = signup.s, t = signup.t }
end

-- Reminders and calendar sync need only the player's responses.
function Events.Mine()
    local guid = ns.MyGUID()
    local record, mine = ns.Records()[guid], {}
    for _, signup in ipairs(record and record.su or {}) do
        mine[signup.g] = Entry(guid, signup)
    end
    return mine
end

-- Counts for all rows in one pass. Share the same sign-ups with the detail
-- view and the export, without sorting or copying every member for every row.
local grouped
local function ForgetSignups()
    grouped = nil
end
for _, event in ipairs({ "DataChanged", "RecordChanged", "RosterUpdated", "LeftHome" }) do
    ns.On(event, ForgetSignups)
end

local function Signups()
    if grouped then return grouped end
    local timer = ns.Perf.Start()
    local members, rows = ns.Members(), {}
    for guid, record in pairs(ns.Records()) do
        if members[guid] then
            for _, signup in ipairs(record.su or {}) do
                local row = rows[signup.g]
                if not row then
                    row = { counts = { 0, 0, 0 }, votes = {} }
                    rows[signup.g] = row
                end
                if not row.votes[guid] then
                    row.votes[guid] = signup
                    if signup.s == ns.STATUS.yes then
                        row.counts[signup.r] = row.counts[signup.r] + 1
                    end
                end
            end
        end
    end
    grouped = rows
    ns.Perf.Finish("Group sign-ups", timer)
    return rows
end

local function Slots(gig)
    return { gig.T or 0, gig.H or 0, gig.D or 0 }
end

local function Before(at, guid, otherTime, otherGUID)
    return at < otherTime or (at == otherTime and guid < otherGUID)
end

-- Compute just my place for the event list and reminders. The order is
-- independent of the cap and survives a change to the number of slots.
local function MyPlace(group, caps)
    local me = ns.MyGUID()
    local vote = group and group.votes[me]
    if not vote then return end
    local entry = Entry(me, vote)
    local cap = caps[entry.role]
    if entry.status == ns.STATUS.yes and cap and cap > 0 and group.counts[entry.role] > cap then
        if not group.place then
            local place = 1
            for guid, other in pairs(group.votes) do
                if other.r == entry.role and other.s == ns.STATUS.yes and Before(other.t, guid, entry.t, me) then
                    place = place + 1
                end
            end
            group.place = place
        end
        if group.place > cap then entry.waitPosition = group.place - cap end
    end
    return entry
end

function Events.MyPlace(item)
    return MyPlace(Signups()[item.key], Slots(item.gig))
end

function Events.Summaries(items)
    local rows, summaries = Signups(), {}
    for _, item in ipairs(items) do
        local group, caps, filled = rows[item.key], Slots(item.gig), 0
        if group then
            for role = 1, 3 do
                local n, cap = group.counts[role], caps[role]
                filled = filled + (cap == 0 and n or math.min(cap, n))
            end
        end
        summaries[item.key] = { filled = filled, mine = MyPlace(group, caps) }
    end
    return summaries
end

-- Who is in: { slots = { [role] = { signups } }, wait = { [role] = {} },
-- maybe = {}, no = {}, calendar = { answers in the game's calendar from
-- members with no SDM sign-up }, mine = our sign-up or nil }.
function Events.Lineup(item)
    local group = Signups()[item.key]
    local lineup = { slots = { {}, {}, {} }, wait = { {}, {}, {} }, maybe = {}, no = {}, calendar = {} }
    local signed = {}
    local yes = { {}, {}, {} }
    local members = ns.Members()
    local me = ns.MyGUID()
    for guid, vote in pairs(group and group.votes or {}) do
        local entry = Entry(guid, vote)
        if guid == me then lineup.mine = entry end
        signed[guid] = true
        if entry.status == ns.STATUS.yes then
            table.insert(yes[entry.role], entry)
        elseif entry.status == ns.STATUS.maybe then
            table.insert(lineup.maybe, entry)
        else
            table.insert(lineup.no, entry)
        end
    end
    local extra = Events.Extra(item)
    for _, answer in ipairs(extra and extra.cv or {}) do
        local guid = (answer.g and members[answer.g] and answer.g) or (answer.n and ns.FindMember(answer.n))
        -- (not the creator: the game's calendar always lists them as confirmed)
        if guid and guid ~= item.creator and not signed[guid] then
            signed[guid] = true
            table.insert(lineup.calendar, { guid = guid, status = answer.s })
        end
    end
    local caps = Slots(item.gig)
    for role = 1, 3 do
        table.sort(yes[role], function(a, b)
            return Before(a.t, a.guid, b.t, b.guid)
        end)
        for i, entry in ipairs(yes[role]) do
            -- a role with no slots set takes everyone
            if caps[role] == 0 or i <= caps[role] then
                table.insert(lineup.slots[role], entry)
            else
                entry.waitPosition = i - caps[role]
                table.insert(lineup.wait[role], entry)
            end
        end
    end
    return lineup
end

local function Own()
    local record = ns.MyRecord()
    if not record then
        return nil, "You aren't in the guild yet."
    end
    record.gg, record.su = record.gg or {}, record.su or {}
    return record
end

-- May we edit (and remove) this event? Its creator and officers.
function Events.CanEdit(item)
    return item ~= nil and (item.creator == ns.MyGUID() or ns.IsOfficer())
end

local function Fields(fields)
    local title = ns.Clip(strtrim(fields.title or ""), ns.LIMITS.title)
    if title == "" then
        return nil, "A title is required."
    end
    if type(fields.at) ~= "number" then
        return nil, "Pick a day and time."
    end
    local function Slots(value)
        return math.max(0, math.min(40, math.floor(tonumber(value) or 0)))
    end
    return {
        ti = title, at = math.floor(fields.at), kd = fields.kind or 1,
        T = Slots(fields.T), H = Slots(fields.H), D = Slots(fields.D),
        d = ns.Clip(strtrim(fields.desc or ""), ns.LIMITS.gigDesc),
    }
end

-- An officer's change to someone else's event (removed: true to remove it).
local function OfficerChange(item, values, removed)
    if not ns.IsOfficer() then
        return false, "Only the event's creator or an officer can change it."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    record.eo = record.eo or {}
    -- A removal hides the event from Find, but still has to reach its creator.
    -- Only discard it once the creator's newer record acknowledges the change.
    local records = ns.Records()
    for i = #record.eo, 1, -1 do
        local old = record.eo[i]
        local creator, id = old.g:match("^(.+):(%d+)$")
        local source = records[creator]
        local acknowledged = false
        if source and (source.t or 0) > old.t then
            acknowledged = true
            for _, raw in ipairs(source.gg or {}) do
                if raw.id == tonumber(id) then
                    acknowledged = raw.t >= old.t
                    break
                end
            end
        end
        if old.g == item.key or acknowledged then
            table.remove(record.eo, i)
        end
    end
    if #record.eo >= ns.LIMITS.eventChanges then
        return false, "Too many pending edits. Ask the event's creator to sync."
    end
    local change = { g = item.key, t = math.max(Lib.Now(), item.gig.t + 1), x = removed and true or false }
    for _, field in ipairs(EDITABLE) do
        change[field] = values and values[field] or item.gig[field]
    end
    table.insert(record.eo, change)
    ns.Touch(record, "E")
    return true, item.key
end

-- Only copy the visible schedule and description. Never carry the original
-- key, calendar links, officer changes, sign-ups or attendance into a draft.
function Events.CanCopy(item)
    return Events.CanEdit(item) and ns.IsMemberPlus() and ns.ActiveGuild()
end

function Events.NextWeek(key)
    local item = Events.Find(key)
    if not Events.CanCopy(item) then return nil, "You can't copy this event." end
    local gig = item.gig
    local clock = ns.Clock(gig.at)
    local day = date("!*t", ns.UTCTime(clock.year, clock.month, clock.day) + 7 * ns.DAY)
    return {
        ti = gig.ti, kd = gig.kd, d = gig.d, T = gig.T, H = gig.H, D = gig.D,
        at = ns.MakeTime(day.year, day.month, day.day, clock.hour, clock.min),
    }
end

function Events.CreateCopy(key, fields)
    if not Events.CanCopy(Events.Find(key)) then return false, "You can't copy this event." end
    local copy, err = Fields(fields)
    if not copy then return false, err end
    if copy.at <= Lib.Now() then return false, "Pick a future date and time." end
    for _, item in ipairs(Events.All()) do
        if item.gig.ti:lower() == copy.ti:lower() and math.floor(item.gig.at / 60) == math.floor(copy.at / 60) then
            return false, "That event is already scheduled at that time."
        end
    end
    return Events.Save(nil, fields)
end

-- Creates an event (key nil) or edits one (its key: ours, or anyone's for
-- officers).
function Events.Save(key, fields)
    if key then
        local item = Events.Find(key)
        if not item then
            return false, "That event is over or was removed."
        end
        if item.creator ~= ns.MyGUID() then
            local values, err = Fields(fields)
            if not values then
                return false, err
            end
            return OfficerChange(item, values)
        end
        return Events.SaveOwn(item.gig.id, fields)
    end
    return Events.SaveOwn(nil, fields)
end

-- Creates or edits (id given) one of our own events.
function Events.SaveOwn(id, fields)
    if not ns.IsMemberPlus() and not id then
        return false, "Initiates can't create events yet. Ask a Member or an officer."
    end
    local record, err = Own()
    if not record then
        return false, err
    end
    local values, problem = Fields(fields)
    if not values then
        return false, problem
    end
    local gig
    for _, existing in ipairs(record.gg) do
        if existing.id == id then
            gig = existing
        end
    end
    if not gig then
        Events.Tidy(record)
        if #record.gg >= ns.LIMITS.gigs then
            return false, ("You can have %d events at once. Remove an old one first."):format(ns.LIMITS.gigs)
        end
        local me = ns.MyGUID()
        local nextID = math.max(Lib.Now(), (ns.state.eventSequence[me] or 0) + 1)
        for _, existing in ipairs(record.gg) do
            nextID = math.max(nextID, existing.id + 1)
        end
        ns.state.eventSequence[me] = nextID
        gig = { id = nextID, ad = {} }
        table.insert(record.gg, gig)
    end
    -- newer than any officer's change, so the creator's edit shows
    local change = Events.OfficerChanges()[Events.Key(ns.MyGUID(), gig)]
    gig.t = math.max(Lib.Now(), change and change.t + 1 or 0)
    for _, field in ipairs(EDITABLE) do
        gig[field] = values[field]
    end
    gig.cx = false
    ns.Touch(record, "G")
    return true, Events.Key(ns.MyGUID(), gig)
end

local function OwnGig(id)
    local record = Own()
    for i, gig in ipairs(record and record.gg or {}) do
        if gig.id == id then
            return record, gig, i
        end
    end
end

-- Removes an event for everyone: ours, or anyone's for officers.
function Events.Remove(key)
    local item = Events.Find(key)
    if not item then
        return false, "That event is over or was removed."
    end
    if item.creator ~= ns.MyGUID() then
        return OfficerChange(item, nil, true)
    end
    local id = item.gig.id
    local record, _, index = OwnGig(id)
    if not index then
        return false, "That event isn't yours."
    end
    table.remove(record.gg, index)
    for i = #(record.gx or {}), 1, -1 do
        if record.gx[i].id == id then
            table.remove(record.gx, i)
        end
    end
    ns.Touch(record, "G")
    return true
end

-- Attendance: the guild members in our group right now.
function Events.TakeAttendance(id)
    local record, gig = OwnGig(id)
    if not gig then
        return false, "That event isn't yours."
    end
    local present, seen = {}, {}
    local function Add(guid)
        if guid and not seen[guid] and ns.Members()[guid] and #present < ns.LIMITS.attendance then
            seen[guid] = true
            present[#present + 1] = guid
        end
    end
    Add(ns.MyGUID())
    local raid = Lib.Plain(ns.Try(IsInRaid)) == true
    local count = Lib.Plain(ns.Try(GetNumGroupMembers)) or 0
    for i = 1, count do
        local unit = raid and ("raid" .. i) or ("party" .. i)
        Add(Lib.Plain(ns.Try(UnitGUID, unit)))
    end
    gig.ad = present -- attendance must not supersede an officer's schedule
    ns.Touch(record, "G")
    return true, #present
end

-- Signs us up (status from ns.STATUS) as role 1-3, or removes our sign-up
-- (status nil). Changing role or coming back from tentative/no takes a new
-- place in line.
function Events.SignUp(key, role, status)
    local record, err = Own()
    if not record then
        return false, err
    end
    for i, signup in ipairs(record.su) do
        if signup.g == key then
            if not status then
                table.remove(record.su, i)
            else
                if signup.r ~= role or signup.s ~= status then
                    if status == ns.STATUS.yes and (signup.s ~= ns.STATUS.yes or signup.r ~= role) then
                        signup.t = Lib.Now()
                    end
                    signup.r, signup.s = role, status
                end
            end
            ns.Touch(record, "S")
            return true
        end
    end
    if not status then
        return true
    end
    Events.TidySignups(record)
    if #record.su >= ns.LIMITS.signups then
        table.remove(record.su, 1)
    end
    table.insert(record.su, { g = ns.Clip(key, ns.LIMITS.gigKey), r = role, s = status, t = Lib.Now() })
    ns.Touch(record, "S")
    return true
end

-- Our own events that are over, or that an officer removed.
local settled = false
function Events.Tidy(record)
    local now = Lib.Now()
    local live = {}
    local changes = Events.OfficerChanges()
    local me = ns.MyGUID()
    for i = #(record.gg or {}), 1, -1 do
        local gig = record.gg[i]
        local keep = (#(gig.ad or {}) > 0) and KEEP_ATTENDED or KEEP_AFTER
        local effective = Effective(Events.Key(me, gig), gig, changes)
        -- Allow the first exchange to bring in schedule changes before expiring anything.
        if gig.cx or (settled and (not effective or effective.at + keep <= now)) then
            table.remove(record.gg, i)
        else
            live[gig.id] = true
        end
    end
    for i = #(record.gx or {}), 1, -1 do
        if not live[record.gx[i].id] then
            table.remove(record.gx, i)
        end
    end
end

function Events.TidySignups(record)
    if not settled then return end
    local live = {}
    for _, item in ipairs(Events.All()) do
        live[item.key] = true
    end
    for i = #(record.su or {}), 1, -1 do
        local signup = record.su[i]
        if not live[signup.g] and signup.t < Lib.Now() - 2 * ns.DAY then
            table.remove(record.su, i)
        end
    end
end

-- Reminders ------------------------------------------------------------------------------------

local reminded = {}
local previous

-- Only announce a transition we have actually observed in this session.
-- Delay until the profile sync is quiet so a partial lineup cannot promote us.
local function CheckMoves()
    if not settled or not ns.ActiveGuild() then return end
    if ns.Sync.Describe() ~= Lib.TextsFor(ns)["idle"] then
        ns.Debounce("CheckEventMoves", 5, CheckMoves)
        return
    end
    local current, now = {}, Lib.Now()
    local answers = Events.Mine()
    if next(answers) then
        for _, item in ipairs(Events.All()) do
            local key = item.key
            if item.gig.at > now and answers[key] and answers[key].status == ns.STATUS.yes then
                local mine = Events.MyPlace(item)
                current[key] = mine
                local old = previous and previous[key]
                if old and old.waitPosition and mine and not mine.waitPosition
                        and old.role == mine.role and old.t == mine.t and ns.settings.gigs.reminders then
                    ns.Print("You're in! %s · %s · %s", ns.Paint("acid", item.gig.ti), Events.ROLE_NAMES[mine.role], ns.When(item.gig.at))
                end
            end
        end
    end
    previous = current
end

for _, event in ipairs({ "DataChanged", "RosterUpdated" }) do
    ns.On(event, function()
        if settled then ns.Debounce("CheckEventMoves", 3, CheckMoves) end
    end)
end
ns.On("LeftHome", function()
    previous, settled = nil, false
end)

function Events.CheckReminders(atLogin)
    if not ns.ready or not ns.settings.gigs.reminders then
        return
    end
    local now, answers = Lib.Now(), Events.Mine()
    if not next(answers) then return end
    for _, item in ipairs(Events.All()) do
        local gig = item.gig
        if not gig.cx and gig.at > now then
            local mine = answers[item.key]
            local login = atLogin and gig.at - now < ns.DAY and not reminded[item.key .. ":login"]
            local soon = gig.at - now <= REMIND_BEFORE and not reminded[item.key .. ":soon"]
            if (login or soon) and mine and mine.status ~= ns.STATUS.no then
                local place = Events.MyPlace(item)
                local wait = place and place.waitPosition and ("Waitlist #" .. place.waitPosition)
                if login then
                    reminded[item.key .. ":login"] = true
                    ns.Print("Event coming up: %s, %s (%s, %s).", ns.Paint("acid", gig.ti), ns.When(gig.at), Events.ROLE_NAMES[mine.role], wait or Events.STATUS_NAMES[mine.status])
                end
                if soon then
                    reminded[item.key .. ":soon"] = true
                    local text = ("%s starts in %d min."):format(ns.Paint("acid", gig.ti), math.max(1, math.floor((gig.at - now) / 60)))
                    if wait then text = text .. " " .. wait end
                    if ns.UI and ns.UI.Toast then
                        ns.UI.Toast(ns.MEDIA .. "Tabard64", text)
                    end
                    ns.Print(text)
                end
            end
        end
    end
end

local function TidyOwn()
    if not ns.ready then return end
    local record = ns.MyRecord()
    if record then
        local before = #(record.gg or {})
        Events.Tidy(record)
        if #(record.gg or {}) ~= before then
            ns.Touch(record, "G")
        end
    end
end

ns.On("DataChanged", function()
    ns.Debounce("TidyEvents", 10, TidyOwn)
end)

-- A login during a long fight can outlast the grace period. Let the
-- profile channel finish its first exchange before irreversible cleanup.
local function Settle()
    if not ns.ready then return end
    if ns.Sync.Describe() ~= Lib.TextsFor(ns)["idle"] then
        ns.Debounce("SettleEvents", 30, Settle)
        return
    end
    settled = true
    TidyOwn()
    CheckMoves()
end

ns.On("HomeReady", function()
    settled = false
    ns.Debounce("SettleEvents", 120, Settle)
end)
ns.On("Ready", function()
    C_Timer.After(30, function()
        Events.CheckReminders(true)
    end)
    C_Timer.NewTicker(60, function()
        Events.CheckReminders(false)
    end)
end)
