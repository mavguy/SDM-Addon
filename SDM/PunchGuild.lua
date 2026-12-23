-- PunchGuild.lua. Only the starts, durations and error counts go on the wire.
-- Keep the existing game records readable by older clients.
local addon, ns = ...
local P, Lib = ns.Punch, LibGuildSync
Lib.Attach(P, {
    title="SDM Monkey Punching", tag="SDMPunch", prefix="SDMPunch", trialPrefix="SDMPunchDev",
    trial=false, protocol="1", savedVariable="SDMPunchDB",
})
local Pack, Data = P.Pack, P.Data
P.DAYS = 31
local MAX = P.DAYS * P.LIMIT
Pack.LIMITS = { text=48, list=MAX }
P.Sync.QUICK_KINDS.R = true
P.Sync.OwnReady = ns.ActiveGuild

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(1)
    local runs = record.runs or {}
    w:Byte(#runs)
    for _, v in ipairs(runs) do
        w:UInt(v.d)
        w:UInt(v.t - (v.d - 1) * ns.DAY)
        w:UInt(v.ms)
        w:UInt(v.e)
    end
    writer:Str(w:Result())
end

function Pack.ReadRecord(reader)
    local r = reader:Sub(reader:UInt())
    local guid = r:Str(40)
    local record = { n=r:Str(48), t=r:UInt(), av=r:UInt(), rl=r:Str(48), runs={} }
    if record.n == "" then record.n = nil end
    if record.rl == "" then record.rl = nil end
    if r:Byte() ~= 1 then error("unknown race record", 0) end
    local count = r:Byte()
    if count > MAX then error("too many races", 0) end
    for i = 1, count do
        local d = r:UInt()
        record.runs[i] = { d=d, t=(d-1)*ns.DAY+r:UInt(), ms=r:UInt(), e=r:UInt() }
    end
    if not r:AtEnd() then error("trailing race data", 0) end
    return guid, record
end

local function earlier(a, b)
    if a.d ~= b.d then return a.d < b.d end
    return a.t < b.t
end

-- A character can start once per server second. Count starts, even when
-- unfinished. Retain the earliest three for an oversubscribed day.
local function trim(runs, day)
    local result, seen, counts = {}, {}, {}
    table.sort(runs, earlier)
    for _, v in ipairs(runs) do
        if v.d <= day and v.d > day - P.DAYS and not seen[v.t] and (counts[v.d] or 0) < P.LIMIT then
            result[#result+1] = v
            seen[v.t], counts[v.d] = true, (counts[v.d] or 0)+1
        end
    end
    return result
end

-- The newest realm day in a record, without asking for the realm's clock.
-- It isn't known yet when the saved records load.
local function newest(t, runs)
    local day = math.floor(t / ns.DAY) - 1
    for _, v in ipairs(runs) do day = math.max(day, v.d) end
    return day
end

function Data.CleanRecord(record, now)
    local r = Data.CleanBase(record, now)
    if not r then return end
    local runs, latest = {}, math.floor(r.t / ns.DAY) + 1
    for i, v in ipairs(type(record.runs) == "table" and record.runs or {}) do
        if i > MAX then break end
        if type(v) == "table" and Lib.IsCount(v.d, latest) and v.d >= 10000
                and Lib.IsCount(v.t, r.t) and v.t >= Lib.MIN_TIME
                and Lib.IsCount(v.ms, P.MAX_MS) and (v.ms == 0 or v.ms >= P.MIN_MS)
                and Lib.IsCount(v.e, P.MAX_ERRORS) and (v.ms > 0 or v.e == 0)
                and math.floor(v.ms/1000) <= r.t - v.t + 1 then
            -- The date must fit some realm clock, from UTC-12 to UTC+14.
            local since = v.t - v.d * ns.DAY
            if since >= -14*3600 and since + math.floor(v.ms/1000) < ns.DAY+12*3600 then
                runs[#runs+1] = { d=v.d, t=v.t, ms=v.ms, e=v.e }
            end
        end
    end
    r.runs = trim(runs, newest(r.t, runs))
    return r
end

Data.STATS = 2
function Data.Stats(record)
    local runs, finished = record.runs or {}, 0
    for _, v in ipairs(runs) do if v.ms > 0 then finished = finished+1 end end
    return #runs, finished
end

function Data.NewOwnRecord() return { t=0, runs={} } end

-- A relog or a partial restore must not erase a spent attempt. Keep completed
-- results when the only other copy is the matching start marker.
function Data.CarryMissing(kept, other)
    local byTime, merged = {}, {}
    local function add(v)
        local old = byTime[v.t]
        if not old or (old.ms == 0 and v.ms > 0) then byTime[v.t] = v end
    end
    for _, v in ipairs(kept.runs) do add(v) end
    for _, v in ipairs(other.runs) do add(v) end
    for _, v in pairs(byTime) do merged[#merged+1] = v end
    local runs = trim(merged, newest(math.max(kept.t, other.t), merged))
    for i = 1, math.max(#runs, #kept.runs) do
        if runs[i] ~= kept.runs[i] then
            kept.runs = runs
            kept.t = math.max(kept.t, other.t)
            return true
        end
    end
    return false
end
Data.AdoptOwn = Data.CarryMissing

function P.WriteStart(day)
    local record = Data.GetOwnRecord(true)
    if not record then return end
    local now = Lib.Now()
    local runs = trim(record.runs, day)
    if runs[#runs] and runs[#runs].t >= now then return end
    runs[#runs+1] = { d=day, t=now, ms=0, e=0 }
    record.runs = runs
    Data.TouchOwn(record, "R")
    P.Sync.BroadcastOwn()
    return now
end

function P.WriteFinish(race)
    local record = Data.GetOwnRecord()
    for _, v in ipairs(record and record.runs or {}) do
        if v.d == race.day and v.t == race.stamp and v.ms == 0 then
            v.ms, v.e = race.ms, race.errors
            Data.TouchOwn(record, "R")
            P.Sync.BroadcastOwn()
            return true
        end
    end
end
