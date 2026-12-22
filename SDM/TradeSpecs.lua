-- TradeSpecs.lua: learned profession branches, keyed by character and skill
-- line. Older SDMs relay profiles without unknown fields, so this small
-- record travels independently. No changes to profile or recipe formats.
local addon, ns = ...
local Lib = LibGuildSync
local Trades = { ADDON_NAME = addon }
ns.TradeSpecs = Trades
Lib.Attach(Trades, {
    title = "SDM Profession Specializations", tag = "SDMTrades",
    prefix = "SDMTrades", trialPrefix = "SDMTradesDev",
    trial = false, protocol = "1", savedVariable = "SDMTradesDB",
})

-- Version 1 stores one learned spell ID (0 for none) for each line in this
-- order. Translate locally, never accept a label supplied by another player.
local lines = { 164, 165, 202 }
local branches = {
    [164] = {
        [9788] = "Armorsmith", [9787] = "Weaponsmith",
        [17039] = "Master Swordsmith", [17040] = "Master Hammersmith", [17041] = "Master Axesmith",
    },
    [165] = { [10656] = "Dragonscale", [10658] = "Elemental", [10660] = "Tribal" },
    [202] = { [20219] = "Gnomish", [20222] = "Goblin" },
}
local WEAPONSMITH = 9787
local masters = { [17039] = true, [17040] = true, [17041] = true }
local Pack, Data = Trades.Pack, Trades.Data
Pack.LIMITS = { text = 48, list = #lines }

function Trades.Sync.OwnReady()
    return ns.ActiveGuild()
end

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(1)
    for _, sl in ipairs(lines) do
        w:UInt(record.specs[sl] or 0)
    end
    writer:Str(w:Result())
end

function Pack.ReadRecord(reader)
    local r = reader:Sub(reader:UInt())
    local guid = r:Str(40)
    local record = { n = r:Str(48), t = r:UInt(), av = r:UInt(), rl = r:Str(48), specs = {} }
    if record.n == "" then record.n = nil end
    if record.rl == "" then record.rl = nil end
    if r:Byte() ~= 1 then error("unknown profession record", 0) end
    for _, sl in ipairs(lines) do
        local id = r:UInt()
        if id ~= 0 then
            if not branches[sl][id] then error("invalid profession branch", 0) end
            record.specs[sl] = id
        end
    end
    return guid, record
end

function Data.CleanRecord(record, now)
    local clean = Data.CleanBase(record, now)
    if not clean or type(record.specs) ~= "table" then return end
    clean.specs = {}
    for _, sl in ipairs(lines) do
        local id = record.specs[sl]
        if branches[sl][id] then clean.specs[sl] = id end
    end
    return clean
end

function Data.Stats(record)
    local count = 0
    for _ in pairs(record.specs) do count = count + 1 end
    return count
end

function Data.NewOwnRecord()
    return { t = 0, specs = {} }
end

function Trades.Name(guid, sl)
    if not branches[sl] then return end
    local guild = Data.CurrentGuild()
    local record = guild and guild.members[guid]
    return record and branches[sl][record.specs[sl]]
end

-- A missing or restricted spellbook is inconclusive. A fully read book with
-- no matching passives returns false. A master can also know Weaponsmith.
local function Learned(sl)
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown
    if not known then return end
    local found = false
    for id in pairs(branches[sl]) do
        local learned = Lib.Plain(ns.Try(known, id))
        if type(learned) ~= "boolean" then return end
        if learned then
            if not found or found == WEAPONSMITH and masters[id] then
                found = id
            elseif id ~= WEAPONSMITH or not masters[found] then
                return -- conflicting branches during a change
            end
        end
    end
    return found
end

local pending = {}
local function Scan()
    local record = ns.MyRecord()
    if record then Trades.Refresh(record.pr) end
end

local function Resolve(sl, old)
    local learned = Learned(sl)
    if learned == nil then
        pending[sl] = nil
        return old
    end
    -- SPELLS_CHANGED can briefly report a passive as missing. Confirm a
    -- loss (also a master falling back to Weaponsmith) on a later sample.
    if old and (not learned or learned == WEAPONSMITH and masters[old]) then
        local check = pending[sl]
        if not check or check.id ~= learned then
            pending[sl] = { id = learned, after = GetTime() + 2 }
            ns.Debounce("ConfirmTradeLoss", 2.1, Scan)
            return old
        end
        if GetTime() < check.after then return old end
    end
    pending[sl] = nil
    return learned or nil
end

local hasBranchProfession = false
function Trades.Refresh(professions)
    if not professions or not ns.ActiveGuild() then return end
    local record = Data.GetOwnRecord(true)
    if not record then return end
    local present = {}
    for _, prof in ipairs(professions) do
        if branches[prof.sl] then present[prof.sl] = true end
    end
    hasBranchProfession = next(present) ~= nil
    local changed = false
    for _, sl in ipairs(lines) do
        local id
        if present[sl] then
            id = Resolve(sl, record.specs[sl])
        else
            pending[sl] = nil
        end
        if id ~= record.specs[sl] then
            record.specs[sl] = id
            changed = true
        end
    end
    -- Leave new, unspecialized characters at t=0. A later empty record
    -- must be shared to clear a branch on other members' clients.
    if changed then Data.TouchOwn(record) end
end

ns.OnGameEvent("SPELLS_CHANGED", function()
    if ns.ready and hasBranchProfession then ns.Debounce("TradeSpells", 1, Scan, 4) end
end)
ns.On("LeftHome", function()
    wipe(pending)
    hasBranchProfession = false
end)
