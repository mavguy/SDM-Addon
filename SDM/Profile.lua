-- Profile.lua: the player's own profile: talent points in each tree (so
-- the spec is known), equipped gear and item level, the main they picked,
-- their guild note (Notes). Professions are read by Crafters.lua.
local _, ns = ...
local Lib = LibGuildSync

local Profile = {}
ns.Profile = Profile

local function Plain(value)
    return Lib.Plain(value)
end

-- Talents ------------------------------------------------------------------------------

-- WoW Forever keeps classic talent trees on the modern talent system: one
-- tree split in three groups, each with the points spent in it. Older ways
-- of asking are tried after it.
local function FromTraitGroups()
    local traits, talents = C_Traits, C_ClassTalents
    if not (traits and traits.GetConfigInfo and traits.GetGroupDisplayInfoByTreeID and traits.GetGroupCurrencyInfo) then
        return nil
    end
    local config = talents and ns.Try(talents.GetActiveConfigID)
    if not Plain(config) and C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local group = ns.Try(C_SpecializationInfo.GetActiveSpecGroup)
        config = group and ns.Try(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
    end
    config = Plain(config)
    if type(config) ~= "number" then
        return nil
    end
    local info = ns.Try(traits.GetConfigInfo, config)
    local tree = type(info) == "table" and type(info.treeIDs) == "table" and Plain(info.treeIDs[1])
    if not tree then
        return nil
    end
    local displays = ns.Try(traits.GetGroupDisplayInfoByTreeID, tree)
    if type(displays) ~= "table" or #displays < 3 then
        return nil
    end
    local sorted = {}
    for i, display in ipairs(displays) do
        sorted[i] = display
    end
    table.sort(sorted, function(a, b)
        return (Plain(a.orderIndex) or 0) < (Plain(b.orderIndex) or 0)
    end)
    local ids = {}
    for i = 1, 3 do
        ids[i] = Plain(sorted[i].groupID)
    end
    local spent = {}
    for _, group in ipairs(ns.Try(traits.GetGroupCurrencyInfo, config, ids) or {}) do
        local currency = type(group) == "table" and type(group.currencyInfos) == "table" and group.currencyInfos[1]
        local id = Plain(group.traitNodeGroupID)
        if currency and id then
            spent[id] = Plain(currency.spent)
        end
    end
    local points, names = {}, {}
    for i = 1, 3 do
        points[i] = type(spent[ids[i]]) == "number" and spent[ids[i]] or 0
        names[i] = Plain(sorted[i].displayName) or ("Tree " .. i)
    end
    return points, names
end

local function FromTalentTabs()
    if not GetTalentTabInfo then
        return nil
    end
    local points, names, any = {}, {}, false
    for i = 1, 3 do
        local a, b, c, _, e = ns.Try(GetTalentTabInfo, i)
        -- classic returns name, icon, points; later clients id, name, ..., points
        local name, spent
        if type(a) == "number" then
            name, spent = b, e
        else
            name, spent = a, c
        end
        name, spent = Plain(name), Plain(spent)
        if type(name) ~= "string" then
            return nil
        end
        names[i], points[i] = name, type(spent) == "number" and spent or 0
        any = any or points[i] > 0
    end
    return points, names, any
end

function Profile.ReadTalents()
    local points, names = FromTraitGroups()
    if points then
        return points, names
    end
    local tabPoints, tabNames = FromTalentTabs()
    if tabPoints then
        return tabPoints, tabNames
    end
end

-- The spec choices for a character: Auto, then its class's trees by name.
-- Druids pick which kind of Feral: { { value, label } }.
function Profile.SpecOptions(record, class)
    local tn = record and record.tn or {}
    local options = { { 0, "Auto" } }
    for i = 1, 3 do
        if class == "DRUID" and i == 2 then
            options[#options + 1] = { 2, "Feral DPS" }
            options[#options + 1] = { 4, "Feral Tank" }
        else
            options[#options + 1] = { i, tn[i] and tn[i] ~= "" and tn[i] or ("Tree " .. i) }
        end
    end
    return options
end

-- "Arms", "Feral Tank", "Hybrid" or nil, from a record's points and the
-- spec picked by hand. class: the character's class ("DRUID").
function Profile.SpecName(record, class)
    if not record then
        return nil
    end
    local tn = record.tn or {}
    local picked = record.sp or 0
    if picked == 4 then
        return "Feral Tank"
    elseif picked >= 1 and picked <= 3 then
        if class == "DRUID" and picked == 2 then
            return "Feral DPS"
        end
        return tn[picked] and tn[picked] ~= "" and tn[picked] or nil
    end
    if not record.tp then
        return nil
    end
    local tp = record.tp
    local best, index, tied = -1, nil, false
    for i = 1, 3 do
        local points = tp[i] or 0
        if points > best then
            best, index, tied = points, i, false
        elseif points == best then
            tied = true
        end
    end
    if best <= 0 then
        return nil
    end
    if tied then
        return "Hybrid"
    end
    return tn[index] ~= "" and tn[index] or nil
end

function Profile.TalentText(record)
    if not record or not record.tp then
        return nil
    end
    return ("%d / %d / %d"):format(record.tp[1] or 0, record.tp[2] or 0, record.tp[3] or 0)
end

-- Gear -----------------------------------------------------------------------------------

local function ReadGear()
    local gear = {}
    for slot = 1, 19 do
        local id = Plain(ns.Try(GetInventoryItemID, "player", slot))
        gear[slot] = type(id) == "number" and id or 0
    end
    local average, equipped = ns.Try(GetAverageItemLevel)
    local level = Plain(equipped) or Plain(average)
    return gear, type(level) == "number" and math.floor(level + 0.5) or 0
end

-- Updating our record ------------------------------------------------------------------------

local function Same(a, b)
    return Lib.Same(a, b)
end

function Profile.Update()
    local record = ns.Data.GetOwnRecord(true)
    if not record then
        return
    end
    local changed = false
    local points, names = Profile.ReadTalents()
    if points then
        for i = 1, 3 do
            names[i] = ns.Clip(names[i], ns.LIMITS.treeName)
        end
        if not Same(record.tp, points) or not Same(record.tn, names) then
            record.tp, record.tn = points, names
            changed = true
        end
    end
    local gear, level = ReadGear()
    if not Same(record.gr, gear) or record.il ~= level then
        record.gr, record.il = gear, level
        changed = true
    end
    if changed then
        ns.Touch(record, "P")
    end
end

-- Mains and alts ------------------------------------------------------------------------------
-- The owner sets a character as a main, then links its alts from it. A link
-- counts unless the alt's own owner says otherwise; an alt on the same
-- account agrees by itself when it logs in, and one on another account is
-- asked once. Officers can link anyone, and their links win.

local function Relink(record, kind)
    ns.ForgetLinks()
    if ns.Fleas then
        ns.Fleas.Invalidate()
    end
    ns.Touch(record, kind)
end

local ALT_RANK = "%s is in the Alt rank, so it can't be a main."

-- Sets this character as a main (or picks its main: mainGUID; "": no choice).
function Profile.SetMain(mainGUID)
    local record, me = ns.MyRecord(), ns.MyGUID()
    if not record then
        return false, "You aren't in the guild yet."
    end
    mainGUID = mainGUID or me
    if mainGUID ~= "" then
        if not ns.Members()[mainGUID] then
            return false, "Nobody in the guild by that name."
        end
        if ns.IsAltRank(mainGUID) then
            return false, mainGUID == me and "This character is in the Alt rank, so it can't be a main. Pick its main instead."
                or ALT_RANK:format(ns.NameOf(mainGUID))
        end
    end
    record.mn = mainGUID
    Relink(record, "P")
    return true
end

-- Links a character as an alt of ours (this character becomes a main).
function Profile.LinkAlt(altGUID)
    local record, me = ns.MyRecord(), ns.MyGUID()
    if not record or not altGUID then
        return false, "You aren't in the guild yet."
    end
    if altGUID == me then
        return false, "That's this character."
    end
    if not ns.Members()[altGUID] then
        return false, "Nobody in the guild by that name."
    end
    if ns.IsAltRank(me) then
        return false, "This character is in the Alt rank, so it can't be a main. Pick its main instead."
    end
    if ns.MainOf(me) == altGUID then
        return false, ("%s is your main. Link from there instead."):format(ns.NameOf(altGUID))
    end
    record.mn = me
    record.ma = record.ma or {}
    for _, alt in ipairs(record.ma) do
        if alt.a == altGUID then
            return true
        end
    end
    if #record.ma >= ns.LIMITS.alts then
        return false, ("A main can have %d alts linked."):format(ns.LIMITS.alts)
    end
    table.insert(record.ma, { a = altGUID, t = Lib.Now() })
    Relink(record, "L")
    return true
end

function Profile.UnlinkAlt(altGUID)
    local record = ns.MyRecord()
    for i = #(record and record.ma or {}), 1, -1 do
        if record.ma[i].a == altGUID then
            table.remove(record.ma, i)
        end
    end
    if record then
        Relink(record, "L")
    end
    return true
end

-- How a character stands as someone's alt: "linked", or why not yet.
function Profile.AltState(mainGUID, altGUID)
    local actual = ns.MainOf(altGUID)
    if actual == mainGUID then
        return "linked"
    end
    local link = ns.OfficerLinks()[altGUID]
    if link and link.m ~= "" then
        return "officer", link.m
    end
    if ns.IsSetMain(altGUID) then
        return "theirMain"
    end
    local record = ns.Records()[altGUID]
    local choice = ns.OwnMainChoice(altGUID)
    if choice then
        return "otherMain", choice
    end
    local claim = ns.Claims()[altGUID]
    if claim and claim.m ~= mainGUID then
        return "claimed", claim.m
    end
    if record then
        return "waiting"
    end
    return "linked"
end

-- Our own officer link for a character: replaced (main: a GUID, or "" to
-- take the officers' links back) or dropped (main nil).
local function SetOfficerLink(record, altGUID, main)
    record.al = record.al or {}
    for i = #record.al, 1, -1 do
        if record.al[i].a == altGUID then
            table.remove(record.al, i)
        end
    end
    if main then
        if #record.al >= ns.LIMITS.altLinks then
            table.remove(record.al, 1)
        end
        table.insert(record.al, { a = altGUID, m = main, t = Lib.Now() })
    end
end

-- Officers link anyone's alt to a main (mainGUID nil or the character itself:
-- it is a main). Their links win over everything else. A character in the
-- Alt rank can't be the main.
function Profile.OfficerLink(altGUID, mainGUID)
    if not ns.IsOfficer() then
        return false, "Only officers can link other members' alts."
    end
    local record = ns.MyRecord()
    if not record or not altGUID then
        return false, "Not in a guild."
    end
    mainGUID = mainGUID or altGUID
    if not ns.Members()[altGUID] or not ns.Members()[mainGUID] then
        return false, "Nobody in the guild by that name."
    end
    if ns.IsAltRank(mainGUID) then
        return false, ALT_RANK:format(ns.NameOf(mainGUID))
    end
    if mainGUID ~= altGUID then
        local top = ns.MainOf(mainGUID)
        if top == altGUID then
            -- the other way round until now: the officer's word turns it
            SetOfficerLink(record, mainGUID, mainGUID)
        elseif top ~= mainGUID then
            -- an alt of an alt is an alt of that alt's main
            mainGUID = top
        end
    end
    SetOfficerLink(record, altGUID, mainGUID)
    Relink(record, "L")
    return true
end

-- An officer takes a character's link back. Officers' links go (ours, and an
-- older one of another officer's); if the character then still counts as an
-- alt by its owner's or its main's doing, the officer's word makes it a main
-- of its own, unless it is in the Alt rank (those can't be mains: returns
-- false and why).
function Profile.OfficerUnlink(altGUID)
    if not ns.IsOfficer() then
        return false, "Only officers can unlink other members' alts."
    end
    local record = ns.MyRecord()
    if not record or not altGUID then
        return false, "Not in a guild."
    end
    SetOfficerLink(record, altGUID, nil)
    ns.ForgetLinks()
    local other = ns.OfficerLinks()[altGUID]
    if other and other.m ~= "" then
        SetOfficerLink(record, altGUID, "")
        ns.ForgetLinks()
    end
    local ok, err = true, nil
    if ns.MainOf(altGUID) ~= altGUID then
        if ns.IsAltRank(altGUID) then
            ok, err = false, ("%s is still linked: they or their main chose it, or their note says so."):format(ns.NameOf(altGUID))
        else
            SetOfficerLink(record, altGUID, altGUID)
        end
    end
    Relink(record, "L")
    return ok, err
end

-- A main linked this character as their alt. One of this account's own
-- characters: agree. Another account's: ask once (UI). Returns the claims
-- to ask about: { { main } }.
function Profile.CheckClaims()
    local record, me = ns.MyRecord(), ns.MyGUID()
    if not record or not me then
        return {}
    end
    ns.state.characters[me] = ns.NameOf(me)
    local claim = ns.Claims()[me]
    if not claim or ns.OwnMainChoice(me) then
        return {}
    end
    if ns.state.characters[claim.m] then
        record.mn = claim.m
        Relink(record, "P")
        ns.Print("Linked as an alt of %s.", ns.ColoredName(claim.m))
        return {}
    end
    local key = me .. ">" .. claim.m
    if ns.state.claimsSeen[key] then
        return {}
    end
    return { { main = claim.m, key = key } }
end

-- The answer to "Is this character an alt of main?"
function Profile.AnswerClaim(mainGUID, yes)
    local record, me = ns.MyRecord(), ns.MyGUID()
    if not record then
        return
    end
    ns.state.claimsSeen[me .. ">" .. mainGUID] = true
    record.mn = yes and mainGUID or me
    Relink(record, "P")
end

local function AskAboutClaims()
    for _, claim in ipairs(Profile.CheckClaims()) do
        if ns.UI and ns.UI.Dialog and not ns.UI.DialogShown() then
            local main = claim.main
            ns.UI.Dialog(("%s linked this character as their alt."):format(ns.NameOf(main)), {}, function()
                Profile.AnswerClaim(main, true)
                return true
            end, { ok = "Yes, it's their alt", cancel = "No", width = 420, onCancel = function()
                Profile.AnswerClaim(main, false)
            end })
        end
        return
    end
end
Profile.AskAboutClaims = AskAboutClaims

ns.On("Ready", function()
    C_Timer.After(8, AskAboutClaims)
end)
ns.On("DataChanged", function()
    ns.Debounce("CheckClaims", 5, AskAboutClaims)
end)

-- Notes are the guild's own public notes: read from the roster, written with
-- the game's note function, so SDM and the guild window always agree. The
-- game allows 31 characters, and editing needs the rank's "Edit Public Note".
Profile.NOTE_MAX = 31

function Profile.Note(guid)
    local member = guid and ns.Members()[guid]
    local note = member and member.nt
    return type(note) == "string" and note ~= "" and note or nil
end

function Profile.CanEditNotes()
    local can = CanEditPublicNote or (C_GuildInfo and C_GuildInfo.CanEditPublicNote)
    return ns.Try(can) == true
end

local function RosterIndexOf(guid)
    local total = Lib.Plain(ns.Try(GetNumGuildMembers)) or 0
    for i = 1, total do
        local name, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, rosterGUID = ns.Try(GetGuildRosterInfo, i)
        if Lib.Plain(rosterGUID) == guid then
            return i, Lib.Plain(name)
        end
    end
end

function Profile.SetNote(guid, text)
    if not Profile.CanEditNotes() then
        return false, "Your guild rank can't edit public notes. Ask an officer."
    end
    local set = GuildRosterSetPublicNote
    if not set then
        return false, "The game doesn't let addons edit notes here."
    end
    text = ns.Clip(strtrim(text or ""), Profile.NOTE_MAX)
    local index = RosterIndexOf(guid)
    if not index then
        return false, "That member isn't in the guild roster right now."
    end
    -- where the game refuses an addon's note (it shows its own "SDM has been
    -- blocked" window once), SDM remembers and doesn't ask again
    local refusedText = "The game doesn't let addons edit notes here. Edit it in the game's guild window."
    if ns.Blocked.Refused("note") then
        return false, refusedText
    end
    local taken, refused = ns.Blocked.During("note", set, index, text)
    if not taken then
        return false, refused and refusedText or "The game refused the note."
    end
    local member = ns.Members()[guid]
    if member then
        member.nt = text
    end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        ns.Try(C_GuildInfo.GuildRoster)
    end
    ns.Fire("RosterUpdated")
    return true
end

function Profile.SetSpec(index)
    local record = ns.MyRecord()
    if not record then
        return
    end
    record.sp = index or 0
    ns.Touch(record, "P")
end

local function Later()
    ns.Debounce("ProfileUpdate", 2, Profile.Update)
end

for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
    "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_AVG_ITEM_LEVEL_UPDATE" }) do
    ns.OnGameEvent(event, Later)
end
ns.On("Ready", Later)
