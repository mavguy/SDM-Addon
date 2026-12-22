-- RaidNetwork.lua. One officer writes a raid. The shared view contains
-- item state and prices, never the maxima or names of losing bidders.
local _, ns = ...
local D, Lib = ns.DKP, LibGuildSync
local N, packet = D.Net, D.Net.Packet
local peers, sentItems, expected, requests = {}, {}, {}, {}
local lease, pulse, syncAt = nil,0,0
local ended = {}
local states = {queued=true,reserved=true,open=true,tie=true,review=true,paid=true,
    delivered=true,unclaimed=true,cancelled=true,reversed=true}
local function int(v,low,high)
    v = tonumber(v)
    if D.Count(v,low,high) then return v end
end
local function validKind(k) return k=="MS" or k=="OS" or k=="PASS" end
local function reset()
    N.Clear()
    wipe(peers)
    wipe(sentItems)
    wipe(requests)
    pulse = 0
end

function N.Busy()
    return lease and lease.expires > Lib.Now() and lease.host ~= ns.MyGUID()
end
function N.Ready(guid)
    return guid == ns.MyGUID() or peers[guid] ~= nil
end

local function state(r,limit)
    local a=r.rules
    return packet("S",r.id,r.rev,Lib.Now(),limit and D.Text(r.name,limit) or r.name,a.seconds,a.minimum,a.start,a.kill,a.finish,
        a.standby and a.bench or -1,r.practice and 1 or 0,r.kills,r.paused and 1 or 0,r.current or 0,r.lastItem or 0,#r.loot)
end
local function leaseMessage(r,ended)
    return packet("L",r.id,r.started,Lib.Now(),ended and 0 or 1)
end
local function walletFields(r,guid)
    local item = D.Auction()
    local main = D.Main(guid)
    local p = D.Account(main)
    local b = main and item and item.bids and item.bids[main]
    if b and b.guid ~= guid then b=nil end
    local balance=main and D.Available(guid) or 0
    local e=p and r.encounters[p.lastCredit]
    local receipt=e and e.paid[main]
    local detail=""
    if receipt and not r.practice then
        detail=("%d:%d:%d:%s:%s"):format(e.id,e.at,receipt.amount,receipt.standby and "S" or "A",e.name)
    end
    local fields = packet(balance,p and p.earned-p.posted or 0,
        item and item.index or 0,b and b.seq or 0,b and b.kind or "",b and b.amount or 0,p and p.kills or 0,detail)
    -- Changing auction numbers alone must not fan out 39 redundant
    -- wallet whispers. A fresh query always requests the private bid too.
    return fields, packet(main or "",balance,p and p.earned-p.posted or 0,p and p.kills or 0,p and p.lastCredit or 0)
end

local function wallet(r,guid)
    local fields,snapshot=walletFields(r,guid)
    if peers[guid] ~= snapshot then
        N.Whisper(guid,packet("W",r.id,r.rev,fields),"wallet",1,30)
        peers[guid]=snapshot
    end
end

local function itemFields(item,limit)
    return packet(item.index,item.id,limit and D.Text(item.label,limit) or item.label,item.minimum,
        item.state,item.due or 0,item.price or 0,item.kind or "",item.winner or "",item.second or 0)
end

local function sendItem(r,item,guid,force,combined)
    local i,raw = item.index,itemFields(item)
    if not force and sentItems[i] == raw then return end
    if not guid then sentItems[i] = raw end
    local priority = r.current == i and 0 or 1
    local function emit(msg,key)
        if guid then N.Whisper(guid,msg,key,priority,30) else N.Share(msg,key,priority) end
    end
    if not combined then emit(packet("I",r.id,r.rev,raw),"item"..i) end
    if item.reason or item.rolls then
        local details = item.reason or ""
        if item.rolls then
            local rolls={}
            for _,roll in ipairs(item.rolls) do rolls[#rolls+1]=ns.NameOf(roll.guid).." "..roll.roll end
            details = D.Text(table.concat(rolls," · "),100)
        end
        local raw=packet("R",r.id,r.rev,i,item.by or "",item.recipient or "",details)
        if item.recipientGUID and #raw+1+#item.recipientGUID<=255 then raw=packet(raw,item.recipientGUID) end
        emit(raw,"detail"..i)
    end
end

-- A mixed raid cannot use RAID. Combine the rules, active copy and
-- recipient's own wallet in ONE whisper. Only the addressed guildmate
-- can receive the packet. A guest gets no part of the raid announcements.
local nextMixed=0
local function whisperView(r,roster,regular)
    local now=Lib.Now()
    if regular and now<nextMixed then return end
    nextMixed=now+25
    local focus=r.loot[r.current]
    if not focus then
        for _,item in ipairs(r.loot) do
            if itemFields(item)~=sentItems[item.index] then focus=item break end
        end
    end
    focus=focus or r.loot[r.lastItem] or r.loot[1]
    local base=state(r):sub(3)
    local raw=focus and itemFields(focus) or "-"
    for guid,row in pairs(roster) do
        if guid~=r.host and row.presence~="offline" then
            local fields,snapshot=walletFields(r,guid)
            local message=packet("T",base,raw,fields)
            if #message>255 then
                message=packet("T",state(r,12):sub(3),focus and itemFields(focus,14) or "-",fields)
            end
            if #message>255 then message=message:match("^(.*~)") end
            if N.Whisper(guid,message,"view",0,25) then
                if peers[guid] then peers[guid]=snapshot end
            else
                N.Whisper(guid,state(r),"state",0,25)
                if focus then sendItem(r,focus,guid,true) end
                wallet(r,guid)
            end
        end
    end
    for _,item in ipairs(r.loot) do
        sendItem(r,item,nil,regular and item==focus,item==focus)
    end
end

local function broadcast(r, regular)
    local roster,allGuild=D.Roster()
    if not allGuild then return whisperView(r,roster,regular) end
    N.Share(state(r),"state",0)
    for i,item in ipairs(r.loot) do
        sendItem(r,item,nil,regular and (i==r.current or i==r.lastItem))
    end
    for guid in pairs(peers) do wallet(r,guid) end
end

function N.Change(what)
    local r = D.run
    if what == "end" then
        reset()
        N.Lease(leaseMessage(r,true))
        lease=nil
        return
    end
    if what == "start" then
        reset()
        N.Lease(leaseMessage(r,false))
        pulse=Lib.Now()+10
    end
    if not r.conflict and ns.IsOfficer() and D.InRaid() then broadcast(r,false) end
end

local function query(view,combined)
    view.asked=Lib.Now()
    N.Whisper(view.host,packet("Q",view.id,view.current or 0,combined and "T" or ""),"query",1)
end
local function forget()
    N.Clear()
    D.remote=nil
    D.Notify()
end
local function readState(guid,f,combined)
    if D.run or ended[f[2]] or not ns.IsOfficer(guid) or #f~=17
            or not f[12]:match("^[01]$") or not f[14]:match("^[01]$") then return end
    local now = Lib.Now()
    local rev,stamp = int(f[3],1,10000000),int(f[4],now-35,now+5)
    local secs,min = int(f[6],10,120),int(f[7],1,D.MAX_COINS)
    local start,kill,finish,bench = int(f[8],0,100),int(f[9],0,100),int(f[10],0,100),int(f[11],-1,100)
    local kills,current,latest,count = int(f[13],0,10000),int(f[15],0,100),int(f[16],0,100),int(f[17],0,100)
    if not rev or not stamp or not secs or not min or not start or not kill or not finish or not bench
        or not kills or not current or not latest or not count or current>count or latest>count then return end
    local v = D.remote
    if v and (v.host ~= guid or v.id ~= f[2] or rev < v.rev) then return end
    if N.Busy() and (lease.host ~= guid or lease.id ~= f[2]) then return end
    if not v then
        v={host=guid,id=f[2],loot={},seq=0}
        D.remote=v
        D.Wake()
    end
    v.rev,v.last,v.name,v.kills,v.total = rev,stamp,D.Text(f[5],36),kills,count
    v.waiting=now-stamp>16 or nil
    v.rules = {seconds=secs,minimum=min,start=start,kill=kill,finish=finish,standby=bench>=0,bench=math.max(0,bench)}
    v.paused = f[14]=="1" and "Officer paused" or nil
    v.practice = f[12]=="1"
    if v.current ~= (current>0 and current or nil) then
        v.current=current>0 and current or nil
        v.pending,v.myBid,v.notice,v.seq=nil,nil,nil,0
    end
    v.lastItem = latest>0 and latest or nil
    if not v.asked then query(v,combined) end
    if not combined then D.Notify() end
    return v
end

local function readItem(v,f,combined)
    local rev,i,id = int(f[3],1,10000000),int(f[4],1,100),int(f[5],1,10000000)
    local minimum,due,price,second = int(f[7],1,D.MAX_COINS),int(f[9],0,Lib.Now()+150),int(f[10],0,D.MAX_COINS),int(f[13],0,D.MAX_COINS)
    if #f~=13 or not rev or not i or not id or not minimum or not states[f[8]] or not due or not price or not second then return end
    local sale=f[8]=="paid" or f[8]=="delivered" or f[8]=="reversed"
    if sale~=(price>0) or sale and (price<minimum or second>price) then return end
    if due>0 and f[8]~="open" or not sale and (f[11]~="" or f[12]~="" or second~=0) then return end
    local old = v.loot[i]
    if old and (rev < old.rev or id ~= old.id) then return end
    if price>0 and (not validKind(f[11]) or f[11]=="PASS" or not Lib.IsGUID(f[12])) then return end
    local item = {index=i,id=id,rev=rev,label=D.Text(f[6],44),minimum=minimum,state=f[8],
        due=due>0 and due or nil, price=price>0 and price or nil,kind=f[11],winner=price>0 and f[12] or nil,second=second}
    if old and old.state == item.state then
        item.reason,item.recipient,item.by = old.reason,old.recipient,old.by
        item.recipientGUID = old.recipientGUID
    end
    v.loot[i]=item
    if v.current==i and item.state~="open" then v.pending,v.myBid = nil,nil end
    if item.price and not v.practice then
        local receipt = "D:"..v.id..":P"..i
        v.receipts=v.receipts or {}
        if not v.receipts[i] and (item.state=="paid" or item.state=="delivered")
                and (ns.IsOfficer() or item.winner==ns.MyGUID()) then
            v.receipts[i]=true
            expected[receipt]={id=v.id,index=i,price=price,main=ns.MainOf(item.winner),host=v.host,untilTime=Lib.Now()+300}
        end
    end
    if not combined then D.Notify() end
end

local function readWallet(v,f)
    local rev,balance,earned = int(f[3],1,10000000),int(f[4],-100000000,100000000),int(f[5],0,1000000)
    local index,seq,n,kills = int(f[6],0,100),int(f[7],0,1000000),int(f[9],0,D.MAX_COINS),int(f[10],0,10000)
    if not rev or not balance or not earned or not index or not seq or not n or not kills then return end
    if v.walletRev and rev<v.walletRev then return end
    v.walletRev,v.wallet,v.earned,v.present=rev,balance,earned,kills
    if not v.practice and f[11] and f[11]~="" then D.Personal(v,f[11]) end
    if index==v.current and seq>0 and seq>=v.seq and validKind(f[8]) then
        v.myBid,v.seq,v.pending,v.notice = {kind=f[8],amount=n},seq,nil,nil
    end
    D.Notify()
end

function D.Bid(kind,n)
    local v,item = D.remote,D.Auction()
    if not v or not item or item.state~="open" or not item.due or Lib.Now()>=item.due or v.paused or v.waiting
            or not ns.ActiveGuild() or D.Restricted() then return false,"Wait for an open auction." end
    if v.pending then return false,"Waiting for the officer." end
    if not D.Main(ns.MyGUID()) or not validKind(kind) or not v.wallet then return false,"Check your main and host balance." end
    if kind=="PASS" then n=0
    elseif not D.Count(n,item.minimum,math.min(D.MAX_COINS,v.wallet)) then return false,"Check your balance and minimum." end
    v.seq=v.seq+1
    local raw=packet("B",v.id,item.index,v.seq,kind,n,item.due)
    if not N.Whisper(v.host,raw,"bid",0,3) then return false,"Could not send bid." end
    local allowance = math.max(7,4+math.ceil((Lib.Number(ns.Try(GetNumGroupMembers)) or 0)/5))
    v.pending,v.notice = {raw=raw,at=GetTime(),sent=GetTime(),seq=v.seq,wait=allowance},nil
    D.Notify()
    return true
end

function N.Manage(index,recipient,reason,release)
    local v = D.remote
    if not v or v.waiting or v.paused or not v.loot[index] or not D.CanReserve(ns.MyGUID()) or D.Restricted() then
        return false,"Raid officer or master looter required."
    end
    if not release and (not Lib.IsGUID(recipient) or not D.Recipients()[recipient]) then
        return false,"Choose a guild member in this raid."
    end
    reason=D.Text(reason,42)
    if not release and reason=="" then return false,"Enter a reason for the raid." end
    -- Older previews display the name. Updated hosts only trust the GUID.
    local name=release and "" or D.Text(ns.NameOf(recipient),32)
    local raw=packet("M",v.id,index,release and 1 or 0,name,reason,release and "" or recipient)
    if not N.Whisper(v.host,raw,"manage"..index,0,8) then return false,"Host unavailable." end
    return true
end

local function handleLease(guid,f)
    local now=Lib.Now()
    local started,stamp=int(f[3],now-86400*7,now+5),int(f[4],now-25,now+5)
    if not stamp or not started then return end
    local r,v = D.run,D.remote
    for id,expires in pairs(ended) do if expires<now then ended[id]=nil end end
    if f[5]=="0" then
        ended[f[2]]=now+40
        if lease and lease.id==f[2] and lease.host==guid then lease=nil end
        if v and v.id==f[2] and v.host==guid then forget() end
        if r and r.conflict==f[2] then r.conflict=nil D.Notify() end
        return
    end
    if f[5]~="1" or ended[f[2]] then return end
    local function earlier(at,host)
        return at<started or at==started and host<guid
    end
    if lease and lease.expires>now and lease.host~=guid and earlier(lease.started,lease.host) then return end
    if r and not r.sandbox then
        if earlier(r.started,r.host) then return end
        if r.kills==0 and not r.pull and #r.loot==0 then
            -- Simultaneous starts. Yield only a completely empty journal.
            reset()
            D.db.active,D.run=nil,nil
            D.Notify()
        else
            r.conflict=f[2]
            D.Pause("Another officer is already hosting.")
        end
    end
    lease={host=guid,id=f[2],started=started,expires=now+26}
    if v and (v.id~=lease.id or v.host~=guid) then forget()
    elseif v and D.Roster()[guid] then v.last=math.max(v.last,stamp) end
end

local function reply(r,guid,op,f)
    local now=GetTime()
    if op=="Q" then
        if requests[guid] and now-requests[guid]<1 then return end
        requests[guid]=now
        local seen=peers[guid]
        if f[4]=="T" then
            local _,snapshot=walletFields(r,guid)
            peers[guid]=snapshot
            D.ReplyChanged()
            return
        end
        peers[guid]=true
        wallet(r,guid)
        if not seen or f[3]=="0" then
            for i,item in ipairs(r.loot) do
                if i==r.current or i==r.lastItem or item.state=="queued" or item.state=="reserved" then
                    sendItem(r,item,guid,true)
                end
            end
        elseif r.current then sendItem(r,r.loot[r.current],guid,true) end
        D.ReplyChanged()
    elseif op=="B" then
        local i,seq,n,due=int(f[3],1,100),int(f[4],1,1000000),int(f[6],0,D.MAX_COINS),int(f[7],1,Lib.Now()+150)
        local item = D.Auction()
        if not i or not seq or not n or not due or not validKind(f[5]) or not item or item.due~=due then return end
        local ok,err=D.AcceptBid(guid,i,seq,f[5],n)
        N.Whisper(guid,packet("A",r.id,i,seq,f[5],n,ok and 1 or 0,D.Text(err,64)),"ack"..i.."."..seq,-1,15)
    elseif op=="M" then
        local i=int(f[3],1,100)
        if i and (f[4]=="1" or f[4]=="0") then
            local ok,err=D.Manage(guid,i,f[7],f[6],f[4]=="1")
            if not ok then N.Whisper(guid,packet("F",r.id,D.Text(err,60)),"error",1,10) end
        end
    end
end

local function verifyReceipt(guid,f)
    if not D.db then return end
    local r=D.run
    if not r or r.id~=f[2] then
        r=nil
        for _,run in ipairs(D.db.history) do if run.id==f[2] then r=run break end end
    end
    local item=r and r.loot[int(f[3],1,100)]
    if item and item.receipt and item.price==tonumber(f[4]) and item.main==f[5] and not item.synced then
        item.synced=guid
        D.Notify()
    end
end

function N.Receive(guid,op,f)
    if op=="J" or op=="K" or op=="Y" then D.BackupMessage(guid,op,f) return end
    if op=="L" then handleLease(guid,f) return end
    if op=="S" then readState(guid,f) return end
    if op=="T" and (#f==35 or #f==26 and f[18]=="-") then
        local view=readState(guid,{unpack(f,1,17)},true)
        if view then
            if #f==35 then readItem(view,{"I",f[2],f[3],unpack(f,18,27)},true) end
            readWallet(view,{"W",f[2],f[3],unpack(f,#f-7)})
        end
        return
    end
    if op=="V" then verifyReceipt(guid,f) return end
    local r,v=D.run,D.remote
    if r and not r.sandbox and r.id==f[2] and ns.IsOfficer() and not r.conflict then
        reply(r,guid,op,f)
        return
    end
    if not v or guid~=v.host or v.id~=f[2] or not ns.IsOfficer(guid) then return end
    if op=="I" then readItem(v,f)
    elseif op=="R" then
        local item=v.loot[int(f[4],1,100)]
        if item and item.rev==tonumber(f[3]) then
            item.by,item.reason=f[5],D.Text(f[7],100)
            if item.state=="reserved" then
                item.recipient=D.Text(f[6],32)
                item.recipientGUID=Lib.IsGUID(f[8]) and f[8] or nil
            end
            D.Notify()
        end
    elseif op=="W" then readWallet(v,f)
    elseif op=="A" and v.pending and tonumber(f[3])==v.current and tonumber(f[4])==v.pending.seq then
        if f[7]=="1" and validKind(f[5]) and int(f[6],0,D.MAX_COINS) then
            v.myBid,v.notice={kind=f[5],amount=tonumber(f[6])},nil
        else
            v.notice=D.Text(f[8],64)
        end
        v.pending=nil
        D.Notify()
    elseif op=="F" then
        v.notice=D.Text(f[3],60)
        D.Notify()
    end
end

local function checkReceipts()
    local ledger=ns.Coins.Build()
    for receipt,row in pairs(expected) do
        local entry=ledger.entries[receipt]
        if entry and ledger.valid[receipt] and entry.m==row.main and entry.a==-row.price then
            N.Whisper(row.host,packet("V",row.id,row.index,row.price,row.main),"receipt"..receipt,2,45)
            expected[receipt]=nil
        elseif row.untilTime<Lib.Now() then expected[receipt]=nil end
    end
end

function N.Tick()
    if not ns.ActiveGuild() then return end
    local r,v,now = D.run,D.remote,Lib.Now()
    if lease and now>lease.expires then
        if r and r.conflict==lease.id then r.conflict=nil end
        lease=nil
    end
    if r and not r.sandbox and not r.conflict and ns.IsOfficer() and D.InRaid() and now>=pulse and not D.Restricted() then
        pulse=now+10
        N.Lease(leaseMessage(r,false))
        broadcast(r,true)
    end
    if v then
        if not D.InRaid() or not ns.IsOfficer(v.host) or now-v.last>35 and not D.Restricted() then
            forget()
            return
        end
        if not v.waiting and now-v.last>16 then v.waiting=true D.Notify() end
        local q=v.pending
        if q then
            if GetTime()-q.at>=q.wait or D.Restricted() or v.waiting or v.paused then
                v.pending,v.notice=nil,"Bid not confirmed. Check with the host."
                D.Notify()
            elseif GetTime()-q.sent>=math.floor(q.wait/2) then
                q.sent=GetTime()
                N.Whisper(v.host,q.raw,"bid",0,3)
            end
        end
        if (not v.wallet and now-v.asked>=10 or now-v.asked>=90+(ns.Pack.Hash(ns.MyGUID())%20))
                and not D.Restricted() then query(v) end
    end
    if next(expected) and now>=syncAt then
        syncAt=now+2
        checkReceipts()
    end
    if r then D.BackupTick(now) end
    N.Flush()
end

ns.On("CoinsChanged",function()
    if not ns.ActiveGuild() then return end
    if next(expected) then checkReceipts() end
    if D.run and not D.run.sandbox then
        for guid in pairs(peers) do wallet(D.run,guid) end
    end
end)
ns.OnGameEvent("GROUP_ROSTER_UPDATE",function()
    if D.remote then
        local host=D.Roster()[D.remote.host]
        if not D.InRaid() then forget()
        elseif not host or host.presence=="offline" then D.remote.waiting=true D.Notify() end
    end
    if D.run and not D.run.sandbox then pulse=0 end
end)
ns.On("HomeReady",function()
    if D.run then pulse=0 end
end)
ns.On("LeftHome",function()
    reset()
    lease=nil
    wipe(expected)
    wipe(ended)
end)
