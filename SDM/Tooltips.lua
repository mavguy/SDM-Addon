-- Tooltips.lua: item tooltips say which SDM members can craft the item.
--
-- Members share the recipes they know (Crafters.lua); the item a recipe makes
-- comes from the game (C_TradeSkillUI.GetRecipeSchematic), looked up a few at
-- a time after login and kept for the account. Lines are added with the
-- game's TooltipDataProcessor, without hooking tooltips.
local _, ns = ...
local Lib = LibGuildSync

local Tooltips = {}
ns.Tooltips = Tooltips

local MAX_NAMES = 5
local PER_STEP = 60

local index       -- [itemID] = { recipeID, ... }
local pending = {} -- recipe IDs still to look up

local function Plain(value)
    return Lib.Plain(value)
end

-- The item a recipe makes (Crafters.lua).
local function OutputOf(recipeID)
    return ns.Crafters.ItemOf(recipeID)
end

-- Rebuilt from the cache when recipes change; unknown recipes are looked up
-- a few at a time.
function Tooltips.Build()
    index = {}
    local seen = {}
    for _, record in pairs(ns.Records()) do
        for _, prof in ipairs(record.pr or {}) do
            for _, recipeID in ipairs(prof.k or {}) do
                if not seen[recipeID] then
                    seen[recipeID] = true
                    local cached = ns.state.recipeItems[recipeID]
                    if cached == nil then
                        pending[#pending + 1] = recipeID
                    elseif cached ~= 0 then
                        index[cached] = index[cached] or {}
                        table.insert(index[cached], recipeID)
                    end
                end
            end
        end
    end
    if #pending > 0 then
        Tooltips.Step()
    end
end

function Tooltips.Step()
    local count = 0
    while #pending > 0 and count < PER_STEP do
        local recipeID = table.remove(pending)
        local itemID = OutputOf(recipeID)
        if itemID and index then
            index[itemID] = index[itemID] or {}
            table.insert(index[itemID], recipeID)
        end
        count = count + 1
    end
    if #pending > 0 then
        C_Timer.After(0.2, Tooltips.Step)
    end
end

-- Members who can craft an item: { { guid, online } }, online first.
function Tooltips.CraftersOf(itemID)
    if not index then
        Tooltips.Build()
    end
    local recipes = index[itemID]
    if not recipes then
        return {}
    end
    local wanted = {}
    for _, recipeID in ipairs(recipes) do
        wanted[recipeID] = true
    end
    local list, seen = {}, {}
    local members = ns.Members()
    for guid, record in pairs(ns.Records()) do
        if members[guid] and not seen[guid] then
            for _, prof in ipairs(record.pr or {}) do
                for _, recipeID in ipairs(prof.k or {}) do
                    if wanted[recipeID] and not seen[guid] then
                        seen[guid] = true
                        list[#list + 1] = { guid = guid, online = members[guid].on == true }
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then
            return a.online
        end
        return ns.NameOf(a.guid) < ns.NameOf(b.guid)
    end)
    return list
end

local function OnItemTooltip(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then
        return
    end
    local itemID = type(data) == "table" and Plain(data.id)
    if type(itemID) ~= "number" then
        return
    end
    local crafters = Tooltips.CraftersOf(itemID)
    if #crafters == 0 then
        return
    end
    local names = {}
    for i = 1, math.min(#crafters, MAX_NAMES) do
        local guid = crafters[i].guid
        names[i] = crafters[i].online and ns.ColoredName(guid) or ns.Paint("dim", ns.NameOf(guid))
    end
    local more = #crafters > MAX_NAMES and (" +%d more"):format(#crafters - MAX_NAMES) or ""
    tooltip:AddLine(ns.Paint("acid", "SDM crafters: ") .. table.concat(names, ", ") .. more, 1, 1, 1, true)
end

Tooltips.OnItemTooltip = OnItemTooltip

ns.On("Ready", function()
    ns.state.recipeItems = ns.state.recipeItems or {}
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            Lib.SafeCall(OnItemTooltip, tooltip, data)
        end)
    end
    C_Timer.After(15, Tooltips.Build)
end)
ns.On("DataChanged", function()
    ns.Debounce("TooltipIndex", 10, function()
        index = nil
    end)
end)
