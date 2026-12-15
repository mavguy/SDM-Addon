-- UI/TabEvents.lua: guild events with tank, healer and DPS slots.
--   * Sign up opens a small window: pick a role and Will attend or Maybe. Once
--     signed up the button reads "Change sign-up", where the sign-up can also
--     be removed. The role last picked is remembered.
--   * Edit (the event's creator and officers) opens the event's window, with
--     Remove event in it.
-- After GuildDB's and GuildHub's sign-up flows (ideas only).
local _, ns = ...
local UI = ns.UI
local Lib = LibGuildSync
local Events = ns.Events

local ROLE_COLOR = { "6fa8dc", "93c47d", "e06666" }

local function RoleText(role)
    return ("|cff%s%s|r"):format(ROLE_COLOR[role], ns.Events.ROLE_NAMES[role])
end

local function KindOptions()
    local options = {}
    for i, name in ipairs(ns.EVENT_KINDS) do
        options[i] = { i, name }
    end
    return options
end

-- A copy uses the new-event flow with editable defaults.
local function EditEvent(item, copyKey)
    local gig = item and item.gig
    if copyKey then
        local draft, why = Events.NextWeek(copyKey)
        if not draft then ns.Print("%s", why) return end
        gig = draft
    end
    local now = Lib.Now()
    local clock = ns.Clock(gig and gig.at or (now + ns.DAY))
    local options = { ok = item and "Save" or "Create" }
    if item then
        options.extra = {
            label = "Remove event",
            confirm = ("Remove \"%s\" for everyone?"):format(gig.ti),
            onClick = function()
                -- the same click takes it out of the game's calendar
                local hadCopy = Events.InCalendar(item)
                local ok, err = Events.Remove(item.key)
                if not ok then return false, err end
                local result, title = ns.Calendar.Remove(item, hadCopy)
                if result == "cancelled" then
                    ns.Print("Removed. Your rank can't delete calendar events, so its calendar copy is now titled \"%s\".", title)
                elseif not result then
                    ns.Print("Removed from SDM. Check calendar.")
                end
                return true
            end,
        }
    end
    -- the game's calendar copy is loaded now, to be changed when Save is clicked
    if item then
        ns.Calendar.Preload(item)
        options.onCancel = ns.Calendar.DoneEditing
    end
    UI.Dialog(item and "Edit event" or copyKey and "Copy to next week" or "New event", {
        { key = "title", label = "Title", width = 330, max = ns.LIMITS.title, default = gig and gig.ti },
        { key = "kind", label = "Kind", kind = "choice", options = KindOptions(), default = gig and gig.kd or 1 },
        { key = "day", label = "Day", kind = "date", default = { clock.year, clock.month, clock.day } },
        { key = "time", label = "Start time (" .. ns.TimeZoneLabel() .. ")", kind = "time", default = gig and { clock.hour, clock.min } or { 20, 0 } },
        { key = "T", label = "Tank slots", kind = "number", width = 50, default = gig and gig.T or 1, hint = "0: no limit" },
        { key = "H", label = "Healer slots", kind = "number", width = 50, default = gig and gig.H or 1 },
        { key = "D", label = "DPS slots", kind = "number", width = 50, default = gig and gig.D or 3 },
        { key = "desc", label = "Details", kind = "multi", width = 350, height = 60, max = ns.LIMITS.gigDesc, default = gig and gig.d },
    }, function(values)
        local at = ns.MakeTime(values.day[1], values.day[2], values.day[3], values.time[1], values.time[2])
        if not item and at < Lib.Now() - 3600 then
            return false, "That time has already passed."
        end
        local fields = { title = values.title, at = at, kind = values.kind, T = values.T, H = values.H, D = values.D, desc = values.desc }
        local ok, key
        if copyKey then
            ok, key = Events.CreateCopy(copyKey, fields)
        else
            ok, key = Events.Save(item and item.key, fields)
        end
        if not ok then
            return false, key
        end
        local saved = Events.Find(key)
        if not saved then
            ns.Calendar.DoneEditing()
            return true
        end
        -- the same click puts a new event in the game's calendar, or changes its copy there
        if not item then
            if ns.Calendar.On() then
                local added, why = ns.Calendar.Add(saved)
                if added then
                    ns.Print("%s is in the game's calendar too.", ns.Paint("acid", saved.gig.ti))
                else
                    ns.Print("Saved in SDM, but not in the game's calendar: %s", why or "the calendar refused it.")
                end
            end
        elseif item.creator == ns.MyGUID() and not ns.Events.InCalendar(item) then
            -- it never reached the calendar (made in combat, or by an older SDM): this save puts it there
            ns.Calendar.DoneEditing()
            if ns.Calendar.On() and saved.gig.at > Lib.Now() then
                local added, why = ns.Calendar.Ensure(saved)
                if added then
                    ns.Print("%s is in the game's calendar now.", ns.Paint("acid", saved.gig.ti))
                else
                    ns.Print("Saved in SDM, but not in the game's calendar: %s", why or "the calendar refused it.")
                end
            end
        elseif not ns.Calendar.Update(item, saved.gig) then
            ns.Print("Saved in SDM. Its calendar copy wasn't changed. Check calendar.")
        end
        UI.ShowEvent(key)
        return true
    end, options)
end
UI.EditEvent = EditEvent

-- What a role's button says: how full it is.
local function RoleNote(item, lineup, role)
    local cap = ({ item.gig.T, item.gig.H, item.gig.D })[role] or 0
    local count = #lineup.slots[role]
    if cap == 0 then
        return ("%d in"):format(count)
    end
    local mine = lineup.mine and lineup.mine.role == role and lineup.mine.status == ns.STATUS.yes
    if mine and lineup.mine.waitPosition then
        return "Waitlist #" .. lineup.mine.waitPosition
    end
    if count >= cap and not mine then
        return ("%d/%d, waitlist"):format(count, cap)
    end
    return ("%d/%d"):format(count, cap)
end

-- Sign up for an event, or change or remove the sign-up.
function UI.SignUpFor(item)
    local me = ns.MyGUID()
    local lineup = Events.Lineup(item)
    local mine = lineup.mine
    local role = mine and mine.role or (me and ns.state.lastRole[me]) or Events.RoleGuess()
    local status = mine and mine.status ~= ns.STATUS.no and mine.status or ns.STATUS.yes
    local key = item.key

    local function Answer(newRole, newStatus)
        local ok, err = Events.SignUp(key, newRole, newStatus)
        if ok == false then
            return false, err
        end
        if newRole and me then
            ns.state.lastRole[me] = newRole
        end
        -- the same click answers the game's calendar too, when the event is in it
        if not ns.Calendar.Answer(item, newStatus) then
            ns.Print("Saved in SDM. The game's calendar couldn't be reached, so answer there too.")
        end
        return true
    end

    local options = { ok = mine and "Save" or "Sign up" }
    if mine then
        options.extra = {
            label = "Remove sign-up",
            onClick = function()
                return Answer(nil, nil)
            end,
        }
    end
    UI.Dialog((mine and "Your sign-up: " or "Sign up: ") .. item.gig.ti, {
        { key = "role", label = "Role", kind = "segment", default = role, options = {
            { 1, "Tank", RoleNote(item, lineup, 1) },
            { 2, "Healer", RoleNote(item, lineup, 2) },
            { 3, "DPS", RoleNote(item, lineup, 3) },
        } },
        { key = "status", label = "Coming?", kind = "segment", default = status, options = {
            { ns.STATUS.yes, "Will attend" },
            { ns.STATUS.maybe, "Maybe" },
        } },
    }, function(values)
        return Answer(values.role, values.status)
    end, options)
end

local function Names(entries)
    local names = {}
    for _, entry in ipairs(entries) do
        local number = entry.waitPosition and ("#" .. entry.waitPosition .. " ") or ""
        names[#names + 1] = number .. ns.ColoredName(entry.guid)
    end
    return #names > 0 and table.concat(names, ", ") or ns.Paint("grey", "nobody yet")
end

local function Build(panel)
    local header = UI.Header(panel, "Events")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "muted")
    hint:SetPoint("LEFT", header, "RIGHT", 12, 0)
    panel.hint = hint
    panel.new = UI.Button(panel, "New event", 100, function()
        EditEvent(nil)
    end)
    panel.new:SetPoint("TOPRIGHT", -4, 0)
    panel.copy = UI.Button(panel, "Copy to next week", 146, function()
        if panel.selected then EditEvent(nil, panel.selected) end
    end)
    panel.copy:SetPoint("RIGHT", panel.new, "LEFT", -6, 0)
    UI.Tip(panel.copy, "Copy to next week", "Review the new event before creating it. Sign-ups and attendance start empty.")

    panel.list = UI.List(panel, 44, function(row)
        row.title = UI.Text(row, "GameFontNormal")
        row.title:SetPoint("TOPLEFT", 6, -5)
        row.place = UI.Text(row, "GameFontHighlightSmall", "gold", "RIGHT")
        row.place:SetPoint("TOPRIGHT", -5, -6)
        row.place:SetWidth(84)
        row.title:SetWordWrap(false)
        row.when = UI.Text(row, "GameFontHighlightSmall", "grey")
        row.when:SetPoint("TOPLEFT", 6, -23)
        row.when:SetPoint("TOPRIGHT", -5, -23)
        row.when:SetWordWrap(false)
        UI.Tip(row, function(self) return self.item.gig.ti end, function(self)
            return ns.When(self.item.gig.at) .. " (" .. ns.TimeZoneLabel() .. ")"
        end)
        row:SetScript("OnClick", function(self)
            panel.selected = self.item.key
            UI.Refresh()
        end)
    end, function(row, item)
        local gig = item.gig
        local lineup = panel.summaries[item.key]
        local filled = lineup.filled
        local mine = lineup.mine
        local waiting = mine and mine.waitPosition
        local status = ""
        if waiting then
            status = "Waitlist #" .. waiting
        elseif mine and mine.status == ns.STATUS.yes then
            status = ns.Paint("acid", "You're in")
        elseif mine and mine.status == ns.STATUS.maybe then
            status = "Maybe"
        end
        row.place:SetText(status)
        row.title:SetWidth(status ~= "" and 142 or 230)
        row.title:SetText(gig.ti)
        local cap = (gig.T or 0) + (gig.H or 0) + (gig.D or 0)
        row.when:SetText(("%s · %s · %d%s"):format(ns.When(gig.at), ns.EVENT_KINDS[gig.kd] or "", filled, cap > 0 and ("/" .. cap) or " in"))
        UI.Shade(row, panel.selected == item.key)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -30)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    panel.list:SetWidth(250)
    panel.list.emptyMessage = "No events planned. Make one!"

    local d = UI.Panel(panel)
    d:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 0)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.detail = d
    d.title = UI.Text(d, "GameFontNormalLarge", "white")
    d.title:SetPoint("TOPLEFT", 10, -10)
    d.title:SetWidth(330)
    d.meta = UI.Text(d, "GameFontHighlightSmall", "grey")
    d.meta:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.meta:SetWidth(340)
    d.you = UI.Text(d, "GameFontHighlight", "acid")
    d.you:SetPoint("TOPLEFT", d.meta, "BOTTOMLEFT", 0, -6)
    d.you:SetWidth(340)
    d.body, d.scroll = UI.ScrollArea(d)
    d.scroll:ClearAllPoints()
    d.scroll:SetPoint("TOPLEFT", d.you, "BOTTOMLEFT", 0, -8)
    d.scroll:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -30, 44)
    d.desc = UI.Text(d.body, "GameFontHighlightSmall", "white")
    d.desc:SetPoint("TOPLEFT", 0, 0)
    d.desc:SetPoint("TOPRIGHT", d.body, "TOPRIGHT", -4, 0)
    d.lineup = UI.Text(d.body, "GameFontHighlightSmall", "white")
    d.lineup:SetPoint("TOPLEFT", d.desc, "BOTTOMLEFT", 0, -10)
    d.lineup:SetPoint("TOPRIGHT", d.desc, "BOTTOMRIGHT", 0, -10)
    d.lineup:SetSpacing(3)

    d.signup = UI.Button(d, "Sign up", 120)
    d.signup:SetPoint("BOTTOMLEFT", 10, 10)
    d.edit = UI.Button(d, "Edit", 60)
    d.edit:SetPoint("BOTTOMRIGHT", -10, 10)
    d.attend = UI.Button(d, "Attendance", 90)
    d.attend:SetPoint("RIGHT", d.edit, "LEFT", -4, 0)
    d.link = UI.Button(d, "Link in chat", 96)
    d.link:SetPoint("TOPRIGHT", -8, -8)
end

local function Refresh(panel)
    panel.hint:SetText(("Times are %s."):format(ns.TimeZoneLabel()))
    local all = Events.All()
    panel.new:SetShown(ns.IsMemberPlus())
    local selected
    for _, item in ipairs(all) do
        if item.key == panel.selected then
            selected = item
        end
    end
    selected = selected or all[1]
    panel.selected = selected and selected.key
    panel.copy:SetShown(Events.CanCopy(selected))
    panel.summaries = Events.Summaries(all)
    panel.list:SetItems(all, true)
    local d = panel.detail
    d.scroll:SetShown(selected ~= nil)
    if d.lastKey ~= panel.selected then
        d.scroll:SetVerticalScroll(0)
        d.lastKey = panel.selected
    end
    local controls = { d.signup, d.edit, d.attend, d.link }
    if not selected then
        for _, part in ipairs({ d.title, d.meta, d.desc, d.lineup, d.you }) do
            part:SetText("")
        end
        for _, control in ipairs(controls) do
            control:Hide()
        end
        return
    end
    local gig = selected.gig
    local lineup = Events.Lineup(selected)
    d.link:Show()
    d.title:SetText(gig.ti)
    local edited = gig.editedBy and (" · edited by " .. ns.NameOf(gig.editedBy)) or ""
    d.meta:SetText(("%s (%s) · %s · by %s%s"):format(ns.When(gig.at), ns.TimeZoneLabel(), ns.EVENT_KINDS[gig.kd] or "", ns.NameOf(selected.creator), edited))
    d.desc:SetText(gig.d or "")
    local lines = {}
    local caps = { gig.T, gig.H, gig.D }
    for role = 1, 3 do
        local cap = caps[role] or 0
        lines[#lines + 1] = ("%s %d%s: %s"):format(RoleText(role), #lineup.slots[role], cap > 0 and ("/" .. cap) or "", Names(lineup.slots[role]))
        if #lineup.wait[role] > 0 then
            lines[#lines + 1] = ns.Paint("grey", "   waitlist: ") .. Names(lineup.wait[role])
        end
    end
    if #lineup.maybe > 0 then
        lines[#lines + 1] = ns.Paint("gold", "Maybe: ") .. Names(lineup.maybe)
    end
    if #lineup.calendar > 0 then
        local names = {}
        for _, entry in ipairs(lineup.calendar) do
            if entry.status ~= ns.STATUS.no then
                local label = entry.status == ns.STATUS.maybe and "maybe" or "will attend"
                names[#names + 1] = ns.ColoredName(entry.guid) .. ns.Paint("muted", " (" .. label .. ")")
            end
        end
        if #names > 0 then
            lines[#lines + 1] = ns.Paint("gold", "In the game's calendar only: ") .. table.concat(names, ", ")
        end
    end
    if Events.InCalendar(selected) then
        lines[#lines + 1] = ns.Paint("muted", "Also in the game's calendar.")
    end
    if #(gig.ad or {}) > 0 then
        local present = {}
        for _, guid in ipairs(gig.ad) do
            present[#present + 1] = { guid = guid }
        end
        lines[#lines + 1] = ns.Paint("green", ("Attended (%d): "):format(#gig.ad)) .. Names(present)
    end
    d.lineup:SetText(table.concat(lines, "\n"))
    d.body:SetHeight(d.desc:GetStringHeight() + d.lineup:GetStringHeight() + 20)

    local mine = lineup.mine
    if mine and mine.status ~= ns.STATUS.no then
        local status = mine.waitPosition and ("waitlist #" .. mine.waitPosition)
            or (mine.status == ns.STATUS.yes and "You're in" or Events.STATUS_NAMES[mine.status])
        d.you:SetText(RoleText(mine.role) .. " · " .. status)
    else
        d.you:SetText("")
    end

    local open = gig.at > Lib.Now() - 3 * 3600
    d.signup:SetShown(open)
    d.signup:SetText(mine and "Change sign-up" or "Sign up")
    d.signup:SetScript("OnClick", function()
        UI.SignUpFor(selected)
    end)
    d.link:SetScript("OnClick", function()
        ns.ChatLinks.Insert(selected)
    end)
    d.edit:SetShown(Events.CanEdit(selected))
    d.edit:SetScript("OnClick", function()
        EditEvent(selected)
    end)
    -- attendance is the creator's: it is kept in their record
    d.attend:SetShown(selected.creator == ns.MyGUID())
    d.attend:SetScript("OnClick", function()
        local ok, count = Events.TakeAttendance(gig.id)
        if ok then
            ns.Print("Attendance taken: %d guild members in your group.", count)
        end
    end)
end

-- Opens the Events tab on one event (from a chat link or the guild window).
function UI.ShowEvent(key)
    UI.Show("events", key)
end

UI.RegisterTab("events", "Events", Build, Refresh)
