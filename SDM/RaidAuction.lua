-- RaidAuction.lua. Item copies use permanent queue numbers. The only
-- operation that charges coins is settlement, before manual delivery.
local _, ns = ...
local Lib, D, Coins = LibGuildSync, ns.DKP, ns.Coins

function D.Auction()
    local r = D.run or D.remote
    return r and r.loot[r.current]
end

function D.Queue(input, minimum, copies)
    local ok,err = D.Writable()
    if not ok then return nil,err end
    local r = D.run
    copies, minimum = copies or 1, minimum or r.rules.minimum
    local id,label = D.Item(input)
    if not id then return nil,"Choose an item from the results." end
    if not D.Count(minimum,1,D.MAX_COINS) or not D.Count(copies,1,10) or #r.loot+copies > 100 then
        return nil,"Check the minimum, copies and 100-item limit."
    end
    local first = #r.loot+1
    for i = first, first+copies-1 do
        r.loot[i] = {index=i, id=id, label=label, state="queued", minimum=minimum, boss=r.lastBoss}
    end
    D.Log(("Queued %s ×%d"):format(label,copies))
    D.Changed("queue")
    return first
end

function D.Requeue(index)
    local r = D.run
    local item = r and r.loot[index]
    if not item or item.requeued or not (item.state=="cancelled" or item.state=="unclaimed" or item.state=="reversed") then
        return nil,"Only requeue a returned, cancelled or unclaimed copy once."
    end
    local i,err = D.Queue(item.id,item.minimum)
    if not i then return nil,err end
    item.requeued, r.loot[i].previous = i,index
    r.loot[i].label, r.loot[i].boss = item.label,item.boss
    return i
end

function D.RecipientName(item)
    if item.recipientGUID and ns.Members()[item.recipientGUID] then
        return ns.ColoredName(item.recipientGUID)
    end
    return item.recipient or "…"
end

function D.Manage(sender,index,recipient,reason,release)
    local ok,err,roster = D.Writable()
    if not ok then return false,err end
    local r = D.run
    if not (r.sandbox and sender==r.host) and not D.CanReserve(sender,roster) then
        return false,"Raid officer or master looter required."
    end
    local item = r.loot[index]
    if not item then return false,"Select a queued item." end
    if release then
        if item.state ~= "reserved" then return false,"This item is not reserved." end
        D.Log(("#%d released by %s"):format(index,ns.NameOf(sender)))
        item.state, item.recipient, item.recipientGUID, item.reason, item.by = "queued", nil, nil, nil, nil
    else
        if item.state ~= "queued" then return false,"Cancel or reverse the auction first." end
        -- Recheck at the host. The chooser and the sender's roster may be stale.
        if not Lib.IsGUID(recipient) or not D.Recipients(roster)[recipient] then
            return false,"Choose a guild member in this raid."
        end
        reason = D.Text(reason,42)
        if reason=="" then return false,"Enter a reason for the raid." end
        local name = D.Text(ns.NameOf(recipient),32)
        if name=="" or name=="?" then return false,"Refresh the raid roster first." end
        item.state,item.by,item.recipient,item.reason = "reserved",sender,name,reason
        item.recipientGUID = recipient
        D.Log(("#%d · %s reserved for %s · %s"):format(index,ns.NameOf(sender),name,reason))
    end
    D.Changed("reserve")
    return true
end

function D.Reserve(index,recipient,reason)
    if D.remote then return D.Net.Manage(index,recipient,reason,false) end
    return D.Manage(ns.MyGUID(),index,recipient,reason,false)
end

function D.Release(index)
    if D.remote then return D.Net.Manage(index,"","",true) end
    return D.Manage(ns.MyGUID(),index,nil,nil,true)
end

local function bidder(r, guid, roster)
    if r.sandbox then
        if guid == r.host then return ns.MainOf(guid) end
        return
    end
    local row = roster[guid]
    if row and row.presence == "inside" then return row.main end
end

local function valid(item,kind,n,balance)
    return kind == "PASS" and n == 0 or (kind == "MS" or kind == "OS")
        and D.Count(n,item.minimum,math.min(D.MAX_COINS,balance))
end

function D.Open(index,kind,n)
    local ok,err = D.Writable()
    if not ok then return false,err end
    local r = D.run
    local blocked,why = D.Restricted(r.sandbox)
    if blocked then return false,why end
    if r.pull then return false,"Wait for the encounter to end." end
    if r.current then return false,"Finish the current item first." end
    local item = r.loot[index]
    if not item or item.state ~= "queued" then return false,"Select a queued item." end
    ok,err=D.Reconcile()
    if not ok then return false,err end
    if not r.practice and Coins.RaidRoom() < D.ReservedSlots()+2 then return false,"Officer ledger nearly full." end
    if not r.sandbox and (not D.Instance() or r.instance and D.Instance() ~= r.instance) then
        return false,"Enter this raid instance."
    end
    kind,n = kind or "PASS",n or 0
    local main = bidder(r,r.host,D.Roster())
    if not valid(item,kind,n,D.Available(r.host)) or kind ~= "PASS" and not main then
        return false,"Check your main, minimum and available coins."
    end
    if not r.sandbox then r.instance=D.Instance() end
    item.bids = {}
    if main then item.bids[main] = {guid=r.host,kind=kind,amount=n,seq=1} end
    item.state,item.due,r.current = "open",Lib.Now()+r.rules.seconds,index
    D.Log(("#%d · %s opened"):format(index,item.label))
    D.Changed("open")
    return true
end

function D.AcceptBid(sender,index,seq,kind,n)
    local ok,err,roster = D.Writable()
    if not ok then return false,err end
    local r,item = D.run,D.Auction()
    if not item or item.index ~= index or item.state ~= "open" or not item.due
        or Lib.Now() >= item.due or D.Restricted() or r.pull then return false,"Bidding is closed or paused." end
    if sender == r.host then return false,"The host commits before bidding opens." end
    local main = bidder(r,sender,roster)
    if not main or not D.Count(seq,1,1000000) then return false,"Check the raid roster and main link." end
    local old = item.bids[main]
    if old then
        if old.guid ~= sender then return false,"Another character has your main's bid." end
        if seq == old.seq and kind == old.kind and n == old.amount then return true end
        if seq <= old.seq then return false,"A newer bid is already recorded." end
    end
    if not valid(item,kind,n,D.Available(sender)) then return false,"Check your balance and the minimum." end
    item.bids[main] = {guid=sender,kind=kind,amount=n,seq=seq}
    D.ReplyChanged() -- no broadcast, including when an offer is below another bid
    return true
end

local function finished(item,state)
    local r = D.run
    item.state,item.bids,item.due,item.remaining,item.outcome,item.problem = state,nil,nil,nil,nil,nil
    if state ~= "paid" then r.current = nil end
    r.lastItem = item.index
    D.Changed("result")
end

local function review(item,why)
    item.state,item.problem,item.due = "review",why,nil
    D.Log(("#%d needs review · %s"):format(item.index,why))
    D.Changed("review")
    return false,why
end

local function settle(item)
    local r = D.run
    if not D.Writable() then return false,"Resume before settling." end
    local blocked,why = D.Restricted(r.sandbox)
    if blocked then return false,why end
    local reconciled,problem=D.Reconcile()
    if not reconciled then return review(item,problem) end
    if item.receipt then D.Changed("result") return true end
    local roster = D.Roster()
    if not r.sandbox and (not D.Instance() or r.instance and D.Instance() ~= r.instance) then
        return review(item,"Check the raid instance.")
    end
    for main,b in pairs(item.bids) do
        if b.kind ~= "PASS" and (bidder(r,b.guid,roster) ~= main or not valid(item,b.kind,b.amount,D.Available(b.guid))) then
            return review(item,ns.NameOf(b.guid).." · check roster, main or balance.")
        end
    end
    local result = item.outcome or D.Result(item.bids,item.minimum)
    if not result then
        D.Log("#"..item.index.." · No bids")
        finished(item,"unclaimed")
        return true
    end
    item.outcome = result
    if result.tied then
        item.state,item.due,item.problem = "tie",nil,nil
        D.Log("#"..item.index.." · Tie. Roll off.")
        D.Changed("tie")
        return true
    end
    local main = result.winner
    local winner = item.bids[main].guid
    local p = D.Account(main,true)
    local receipt = "D:"..r.id..":P"..item.index
    local cost = result.price
    if not r.practice then
        local batch = {}
        local credit = D.Credit(p,p.earned)
        if credit then batch[1] = credit end
        batch[#batch+1] = {id=receipt, m=main, a=-cost,
            r=("DKP #%d · %s · %s · %s"):format(item.index,item.id,ns.NameOf(winner),item.label)}
        if Coins.RaidRoom() < #batch+D.ReservedSlots() then return review(item,"Officer ledger nearly full.") end
        local ok,err = Coins.CommitRaid(batch)
        if not ok then return review(item,err) end
    end
    p.posted,p.spent = p.earned,p.spent+cost
    item.main,item.winner,item.price,item.receipt,item.closed = main,winner,cost,receipt,Lib.Now()
    item.kind,item.second = result.kind,result.second
    D.Log(("#%d · %s won · %d coins"):format(item.index,ns.NameOf(winner),cost))
    finished(item,"paid")
    return true
end

function D.Retry()
    local item = D.Auction()
    if not D.run or not item or item.state~="review" then return false,"No pending settlement." end
    return settle(item)
end

-- Everyone tied for the lead rolls. If the highest roll ties, keep just
-- those players in the next roll. The price is capped at the original bid.
function D.Roll()
    local item = D.Auction()
    if not D.Writable() or not item or item.state ~= "tie" then return false,"No active tie." end
    local blocked,why = D.Restricted(D.run.sandbox)
    if blocked then return false,why end
    local result, high, nextRoll, rolls = item.outcome, 0, {}, {}
    for _,main in ipairs(result.tied) do
        local n = math.random(1,100)
        local guid = item.bids[main].guid
        rolls[#rolls+1] = {guid=guid,roll=n}
        if n > high then high,nextRoll = n,{} end
        if n == high then nextRoll[#nextRoll+1] = main end
    end
    item.rolls = rolls
    for _,b in ipairs(rolls) do D.Log(("#%d · %s rolled %d"):format(item.index,ns.NameOf(b.guid),b.roll)) end
    if #nextRoll > 1 then
        result.tied = nextRoll
        D.Changed("tie")
        return true
    end
    result.tied,result.winner = nil,nextRoll[1]
    return settle(item)
end

function D.Cancel(reason)
    local ok,err = D.Writable(true)
    if not ok then return false,err end
    ok,err=D.Reconcile()
    if not ok then return false,err end
    local item = D.Auction()
    reason = D.Text(reason,64)
    if not item or item.state == "paid" or reason == "" then return false,"Enter a reason or undo the purchase." end
    item.reason = reason
    D.Log(("#%d cancelled · %s"):format(item.index,reason))
    finished(item,"cancelled")
    return true
end

function D.Deliver(index)
    local ok,err = D.Writable(true)
    if not ok then return false,err end
    local item = D.Auction()
    if not item or item.index ~= index or item.state ~= "paid" then return false,"No item awaiting delivery." end
    D.Log("#"..item.index.." · Delivered")
    finished(item,"delivered")
    return true
end

local function reverse(item,note)
    local r = D.run
    local p = r.accounts[item.main]
    p.spent = p.spent-item.price
    item.reason,item.state = note,"reversed"
    if r.current == item.index then r.current = nil end
    r.lastItem = item.index
    D.Log(("#%d reversed · %s"):format(item.index,note))
    D.Changed("result")
end

function D.Undo(index,reason)
    local ok,err = D.Writable(true)
    if not ok then return false,err end
    local r = D.run
    local item = r.loot[index]
    reason = D.Text(reason,60)
    if not item or (item.state ~= "paid" and item.state ~= "delivered") or reason == "" then
        return false,"Select a paid item and enter a reason."
    end
    if not r.practice then
        ok,err = Coins.Reverse(item.receipt,reason)
        if not ok then return false,err end
    end
    if item.state~="reversed" then reverse(item,reason) end
    return true
end

-- An officer can also undo an entry from the original Monkey Coins tab.
ns.On("CoinsChanged",function()
    local r = D.run
    if not r or r.practice then return end
    local ledger = Coins.Build()
    for _,item in ipairs(r.loot) do
        if item.state == "paid" or item.state == "delivered" then
            local correction = ledger.voided[item.receipt]
            if correction then reverse(item,correction.r or "Officer undo") end
        end
    end
end)

function D.HoldTimer()
    local item = D.Auction()
    if item and item.state == "open" and item.due then
        item.remaining,item.due = math.max(10,item.due-Lib.Now()),nil
    end
end
function D.RestartTimer()
    local item = D.Auction()
    if item and item.state == "open" and item.remaining then
        item.due,item.remaining = Lib.Now()+item.remaining,nil
    end
end
function D.CheckAuction()
    local item = D.Auction()
    if not item or item.state ~= "open" or D.run.paused then return end
    if D.Restricted(D.run.sandbox) or D.run.pull then
        if item.due then
            D.HoldTimer()
            D.Changed("pause")
        end
    elseif item.remaining then
        D.RestartTimer()
        D.Changed("resume")
    elseif item.due and Lib.Now() >= item.due then
        settle(item)
    end
end
