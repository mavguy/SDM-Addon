-- RaidBackup.lua. One other connected SDM officer gets bounded, read-only
-- attendance receipts. No balances, bids or additional ledger writers.
local _, ns = ...
local D, Lib = ns.DKP, LibGuildSync
local N = D.Net
local pending = {}

function D.Copies()
    if not D.db or not ns.IsOfficer() then return {} end
    D.db.copies=D.db.copies or {}
    return D.db.copies
end

-- We have an instance map and difficulty, not a guaranteed lockout ID.
-- Short-range overlaps only prompt a review. Never discard a valid clear.
function D.Recent(r,id,main)
    if r.practice then return false end
    local since=Lib.Now()-12*3600
    for _,other in ipairs(D.History()) do
        local e=other.encounters[id]
        if r.id~=other.id and other.instance==r.instance and e and e.at>=since and e.paid[main] then return true end
    end
    for _,e in ipairs(D.Copies()) do
        if e.run~=r.id and e.instance==r.instance and e.id==id and e.at>=since and e.paid[main] then return true end
    end
    return false
end

local function pack(e)
    local parts={}
    for main,row in pairs(e.paid) do
        local alt=main~=row.guid and row.guid or ""
        parts[#parts+1]=main..":"..alt..":"..row.amount..":"..(row.standby and "S" or "A")
    end
    table.sort(parts)
    return table.concat(parts,",")
end

local function decode(raw)
    local paid,count={},0
    for line in raw:gmatch("[^,]+") do
        local main,alt,n,kind=line:match("^([%w%-]+):([%w%-]*):(%d+):([AS])$")
        if not main or not Lib.IsGUID(main) or #main>40 or paid[main] or count>=100
                or alt~="" and (not Lib.IsGUID(alt) or #alt>40) or not D.Count(tonumber(n),0,200) then return end
        paid[main]={guid=alt~="" and alt or main,amount=tonumber(n),standby=kind=="S"}
        count=count+1
    end
    return paid
end

local function send(r,e,guid)
    local raw=pack(e)
    local size=math.max(1,math.ceil(#raw/172))
    if size>52 then return end
    local code=ns.Pack.Hash(raw)
    local key="journal"..e.id.."."
    N.Whisper(guid,N.Packet("J",r.id,e.id,e.version,size,code,r.instance,e.at,r.name,e.name),key.."header",2,40)
    for i=1,size do
        N.Whisper(guid,N.Packet("K",r.id,e.id,e.version,i,raw:sub((i-1)*172+1,i*172)),key..i,2,40)
    end
    e.holder,e.digest,e.retry=guid,code,Lib.Now()+25
end

function D.BackupTick(now)
    local r=D.run
    if not r or r.practice or r.kills==0 or r.conflict or not ns.IsOfficer() or D.Restricted()
            or now<(r.checkBackup or 0) then return end
    r.checkBackup=now+5
    local needs
    for _,e in pairs(r.encounters) do if not e.ack and (e.retry or 0)<=now then needs=true break end end
    if not needs then return end
    local holder
    for guid,row in pairs(D.Roster()) do
        if guid~=r.host and row.presence~="offline" and ns.IsOfficer(guid) and N.Ready(guid)
                and (not holder or guid<holder) then holder=guid end
    end
    if not holder then return end
    for _,e in pairs(r.encounters) do
        if not e.ack and (e.retry or 0)<=now then send(r,e,holder) end
    end
end

local function save(e)
    local raw=table.concat(e.pieces)
    if ns.Pack.Hash(raw)~=e.digest then return end
    local paid=decode(raw)
    if not paid then return end
    local list=D.Copies()
    for i,old in ipairs(list) do
        if old.host==e.host and old.run==e.run and old.id==e.id then
            if old.version>e.version or old.version==e.version and old.digest~=e.digest then return end
            table.remove(list,i)
            break
        end
    end
    e.paid,e.pieces=paid,nil
    table.insert(list,1,e)
    if #list>100 then table.remove(list) end
    N.Whisper(e.host,N.Packet("Y",e.run,e.id,e.version,e.digest),"journalAck"..e.id,2,30)
    D.Notify()
end

function D.BackupMessage(guid,op,f)
    if not ns.IsOfficer() or not ns.IsOfficer(guid) then return end
    local id,version=tonumber(f[3]),tonumber(f[4])
    if not D.Count(id,1,10000000) or not D.Count(version,1,10000000) then return end
    if op=="Y" then
        local r=D.run
        local e=r and r.id==f[2] and r.encounters[id]
        if e and e.holder==guid and version==e.version and tonumber(f[5])==e.digest then
            e.ack=guid
            D.Notify()
        end
        return
    end
    local v=D.remote
    if not v or v.practice or v.id~=f[2] or v.host~=guid then return end
    if op=="J" then
        local n,digest,at=tonumber(f[5]),tonumber(f[6]),tonumber(f[8])
        if #f~=10 or not D.Count(n,1,52) or not D.Count(digest,0,4294967295)
                or not f[7]:match("^%d+:%d+$") or not D.Count(at,Lib.Now()-86400,Lib.Now()+5) then return end
        if pending.raid~=v then pending={raid=v,count=0} end
        if not pending[id] then
            if pending.count>=100 then return end
            pending.count=pending.count+1
        end
        pending[id]={id=id,version=version,host=guid,run=f[2],instance=f[7],at=at,raid=D.Text(f[9],36),
            name=D.Text(f[10],48),digest=digest,n=n,pieces={},got=0}
    elseif op=="K" then
        local e,i=pending[id],tonumber(f[5])
        if not e or pending.raid~=v or e.version~=version or not D.Count(i,1,e.n)
                or not f[6] or #f[6]>172 or e.pieces[i] then return end
        e.pieces[i],e.got=f[6],e.got+1
        if e.got==e.n then
            pending[id],pending.count=nil,pending.count-1
            save(e)
        end
    end
end

ns.On("LeftHome",function() pending={} end)
