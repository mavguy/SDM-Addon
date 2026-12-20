-- KegGuild.lua. The lobby, invitations and turns are transient. Only the
-- character's daily W/L totals are saved or shared via guild record sync.
local addon, ns = ...
local Lib, K, M = LibGuildSync, ns.Keg, ns.KegMatch
local KW = { ADDON_NAME=addon, match=M.new() }
ns.KW=KW
Lib.Attach(KW, {
    title="SDM Keg Wars", tag="SDMKeg", prefix="SDMKeg", trialPrefix="SDMKegDev",
    trial=false, protocol="1", savedVariable="SDMKegDB",
})

local Pack, Data = KW.Pack, KW.Data
local DAYS, LIMIT = 31, 65535
Pack.LIMITS={text=48,list=DAYS}
KW.Sync.QUICK_KINDS.K=true
function KW.Sync.OwnReady()
    return ns.ActiveGuild()
end
function Pack.WriteRecord(writer,guid,record)
    local w=Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(1)
    local days=record.days or {}
    w:Byte(#days)
    for _,row in ipairs(days) do
        w:UInt(row.d)
        w:UInt(row.w)
        w:UInt(row.l)
    end
    writer:Str(w:Result())
end
function Pack.ReadRecord(reader)
    local r=reader:Sub(reader:UInt())
    local guid=r:Str(40)
    local record={n=r:Str(48),t=r:UInt(),av=r:UInt(),rl=r:Str(48),days={}}
    if record.n=="" then record.n=nil end
    if record.rl=="" then record.rl=nil end
    if r:Byte()~=1 then error("unknown duel record",0) end
    local count=r:Byte()
    if count>DAYS then error("too many duel days",0) end
    for i=1,count do
        record.days[i]={d=r:UInt(),w=r:UInt(),l=r:UInt()}
    end
    return guid,record
end

local function newer(a,b) return a.d>b.d end
function Data.CleanRecord(record,now)
    local r=Data.CleanBase(record,now)
    if not r then return end
    local seen={}
    local latest=math.floor(r.t/ns.DAY)+1 -- allow the realm's offset at the time of play
    r.days={}
    for i,v in ipairs(type(record.days)=="table" and record.days or {}) do
        if i>DAYS then break end
        if type(v)=="table" and Lib.IsCount(v.d,latest) and v.d>=10000 and not seen[v.d]
                and Lib.IsCount(v.w,LIMIT) and Lib.IsCount(v.l,LIMIT) and v.w+v.l>0 then
            r.days[#r.days+1]={d=v.d,w=v.w,l=v.l}
            seen[v.d]=true
        end
    end
    table.sort(r.days,newer)
    return r
end
Data.STATS=1
function Data.Stats(r) return #(r.days or {}) end
function Data.NewOwnRecord() return {t=0,days={}} end
function Data.AdoptOwn(own,r)
    if #(own.days or {})==0 and #(r.days or {})>0 then
        own.days=r.days
        return true
    end
    return false
end

local function recordResult(won,at)
    local r=Data.GetOwnRecord(true)
    if not r then return end
    local day=ns.Daily.Today(at)
    local today={d=day,w=0,l=0}
    local days={today}
    for _,v in ipairs(r.days or {}) do
        if v.d==day then
            today.w,today.l=v.w,v.l
        elseif v.d<day and v.d>day-DAYS then
            days[#days+1]=v
        end
    end
    local field=won and "w" or "l"
    today[field]=math.min(LIMIT,today[field]+1)
    r.days=days
    Data.TouchOwn(r,"K")
end
function KW.Board(period)
    local day=ns.Daily.Today()
    local first=ns.Games.PeriodStart(period,day)
    local guild,members=Data.CurrentGuild(),ns.Members()
    local rows,byMain={},{}
    for guid,r in pairs(guild and guild.members or {}) do
        if members[guid] then
            local main=ns.MainOf(guid)
            for _,v in ipairs(r.days or {}) do
                if v.d>=first and v.d<=day then
                    local row=byMain[main]
                    if not row then
                        row={guid=main,name=ns.NameOf(main),w=0,l=0}
                        rows[#rows+1],byMain[main]=row,row
                    end
                    row.w,row.l=row.w+v.w,row.l+v.l
                end
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.w~=b.w then return a.w>b.w end
        if a.l~=b.l then return a.l<b.l end
        if a.name~=b.name then return a.name<b.name end
        return a.guid<b.guid
    end)
    return rows
end

-- A live reply, not a saved profile, enables Challenge. Older versions
-- seen on SDM channels this session can appear as SDM only.
local TYPE=string.byte("K")
local POLL, TTL=30,65
local seen, watchers, lastInvite={}, {}, {}
local clock, lastPoll, lastBusy
local function rival(guid)
    return guid and guid~=ns.playerGUID and ns.Members()[guid] and ns.Roster.IsOnline(guid)
        and not ns.SameMain(guid,ns.playerGUID)
end
function KW.Available()
    return ns.ActiveGuild() and not InCombatLockdown() and not KW.Comm.IsPaused()
        and not ns.Try(C_ChatInfo.InChatMessagingLockdown)
end
local function busy()
    return KW.practice~=nil or KW.match.phase~="idle" or not KW.Available()
end
local function send(text,guid)
    if not ns.ActiveGuild() or (guid and not rival(guid)) then return end
    local w=KW.Sync.Begin(TYPE)
    -- Address the recipient inside the frame as well as in the whisper.
    w:Str(guid or "")
    w:Str(text)
    return KW.Comm.Send(w:Result(),guid and "WHISPER" or "GUILD",
        guid and ns.Roster.NameOf(guid) or nil,"control")
end
local function presence(guid)
    send(busy() and "P1" or "P0",guid)
end
local function announce()
    local now,blocked=Lib.Now(),busy()
    if lastBusy==blocked then return end
    lastBusy=blocked
    for guid,when in pairs(watchers) do
        if now-when<TTL and rival(guid) then presence(guid) else watchers[guid]=nil end
    end
end
function KW.Poll()
    local now=Lib.Now()
    if not busy() and (not lastPoll or now-lastPoll>=POLL) then
        if send("?") then lastPoll=now end
    end
end
function KW.Online()
    local now,rows=Lib.Now(),{}
    for guid,info in pairs(seen) do
        if rival(guid) then
            local ready=info.at and now-info.at<TTL
            local rank=ready and (info.busy and 2 or 1) or 3
            rows[#rows+1]={guid=guid,name=ns.NameOf(guid),rank=rank}
        end
    end
    table.sort(rows,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.name<b.name
    end)
    return rows
end
local function changed(e)
    ns.Fire("KegChanged",e)
end
local function drive(op,peer,a,b,c)
    local m=KW.match
    local e=M.apply(m,op,Lib.Now(),peer,a,b,c)
    for _,msg in ipairs(e.sent) do send(msg.text,msg.to) end
    if e.result and ns.ActiveGuild() then recordResult(e.result.won,e.result.at) end
    if M.busy(m) and not clock then
        clock=C_Timer.NewTicker(1,function() KW.Tick() end)
    elseif not M.busy(m) and clock then
        clock:Cancel()
        clock=nil
    end
    if e.changed then
        announce()
        changed(e)
    end
    return e
end
local function randomID()
    return math.random(1,32000)*32000+math.random(1,32000)
end
function KW.Challenge(guid)
    local info=seen[guid]
    if busy() or not rival(guid) or not info or not info.at or Lib.Now()-info.at>=TTL or info.busy then return end
    return drive("invite",guid,randomID())
end
function KW.Accept()
    local m=KW.match
    if m.phase=="incoming" and KW.Available() and rival(m.peer) then return drive("accept") end
end
function KW.Shoot(angle,power,kind)
    if KW.Available() and not KW.practice and rival(KW.match.peer) then
        return drive("shoot",nil,angle,power,kind)
    end
end
function KW.Leave()
    KW.practice=nil
    return drive("leave")
end
function KW.Practice()
    if not KW.Available() or KW.match.phase~="idle" then return end
    KW.match.status=nil
    KW.practice=K.new(randomID())
    announce()
    changed()
end
function KW.Tick()
    if not ns.ActiveGuild() then return end
    local m=KW.match
    if not M.busy(m) then return end
    if not rival(m.peer) then drive("offline") return end
    if KW.Available() or (m.deadline and Lib.Now()>=m.deadline) then
        local e=drive("tick")
        if not e.changed then ns.Fire("KegClock") end
    end
end

KW.Sync.handlers[TYPE]=function(reader,sender)
    if not ns.ActiveGuild() then return end
    local guid=ns.Roster.GUIDOfSender(sender)
    if not rival(guid) then return end
    local target,text=reader:Str(40),reader:Str(68)
    if not reader:AtEnd() then return end
    local now=Lib.Now()
    if text=="?" and target=="" then
        if watchers[guid] and now-watchers[guid]<5 then return end
        watchers[guid]=now
        presence(guid)
    elseif target~=ns.playerGUID then
        return
    elseif text=="P0" or text=="P1" then
        seen[guid]={at=now,busy=text=="P1"}
        ns.Debounce("KegPresence",.15,changed,1)
    elseif text:sub(1,2)=="I:" then
        -- Duplicate requests are already tracked by the protocol. Rate-limit
        -- new popups from a single sender independently of packet retries.
        local last=lastInvite[guid]
        local block=KW.practice~=nil or not KW.Available() or (last and now-last<8)
        local e=drive("receive",guid,text,randomID(),block)
        if e.changed and KW.match.phase=="incoming" then lastInvite[guid]=now end
    else
        drive("receive",guid,text)
    end
end

ns.OnGameEvent("CHAT_MSG_ADDON",function(prefix,_,_,sender)
    prefix=Lib.Plain(prefix)
    if prefix~="SDMGuild" and prefix~="SDMGames" then return end
    local guid=ns.Roster.GUIDOfSender(Lib.Plain(sender))
    if guid and guid~=ns.playerGUID and not seen[guid] and ns.Roster.IsOnline(guid) then
        seen[guid]={}
    end
end)
KW.On("TargetOffline",function(target)
    local guid=ns.Roster.GUIDOfSender(target)
    if guid then
        seen[guid]=nil
        if guid==KW.match.peer and M.busy(KW.match) then drive("offline") else changed() end
    end
end)
KW.On("DataChanged",function() ns.Debounce("KegBoard",.15,changed,1) end)
ns.On("RosterUpdated",function()
    if not ns.ActiveGuild() then return end
    for guid in pairs(seen) do if not rival(guid) then seen[guid]=nil end end
    if M.busy(KW.match) and not rival(KW.match.peer) then drive("offline") end
end)
local function combat()
    if ns.ActiveGuild() then
        announce()
        KW.Tick()
        changed()
    end
end
ns.OnGameEvent("PLAYER_REGEN_DISABLED",combat)
ns.OnGameEvent("PLAYER_REGEN_ENABLED",combat)
ns.On("LeftHome",function()
    if clock then clock:Cancel() clock=nil end
    wipe(seen)
    wipe(watchers)
    wipe(lastInvite)
    KW.match,KW.practice,lastPoll,lastBusy=M.new(),nil,nil,nil
    changed()
end)
