-- RaidRecovery.lua. Compare the saved host journal with published
-- receipts. Reconciliation only updates local state. It cannot pay anyone.
local _, ns = ...
local D, Coins = ns.DKP, ns.Coins
local function wait()
    return false,"Receipts disagree. Wait for coin sync and check raid history."
end

local function payment(r,entry,index,void)
    local item=r.loot[index]
    if not item or entry.a>=0 then return end
    local bid=item.bids and item.bids[entry.m]
    local winner=item.winner or bid and bid.guid
    local reason=("DKP #%d · %d · "):format(index,item.id)
    if not winner or entry.r:sub(1,#reason)~=reason then return end
    if item.receipt then
        if item.main~=entry.m or item.price~=-entry.a or item.receipt~=entry.id then return end
    elseif r.current~=index or not bid or bid.kind=="PASS" or bid.amount < -entry.a
            or not entry.r:find(reason..ns.NameOf(winner).." · ",1,true) then
        return
    end
    return {item=item,main=entry.m,price=-entry.a,at=entry.t,receipt=entry.id,
        winner=winner,kind=item.kind or bid.kind,void=void}
end

function D.Reconcile(ending)
    local r=D.run
    if not r or r.practice then return true end
    local ledger=Coins.Build()
    local prefix="D:"..r.id..":"
    local credits,spent,sales,closing={},{},{},false
    for id,e in pairs(ledger.entries) do
        if id:sub(1,#prefix)==prefix then
            if not ledger.valid[id] or Coins.AuthorOf(e)~=r.host then return wait() end
            local suffix=id:sub(#prefix+1)
            local index=tonumber(suffix:match("^P(%d+)$"))
            if index then
                local sale=payment(r,e,index,ledger.voided[id])
                if not sale then return wait() end
                sales[index]=sale
                if not sale.void then spent[e.m]=(spent[e.m] or 0)+sale.price end
            else
                local kind,n,total=suffix:match("^([CF])(%d+):(%d+)$")
                local p=r.accounts[e.m]
                if not p or not kind or tonumber(n)~=p.index or e.a<=0 then return wait() end
                if kind=="F" then closing=true end
                local group=credits[e.m] or {}
                group[#group+1]={total=tonumber(total),amount=e.a,final=kind=="F"}
                credits[e.m]=group
            end
        end
    end
    -- A missing intermediate credit cannot be inferred from a later total.
    local totals={}
    for main,p in pairs(r.accounts) do
        local group=credits[main] or {}
        table.sort(group,function(a,b) return a.total<b.total end)
        local total=0
        for i,row in ipairs(group) do
            total=total+row.amount
            if total~=row.total or row.final and i~=#group then return wait() end
        end
        if total<p.posted or total>p.earned and not (closing and total==p.earned+r.rules.finish)
                or closing and total<p.earned then return wait() end
        totals[main]=total
    end
    for _,item in ipairs(r.loot) do
        if item.receipt and not sales[item.index] then return wait() end
    end
    for main,total in pairs(totals) do
        local p=r.accounts[main]
        p.posted,p.spent=total,spent[main] or 0
    end
    for index,s in pairs(sales) do
        local item=s.item
        if not item.receipt then
            item.main,item.winner,item.price,item.kind=s.main,s.winner,s.price,s.kind
            item.receipt,item.closed,item.state=s.receipt,s.at,"paid"
            item.bids,item.outcome,item.remaining,item.due,item.problem=nil,nil,nil,nil,nil
            r.lastItem=index
            D.Log("Recovered purchase #"..index)
        end
        if s.void then
            item.state,item.reason="reversed",s.void.r
            if r.current==index then r.current=nil end
        end
    end
    if closing then
        r.closing=true
        if not ending then return false,"Final credits already recorded. End raid to archive." end
    end
    return true
end
