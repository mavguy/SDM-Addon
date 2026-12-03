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

-- Professions without a recipe window (Herbalism, Skinning, Fishing).
local NO_RECIPES = { [182] = true, [393] = true, [356] = true }

local function Plain(value)
    return Lib.Plain(value)
end

local function ReadProfessions()
    local found = {}
    if not GetProfessions then
        return found
    end
    local indices = { GetProfessions() }
    for order = 1, select("#", GetProfessions()) do
        local index = indices[order]
        if index then
            local name, _, rank, maxRank, _, _, skillLine = ns.Try(GetProfessionInfo, index)
            name, rank, maxRank, skillLine = Plain(name), Plain(rank), Plain(maxRank), Plain(skillLine)
            if type(skillLine) == "number" and skillLine > 0 and type(rank) == "number" then
                found[skillLine] = { r = rank, m = maxRank or rank, nm = type(name) == "string" and name or nil }
            end
        end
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

local function SessionSkillLine()
    local info = ns.Try(TradeSkill.GetChildProfessionInfo)
    if type(info) ~= "table" or not info.professionID or info.professionID == 0 then
        info = ns.Try(TradeSkill.GetBaseProfessionInfo)
    end
    if type(info) ~= "table" then
        return nil
    end
    local parent = Plain(info.parentProfessionID)
    if parent and parent > 0 then
        return parent
    end
    return Plain(info.professionID)
end

function Crafters.ScanOpenProfession()
    if not IsOwnSession() then
        return
    end
    local ids = ns.Try(TradeSkill.GetAllRecipeIDs)
    local filtered = false
    if type(ids) ~= "table" or #ids == 0 then
        ids, filtered = ns.Try(TradeSkill.GetFilteredRecipeIDs), true
    end
    if type(ids) ~= "table" then
        return
    end
    local skillLine = SessionSkillLine()
    local record = ns.Data.GetOwnRecord(true)
    if not skillLine or not record then
        return
    end
    local prof
    for _, p in ipairs(record.pr or {}) do
        if p.sl == skillLine then
            prof = p
        end
    end
    if not prof then
        Crafters.UpdateLevels()
        for _, p in ipairs(record.pr or {}) do
            if p.sl == skillLine then
                prof = p
            end
        end
    end
    if not prof then
        return
    end
    local learned, seen = {}, {}
    if filtered and type(prof.k) == "table" then
        for _, id in ipairs(prof.k) do
            seen[id] = true
            learned[#learned + 1] = id
        end
    end
    for _, recipeID in ipairs(ids) do
        local info = ns.Try(TradeSkill.GetRecipeInfo, recipeID)
        if type(info) == "table" and info.learned and not info.isDummyRecipe and not seen[recipeID] then
            seen[recipeID] = true
            learned[#learned + 1] = recipeID
        end
    end
    table.sort(learned)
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
    for _, record in pairs(ns.Records()) do
        for _, prof in ipairs(record.pr or {}) do
            local entry = by[prof.sl] or { sl = prof.sl, nm = prof.nm or ("Profession " .. prof.sl), crafters = 0 }
            entry.crafters = entry.crafters + 1
            if prof.nm then
                entry.nm = prof.nm
            end
            by[prof.sl] = entry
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

-- Searches recipes by name. skillLine: only that profession (nil: all).
-- Returns { { recipeID, name, sl, prof, crafters = { { guid, online, rank } } } },
-- online crafters first, at most limit results.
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

local requested = {}

-- What we know of an item: { quality, level (required), classID, subclassID }.
-- Quality and level come once the game has loaded the item; it is asked for,
-- and "ItemsLoaded" fires (News.lua) when it arrives.
function Crafters.ItemFacts(itemID)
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

-- Recipes the guild can make: { { recipeID, name, sl, prof, crafters,
-- itemID, quality, level, usable } }. options: { usable = only what this
-- character can use, sort = { key = "name" | "level" | "crafters", desc } }.
function Crafters.Search(text, skillLine, limit, options)
    text = strtrim(text or ""):lower()
    limit = limit or 200
    local recipes = {}
    local members = ns.Members()
    for guid, record in pairs(ns.Records()) do
        if members[guid] then
            for _, prof in ipairs(record.pr or {}) do
                if (not skillLine or prof.sl == skillLine) and type(prof.k) == "table" then
                    for _, recipeID in ipairs(prof.k) do
                        local entry = recipes[recipeID]
                        if not entry then
                            local name = Crafters.RecipeName(recipeID) or ("Recipe " .. recipeID)
                            if text == "" or name:lower():find(text, 1, true) then
                                entry = { recipeID = recipeID, name = name, sl = prof.sl, prof = prof.nm, crafters = {} }
                            else
                                entry = false
                            end
                            recipes[recipeID] = entry
                        end
                        if entry then
                            entry.crafters[#entry.crafters + 1] = { guid = guid, online = members[guid].on == true, rank = prof.r, t = record.t }
                        end
                    end
                end
            end
        end
    end
    options = options or {}
    local class, level = Crafters.Me()
    local list = {}
    for _, entry in pairs(recipes) do
        if entry then
            table.sort(entry.crafters, function(a, b)
                if a.online ~= b.online then
                    return a.online
                end
                return ns.NameOf(a.guid) < ns.NameOf(b.guid)
            end)
            entry.itemID = Crafters.ItemOf(entry.recipeID)
            local facts = entry.itemID and Crafters.ItemFacts(entry.itemID) or {}
            entry.quality, entry.level = facts.quality, facts.level
            entry.usable = Crafters.Usable(facts, class, level)
            if entry.usable or not options.usable then
                list[#list + 1] = entry
            end
        end
    end
    local sort = options.sort or { key = "name" }
    table.sort(list, function(a, b)
        local x, y
        if sort.key == "level" then
            x, y = a.level or 0, b.level or 0
        elseif sort.key == "crafters" then
            x, y = #a.crafters, #b.crafters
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
    return list
end

-- Members with a profession (for browsing without a search): { { guid, rank, max, recipes } }.
function Crafters.WithProfession(skillLine)
    local list = {}
    local members = ns.Members()
    for guid, record in pairs(ns.Records()) do
        if members[guid] then
            for _, prof in ipairs(record.pr or {}) do
                if prof.sl == skillLine then
                    list[#list + 1] = { guid = guid, rank = prof.r, max = prof.m, recipes = type(prof.k) == "table" and #prof.k or nil, online = members[guid].on == true, t = record.t }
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
ns.On("Ready", Crafters.UpdateLevels)
