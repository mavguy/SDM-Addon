-- UI/TabRoster.lua: the roster (sortable, filterable) with mains and alts,
-- guild rank and Age (days in the guild), and each member's profile: talent
-- points per tree and spec, gear, professions, their guild note (Notes) and
-- Flea Points.
local _, ns = ...
local UI = ns.UI
local Lib = LibGuildSync
local C = ns.COLORS

local COLUMNS = {
    { key = "name", label = "Name", x = 4, w = 128 },
    { key = "level", label = "Lvl", x = 134, w = 26, justify = "RIGHT" },
    { key = "spec", label = "Spec", x = 168, w = 86 },
    { key = "rank", label = "Rank", x = 258, w = 96 },
    { key = "age", label = "Age", x = 356, w = 54, justify = "RIGHT" },
}

local function ClassName(class)
    return class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or (class:sub(1, 1) .. class:sub(2):lower())) or "?"
end

-- Every member, with what the columns show.
local function Rows()
    local list = {}
    local records = ns.Records()
    for guid, member in pairs(ns.Members()) do
        local record = records[guid]
        local main = ns.MainOf(guid)
        list[#list + 1] = {
            guid = guid, member = member, record = record,
            hasAddon = record ~= nil and (record.t or 0) > 0,
            alt = main ~= guid,
            spec = ns.Profile.SpecName(record, member.c),
            age = ns.Recruit.AgeDays(guid),
        }
    end
    return list
end

local function Filtered(panel)
    local filter = panel.filter
    local text = strtrim(panel.searchText or ""):lower()
    local list = {}
    for _, row in ipairs(Rows()) do
        local member = row.member
        local keep = true
        if filter.online and not member.on then
            keep = false
        elseif filter.rank ~= -1 and member.ri ~= filter.rank then
            keep = false
        elseif filter.class ~= "" and member.c ~= filter.class then
            keep = false
        elseif filter.addon == "with" and not row.hasAddon or filter.addon == "without" and row.hasAddon
            or filter.addon == "old" and not ns.Update.IsBehind(row.guid) then
            keep = false
        elseif text ~= "" and not ((member.n or ""):lower():find(text, 1, true) or (member.nt or ""):lower():find(text, 1, true)) then
            keep = false
        end
        if keep then
            list[#list + 1] = row
        end
    end
    local sort = panel.sort
    local function Value(row)
        if sort.key == "level" then
            return row.member.l or 0
        elseif sort.key == "spec" then
            return row.spec or (row.hasAddon and "~" or "~~")
        elseif sort.key == "rank" then
            return row.member.ri or 99
        elseif sort.key == "age" then
            return row.age or -1
        end
        return (row.member.n or ""):lower()
    end
    table.sort(list, function(a, b)
        local va, vb = Value(a), Value(b)
        if va ~= vb then
            if sort.desc then
                return va > vb
            end
            return va < vb
        end
        return (a.member.n or "") < (b.member.n or "")
    end)
    return list
end

local function RankOptions()
    local ranks, seen = {}, {}
    for _, member in pairs(ns.Members()) do
        if member.ri and not seen[member.ri] then
            seen[member.ri] = true
            ranks[#ranks + 1] = { member.ri, member.rk or ("Rank " .. member.ri) }
        end
    end
    table.sort(ranks, function(a, b)
        return a[1] < b[1]
    end)
    table.insert(ranks, 1, { -1, "All ranks" })
    return ranks
end

local function ClassOptions()
    local classes, seen = {}, {}
    for _, member in pairs(ns.Members()) do
        if member.c and not seen[member.c] then
            seen[member.c] = true
            classes[#classes + 1] = { member.c, ClassName(member.c) }
        end
    end
    table.sort(classes, function(a, b)
        return a[2] < b[2]
    end)
    table.insert(classes, 1, { "", "All classes" })
    return classes
end

-- Our own main button: "Set as main" until this character is one, then
-- "Link alts". On a character in the Alt rank (which can't be a main) it
-- picks its main instead.
local function MainButton()
    local me = ns.MyGUID()
    if ns.IsAltRank(me) then
        UI.PickMain(me)
    elseif ns.IsSetMain(me) then
        UI.LinkAlts(me)
    else
        local ok, err = ns.Profile.SetMain()
        if ok then
            ns.Print("%s is set as your main. Now link its alts.", ns.ColoredName(me))
        else
            ns.Print(err)
        end
        UI.Refresh()
    end
end

local function MainButtonText(guid)
    if ns.IsAltRank(guid) then
        return ns.MainOf(guid) ~= guid and "Change main" or "Pick main"
    end
    return ns.IsSetMain(guid) and "Link alts" or "Set as main"
end

local function NoteDialog(guid)
    UI.Dialog(guid == ns.MyGUID() and "Your note" or ("Note for " .. ns.NameOf(guid)), {
        { key = "note", label = ("Guild note, shown in the guild window too (up to %d characters)"):format(ns.Profile.NOTE_MAX), width = 330, max = ns.Profile.NOTE_MAX, default = ns.Profile.Note(guid) },
    }, function(values)
        return ns.Profile.SetNote(guid, values.note)
    end)
end

local function Build(panel)
    panel.sort = { key = "name", desc = false }
    panel.filter = { online = false, rank = -1, class = "", addon = "all" }

    local header = UI.Header(panel, "Roster")
    header:SetPoint("TOPLEFT", 4, -4)
    panel.search = UI.Search(panel, 150, "Search names and notes", function(text)
        panel.searchText = text
        UI.Refresh()
    end)
    panel.search:SetPoint("LEFT", header, "RIGHT", 18, 0)
    panel.online = UI.Check(panel, "Online only", function()
        return panel.filter.online
    end, function(value)
        panel.filter.online = value
        UI.Refresh()
    end)
    panel.online:SetPoint("LEFT", panel.search, "RIGHT", 10, 0)
    local legend = UI.Text(panel, "GameFontHighlightSmall", "muted", "RIGHT")
    legend:SetPoint("TOPRIGHT", -4, -8)
    legend:SetText(UI.MISSING .. " = SDM Addon Missing")

    panel.rankFilter = UI.Choice(panel, 112, RankOptions(), function()
        return panel.filter.rank
    end, function(value)
        panel.filter.rank = value
        UI.Refresh()
    end)
    panel.rankFilter:SetPoint("TOPLEFT", 0, -30)
    panel.classFilter = UI.Choice(panel, 104, ClassOptions(), function()
        return panel.filter.class
    end, function(value)
        panel.filter.class = value
        UI.Refresh()
    end)
    panel.classFilter:SetPoint("LEFT", panel.rankFilter, "RIGHT", 6, 0)
    panel.addonFilter = UI.Choice(panel, 112, { { "all", "Everyone" }, { "with", "Has SDM" }, { "without", "SDM missing" }, { "old", "SDM out of date" } }, function()
        return panel.filter.addon
    end, function(value)
        panel.filter.addon = value
        UI.Refresh()
    end)
    panel.addonFilter:SetPoint("LEFT", panel.classFilter, "RIGHT", 6, 0)
    panel.count = UI.Text(panel, "GameFontHighlightSmall", "muted")
    panel.count:SetPoint("LEFT", panel.addonFilter, "RIGHT", 10, 0)

    panel.columns = UI.ColumnHeaders(panel, COLUMNS, panel.sort, function(key)
        if panel.sort.key == key then
            panel.sort.desc = not panel.sort.desc
        else
            panel.sort.key, panel.sort.desc = key, key == "level" or key == "age"
        end
        panel.columns:Refresh()
        UI.Refresh()
    end)
    panel.columns:SetPoint("TOPLEFT", 0, -60)
    panel.columns:SetWidth(430)

    panel.list = UI.List(panel, 22, function(row)
        row.cells = {}
        for i, column in ipairs(COLUMNS) do
            local cell = UI.Text(row, i == 1 and "GameFontHighlight" or "GameFontHighlightSmall", "white", column.justify)
            cell:SetPoint("LEFT", column.x, 0)
            cell:SetWidth(column.w)
            cell:SetWordWrap(false)
            row.cells[i] = cell
        end
        row:SetScript("OnClick", function(self)
            panel.selected = self.item.guid
            UI.Refresh()
        end)
    end, function(row, item)
        local member = item.member
        local c = row.cells
        local name = member.on and ns.ColoredName(item.guid) or ns.Paint("dim", member.n or "?")
        c[1]:SetText(name .. (item.alt and ns.Paint("muted", " (alt)") or ""))
        c[2]:SetText(member.l or "")
        if item.hasAddon then
            c[3]:SetText(item.spec or ns.Paint("dim", "-"))
        else
            c[3]:SetText(UI.MISSING)
        end
        c[4]:SetText(member.rk or "")
        c[5]:SetText(item.age and (item.age .. "d") or ns.Paint("dim", "-"))
        UI.Shade(row, panel.selected == item.guid)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -78)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    panel.list:SetWidth(430)
    panel.list.emptyMessage = "Nobody matches these filters."

    -- the profile
    local p = UI.Panel(panel)
    p:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 48)
    p:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.profile = p
    p.view = "profile"
    p.name = UI.Text(p, "GameFontNormalMed3")
    p.name:SetPoint("TOPLEFT", 10, -11)
    p.name:SetWidth(158)
    p.name:SetWordWrap(false)
    p.showProfile = UI.FlatButton(p, "Profile", 54, 18, function()
        p.view = "profile"
        UI.Refresh()
    end)
    p.showGear = UI.FlatButton(p, "Gear", 46, 18, function()
        p.view = "gear"
        UI.Refresh()
    end)
    p.showGear:SetPoint("TOPRIGHT", -8, -8)
    p.showProfile:SetPoint("RIGHT", p.showGear, "LEFT", -3, 0)
    p.sub = UI.Text(p, "GameFontHighlightSmall", "muted")
    p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
    p.sub:SetWidth(258)
    p.age = UI.Text(p, "GameFontHighlightSmall", "muted")
    p.age:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -3)
    p.age:SetWidth(258)
    -- The line stays short ("Online · In SDM 30 days"). The date, and who set
    -- it by hand, are its tooltip; officers click the line to set or change
    -- the join date of a member whose join SDM never saw.
    p.ageClick = CreateFrame("Button", nil, p)
    p.ageClick:SetAllPoints(p.age)
    p.ageClick:SetScript("OnClick", function(self)
        if self.guid and self.canSet then
            UI.SetJoinDate(self.guid)
        end
    end)
    p.ageClick:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.joined then
            GameTooltip:SetText("Joined " .. ns.FormatDate(self.joined), 1, 1, 1)
            if self.setBy then
                GameTooltip:AddLine("Set by " .. ns.NameOf(self.setBy), 0.8, 0.8, 0.8, true)
            end
            if self.canSet then
                GameTooltip:AddLine("Click to change the date (officers only).", C.acid[1], C.acid[2], C.acid[3], true)
            end
        else
            GameTooltip:SetText("Join date", 1, 1, 1)
            GameTooltip:AddLine("SDM didn't see this member join. Click to set the date they joined Sonic Death Monkey (officers only).", 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    p.ageClick:SetScript("OnLeave", GameTooltip_Hide)
    p.ageClick:Hide()
    p.mainLine = UI.Text(p, "GameFontHighlightSmall", "white")
    p.mainLine:SetPoint("TOPLEFT", p.age, "BOTTOMLEFT", 0, -3)
    p.mainLine:SetWidth(258)

    -- Profile view: talents, professions, Notes
    local o = CreateFrame("Frame", nil, p)
    o:SetPoint("TOPLEFT", p.mainLine, "BOTTOMLEFT", 0, -10)
    o:SetPoint("RIGHT", -10, 0)
    o:SetPoint("BOTTOM", 0, 36)
    p.overview = o
    p.talentHeader = UI.Eyebrow(o, "Talents")
    p.talentHeader:SetPoint("TOPLEFT", 0, 0)
    p.bars = {}
    for i = 1, 3 do
        local label = UI.Text(o, "GameFontHighlightSmall", "white")
        label:SetPoint("TOPLEFT", p.talentHeader, "BOTTOMLEFT", 0, -5 - (i - 1) * 15)
        label:SetWidth(92)
        label:SetWordWrap(false)
        local barBack = o:CreateTexture(nil, "ARTWORK")
        barBack:SetTexture(UI.WHITE)
        barBack:SetVertexColor(C.line[1], C.line[2], C.line[3], 1)
        barBack:SetSize(120, 8)
        barBack:SetPoint("LEFT", label, "RIGHT", 4, 0)
        local bar = o:CreateTexture(nil, "OVERLAY")
        bar:SetTexture(UI.WHITE)
        bar:SetHeight(8)
        bar:SetPoint("LEFT", barBack, "LEFT")
        local points = UI.Text(o, "GameFontHighlightSmall", "white")
        points:SetPoint("LEFT", barBack, "RIGHT", 6, 0)
        p.bars[i] = { label = label, bar = bar, points = points }
    end
    p.spec = UI.Text(o, "GameFontNormal", "acid")
    p.spec:SetPoint("TOPLEFT", p.talentHeader, "BOTTOMLEFT", 0, -52)
    p.spec:SetWidth(258)
    p.ilvl = UI.Text(o, "GameFontHighlightSmall", "white")
    p.ilvl:SetPoint("TOPLEFT", p.spec, "BOTTOMLEFT", 0, -6)
    local profHeader = UI.Eyebrow(o, "Professions")
    profHeader:SetPoint("TOPLEFT", p.ilvl, "BOTTOMLEFT", 0, -10)
    p.prof = UI.Text(o, "GameFontHighlightSmall", "white")
    p.prof:SetPoint("TOPLEFT", profHeader, "BOTTOMLEFT", 0, -4)
    p.prof:SetWidth(258)
    p.notes = UI.Text(o, "GameFontHighlightSmall", "white")
    p.notes:SetPoint("TOPLEFT", p.prof, "BOTTOMLEFT", 0, -10)
    p.notes:SetWidth(258)
    p.notes:SetSpacing(2)

    -- Gear view: the character sheet
    local g = CreateFrame("Frame", nil, p)
    g:SetPoint("TOPLEFT", p.mainLine, "BOTTOMLEFT", 0, -10)
    g:SetPoint("RIGHT", -10, 0)
    g:SetPoint("BOTTOM", 0, 36)
    p.gearView = g
    p.doll = UI.GearDoll(g, 26)
    p.doll:SetPoint("TOPLEFT")
    p.doll:SetPoint("TOPRIGHT")

    p.whisper = UI.Button(p, "Whisper", 70)
    p.whisper:SetPoint("BOTTOMLEFT", 8, 8)
    p.invite = UI.Button(p, "Invite", 56)
    p.invite:SetPoint("LEFT", p.whisper, "RIGHT", 4, 0)
    p.setMain = UI.Button(p, "Set as main", 84, MainButton)
    p.setMain:SetPoint("BOTTOMLEFT", 8, 8)
    p.editNote = UI.Button(p, "Note", 48)
    p.link = UI.Button(p, "Link alts", 70)
    p.specPick = UI.Choice(p, 112, { { 0, "Auto" } }, function()
        local record = ns.MyRecord()
        return record and record.sp or 0
    end, function(value)
        ns.Profile.SetSpec(value)
    end)
    p.specPick:SetPoint("BOTTOMRIGHT", -6, 8)
end

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }

-- Officers set (or change, or clear) the join date of a member whose join SDM
-- never saw: most members who were in the guild before SDM was.
function UI.SetJoinDate(guid)
    local member = guid and ns.Members()[guid]
    if not member or not ns.IsOfficer() or ns.Recruit.JoinSeen(guid) then
        return
    end
    local current = ns.Recruit.JoinedAt(guid)
    local clock = ns.Clock(current or Lib.Now())
    local months = {}
    for i, name in ipairs(MONTHS) do
        months[i] = { i, name }
    end
    local options = { ok = "Save", width = 340 }
    if current then
        options.extra = {
            label = "Clear date",
            onClick = function()
                return ns.Recruit.SetJoinDate(guid, nil)
            end,
        }
    end
    return UI.Dialog("Join date: " .. (member.n or "?"), {
        { key = "month", label = "Month", kind = "choice", options = months, default = clock.month, width = 130 },
        { key = "day", label = "Day", kind = "number", width = 50, max = 2, default = clock.day },
        { key = "year", label = "Year", kind = "number", width = 60, max = 4, default = clock.year, hint = "The day they joined SDM" },
    }, function(values)
        local year, month, day = values.year, values.month, values.day
        if not year or year ~= math.floor(year) or year < ns.Recruit.FIRST_YEAR or year > 9999 then
            return false, ("Type the year, %d or later."):format(ns.Recruit.FIRST_YEAR)
        end
        if not day or day ~= math.floor(day) or day < 1 or day > ns.DaysInMonth(year, month) then
            return false, ("%s %d has no day %s."):format(MONTHS[month], year, tostring(values.day or "?"))
        end
        local now = Lib.Now()
        if ns.MakeTime(year, month, day, 0, 0) > now then
            return false, "That date is in the future."
        end
        -- noon, so the day reads the same on every member's clock
        return ns.Recruit.SetJoinDate(guid, math.min(ns.MakeTime(year, month, day, 12, 0), now))
    end, options)
end

local function ShowProfile(panel, guid)
    local p = panel.profile
    local member = guid and ns.Members()[guid]
    p.overview:SetShown(p.view ~= "gear")
    p.gearView:SetShown(p.view == "gear")
    p.showProfile:SetSelected(p.view ~= "gear")
    p.showGear:SetSelected(p.view == "gear")
    p.ageClick:Hide()
    if not member then
        p.name:SetText("Pick a member")
        for _, part in ipairs({ p.sub, p.age, p.mainLine, p.spec, p.ilvl, p.prof, p.notes }) do
            part:SetText("")
        end
        return
    end
    local record = ns.Records()[guid]
    local mine = guid == ns.MyGUID()
    p.name:SetText(ns.ColoredName(guid))
    p.sub:SetText(("Level %s %s · %s"):format(member.l or "?", ClassName(member.c), member.rk or ""))
    local seen = member.on and ns.Paint("acid", "Online") or (member.lo and ("Seen " .. ns.SeenText(false, member.lo)) or "Offline")
    local joined = ns.Recruit.JoinedAt(guid)
    local setBy = ns.Recruit.JoinSetBy(guid)
    local age
    if joined then
        age = " · " .. ns.InGuildText(ns.Days(Lib.Now() - joined))
    else
        age = " · Join date unknown"
    end
    -- a date SDM didn't see is the officers' to set or change: a click on
    -- the line (a known date says so in its tooltip, not on the line)
    local canSet = ns.IsOfficer() and not ns.Recruit.JoinSeen(guid)
    if canSet and not joined then
        age = age .. " · " .. ns.Paint("gold", "[set date]")
    end
    p.age:SetText(seen .. age)
    p.ageClick.guid, p.ageClick.canSet = guid, canSet
    p.ageClick.joined, p.ageClick.setBy = joined, setBy
    p.ageClick:SetShown(canSet or joined ~= nil)

    local main = ns.MainOf(guid)
    local lines = {}
    if main ~= guid then
        lines[#lines + 1] = "Alt of " .. ns.ColoredName(main)
    elseif ns.IsAltRank(guid) then
        lines[#lines + 1] = ns.Paint("gold", "Alt rank, not linked to a main")
    end
    local alts = ns.AltsOf(main)
    if #alts > 0 and main == guid then
        local names = {}
        for _, alt in ipairs(alts) do
            names[#names + 1] = ns.ColoredName(alt)
        end
        lines[#lines + 1] = "Alts: " .. table.concat(names, ", ")
    end
    if ns.IsMain(main) and ns.IsMemberPlus(main) then
        lines[#lines + 1] = ns.Paint("acid", ("%d Flea Points"):format(ns.Fleas.Balance(main)))
    end
    p.mainLine:SetText(table.concat(lines, "\n"))

    local hasTalents = record and record.tp
    local color = ns.ClassColor(member.c)
    for i, bar in ipairs(p.bars) do
        local points = hasTalents and record.tp[i] or 0
        bar.label:SetText(hasTalents and record.tn[i] ~= "" and record.tn[i] or ("Tree " .. i))
        bar.bar:SetWidth(math.max(1, 120 * math.min(points, 51) / 51))
        bar.bar:SetVertexColor(color[1], color[2], color[3], hasTalents and 0.95 or 0)
        bar.points:SetText(hasTalents and points or "")
    end
    if hasTalents then
        p.spec:SetText(("%s  ·  %s"):format(ns.Profile.TalentText(record), ns.Profile.SpecName(record, member.c) or "no points spent"))
    else
        p.spec:SetText(ns.Paint("muted", record and "Talents not shared yet" or (UI.MISSING .. " SDM Addon Missing: roster info only")))
    end
    p.ilvl:SetText(record and record.il and record.il > 0 and ("Item level " .. record.il .. ns.Paint("muted", " · see Gear")) or "")

    local profs = {}
    for _, prof in ipairs(record and record.pr or {}) do
        profs[#profs + 1] = ("%s %s/%s%s"):format(ns.Paint("gold", prof.nm or "?"), prof.r, prof.m, prof.k and ns.Paint("muted", (" · %d recipes"):format(#prof.k)) or "")
    end
    p.prof:SetText(#profs > 0 and table.concat(profs, "\n") or ns.Paint("muted", "No professions shared"))
    local note = ns.Profile.Note(guid)
    local notes = { ns.Paint("acid", "NOTES  ") .. (note or ns.Paint("dim", "none")) }
    if record and record.t and record.t > 0 then
        notes[#notes + 1] = ns.Paint("dim", ("Shared %s ago%s"):format(ns.Ago(record.t), record.av and record.av > 0 and (" · SDM " .. Lib.VersionString(record.av)) or ""))
    end
    p.notes:SetText(table.concat(notes, "\n"))
    if p.view == "gear" then
        p.doll:SetGear(record and record.gr, guid, record and record.il)
    end

    local officer = ns.IsOfficer()
    local canEditNote = mine or ns.Profile.CanEditNotes()
    p.whisper:SetShown(not mine)
    p.invite:SetShown(not mine and member.on == true)
    p.setMain:SetShown(mine)
    p.setMain:SetText(MainButtonText(guid))
    p.specPick:SetShown(mine)
    p.editNote:SetShown(canEditNote)
    p.link:SetShown(officer and not mine)
    -- an unlinked character in the Alt rank can't have alts: its main is picked
    local pickMain = ns.IsAltRank(guid) and ns.MainOf(guid) == guid
    p.link:SetText(pickMain and "Set main" or "Link alts")
    p.editNote:ClearAllPoints()
    p.link:ClearAllPoints()
    if mine then
        p.editNote:SetPoint("LEFT", p.setMain, "RIGHT", 4, 0)
        p.specPick:SetOptions(ns.Profile.SpecOptions(record, member.c))
    else
        p.editNote:SetPoint("LEFT", p.invite, "RIGHT", 4, 0)
        p.link:SetPoint("BOTTOMRIGHT", -8, 8)
        p.whisper:SetScript("OnClick", function()
            ns.OpenWhisper(member.n)
        end)
        p.invite:SetScript("OnClick", function()
            ns.InviteToGroup(member.n)
        end)
        p.link:SetScript("OnClick", function()
            if pickMain then
                UI.PickMain(guid)
            else
                UI.LinkAlts(ns.MainOf(guid))
            end
        end)
    end
    p.editNote:SetScript("OnClick", function()
        NoteDialog(guid)
    end)
end

local function Refresh(panel)
    panel.rankFilter:SetOptions(RankOptions())
    panel.classFilter:SetOptions(ClassOptions())
    local items = Filtered(panel)
    panel.list:SetItems(items, true)
    panel.count:SetText(("%d shown"):format(#items))
    if not panel.selected or not ns.Members()[panel.selected] then
        panel.selected = ns.MyGUID()
    end
    ShowProfile(panel, panel.selected)
end

function UI.ShowMember(guid)
    UI.Show("roster")
    for _, tab in ipairs(UI.tabs) do
        if tab.id == "roster" and tab.panel then
            tab.panel.selected = guid
        end
    end
    UI.Refresh()
end

UI.RegisterTab("roster", "Roster", Build, Refresh)
