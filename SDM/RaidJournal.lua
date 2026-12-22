-- RaidJournal.lua. The host keeps detailed attendance. Other clients
-- can search the existing Monkey Coins receipts without private bids.
local _, ns = ...
local D, Coins = ns.DKP, ns.Coins

function D.Wish(input)
    local id,label = D.Item(input)
    if not D.db or not id then return false,"Choose an item from the results." end
    local list = D.db.wishes
    if list[id] then
        list[id] = nil
    else
        local count = 0
        for _ in pairs(list) do count=count+1 end
        if count>=100 then return false,"Remove an item first. The limit is 100." end
        list[id] = label
    end
    D.Notify()
    return true
end

-- An old client can read these as ordinary, signed officer adjustments.
-- Only SDM purchase receipts contribute to the displayed price sample.
function D.Prices(itemID)
    local ledger, list = Coins.Build(), {}
    for id,e in pairs(ledger.entries) do
        if id:match("^D:.-:P%d+$") and ledger.valid[id] and not ledger.voided[id] and e.a<0
                and tonumber((e.r or ""):match("^DKP #%d+ · (%d+) ·")) == itemID then
            list[#list+1]=e
        end
    end
    table.sort(list,function(a,b) return a.t>b.t or a.t==b.t and a.id>b.id end)
    local prices={}
    for i=1,math.min(5,#list) do prices[i]=-list[i].a end
    return prices
end

local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""))
end

local function add(rows,at,title,note,context)
    local query = rows.query
    local sortTitle=plain(title)
    if query=="" or (sortTitle.." "..plain(note).." "..(context or "")):lower():find(query,1,true) then
        rows[#rows+1] = {at=at,title=title,note=note,sortTitle=sortTitle}
    end
end

local function bossRows(rows,e,context)
    for main,row in pairs(e.paid) do
        local who=ns.ColoredName(row.guid)..(row.guid~=main and " (main "..ns.ColoredName(main)..")" or "")
        local title=("%s   ·   %s   ·   +%d%s"):format(e.name,who,row.amount,row.standby and " standby" or "")
        add(rows,e.at,title,context.."   ·   "..ns.When(e.at))
    end
end

local function summarize(rows,r,ledger)
    local label = r.name.." · "..ns.ColoredName(r.host)
    local title = ("%s   ·   %d bosses   ·   %d mains"):format(label,r.kills,r.count)
    add(rows,r.ended or r.started,title,ns.When(r.started).."   ·   "..(r.ended and "Ended" or "In progress"))
    for main,p in pairs(r.accounts) do
        local spent=p.spent
        for _,item in ipairs(r.loot) do
            if item.main==main and item.state~="reversed" and ledger.voided[item.receipt] then spent=spent-item.price end
        end
        local name=ns.ColoredName(main)
        if p.character and p.character~=main then name=name.." on "..ns.ColoredName(p.character) end
        local totals=("%s   ·   Earned %d    Spent %d    Net %+d"):format(name,p.earned,spent,p.earned-spent)
        local note=("%s   ·   %d kills   ·   %d standby   ·   %d pending"):format(label,p.kills,p.standby,p.earned-p.posted)
        add(rows,p.last or r.started,totals,note)
    end
    for _,item in ipairs(r.loot) do
        local boss = r.encounters[item.boss]
        local info = label..(boss and "   ·   "..boss.name or "")
        local name = ("#%d   %s   (%d)"):format(item.index,item.label,item.id)
        local void = ledger.voided[item.receipt]
        if item.price then
            local cost = (void or item.state=="reversed") and "Refunded" or "Paid"
            name = ("%s   ·   %s   ·   %s %d   ·   %s"):format(name,ns.ColoredName(item.winner),cost,item.price,item.kind)
            info=info.."   ·   Main "..ns.ColoredName(item.main)
        elseif item.recipient then
            name = name.."   ·   Reserved for "..D.RecipientName(item)
            info=info.."   ·   "..ns.ColoredName(item.by)
        else
            name = name.."   ·   "..item.state
        end
        local reason = void and void.r or item.reason
        add(rows,item.closed or r.started,name,info..(reason and "   ·   "..reason or ""))
    end
    for _,e in pairs(r.encounters) do
        bossRows(rows,e,label..(e.ack and "   ·   Copy on "..ns.ColoredName(e.ack) or ""))
    end
    for _,entry in ipairs(r.log) do add(rows,entry.at,entry.text,ns.When(entry.at).."   ·   "..label) end
end

function D.Personal(v,detail)
    local id,at,n,kind,boss=detail:match("^(%d+):(%d+):(%d+):([SA]):(.+)$")
    id,at,n=tonumber(id),tonumber(at),tonumber(n)
    local now=LibGuildSync.Now()
    if not D.db or not D.Count(id,1,10000000) or not D.Count(at,now-86400,now+5)
            or not D.Count(n,0,200) then return end
    D.db.personal=D.db.personal or {}
    local list=D.db.personal
    for _,old in ipairs(list) do
        if old.host==v.host and old.id==id and old.run==v.id then return end
    end
    table.insert(list,1,{run=v.id,host=v.host,id=id,at=at,name=v.name,boss=D.Text(boss,48),amount=n,standby=kind=="S"})
    if #list>100 then table.remove(list) end
end

function D.Report(query)
    local ledger = Coins.Build()
    local rows = {query=strtrim(query or ""):lower()}
    if D.run then summarize(rows,D.run,ledger) end
    for _,r in ipairs(D.History()) do summarize(rows,r,ledger) end
    for _,e in ipairs(D.db and D.db.personal or {}) do
        local title=("%s   ·   +%d%s"):format(e.boss,e.amount,e.standby and " standby" or "")
        add(rows,e.at,title,("%s   ·   %s   ·   %s   ·   Your attendance"):format(ns.When(e.at),e.name,ns.ColoredName(e.host)))
    end
    for _,e in ipairs(D.Copies()) do
        bossRows(rows,e,"Officer copy   ·   "..e.raid.."   ·   "..ns.ColoredName(e.host))
    end
    for id,e in pairs(ledger.entries) do
        if id:match("^D:") and ledger.valid[id] then
            local title = ("%s   ·   %+d   ·   %s"):format(ns.ColoredName(e.m),e.a,e.r)
            local note = ns.When(e.t).."   ·   "..ns.ColoredName(Coins.AuthorOf(e))
            if ledger.voided[id] then
                note=note..(e.a<0 and "   ·   Refunded" or "   ·   Undone").."   ·   "..ledger.voided[id].r
            end
            add(rows,e.t,title,note)
        end
    end
    table.sort(rows,function(a,b) return a.at>b.at or a.at==b.at and a.sortTitle<b.sortTitle end)
    rows.query=nil
    return rows
end
