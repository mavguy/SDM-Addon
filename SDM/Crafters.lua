-- Crafters.lua: the player's professions and recipes, and the crafter
-- directory (who in SDM can make what).
--
-- Adapted from Guild Professions & Recipes by Nedyar (MIT): skill levels can
-- be read at any time; the list of recipes only while a profession window is
-- open, so each member's recipes are read the first time they open each
-- profession, and kept up to date as they learn new ones.
local _, ns = ...
local Lib = LibGuildSync

local Crafters = {}
ns.Crafters = Crafters

local TradeSkill = C_TradeSkillUI or {}
local MILESTONES = { 75, 150, 225, 300 }

-- Gathering professions: shown on profiles, left out of the Crafters tab
-- (Herbalism, Mining, Skinning, Fishing).
local GATHERING = { [182] = true, [186] = true, [393] = true, [356] = true }
local GATHERING_NAMES = { herbalism = true, mining = true, skinning = true, fishing = true }

function Crafters.IsGathering(prof)
    return GATHERING[prof.sl] == true or (prof.nm ~= nil and GATHERING_NAMES[prof.nm:lower()] == true)
end

local function Plain(value)
    return Lib.Plain(value)
end

local function ReadProfessions()
    if not GetProfessions or not GetProfessionInfo then return end
    -- The result has gaps. Read it once, and keep the last good snapshot
    -- if either API is temporarily unavailable.
    local indices = { pcall(GetProfessions) }
    if not indices[1] then return end
    local found = {}
    indices[1] = nil
    for _, value in pairs(indices) do
        local index = Lib.Number(value)
        if not index then return end
        local name, _, rank, maxRank, _, _, skillLine = ns.Try(GetProfessionInfo, index)
        name, rank, maxRank, skillLine = Plain(name), Lib.Number(rank), Lib.Number(maxRank), Lib.Number(skillLine)
        if not skillLine or skillLine <= 0 or not rank then return end
        found[skillLine] = { r = rank, m = maxRank or rank, nm = type(name) == "string" and name or nil }
    end
    return found
end

function Crafters.UpdateLevels()
    local record = ns.Data.GetOwnRecord(true)
    if not record then
        return
    end
    record.pr = record.pr or {}
    local found = ReadProfessions()
    if not found then return end
    local trustDrops = GetTime() - (ns.loginTime or 0) > 10
    local old = {}
    for _, prof in ipairs(record.pr) do
        old[prof.sl] = prof
    end
    local list, changed = {}, false
    for skillLine, info in pairs(found) do
        local before = old[skillLine]
        local prof = { sl = skillLine, r = info.r, m = info.m, nm = ns.Clip(info.nm or (before and before.nm) or "", ns.LIMITS.profName), k = before and before.k }
        if prof.nm == "" then
            prof.nm = nil
        end
        if not before or before.r ~= prof.r or before.m ~= prof.m or before.nm ~= prof.nm then
            changed = true
            if before then
                for _, milestone in ipairs(MILESTONES) do
                    if before.r < milestone and prof.r >= milestone then
                        ns.Fire("ProfessionMilestone", skillLine, milestone, prof.nm)
                    end
                end
            end
        end
        list[#list + 1] = prof
    end
    for skillLine, before in pairs(old) do
        if not found[skillLine] then
            if trustDrops then
                changed = true
            else
                list[#list + 1] = before
            end
        end
    end
    table.sort(list, function(a, b)
        return a.sl < b.sl
    end)
    if changed then
        record.pr = list
        ns.Touch(record, "P")
    end
    ns.TradeSpecs.Refresh(record.pr)
end

-- Recipes ------------------------------------------------------------------------------------

local function IsOwnSession()
    if ns.Try(TradeSkill.IsTradeSkillReady) ~= true or ns.Try(TradeSkill.IsDataSourceChanging) == true then
        return false
    end
    for _, check in ipairs({ TradeSkill.IsTradeSkillLinked, TradeSkill.IsTradeSkillGuild, TradeSkill.IsTradeSkillGuildMember, TradeSkill.IsNPCCrafting }) do
        if ns.Try(check) then
            return false
        end
    end
    return true
end

-- The profession the open window shows, as one of ours (record.pr). The
-- window names it in several ways depending on the client (the profession,
-- a per-expansion child of it, or only by name), so every way is tried, and
-- then the recipes themselves are asked which profession they belong to.
local function SessionProfession(record, ids)
    local candidates, names = {}, {}
    local function Add(id)
        id = Plain(id)
        if type(id) == "number" and id > 0 then
            candidates[#candidates + 1] = id
        end
    end
    for _, read in ipairs({ TradeSkill.GetChildProfessionInfo, TradeSkill.GetBaseProfessionInfo }) do
        local info = ns.Try(read)
        if type(info) == "table" then
            Add(info.parentProfessionID)
            Add(info.professionID)
            for _, key in ipairs({ "parentProfessionName", "professionName" }) do
                local name = Plain(info[key])
                if type(name) == "string" and name ~= "" then
                    names[#names + 1] = name:lower()
                end
            end
        end
    end
    for i = 1, math.min(#ids, 5) do
        local info = ns.Try(TradeSkill.GetProfessionInfoByRecipeID, ids[i])
        if type(info) == "table" then
            Add(info.parentProfessionID)
            Add(info.professionID)
        end
        local line, _, parent = ns.Try(TradeSkill.GetTradeSkillLineForRecipe, ids[i])
        Add(parent)
        Add(line)
    end
    local function Find()
        for _, id in ipairs(candidates) do
            for _, prof in ipairs(record.pr or {}) do
                if prof.sl == id then
                    return prof
                end
            end
        end
        -- by name: "Leatherworking", or a child such as "Classic Leatherworking"
        for _, name in ipairs(names) do
            for _, prof in ipairs(record.pr or {}) do
                local own = prof.nm and prof.nm:lower()
                if own and own ~= "" and (name == own or name:find(own, 1, true)) then
                    return prof
                end
            end
        end
    end
    local prof = Find()
    if not prof then
        Crafters.UpdateLevels()
        prof = Find()
    end
    return prof, candidates, names
end

local function SpellKnown(spellID)
    local known = IsPlayerSpell or (C_SpellBook and C_SpellBook.IsSpellKnown)
    return known ~= nil and ns.Try(known, spellID) == true
end

-- What the last read of a profession window found, for /sdm scan.
Crafters.lastScan = nil

function Crafters.ScanOpenProfession()
    local scan = { at = Lib.Now() }
    Crafters.lastScan = scan
    if not IsOwnSession() then
        scan.note = "the window isn't ready, or isn't your own profession"
        -- a big profession can take a moment to load: look again shortly
        Crafters.retries = (Crafters.retries or 0) + 1
        if Crafters.retries <= 6 then
            C_Timer.After(1, function()
                ns.Debounce("ScanProfession", 0.5, Crafters.ScanOpenProfession)
            end)
        end
        return
    end
    Crafters.retries = 0
    local ids = ns.Try(TradeSkill.GetAllRecipeIDs)
    local filtered = false
    if type(ids) ~= "table" or #ids == 0 then
        ids, filtered = ns.Try(TradeSkill.GetFilteredRecipeIDs), true
    end
    if type(ids) ~= "table" then
        scan.note = "the game gave no recipe list"
        return
    end
    scan.listed, scan.filtered = #ids, filtered
    local record = ns.Data.GetOwnRecord(true)
    if not record then
        scan.note = "no record yet (not in a guild?)"
        return
    end
    local prof, candidates, names = SessionProfession(record, ids)
    scan.ids, scan.names = table.concat(candidates, ","), table.concat(names, ",")
    if not prof then
        scan.note = "the open profession didn't match any of yours"
        return
    end
    scan.prof = prof.nm or tostring(prof.sl)
    local learned, seen = {}, {}
    if filtered and type(prof.k) == "table" then
        for _, id in ipairs(prof.k) do
            seen[id] = true
            learned[#learned + 1] = id
        end
    end
    local unflagged = {}
    for _, recipeID in ipairs(ids) do
        local info = ns.Try(TradeSkill.GetRecipeInfo, recipeID)
        if type(info) == "table" and not info.isDummyRecipe and not seen[recipeID] then
            if info.learned then
                seen[recipeID] = true
                learned[#learned + 1] = recipeID
            else
                unflagged[#unflagged + 1] = recipeID
            end
        end
    end
    -- a window that marks nothing as learned: ask the spell book instead
    if #learned == 0 then
        for _, recipeID in ipairs(unflagged) do
            if SpellKnown(recipeID) then
                learned[#learned + 1] = recipeID
            end
        end
        scan.spellBook = #learned
    end
    table.sort(learned)
    scan.learned = #learned
    if #learned == 0 and type(prof.k) == "table" and #prof.k > 0 then
        return
    end
    while #learned > ns.LIMITS.recipes do
        table.remove(learned)
    end
    if not Lib.Same(prof.k, learned) then
        prof.k = learned
        ns.Touch(record, "R")
    end
end

-- /sdm scan: what the last read found, to track down a profession that
-- doesn't show its recipes.
function Crafters.Report()
    Crafters.UpdateLevels()
    Crafters.retries = 0
    Crafters.ScanOpenProfession()
    local scan = Crafters.lastScan or {}
    ns.Print("Profession window: %s", scan.note or ("read " .. (scan.prof or "?")))
    ns.Print("  recipes listed %s%s, learned %s%s", tostring(scan.listed or 0), scan.filtered and " (filtered list)" or "",
        tostring(scan.learned or 0), scan.spellBook and " (from the spell book)" or "")
    ns.Print("  the window calls it: ids [%s] names [%s]", scan.ids or "", scan.names or "")
    local mine = {}
    local record = ns.MyRecord()
    for _, prof in ipairs(record and record.pr or {}) do
        local branch = ns.TradeSpecs.Name(ns.MyGUID(), prof.sl)
        mine[#mine + 1] = ("%s (%d)%s: %s recipes"):format(prof.nm or "?", prof.sl,
            branch and (" · " .. branch) or "", prof.k and #prof.k or "no")
    end
    ns.Print("  your professions: %s", #mine > 0 and table.concat(mine, "; ") or "none read yet")
end

-- The directory ------------------------------------------------------------------------------

local nameCache = {}

function Crafters.RecipeName(recipeID)
    local cached = nameCache[recipeID]
    if cached then
        return cached
    end
    local name
    if C_Spell and C_Spell.GetSpellName then
        name = Plain(ns.Try(C_Spell.GetSpellName, recipeID))
    end
    if not name and GetSpellInfo then
        name = Plain(ns.Try(GetSpellInfo, recipeID))
    end
    if type(name) == "string" and name ~= "" then
        nameCache[recipeID] = name
        return name
    end
    return nil
end

-- Every profession anyone shares: { { sl, nm, crafters = n } } by name.
function Crafters.Professions()
    local by = {}
    local members = ns.Members()
    for guid, record in pairs(ns.Records()) do
        for _, prof in ipairs(record.pr or {}) do
          if members[guid] and not Crafters.IsGathering(prof) then
            local entry = by[prof.sl] or { sl = prof.sl, nm = prof.nm or ("Profession " .. prof.sl), crafters = 0 }
            entry.crafters = entry.crafters + 1
            if prof.nm then
                entry.nm = prof.nm
            end
            by[prof.sl] = entry
          end
        end
    end
    local list = {}
    for _, entry in pairs(by) do
        list[#list + 1] = entry
    end
    table.sort(list, function(a, b)
        return a.nm < b.nm
    end)
    return list
end

-- Items ---------------------------------------------------------------------------------------

-- The item a recipe makes, or nil (an enchantment): from the account's
-- cache, else the game (C_TradeSkillUI.GetRecipeSchematic).
function Crafters.ItemOf(recipeID)
    local cache = ns.state.recipeItems
    local known = cache[recipeID]
    if known ~= nil then
        return known ~= 0 and known or nil
    end
    local schematic = C_TradeSkillUI and ns.Try(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    local itemID = type(schematic) == "table" and Plain(schematic.outputItemID)
    if not (type(itemID) == "number" and itemID > 0) and C_TradeSkillUI and C_TradeSkillUI.GetRecipeOutputItemData then
        local output = ns.Try(C_TradeSkillUI.GetRecipeOutputItemData, recipeID)
        itemID = type(output) == "table" and Plain(output.itemID)
    end
    if type(itemID) == "number" and itemID > 0 then
        cache[recipeID] = itemID
        return itemID
    end
    if type(schematic) == "table" then
        cache[recipeID] = 0 -- makes no item (an enchantment)
    end
    return nil
end

-- What a recipe takes: { list = { { itemID, count }... } in the game's order,
-- min, max (how many it makes) }, or nil while the game can't say. Only the
-- materials every craft needs (the game's "basic" reagents): optional extras
-- are left out. Asked of the game once per recipe each session; it answers
-- for any recipe, known to this character or not.
local BASIC_REAGENT = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
local materialsCache = {}
function Crafters.Materials(recipeID)
    local known = materialsCache[recipeID]
    if known then
        return known
    end
    local schematic = C_TradeSkillUI and ns.Try(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
    if type(schematic) ~= "table" then
        return nil
    end
    local list = {}
    local slots = schematic.reagentSlotSchematics
    for _, slot in ipairs(type(slots) == "table" and slots or {}) do
        if type(slot) == "table" then
            local kind, count = Plain(slot.reagentType), Plain(slot.quantityRequired)
            local first = type(slot.reagents) == "table" and slot.reagents[1]
            local itemID = type(first) == "table" and Plain(first.itemID)
            if (kind == nil or kind == BASIC_REAGENT) and type(itemID) == "number" and itemID > 0 and type(count) == "number" and count > 0 then
                list[#list + 1] = { itemID = itemID, count = count }
            end
        end
    end
    local min, max = Plain(schematic.quantityMin), Plain(schematic.quantityMax)
    min = type(min) == "number" and min > 0 and min or 1
    max = type(max) == "number" and max >= min and max or min
    known = { list = list, min = min, max = max }
    materialsCache[recipeID] = known
    return known
end

local requested = {}

-- An item's name, quality and icon for a line of text. The name is nil while
-- the game hasn't loaded the item: it is asked for, and "ItemsLoaded" fires
-- (News.lua) when it arrives.
function Crafters.ItemLabel(itemID)
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, quality = ns.Try(info, itemID)
    name, quality = Plain(name), Plain(quality)
    if type(name) ~= "string" or name == "" then
        name = C_Item and C_Item.GetItemNameByID and Plain(ns.Try(C_Item.GetItemNameByID, itemID)) or nil
        if type(name) ~= "string" or name == "" then
            name = nil
            ns.News.ItemLink(itemID) -- asks the game for it
        end
    end
    if type(quality) ~= "number" and C_Item and C_Item.GetItemQualityByID then
        quality = Plain(ns.Try(C_Item.GetItemQualityByID, itemID))
    end
    local icon = C_Item and C_Item.GetItemIconByID and Plain(ns.Try(C_Item.GetItemIconByID, itemID)) or nil
    return name, type(quality) == "number" and quality or nil, icon
end

-- What we know of an item: { quality, level (required), classID, subclassID }.
-- Quality and level come once the game has loaded the item; it is asked for,
-- and "ItemsLoaded" fires (News.lua) when it arrives.
local factsCache = {}
function Crafters.ItemFacts(itemID)
    if factsCache[itemID] then
        return factsCache[itemID]
    end
    local facts = {}
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if instant then
        local _, _, _, _, _, classID, subclassID = ns.Try(instant, itemID)
        facts.classID, facts.subclassID = Plain(classID), Plain(subclassID)
    end
    local info = C_Item and C_Item.GetItemInfo or GetItemInfo
    local name, _, quality, _, minLevel, _, _, _, _, _, _, classID, subclassID = ns.Try(info, itemID)
    if Plain(name) then
        facts.quality, facts.level = Plain(quality), Plain(minLevel)
        facts.classID = facts.classID or Plain(classID)
        facts.subclassID = facts.subclassID or Plain(subclassID)
        factsCache[itemID] = facts -- loaded: an item's facts don't change
    elseif not requested[itemID] then
        requested[itemID] = true
        ns.News.ItemLink(itemID) -- asks the game for it
    end
    if facts.quality == nil and C_Item and C_Item.GetItemQualityByID then
        facts.quality = Plain(ns.Try(C_Item.GetItemQualityByID, itemID))
    end
    return facts
end

-- Who can wear and wield what (the trainable proficiencies).
local ARMOR = {      -- armor subclass: 1 cloth, 2 leather, 3 mail, 4 plate, 6 shield, 7-9 relics
    [2] = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, SHAMAN = true, DRUID = true },
    [3] = { WARRIOR = true, PALADIN = true, HUNTER = true, SHAMAN = true },
    [4] = { WARRIOR = true, PALADIN = true },
    [6] = { WARRIOR = true, PALADIN = true, SHAMAN = true },
    [7] = { PALADIN = true }, [8] = { DRUID = true }, [9] = { SHAMAN = true },
}
local function Set(...)
    local set = {}
    for i = 1, select("#", ...) do
        set[select(i, ...)] = true
    end
    return set
end
local WEAPONS = {    -- weapon subclasses each class can learn
    WARRIOR = Set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18),
    PALADIN = Set(0, 1, 4, 5, 6, 7, 8),
    HUNTER = Set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18),
    ROGUE = Set(2, 3, 4, 7, 13, 15, 16, 18),
    PRIEST = Set(4, 10, 15, 19),
    SHAMAN = Set(0, 1, 4, 5, 10, 13, 15),
    MAGE = Set(7, 10, 15, 19),
    WARLOCK = Set(7, 10, 15, 19),
    DRUID = Set(4, 5, 10, 13, 15),
}
local ARMOR_CLASS, WEAPON_CLASS = 4, 2

-- Can this class at this level use the item? An item not loaded yet counts
-- as usable until the game says more.
function Crafters.Usable(facts, class, level)
    if facts.level and level and facts.level > level then
        return false
    end
    if facts.classID == ARMOR_CLASS and ARMOR[facts.subclassID] then
        return ARMOR[facts.subclassID][class] == true
    end
    if facts.classID == WEAPON_CLASS and WEAPONS[class] and facts.subclassID and facts.subclassID ~= 14 and facts.subclassID ~= 20 then
        return WEAPONS[class][facts.subclassID] == true
    end
    return true
end

function Crafters.Me()
    local _, class = ns.Try(UnitClass, "player")
    return Plain(class), Plain(ns.Try(UnitLevel, "player"))
end

-- One shared crafter per profession. Local scans replace k, and a peer's
-- unrelated edit can bring a new table with exactly the same recipe IDs.
local recipeIndex, sources = {}, {}
local jobs, head, scheduled = {}, 1, false
local dirty, rosterRevision = true, 0
local BATCH = 1500

local function Queue(source, removing)
    jobs[#jobs + 1] = { source = source, removing = removing, next = 1 }
end

local function Reconcile()
    dirty = false
    local timer = ns.Perf.Start()
    local seen, changed = {}, false
    for guid, record in pairs(ns.Records()) do
        for _, prof in ipairs(record.pr or {}) do
            if type(prof.k) == "table" and #prof.k > 0 and not Crafters.IsGathering(prof) then
                local bySkill = sources[guid] or {}
                sources[guid] = bySkill
                local old = bySkill[prof.sl]
                if old and old.prof == prof.nm and (old.k == prof.k or Lib.Same(old.k, prof.k)) then
                    old.rank, old.t, old.k = prof.r, record.t, prof.k
                    seen[old] = true
                else
                    if old then Queue(old, true) end
                    local source = { guid = guid, rank = prof.r, t = record.t, sl = prof.sl, prof = prof.nm, k = prof.k }
                    bySkill[prof.sl], seen[source] = source, true
                    Queue(source, false)
                    changed = true
                end
            end
        end
    end
    for guid, bySkill in pairs(sources) do
        for sl, source in pairs(bySkill) do
            if not seen[source] then
                Queue(source, true)
                bySkill[sl], changed = nil, true
            end
        end
        if not next(bySkill) then sources[guid] = nil end
    end
    ns.Perf.Finish("Check professions", timer)
    if changed then ns.Fire("RecipesChanged") end
end

local function Step(budget)
    if dirty then Reconcile() end
    if head > #jobs then return true end
    local timer = ns.Perf.Start()
    local members = ns.Members()
    while head <= #jobs and budget > 0 do
        local job = jobs[head]
        local source = job.source
        local member = members[source.guid]
        source.online = member ~= nil and member.on == true
        local last = math.min(#source.k, job.next + budget - 1)
        for i = job.next, last do
            local id = source.k[i]
            local entry = recipeIndex[id]
            if job.removing then
                if entry then
                    local list = entry.crafters
                    for j = #list, 1, -1 do
                        if list[j] == source then
                            list[j] = list[#list]
                            list[#list] = nil
                            break
                        end
                    end
                    if #list == 0 then
                        recipeIndex[id] = nil
                    else
                        entry.sl, entry.prof, entry.revision = list[1].sl, list[1].prof, nil
                    end
                end
            else
                if not entry then
                    entry = { recipeID = id, sl = source.sl, prof = source.prof, crafters = {},
                        count = 0, online = 0, revision = rosterRevision }
                    recipeIndex[id] = entry
                end
                entry.crafters[#entry.crafters + 1] = source
                -- Include the initial counts in the bounded work. A roster
                -- change during a build forces a fresh count before display.
                if member then
                    entry.count = entry.count + 1
                    if source.online then entry.online = entry.online + 1 end
                end
            end
        end
        budget, job.next = budget - (last - job.next + 1), last + 1
        if last == #source.k then head = head + 1 end
    end
    ns.Perf.Finish("Recipe index batch", timer)
    if head <= #jobs then return false end
    jobs, head = {}, 1
    return true
end

-- UI and tooltips yield between batches. A synchronous query still returns
-- a complete index, even if it arrives partway through a build.
local function Continue()
    if Step(BATCH) then
        scheduled = false
        ns.Fire("RecipesReady")
    else
        C_Timer.After(0.01, Continue)
    end
end

function Crafters.Prepare()
    if scheduled then return false end
    if Step(BATCH) then return true end
    scheduled = true
    C_Timer.After(0.01, Continue)
    return false
end

function Crafters.Index()
    Step(math.huge)
    return recipeIndex
end

-- Defer the comparison until somebody actually needs recipes. Most
-- profile changes are unrelated, and several can arrive in one sync.
local function MarkDirty() dirty = true end
ns.On("DataChanged", MarkDirty)
ns.On("RecordChanged", MarkDirty)
ns.On("RosterUpdated", function()
    rosterRevision = rosterRevision + 1
end)

local function Counts(entry, members)
    if entry.revision == rosterRevision then return end
    local count, online = 0, 0
    for _, crafter in ipairs(entry.crafters) do
        local member = members[crafter.guid]
        crafter.online = member ~= nil and member.on == true
        if member then
            count = count + 1
            if crafter.online then online = online + 1 end
        end
    end
    entry.count, entry.online, entry.revision = count, online, rosterRevision
end

local function ByOnlineThenName(a, b)
    if a.online ~= b.online then
        return a.online
    end
    return ns.NameOf(a.guid) < ns.NameOf(b.guid)
end

-- A recipe's crafters still in the guild, online first: { { guid, online, rank, spec } }.
function Crafters.CraftersOf(entry)
    local members = ns.Members()
    local list = {}
    for _, crafter in ipairs(entry and entry.crafters or {}) do
        local member = members[crafter.guid]
        if member then
            list[#list + 1] = { guid = crafter.guid, online = member.on == true, rank = crafter.rank,
                t = crafter.t, spec = ns.TradeSpecs.Name(crafter.guid, crafter.sl) }
        end
    end
    table.sort(list, ByOnlineThenName)
    return list
end

-- Called by Ask. Look up the recipe and recipient again at click time,
-- since either may have changed while the player was entering a quantity.
function Crafters.Request(guid, recipeID, quantity)
    if not ns.ActiveGuild() then return false, "Waiting for the roster." end
    local member = ns.Members()[guid]
    if not member or not member.on then return false, "That crafter is offline." end
    if guid == ns.MyGUID() then return false, "That's your own recipe." end
    local count = tonumber(quantity)
    if not count or count < 1 or count > 999 or count ~= math.floor(count)
            or (type(quantity) == "string" and not quantity:match("^%d+$")) then
        return false, "Enter a quantity from 1 to 999."
    end
    if not Crafters.Prepare() then return false, "Recipes are still loading." end
    local recipe = recipeIndex[recipeID]
    for _, crafter in ipairs(recipe and recipe.crafters or {}) do
        if crafter.guid == guid then
            local name = Crafters.RecipeName(recipeID) or recipe.name
            if not name then return false, "That recipe is still loading." end
            local draft = ("Hi! Could you craft %d x %s for me? What should I bring?"):format(count, name)
            return ns.OpenWhisper(member.n, draft)
        end
    end
    return false, "That recipe is no longer available from this crafter."
end

-- Recipes the guild can make: { { recipeID, name, sl, prof, crafters, count
-- (crafters in the guild), online (of them), itemID, quality, level, usable } }.
-- options: { usable = only what this character can use, quality = only items
-- of exactly this quality (3 rare, 4 epic, 5 legendary; a recipe that makes
-- no item, or one the game hasn't loaded yet, has none), sort = { key =
-- "name" | "level" | "crafters", desc } }.
function Crafters.Search(text, skillLine, limit, options)
    text = strtrim(text or ""):lower()
    local timer = ns.Perf.Start()
    limit = math.max(0, limit or math.huge)
    options = options or {}
    local members = ns.Members()
    local class, level = Crafters.Me()
    local list = {}
    for recipeID, entry in pairs(Crafters.Index()) do
        if not entry.lower then
            -- a name the game hasn't loaded yet is asked for again next time
            local name = Crafters.RecipeName(recipeID)
            entry.name = name or ("Recipe " .. recipeID)
            entry.lower = name and name:lower() or nil
        end
        if (not skillLine or entry.sl == skillLine) and (text == "" or (entry.lower or entry.name:lower()):find(text, 1, true)) then
            Counts(entry, members)
            if entry.count > 0 then
                entry.itemID = Crafters.ItemOf(recipeID)
                local facts = entry.itemID and Crafters.ItemFacts(entry.itemID) or {}
                entry.quality, entry.level = facts.quality, facts.level
                entry.usable = Crafters.Usable(facts, class, level)
                if (entry.usable or not options.usable) and (not options.quality or entry.quality == options.quality) then
                    list[#list + 1] = entry
                end
            end
        end
    end
    local sort = options.sort or { key = "name" }
    table.sort(list, function(a, b)
        local x, y
        if sort.key == "level" then
            x, y = a.level or 0, b.level or 0
        elseif sort.key == "crafters" then
            x, y = a.count, b.count
        end
        if x ~= y then
            if sort.desc then
                return x > y
            end
            return x < y
        end
        if a.name ~= b.name then
            if sort.key == "name" and sort.desc then
                return a.name > b.name
            end
            return a.name < b.name
        end
        return a.recipeID < b.recipeID
    end)
    while #list > limit do
        table.remove(list)
    end
    ns.Perf.Finish("Recipe search", timer)
    return list
end

-- Members with a profession (for browsing without a search): { { guid, rank, max, recipes, spec } }.
function Crafters.WithProfession(skillLine)
    local list = {}
    local members = ns.Members()
    for guid, record in pairs(ns.Records()) do
        if members[guid] then
            for _, prof in ipairs(record.pr or {}) do
                if prof.sl == skillLine then
                    list[#list + 1] = { guid = guid, rank = prof.r, max = prof.m, spec = ns.TradeSpecs.Name(guid, skillLine),
                        recipes = type(prof.k) == "table" and #prof.k or nil, online = members[guid].on == true, t = record.t }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then
            return a.rank > b.rank
        end
        return ns.NameOf(a.guid) < ns.NameOf(b.guid)
    end)
    return list
end

local function ScanSoon()
    ns.Debounce("ScanProfession", 0.5, Crafters.ScanOpenProfession)
end

for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }) do
    ns.OnGameEvent(event, ScanSoon)
end
ns.OnGameEvent("SKILL_LINES_CHANGED", function()
    ns.Debounce("ProfessionLevels", 1, Crafters.UpdateLevels)
end)
ns.On("HomeReady", function()
    Crafters.UpdateLevels()
    -- Recheck once after the login grace period for delayed skills/spells.
    ns.Debounce("VerifyProfessions", 12, function()
        if ns.ActiveGuild() then Crafters.UpdateLevels() end
    end)
end)
