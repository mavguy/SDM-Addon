-- RaidWindow.lua. A detachable raid desk. Hiding it never ends a raid.
local _, ns = ...
local D, UI, Lib = ns.DKP, ns.UI, LibGuildSync
local K = UI.DKP
local label, button = K.Label, K.Button
local states = {queued="Queued",reserved="Reserved",open="Bidding",tie="Tie pending",review="Unsettled",
    paid="Paid · awaiting loot",delivered="Delivered",cancelled="Cancelled",unclaimed="Unclaimed",reversed="Refunded"}

local function page(f)
    local p = CreateFrame("Frame",nil,f)
    p:SetPoint("TOPLEFT",14,-161)
    p:SetSize(716,281)
    return p
end

local function makeList(p,width,height,build,fill)
    local list=UI.List(p,39,build,fill)
    list:SetSize(width,height)
    list:SetPoint("TOPLEFT",0,0)
    return list
end

local function twoLines(row,w)
    row.title=label(row,8,3,w,"white","GameFontHighlight")
    row.note=label(row,8,21,w,"muted")
end
local function fillLines(row,info)
    row.title:SetText(info.title)
    row.note:SetText(info.note)
end

local function buildLoot(f)
    local p=page(f)
    f.queueList=makeList(p,330,281,function(row)
        row.icon=K.ItemSlot(row,29)
        row.icon:SetPoint("LEFT",5,0)
        row.name=label(row,43,3,268,"white","GameFontHighlight")
        row.state=label(row,43,21,270,"muted")
        row:SetScript("OnClick",function(self) f.selected=self.item.index K.Refresh() end)
    end,function(row,item)
        K.ItemIcon(row.icon,item.id,item.label,row.name,"#"..item.index.."   ")
        local state = states[item.state]
        if item.recipient then state=state.." · "..D.RecipientName(item) end
        if item.price then state=state.." · "..item.price.." coins" end
        if D.db.wishes[item.id] then state=ns.Paint("gold","Wanted").."  ·  "..state end
        row.state:SetText(state)
        UI.Shade(row,item.index==f.selected)
    end)
    local detail=UI.Panel(p)
    detail:SetSize(374,277)
    detail:SetPoint("TOPRIGHT",0,0)
    f.icon=K.ItemSlot(detail,40,346)
    f.icon:SetPoint("TOPLEFT",14,-14)
    f.item=label(detail,66,14,296,"white","GameFontNormalLarge",38)
    f.state=label(detail,14,66,266,"acid","GameFontHighlight")
    f.time=label(detail,284,63,74,"gold","GameFontNormalLarge")
    f.info=label(detail,14,94,346,"white","GameFontHighlight",86)
    f.prices=label(detail,14,189,346,"gold",nil,29)
    K.Actions(f,detail)
    return p
end

local function buildReview(f)
    local p=page(f)
    f.issues=makeList(p,716,281,function(row)
        twoLines(row,480)
        local function resolve(award)
            local i=row.item.index
            local title=award and "Credit this player?" or "Skip this player?"
            K.Reason(title,award and "Credit" or "Skip",function(reason) return D.Review(i,award,reason) end)
        end
        row.credit=button(row,508,6,92,"Credit",function() resolve(true) end)
        row.skip=button(row,606,6,92,"Skip",function() resolve(false) end)
    end,function(row,item)
        fillLines(row,item)
        row.credit:SetShown(not item.resolved)
        row.skip:SetShown(not item.resolved)
    end)
    f.issues.emptyMessage="No attendance decisions waiting."
    return p
end

local function buildAttendance(f)
    local p=page(f)
    f.people=makeList(p,716,281,function(row)
        twoLines(row,430)
        row.right=label(row,450,4,244,"gold")
        row.coins=label(row,450,21,244,"muted")
    end,function(row,data)
        fillLines(row,data)
        row.right:SetText(data.right)
        row.coins:SetText(data.coins)
    end)
    f.people.emptyMessage="Join a guild raid to check the roster."
    return p
end

local function buildHistory(f)
    local p=page(f)
    f.search=UI.Search(p,256,"Raid, boss, item, member or officer",function(text)
        f.query=text
        if f.history then f.history:SetItems(D.Report(text)) end
    end)
    f.search:SetPoint("TOPRIGHT",-4,34)
    f.history=makeList(p,716,281,function(row) twoLines(row,688) end,fillLines)
    f.history.emptyMessage="No matching receipts or hosted raids."
    return p
end

local function build()
    local f=K.Window(744,486,0,30)
    local icon=UI.Icon(f,33,ns.MEDIA.."Tabard64")
    icon:SetPoint("TOPLEFT",14,-9)
    f.heading=label(f,57,15,368,"white","GameFontNormalLarge")
    f.heading:SetText("Monkey Coins   /   Raid bidding")
    f.close=button(f,699,12,31,"×",function() f:Hide() end)
    f.solo=button(f,427,12,126,"Solo practice",function() K.Act(D.Start({sandbox=true})) end,
        "Practice with 65 simulated coins. No messages, loot or ledger changes.")
    f.start=button(f,559,12,132,"Start raid",K.Start,"For SDM officers. Choose a live raid or group practice.")
    f.test=button(f,336,12,106,"Test kill",function() K.Act(D.SimulateKill()) end)
    f.pause=button(f,450,12,111,"Pause",function()
        if D.run and D.run.paused then K.Act(D.Resume()) else K.Act(D.Pause()) end
    end)
    f.finish=button(f,569,12,122,"End raid",K.End)
    local banner=UI.Panel(f)
    banner:SetPoint("TOPLEFT",14,-51)
    banner:SetSize(716,61)
    f.name=label(banner,12,10,407,"acid","GameFontHighlight")
    f.wallet=label(banner,424,10,280,"gold","GameFontHighlight")
    f.rules=label(banner,12,35,694,"muted")
    f.tabs,f.pages={},{}
    f.pages.loot=buildLoot(f)
    f.pages.review=buildReview(f)
    f.pages.attendance=buildAttendance(f)
    f.pages.history=buildHistory(f)
    f.tab="loot"
    for i,spec in ipairs({{"loot","Loot"},{"attendance","Raiders"},{"review","Review"},{"history","History"}}) do
        local id=spec[1]
        f.tabs[id]=button(f,14+(i-1)*107,123,102,spec[2],function() f.tab=id K.Refresh() end)
    end
    f.wishes=button(f,467,123,126,"Wishlist",K.Wishes,"Mark an item to highlight it privately when it appears.")
    f.queue=button(f,600,123,130,"Queue item",function() K.Queue(f) end)
    f.standby=button(f,600,123,130,"Standby",K.Standby)
    f.missing=button(f,600,123,130,"Missed boss",K.Missing)
    f.message=label(f,16,452,710,"muted",nil,30)
    return f
end

local function attendance(f,r)
    local rows,seen,signup={},{},{}
    local event = r and r.event and ns.Events.Find(r.event)
    if event then
        local line=ns.Events.Lineup(event)
        for _,group in ipairs(line.slots) do
            for _,entry in ipairs(group) do signup[entry.guid]="Signed up" end
        end
        for _,group in ipairs(line.wait) do
            for _,entry in ipairs(group) do signup[entry.guid]="Waitlisted" end
        end
    end
    local a=D.Auction()
    local function add(guid,main,where)
        if seen[guid] then return end
        seen[guid]=true
        local ready = D.run and D.Net.Ready(guid)
        local p=D.Account(main)
        local status = (main and where or "Check main link")..(event and ("   ·   "..(signup[guid] or "Walk-in")) or "")
        if D.run and not D.run.sandbox then
            status=status..(ready and "   ·   Connected" or "   ·   No add-on reply")
            if a and a.bids and main then
                status=status..(a.bids[main] and "   ·   Responded" or "   ·   Waiting")
            end
        end
        local total = p and ("%d kills   ·   %d standby"):format(p.kills,p.standby) or ""
        local coins = p and ("+%d earned    -%d spent    %d pending"):format(p.earned,p.spent,p.earned-p.posted) or ""
        if not D.run and r and guid==ns.MyGUID() then
            total=("%d kills   ·   %d pending"):format(r.present or 0,r.earned or 0)
        end
        if p and p.first then total=total.."   ·   "..ns.FormatClock(ns.Clock(p.first).hour,ns.Clock(p.first).min) end
        rows[#rows+1]={sortName=ns.NameOf(guid),title=ns.ColoredName(guid)..(main and guid~=main and "   ·   Main "..ns.ColoredName(main) or ""),
            note=status,right=total,coins=coins}
    end
    if r and r.sandbox then
        add(ns.MyGUID(),ns.MainOf(ns.MyGUID()),"Solo")
    else
        local where={inside="In zone",away="Out of zone",unknown="Unknown zone",offline="Offline"}
        for guid,row in pairs(D.Roster()) do add(guid,row.main,where[row.presence]) end
        if D.run then
            for main,guid in pairs(D.run.bench) do add(guid,main,"Standby") end
            for main,p in pairs(D.run.accounts) do if p.character then add(p.character,main,"Left raid") end end
        end
        for guid in pairs(signup) do add(guid,D.Main(guid),"Absent") end
    end
    table.sort(rows,function(a,b) return a.sortName<b.sortName end)
    f.people:SetItems(rows,true)
end

local function review(f,r)
    local rows={}
    for i,issue in ipairs(r and r.issues or {}) do
        local boss=r.encounters[issue.id]
        local name=ns.ColoredName(issue.guid).."   ·   "..boss.name
        local reason=issue.why
        if issue.resolved then reason=reason..(issue.award and "   ·   Credited   ·   " or "   ·   Skipped   ·   ")..issue.note end
        rows[#rows+1]={index=i,resolved=issue.resolved,title=name,note=reason}
    end
    table.sort(rows,function(a,b)
        if not a.resolved~=not b.resolved then return not a.resolved end
        return a.index<b.index
    end)
    f.issues:SetItems(rows,true)
end

local function details(r,item)
    local state=item.state
    if state=="queued" then
        return "Private maximum   ·   Main spec before off spec\n\nOne coin above the next bid in the winning group. A lone bidder pays the minimum."
    elseif state=="reserved" then
        return ("For %s\n%s\n\n%s   ·   No charge"):format(D.RecipientName(item),item.reason or "",ns.ColoredName(item.by))
    elseif state=="open" then
        if not D.run then return "Use the bid card to revise or pass until closing.\n\nYour last accepted bid counts." end
        local count=0
        for _ in pairs(item.bids) do count=count+1 end
        return ("%d responses including passes\n\nYour choice is locked. See Raiders for responses."):format(count)
    elseif state=="tie" then
        return "Tied for the lead. The host rolls for each tied player. Another tie means another roll. No charge yet."
    elseif state=="review" then
        return item.problem or "The host is checking this result. No charge yet."
    elseif item.price then
        local who = ns.ColoredName(item.winner)
        local main = item.main or ns.MainOf(item.winner)
        if main~=item.winner then who=who.."  (main "..ns.ColoredName(main)..")" end
        local price = item.second and item.second>0 and ("Next %s bid %d · capped at the winning bid"):format(item.kind,item.second)
            or "Only eligible bid · minimum price"
        local extra = state=="paid" and "Give out the loot manually." or ""
        if item.reason and item.reason~="" then extra=item.reason end
        if item.rolls then
            local rolls={}
            for _,v in ipairs(item.rolls) do rolls[#rolls+1]=ns.ColoredName(v.guid).." "..v.roll end
            extra=table.concat(rolls,"   ·   ")
        end
        return ("%s   ·   %s   ·   %d coins\n%s\n%s"):format(who,item.kind,item.price,price,extra)
    end
    return item.reason or "No bids. No coins changed hands."
end

local function loot(f,r)
    local list={}
    for i=1,r and (r.total or #r.loot) or 0 do
        if r.loot[i] then list[#list+1]=r.loot[i] end
    end
    if r and (not f.selected or r.current and f.current~=r.current) then f.selected=r.current or 1 end
    f.current=r and r.current
    local item=r and r.loot[f.selected]
    f.queueList.emptyMessage=r and "No loot queued." or "Waiting for a Monkey Coin raid."
    f.queueList:SetItems(list,true)
    local state=item and item.state
    local host,active = D.run~=nil,r and not r.paused
    local manage = active and (r.sandbox or D.CanReserve(ns.MyGUID()))
    f.auction:SetShown(host and active and state=="queued" and not r.current)
    f.reserve:SetShown(manage and state=="queued")
    f.release:SetShown(manage and state=="reserved")
    f.bid:SetShown(not host and state=="open" and not r.waiting and not r.paused)
    f.roll:SetShown(host and active and state=="tie")
    f.retry:SetShown(host and active and state=="review")
    f.cancel:SetShown(host and (state=="open" or state=="tie" or state=="review"))
    f.deliver:SetShown(host and state=="paid")
    f.undo:SetShown(host and (state=="paid" or state=="delivered"))
    f.requeue:SetShown(host and active and (state=="unclaimed" or state=="cancelled" or state=="reversed") and not item.requeued)
    K.ItemIcon(f.icon,item and item.id,item and item.label or (r and "Loot queue" or "How to raid"),f.item)
    f.time:SetText(K.Remaining(item))
    if item then
        f.state:SetText(states[state].."   ·   Min "..item.minimum)
        f.info:SetText(details(r,item))
        local prices=D.Prices(item.id)
        local text=#prices>0 and "Recent prices   "..table.concat(prices,"  /  ") or "No previous sales"
        if item.synced then text=text.."   ·   Receipt confirmed" end
        f.prices:SetText(text)
    else
        f.state:SetText(r and (host and "Find an item to queue" or "Waiting for the host") or "Main spec  >  Off spec  >  Pass")
        f.info:SetText(r and (host and "Choose Queue item, then start bidding or reserve a copy. The host locks their own choice first." or
            "An auction opens a private bid card here. The host confirms your maximum. You can change it until the timer ends.") or
            "Join a raid hosted by an SDM officer. A bid card opens when loot is ready.\n\nTry Solo practice with 65 simulated coins.")
        f.prices:SetText(r and r.practice and "Practice   ·   No real coins or loot" or "")
    end
end

local function header(f,r)
    local host = D.run
    f.solo:SetShown(not r)
    f.start:SetShown(not r and ns.IsOfficer())
    f.test:SetShown(host and r.practice)
    f.pause:SetShown(host~=nil)
    f.pause:SetText(r and r.paused and "Resume" or "Pause")
    f.finish:SetShown(host~=nil)
    f.queue:SetShown(host and f.tab=="loot" and not r.paused)
    f.wishes:SetShown(f.tab=="loot")
    f.standby:SetShown(host and f.tab=="attendance" and r.rules.standby and not r.paused)
    f.missing:SetShown(host and f.tab=="review" and not r.paused)
    local pending=0
    for _,issue in ipairs(host and host.issues or {}) do if not issue.resolved then pending=pending+1 end end
    f.tabs.review:SetText(pending>0 and ("Review ("..pending..")") or "Review")
    f.tabs.review:SetShown(host~=nil)
    local me=ns.MyGUID()
    local main=D.Main(me)
    local wallet=main and ns.ColoredName(main) or "Check main link"
    local amount=D.remote and D.remote.wallet==nil and "…" or D.Available(me)
    local account=D.Account(main)
    local unposted=account and account.earned-account.posted or r and r.earned or 0
    local breakdown=type(amount)=="number" and unposted>0 and ((amount-unposted).." + "..unposted.." = ") or ""
    f.wallet:SetText(("%s   ·   %s%s coins"):format(wallet,breakdown,amount))
    if r then
        local a=r.rules
        local mode = r.practice and "Practice" or "Live"
        f.name:SetText(("%s   ·   %s   ·   %d kills"):format(mode,r.name,r.kills))
        f.rules:SetText(("First pull +%d    Boss +%d    Finish +%d    %s    ·    Min %d    ·    %ds    ·    Host %s"):format(
            a.start,a.kill,a.finish,a.standby and "Standby +"..a.bench or "Standby off",a.minimum,a.seconds,ns.ColoredName(r.host)))
        local msg=r.waiting and "Waiting for the host. Bidding is paused." or r.paused or r.notice or (r.pull and "Encounter in progress. Bidding paused.")
            or (pending>0 and "Resolve the outstanding attendance decisions under Review before ending the raid.")
            or (r.practice and "Practice balances only. No coins will be posted.")
            or (host and ((r.lastSummary or "Earnings post at purchase or raid end.").."   ·   Ledger space "..ns.Coins.RaidRoom().." / "..ns.Coins.MAX_ENTRIES))
            or (("Host confirmed   ·   %d kills   ·   %d coins pending"):format(r.present or 0,r.earned or 0))
        f.message:SetText(msg)
    else
        f.name:SetText("No active Monkey Coin raid")
        f.rules:SetText("Only a raid started by an SDM officer awards coins. Solo practice stays on this character.")
        f.message:SetText(ns.IsOfficer() and "Join a raid to host. For a rehearsal, choose Group practice under Start raid." or
            "You can close this window. A bid card appears when your host opens an auction.")
    end
end

function K.Refresh()
    local f=UI.raid
    if not f or not f:IsShown() then return end
    if not D.db or not ns.ActiveGuild() then f:Hide() return end
    local r=D.run or D.remote
    if r~=f.raid then
        f.raid,f.selected,f.current = r,nil,nil
        f.queueList.offset=0
        if r or f.tab=="review" then f.tab="loot" end
    end
    header(f,r)
    for key,frame in pairs(f.pages) do
        frame:SetShown(f.tab==key)
        f.tabs[key]:SetSelected(f.tab==key)
    end
    if f.tab=="loot" then loot(f,r)
    elseif f.tab=="attendance" then attendance(f,r)
    elseif f.tab=="review" then review(f,D.run)
    elseif f.tab=="history" then f.history:SetItems(D.Report(f.query),true) end
end

function UI.OpenRaid()
    if not D.db or not ns.ActiveGuild() then return end
    UI.raid=UI.raid or build()
    UI.Present(UI.raid)
    K.Refresh()
end

ns.On("RaidChanged",K.Refresh)
ns.On("CoinsChanged",K.Refresh)
ns.On("RaidTick",function()
    local f=UI.raid
    if not f or not f:IsShown() or not f.raid or f.tab~="loot" then return end
    local item=f.raid.loot[f.selected]
    if item and item.state=="open" then f.time:SetText(K.Remaining(item)) end
end)
