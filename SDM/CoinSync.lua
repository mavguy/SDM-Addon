-- CoinSync.lua: a full officer ledger may exceed one LibGuildSync message
-- even after compression. Keep ordinary messages and saved records unchanged.
-- New clients reassemble oversized updates before normal validation and merge.
local _, ns = ...
local F = ns.F
local Pack, Sync = F.Pack, F.Sync
local UPDATE, RECORDS, PART = string.byte("URL", 1, 3)
local SIZE, MAX_PARTS = 2048, 96 -- covers 500 entries with maximum-length fields
local transfers, cleanup = {}, nil
local status = { pending = 0, failures = 0, split = 0 }
ns.Coins.syncStatus = status

local function Expire()
    local now = GetTime()
    for key, transfer in pairs(transfers) do
        if now - transfer.last > 120 then transfers[key] = nil end
    end
    if not next(transfers) and cleanup then
        cleanup:Cancel()
        cleanup = nil
    end
end

ns.On("LeftHome", function()
    wipe(transfers)
    Expire()
end)

Sync.handlers[PART] = function(reader, sender, guildKey, protocol)
    local hash, session = reader:UInt(), reader:UInt()
    local index, count = reader:Byte(), reader:Byte()
    if session > 65535 or count < 2 or count > MAX_PARTS or index < 1 or index > count then return end
    local data = reader:Str(SIZE)
    if not reader:AtEnd() or #data == 0 or (index < count and #data ~= SIZE) then return end

    local key = sender .. ":" .. session .. ":" .. hash
    local transfer = transfers[key]
    if not transfer then
        local total, fromSender = 0, 0
        for _, other in pairs(transfers) do
            total = total + 1
            if other.sender == sender then fromSender = fromSender + 1 end
        end
        if total >= 24 or fromSender >= 3 then return end
        transfer = { sender = sender, count = count, got = 0, parts = {} }
        transfers[key] = transfer
        if not cleanup then cleanup = C_Timer.NewTicker(30, Expire) end
    end
    if count ~= transfer.count or transfer.parts[index] then return end
    transfer.parts[index], transfer.last = data, GetTime()
    transfer.got = transfer.got + 1
    if transfer.got < count then
        if session > 0 then
            -- An empty records batch keeps an existing whisper session alive
            -- while a throttled transfer takes longer than its idle timeout.
            local ping = Pack.Writer()
            ping:UInt(session)
            Sync.handlers[RECORDS](Pack.Reader(ping:Result()), sender, guildKey, protocol)
        end
        return
    end

    transfers[key] = nil
    local raw = table.concat(transfer.parts)
    if Pack.Hash(raw) ~= hash then return end
    local inner = Pack.Reader(raw)
    local kind = inner:Byte()
    if kind ~= (session > 0 and RECORDS or UPDATE) or inner:UInt() ~= Pack.Hash(guildKey) then return end
    if session > 0 and inner:UInt() ~= session then return end
    -- Recheck owner, sender, session and all record fields using the usual handlers.
    F.Comm.handler(raw, sender, session > 0 and "WHISPER" or "GUILD", protocol)
end

-- Called only for coin updates and record batches. Track completion of the
-- logical send, so a dropped part cannot mark an incomplete ledger as sent.
function ns.Coins.SendLedger(send, raw, channel, target, lane, done)
    local kind = raw:byte(1)
    if kind ~= UPDATE and kind ~= RECORDS then return send(raw, channel, target, lane, done) end
    status.pending = status.pending + 1
    local function Finish(sent)
        status.pending = status.pending - 1
        if not sent then
            status.failures = status.failures + 1
            if kind == UPDATE then F.Data.OwnState().sentFP = nil end
        end
        if done then done(sent) end
    end
    if send(raw, channel, target, lane, Finish) then return true end

    local count = math.ceil(#raw / SIZE)
    if count < 2 or count > MAX_PARTS then
        -- A false return leaves the caller responsible for its callback.
        done = nil
        Finish(false)
        return false
    end
    local session = 0
    if kind == RECORDS then
        local reader = Pack.Reader(raw)
        reader:Byte()
        reader:UInt()
        session = reader:UInt()
    end
    status.split = status.split + 1
    local hash, remaining, ok = Pack.Hash(raw), count, true
    local function PartDone(sent)
        remaining, ok = remaining - 1, ok and sent
        if remaining == 0 then Finish(ok) end
    end
    for i = 1, count do
        local writer = Sync.Begin(PART)
        writer:UInt(hash)
        writer:UInt(session)
        writer:Byte(i)
        writer:Byte(count)
        writer:Str(raw:sub((i - 1) * SIZE + 1, i * SIZE))
        if not send(writer:Result(), channel, target, lane, PartDone) then PartDone(false) end
    end
    return true
end
