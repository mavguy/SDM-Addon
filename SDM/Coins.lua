-- Coins.lua: Monkey Coins, SDM's own currency (called Flea Points until
-- 0.5.6). Members+ earn them on their main (alts share their main's coins);
-- they are spent at Monkey Coin raids (coming soon).
--
-- The ledger travels on its own LibGuildSync channel (ns.F). Each member's
-- ledger record holds the entries they wrote: { e = { entry, ... } }, an
-- entry being
--   id  unique: "R:<recruit GUID>", "A:<author GUID>:<time>:<n>", "V:<id>"
--   k   kind: 1 recruit reward, 2 officer adjustment, 3 boss kill (coming
--       soon), 4 Monkey Coin raid spend (coming soon), 5 reversal of another entry
--   m   the character who earns (or loses) the coins; they count for its main
--   a   amount (negative to take coins away)
--   t   when; au author (another officer's, for a mirrored copy)
--   r   reason; x the entry a reversal voids; j a recruit's join time
--
-- Entries are only ever added. An entry counts once however many records
-- hold it, and only when its rules hold for the reader:
--   recruit reward: written by a Member+ (the inviter's own client or an
--     officer's), at least 7 days after the join, once per recruited
--     character; alts don't count (a recruit linked as anyone's alt, even
--     later, earns nothing);
--   adjustment and reversal: written by an officer, or held by one. Officers'
--     clients copy each other's adjustments into their own ledger, so coins
--     survive an officer leaving or being demoted.
local _, ns = ...
local Lib = LibGuildSync
local F = ns.F
local Pack, Data = F.Pack, F.Data

local Coins = {}
ns.Coins = Coins

Coins.KIND = { recruit = 1, adjust = 2, boss = 3, spend = 4, reversal = 5 }
local K = Coins.KIND
Coins.RECRUIT_COINS = 5
Coins.RECRUIT_DAYS = 7
Coins.REJOIN_DAYS = 90
Coins.MAX_ENTRIES = 500

local LIM = { id = 80, guid = 40, reason = 80 }
Pack.LIMITS = { text = 80, list = 10 }
F.Sync.QUICK_KINDS.E = true

-- Records ------------------------------------------------------------------------------

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    local entries = record.e or {}
    w:UInt(#entries)
    for _, entry in ipairs(entries) do
        local body = Pack.Writer()
        body:Str(entry.id)
        body:Byte(entry.k)
        body:Str(entry.m)
        body:Int(entry.a)
        body:UInt(entry.t)
        body:Str(entry.au or "")
        body:Str(entry.r or "")
        body:Str(entry.x or "")
        body:UInt(entry.j or 0)
        w:Str(body:Result())
    end
    writer:Str(w:Result())
end

function Pack.ReadRecord(reader)
    reader = reader:Sub(reader:UInt())
    local guid = reader:Str(LIM.guid)
    local record = { n = reader:Str(48), t = reader:UInt(), av = reader:UInt(), rl = reader:Str() }
    if record.n == "" then
        record.n = nil
    end
    if record.rl == "" then
        record.rl = nil
    end
    local count = reader:UInt()
    if count > Coins.MAX_ENTRIES then
        error("too many entries", 0)
    end
    record.e = {}
    for i = 1, count do
        local body = reader:Sub(reader:UInt())
        local entry = { id = body:Str(LIM.id), k = body:Byte(), m = body:Str(LIM.guid), a = body:Int(), t = body:UInt() }
        entry.au = body:Str(LIM.guid)
        entry.r = body:Str(LIM.reason)
        entry.x = body:Str(LIM.id)
        entry.j = body:UInt()
        for _, key in ipairs({ "au", "r", "x" }) do
            if entry[key] == "" then
                entry[key] = nil
            end
        end
        if entry.j == 0 then
            entry.j = nil
        end
        record.e[i] = entry
    end
    return guid, record
end

local function IsGUID(value)
    return type(value) == "string" and #value <= LIM.guid and (Lib.IsGUID(value) or value:match("^Player%-%d+%-%x+$") ~= nil)
end

local function CleanEntry(entry, now)
    if type(entry) ~= "table" then
        return nil
    end
    local id, k, m, a, t = entry.id, entry.k, entry.m, entry.a, entry.t
    if type(id) ~= "string" or id == "" or #id > LIM.id then
        return nil
    end
    if type(k) ~= "number" or k < 1 or k > 5 or k ~= math.floor(k) then
        return nil
    end
    if not IsGUID(m) or type(a) ~= "number" or a ~= math.floor(a) or math.abs(a) > 100000 then
        return nil
    end
    if type(t) ~= "number" or t < Lib.MIN_TIME or (now and t > now + 300) then
        return nil
    end
    local clean = { id = id, k = k, m = m, a = a, t = math.floor(t) }
    if entry.au ~= nil then
        if not IsGUID(entry.au) then
            return nil
        end
        clean.au = entry.au
    end
    clean.r = type(entry.r) == "string" and entry.r ~= "" and ns.Clip(entry.r, LIM.reason) or nil
    clean.x = type(entry.x) == "string" and entry.x ~= "" and #entry.x <= LIM.id and entry.x or nil
    clean.j = type(entry.j) == "number" and entry.j > 0 and math.floor(entry.j) or nil
    return clean
end

function Data.CleanRecord(record, now)
    local clean = Data.CleanBase(record, now)
    if not clean then
        return nil
    end
    clean.e = {}
    local seen = {}
    for _, entry in ipairs(type(record.e) == "table" and record.e or {}) do
        local good = CleanEntry(entry, now)
        if good and not seen[good.id] and #clean.e < Coins.MAX_ENTRIES then
            seen[good.id] = true
            clean.e[#clean.e + 1] = good
        end
    end
    return clean
end

Data.STATS = 1
function Data.Stats(record)
    return #(record.e or {})
end

function Data.NewOwnRecord()
    return { t = 0, e = {} }
end

-- Our ledger from someone else's copy (a reinstall): keep every entry.
function Data.AdoptOwn(own, record)
    local have, took = {}, false
    own.e = own.e or {}
    for _, entry in ipairs(own.e) do
        have[entry.id] = true
    end
    for _, entry in ipairs(record.e or {}) do
        if not have[entry.id] and #own.e < Coins.MAX_ENTRIES then
            own.e[#own.e + 1] = entry
            have[entry.id] = true
            took = true
        end
    end
    return took
end

function F.Sync.OwnReady()
    return ns.ready == true and not ns.outside
end

-- Reading the ledger -------------------------------------------------------------------------

local function LedgerRecords()
    local guild = Data.CurrentGuild()
    return guild and guild.members or {}
end

-- Builds the ledger: { entries = { [id] = entry with .holders }, valid =
-- { [id] = true }, voided = { [id] = reversal }, balances = { [main GUID] =
-- coins }, history = { [main GUID] = { entries newest first } } }.
local cache

function Coins.Invalidate()
    cache = nil
end

local function AuthorOf(entry, holder)
    return entry.au or holder
end

local function RecruitValid(entry, author)
    if not (ns.IsMemberPlus(author) or ns.IsOfficer(author)) then
        return false
    end
    local recruit = entry.id:match("^R:(.+)$")
    if not recruit or not entry.j then
        return false
    end
    if entry.t - entry.j < (Coins.RECRUIT_DAYS * ns.DAY) - 3600 then
        return false
    end
    if entry.a ~= Coins.RECRUIT_COINS then
        return false
    end
    if recruit == entry.m or ns.SameMain(recruit, entry.m) then
        return false
    end
    -- alts don't count: the recruit must be a main, and not in an alt rank
    if ns.Members()[recruit] and not ns.IsMain(recruit) then
        return false
    end
    return true
end

function Coins.Build()
    if cache then
        return cache
    end
    local entries, holders = {}, {}
    for holder, record in pairs(LedgerRecords()) do
        for _, entry in ipairs(record.e or {}) do
            local kept = entries[entry.id]
            if not kept or entry.t < kept.t then
                entries[entry.id] = entry
            end
            holders[entry.id] = holders[entry.id] or {}
            holders[entry.id][holder] = AuthorOf(entry, holder)
        end
    end

    local valid = {}
    for id, entry in pairs(entries) do
        local ok = false
        for holder, author in pairs(holders[id]) do
            if entry.k == K.recruit then
                -- the copy's own author must qualify
                if author == holder and RecruitValid(entry, author) then
                    ok = true
                end
            elseif entry.k == K.adjust or entry.k == K.reversal then
                if ns.IsOfficer(author) or ns.IsOfficer(holder) then
                    ok = true
                end
            end
            if ok then
                break
            end
        end
        valid[id] = ok or nil
    end

    -- Reversals void their target (a reversal of a reversal restores it).
    local voided = {}
    local reversals = {}
    for id, entry in pairs(entries) do
        if valid[id] and entry.k == K.reversal and entry.x then
            reversals[#reversals + 1] = entry
        end
    end
    table.sort(reversals, function(a, b)
        return a.t < b.t
    end)
    for _, reversal in ipairs(reversals) do
        if not voided[reversal.id] then
            voided[reversal.x] = reversal
        end
    end

    local balances, history = {}, {}
    for id, entry in pairs(entries) do
        if valid[id] then
            local main = ns.MainOf(entry.m) or entry.m
            history[main] = history[main] or {}
            table.insert(history[main], entry)
            if not voided[id] and (entry.k == K.recruit or entry.k == K.adjust) then
                balances[main] = (balances[main] or 0) + entry.a
            end
        end
    end
    for _, list in pairs(history) do
        table.sort(list, function(a, b)
            return a.t > b.t
        end)
    end
    cache = { entries = entries, holders = holders, valid = valid, voided = voided, balances = balances, history = history }
    return cache
end

function Coins.Balance(guid)
    return Coins.Build().balances[ns.MainOf(guid)] or 0
end

-- Build rows once. The tab applies its own filters and ordering.
function Coins.StandingRows()
    local ledger, members = Coins.Build(), ns.Members()
    local list, seen = {}, {}
    for guid in pairs(members) do
        local main = ns.MainOf(guid)
        if not seen[main] and members[main] and ns.IsMain(main) and ns.IsMemberPlus(main) then
            seen[main] = true
            list[#list + 1] = { main = main, name = ns.NameOf(main), coins = ledger.balances[main] or 0 }
        end
    end
    for main, coins in pairs(ledger.balances) do
        if not seen[main] and not members[main] then
            seen[main] = true
            list[#list + 1] = { main = main, name = ns.NameOf(main), coins = coins, gone = true }
        end
    end
    return list
end

-- Members+ mains by balance, highest first. Linked alts count for their main.
function Coins.Standings()
    local list = Coins.StandingRows()
    table.sort(list, function(a, b)
        if a.coins ~= b.coins then
            return a.coins > b.coins
        end
        return a.name < b.name
    end)
    return list
end

-- Characters in an alt rank no officer or owner has linked to a main yet.
function Coins.UnlinkedAlts()
    local list = {}
    for guid in pairs(ns.Members()) do
        if ns.IsAltRank(guid) and ns.MainOf(guid) == guid then
            list[#list + 1] = guid
        end
    end
    table.sort(list, function(a, b)
        return ns.NameOf(a) < ns.NameOf(b)
    end)
    return list
end

function Coins.HasRecruitAward(recruitGUID)
    local ledger = Coins.Build()
    return ledger.valid["R:" .. recruitGUID] == true and not ledger.voided["R:" .. recruitGUID]
end

function Coins.Describe(entry)
    if entry.k == K.recruit then
        local recruit = entry.id:match("^R:(.+)$")
        return ("Recruit stayed a week: %s"):format(recruit and ns.NameOf(recruit) or "?")
    elseif entry.k == K.adjust then
        return entry.r or "Officer adjustment"
    elseif entry.k == K.reversal then
        local target = Coins.Build().entries[entry.x or ""]
        local what = target and Coins.Describe(target) or "an entry"
        if target and target.a ~= 0 then
            what = ("%s%s: %s"):format(target.a > 0 and "+" or "", ns.CoinsText(target.a), what)
        end
        return ("Undone (%s). Reason: %s"):format(what, entry.r or "none given")
    elseif entry.k == K.boss then
        return "Boss kill"
    elseif entry.k == K.spend then
        return "Monkey Coin raid"
    end
    return "?"
end

-- Writing --------------------------------------------------------------------------------------

local function OwnLedger()
    local record = Data.GetOwnRecord(true)
    if record then
        record.e = record.e or {}
    end
    return record
end

-- A completed auction can post the winner's accrued earnings and purchase
-- together. Keep the existing adjustment format so older peers see both.
-- Validate the whole batch against the merged ledger before changing it.
function Coins.RaidRoom()
    local record = OwnLedger()
    return record and math.max(0, Coins.MAX_ENTRIES - #record.e) or 0
end

function Coins.CommitRaid(rows)
    if not ns.ActiveGuild() or not ns.IsOfficer() then return false, "Officer required." end
    local record = OwnLedger()
    if not record then return false, "Ledger unavailable." end
    local ledger, seen, delta, batch = Coins.Build(), {}, {}, {}
    for _, row in ipairs(rows) do
        local id, m, a = row.id, row.m, row.a
        if type(id) ~= "string" or not id:match("^D:[%w:.-]+$") or #id > 64 or seen[id]
                or not IsGUID(m) or not ns.Members()[m] or not ns.IsMain(m) or not ns.IsMemberPlus(m)
                or type(a) ~= "number" or a == 0 or math.abs(a) > 10000 or a ~= math.floor(a)
                or type(row.r) ~= "string" or strtrim(row.r) == "" then
            return false, "Check the receipt and main link."
        end
        seen[id] = true
        local old, reason = ledger.entries[id], ns.Clip(row.r, LIM.reason)
        if old then
            if not ledger.valid[id] or ledger.voided[id] or old.k ~= K.adjust or old.m ~= m
                    or old.a ~= a or old.r ~= reason or Coins.AuthorOf(old) ~= ns.MyGUID() then
                return false, "Conflicting or reversed receipt. Review coin history."
            end
        else
            delta[m] = (delta[m] or 0) + a
            batch[#batch + 1] = {id=id, k=K.adjust, m=m, a=a, r=reason, t=Lib.Now()}
        end
    end
    if #batch == 0 then return true end
    if #batch > Coins.RaidRoom() then return false, "Officer ledger full. Keep this raid for recovery." end
    for main, amount in pairs(delta) do
        if amount < 0 and (ledger.balances[main] or 0) + amount < 0 then
            return false, "Balance changed. Review this purchase."
        end
    end
    for _, entry in ipairs(batch) do record.e[#record.e + 1] = entry end
    Coins.Invalidate()
    Data.TouchOwn(record, "E")
    return true
end

local function Holds(record, id)
    for _, entry in ipairs(record.e) do
        if entry.id == id then
            return true
        end
    end
    return false
end

local function Add(entry)
    local record = OwnLedger()
    if not record or Holds(record, entry.id) then
        return false
    end
    local reserved = ns.DKP and ns.DKP.ReservedSlots and ns.DKP.ReservedSlots() or 0
    if reserved > 0 then
        local id = "D:" .. ns.DKP.run.id .. ":P"
        if entry.k == K.reversal and entry.x and entry.x:sub(1, #id) == id then reserved = reserved - 1 end
        if #record.e + reserved >= Coins.MAX_ENTRIES then return false end
    end
    if #record.e >= Coins.MAX_ENTRIES then
        -- make room: the oldest copy of another officer's entry goes first
        for i, old in ipairs(record.e) do
            if old.au then
                table.remove(record.e, i)
                break
            end
        end
        if #record.e >= Coins.MAX_ENTRIES then
            return false
        end
    end
    table.insert(record.e, entry)
    Coins.Invalidate()
    Data.TouchOwn(record, "E")
    return true
end

local counter = 0
local function NewAdjustID()
    counter = counter + 1
    return ("A:%s:%d:%d"):format(ns.MyGUID(), Lib.Now(), counter)
end

-- An officer adds (or, with a negative amount, removes) coins.
function Coins.Adjust(targetGUID, amount, reason)
    if not ns.IsOfficer() then
        return false, "Only officers can add or remove Monkey Coins."
    end
    amount = tonumber(amount)
    if not amount or amount == 0 or amount ~= math.floor(amount) or math.abs(amount) > 10000 then
        return false, "The amount must be a whole number, like 5 or -3."
    end
    reason = strtrim(reason or "")
    if reason == "" then
        return false, "A reason is required."
    end
    if not targetGUID or not ns.Members()[targetGUID] then
        return false, "That member isn't in the guild roster."
    end
    local main = ns.MainOf(targetGUID)
    local ok = Add({ id = NewAdjustID(), k = K.adjust, m = main, a = amount, t = Lib.Now(), r = ns.Clip(reason, LIM.reason) })
    return ok, ok and nil or "Couldn't add the entry."
end

-- Who wrote an entry (the original author of a mirrored copy).
function Coins.AuthorOf(entry)
    if entry.au then
        return entry.au
    end
    for holder, author in pairs(Coins.Build().holders[entry.id] or {}) do
        if author == holder then
            return holder
        end
    end
end

-- Officers undo an entry. The entry and the undo both stay in the history,
-- with who undid it, when and why.
function Coins.Reverse(id, reason)
    if not ns.IsOfficer() then
        return false, "Only officers can undo entries."
    end
    reason = strtrim(reason or "")
    if reason == "" then
        return false, "A reason is required."
    end
    local ledger = Coins.Build()
    local target = ledger.entries[id]
    if not target or not ledger.valid[id] then
        return false, "That entry isn't in the ledger."
    end
    if ledger.voided[id] then
        return false, "That entry is already undone."
    end
    local ok = Add({ id = "V:" .. id .. ":" .. Lib.Now(), k = K.reversal, m = target.m, a = 0, t = Lib.Now(), x = id, r = ns.Clip(reason or "", LIM.reason) })
    return ok
end

-- A recruit stayed a week: 5 coins to the inviter. Written by the inviter's own
-- client or an officer's (Recruit.lua decides).
function Coins.AwardRecruit(recruitGUID, inviterGUID, joinTime)
    local id = "R:" .. recruitGUID
    local record = OwnLedger()
    if not record or Holds(record, id) then
        return false
    end
    local entry = { id = id, k = K.recruit, m = inviterGUID, a = Coins.RECRUIT_COINS, t = Lib.Now(), j = joinTime }
    if not RecruitValid(entry, ns.MyGUID()) then
        return false
    end
    return Add(entry)
end

-- Officers copy the other officers' adjustments and reversals into their own
-- ledger, so they survive their author leaving or losing the rank.
function Coins.Mirror()
    if not ns.IsOfficer() then
        return
    end
    local record = OwnLedger()
    if not record then
        return
    end
    local ledger = Coins.Build()
    local added = false
    local limit = Coins.MAX_ENTRIES - (ns.DKP and ns.DKP.ReservedSlots and ns.DKP.ReservedSlots() or 0)
    for id, entry in pairs(ledger.entries) do
        if ledger.valid[id] and (entry.k == K.adjust or entry.k == K.reversal) and not Holds(record, id) and #record.e < limit then
            local copy = {}
            for key, value in pairs(entry) do
                copy[key] = value
            end
            copy.au = entry.au or (function()
                for holder, author in pairs(ledger.holders[id]) do
                    if author == holder then
                        return holder
                    end
                end
            end)()
            if copy.au and copy.au ~= ns.playerGUID then
                table.insert(record.e, copy)
                added = true
            end
        end
    end
    if added then
        Coins.Invalidate()
        Data.TouchOwn(record, "E")
    end
end

F.On("DataChanged", function()
    Coins.Invalidate()
    ns.Fire("CoinsChanged")
    ns.Debounce("CoinsMirror", 20, Coins.Mirror)
end)
ns.On("DataChanged", Coins.Invalidate)
ns.On("RosterUpdated", Coins.Invalidate)
