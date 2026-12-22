-- RaidControls.lua. Keep each editor bound to the session and copy that
-- opened it, even if a new auction arrives while someone is typing.
local _, ns = ...
local D, UI, Lib = ns.DKP, ns.UI, LibGuildSync
local K = {}
UI.DKP = K

function K.Window(width, height, x, y)
    local f = UI.Panel(UIParent, ns.COLORS.bg, ns.COLORS.lineHover)
    f:Hide()
    f:SetSize(width,height)
    f:SetPoint("CENTER",x,y)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving)
    f:SetScript("OnDragStop",f.StopMovingOrSizing)
    return f
end

function K.Label(parent, x, y, width, color, font, height)
    local t = UI.Text(parent,font or "GameFontHighlightSmall",color)
    t:SetPoint("TOPLEFT",x,-y)
    t:SetWidth(width)
    t:SetJustifyV("TOP")
    t:SetWordWrap(height ~= nil)
    if height then t:SetHeight(height) end
    return t
end

function K.Button(parent, x, y, w, name, fn, tip)
    local b = UI.FlatButton(parent,name,w,25,fn)
    b:SetPoint("TOPLEFT",x,-y)
    if tip then UI.Tip(b,name,tip) end
    return b
end

function K.Remaining(item)
    if not item or item.state ~= "open" then return "" end
    if not item.due then return "Paused" end
    return math.max(0,item.due-Lib.Now()).."s"
end

function K.Act(ok, why)
    if not ok and UI.raid then UI.raid.message:SetText(ns.Paint("red",why or "Action unavailable.")) end
end

local function editor(title, fields, submit, action, width)
    local raid = D.run or D.remote
    return UI.Dialog(title,fields,function(values)
        if raid ~= (D.run or D.remote) or not ns.ActiveGuild() then return false,"Raid changed. Reopen this window." end
        local ok,why = submit(values)
        if not ok then return false,why end
        return true
    end,{ok=action,width=width or 406})
end

local function number(key,label,value,hint)
    return {key=key,label=label,kind="number",default=value,width=80,max=5,hint=hint}
end

function K.Start()
    local events = {{"","Unscheduled raid"}}
    for _,item in ipairs(ns.Events.All()) do
        if math.abs(item.gig.at-Lib.Now()) < ns.DAY * 2 then
            events[#events+1] = {item.key,item.gig.ti.." · "..ns.When(item.gig.at)}
        end
    end
    local _,place = D.Instance()
    local info=D.Preflight()
    local fields = {
        {key="name",label="Raid name",default=place or "Monkey Coin raid",width=356,max=36},
        {key="event",label="Compare attendance with",kind="choice",options=events,default="",width=366},
        {key="practice",label="Mode",kind="choice",width=366,default=false,
            options={{false,"Live raid · use real Monkey Coins"},{true,"Group practice · simulated balances"}}},
        number("seconds","Auction length",30,"Seconds  ·  10 to 120"),
        number("minimum","Minimum bid",1,"Coins  ·  editable for each item"),
        number("start","First pull bonus",1,"After the first kill"),
        number("kill","Each boss kill",2,"Present at pull and kill"),
        number("finish","Finish bonus",1,"Present at end with at least half the kills"),
        number("bench","Standby per kill",0,"0 disables standby  ·  suggested rate 1"),
        {key="preflight",kind="custom",label="Raid check",build=function(parent)
            local f=UI.Panel(parent)
            f:SetSize(403,53)
            K.Label(f,8,7,386,"muted"):SetText(("%d / %d guild  ·  %d mains  ·  %d shared  ·  %d ineligible"):format(
                info.guild,info.count,info.mains,info.duplicates,info.unlinked))
            K.Label(f,8,28,386,"gold"):SetText(("Master looter %s   ·   %d free ledger slots"):format(
                info.master and ns.ColoredName(info.master) or "—",info.slots))
            return f
        end},
    }
    local dialog=editor("Start a Monkey Coin raid",fields,function(t)
        if not t.seconds or not t.minimum or not t.start or not t.kill or not t.finish or not t.bench then
            return false,"Enter each timer and rate."
        end
        t.standby = t.bench > 0
        if t.event == "" then t.event=nil end
        return D.Start(t)
    end,"Start raid",430)
    dialog:SetClampedToScreen(true)
end

local function selectCopy(f, i, why)
    if not i then return false,why end
    f.selected = i
    f.queueList.offset = math.max(0,i-f.queueList:Visible())
    K.Refresh()
    return true
end

function K.Queue(f)
    local r = D.run
    if not r then return end
    local fields=K.ItemFields()
    fields[#fields+1]=number("copies","Copies",1,"Each copy has a separate auction")
    fields[#fields+1]=number("minimum","Minimum bid",r.rules.minimum,"Coins")
    local dialog=editor("Queue loot",fields,function(t)
        if not t.minimum or not t.copies then return false,"Enter both copies and minimum." end
        return selectCopy(f,D.Queue(K.Picked(t.item),t.minimum,t.copies))
    end,"Queue",500)
    K.BindPicker(dialog,true)
end

function K.Wishes()
    local dialog=editor("Private wishlist",K.ItemFields(),function(t)
        return D.Wish(K.Picked(t.item))
    end,"Add",500)
    K.BindPicker(dialog,false)
end

local function orderPlayers(opts)
    table.sort(opts,function(a,b) return ns.NameOf(a[1])<ns.NameOf(b[1]) end)
end

local reserveDialog,recipient
local function recipients()
    local opts,roster={},D.Recipients()
    for guid in pairs(roster) do opts[#opts+1]={guid,ns.ColoredName(guid)} end
    orderPlayers(opts)
    if not (D.run and D.run.sandbox) then table.insert(opts,1,{"","Choose a guild raider"}) end
    return opts,roster
end

local function refreshRecipients()
    if not recipient or not reserveDialog:IsShown() or reserveDialog.widgets[2]~=recipient then return end
    local opts,roster=recipients()
    if not roster[recipient.get()] then recipient:Pick("") end
    recipient:SetOptions(opts)
end
ns.OnGameEvent("GROUP_ROSTER_UPDATE",refreshRecipients)
ns.On("RosterUpdated",refreshRecipients)

function K.Reserve(i)
    local solo=D.run and D.run.sandbox
    reserveDialog=editor("Reserve copy #"..i.." outside DKP",{
        {key="to",label="Guild member in this raid",kind="choice",options=recipients(),
            default=solo and ns.MyGUID() or "",width=352},
        {key="why",label="Reason shown to the raid",max=42,width=346},
    },function(t) return D.Reserve(i,t.to,t.why) end,"Reserve")
    recipient=reserveDialog.widgets[2]
end

function K.Open(i)
    local item = D.run and D.run.loot[i]
    if not item then return end
    editor("Open bidding for copy #"..i,{
        {key="kind",kind="choice",label="Lock your own bid before bidding opens",width=332,default="PASS",
            options={{"PASS","Pass"},{"MS","Main spec"},{"OS","Off spec"}}},
        number("max","Your private maximum  ·  ignored when passing",item.minimum,
            ("Min %d   ·   Available %d"):format(item.minimum,D.Available(ns.MyGUID()))),
    },function(t)
        return D.Open(i,t.kind,t.kind=="PASS" and 0 or t.max)
    end,"Open bids")
end

function K.Reason(title, action, submit)
    editor(title,{{key="why",label="Reason for the raid log",max=56,width=352}},
        function(t) return submit(t.why) end,action)
end

function K.Standby()
    local opts = {}
    for guid,member in pairs(ns.Members()) do
        if member.on and D.Main(guid) then opts[#opts+1] = {guid,ns.ColoredName(guid)} end
    end
    orderPlayers(opts)
    editor("Standby check-in",{
        {key="who",label="Online guildmate outside the raid",kind="choice",options=opts,
            default=opts[1] and opts[1][1],width=330},
        {key="add",label="Check availability with the player first",kind="choice",width=330,default=true,
            options={{true,"Add to standby"},{false,"Remove from standby"}}},
    },function(t) return D.Standby(t.who,t.add) end,"Apply")
end

function K.Missing()
    editor("Record a missed encounter",{
        {key="id",kind="number",label="Encounter ID",width=104,max=8},
        {key="name",label="Boss name  ·  review each raider before paying",width=350,max=44},
    },function(t)
        if D.Text(t.name,44)=="" then return false,"Enter the boss name." end
        return D.MissingBoss(t.id,t.name)
    end,"Review")
end

local function results(parent,info,practice)
    local p=UI.Panel(parent)
    p:SetSize(520,295)
    p.totals=K.Label(p,12,11,496,"gold","GameFontHighlight")
    p.totals:SetText(("%d earned    ·    %d spent    ·    Net %+d    ·    %d pending"):format(
        info.earned,info.spent,info.earned-info.spent,info.pending))
    local loot=K.Label(p,12,36,496,"muted")
    loot:SetText(("%d bosses     %d sales     %d reserved     %d refunds     %d awaiting sync"):format(
        info.kills,info.sales,info.reserved,info.refunds,info.unconfirmed))
    local cols={ {12,170,"Main","name"}, {186,50,"Kills","kills"}, {241,60,"Earned","earned"},
        {306,55,"Spent","spent"}, {366,53,"Net","net"}, {427,70,"Pending","pending"} }
    for _,v in ipairs(cols) do K.Label(p,v[1],61,v[2],"acid"):SetText(v[3]) end
    p.list=UI.List(p,23,function(row)
        for _,v in ipairs(cols) do row[v[4]]=K.Label(row,v[1],5,v[2],"white") end
    end,function(row,data)
        for _,v in ipairs(cols) do row[v[4]]:SetText(v[4]=="name" and ns.ColoredName(data.main) or tostring(data[v[4]])) end
    end)
    p.list:SetSize(518,161)
    p.list:SetPoint("TOPLEFT",0,-82)
    p.list.emptyMessage="No attendance or purchases recorded."
    p.list:SetItems(info.rows)
    local note=K.Label(p,12,255,496,"muted",nil,30)
    note:SetText(practice and "Practice ends here. All simulated balances are discarded." or
        ("Includes %d finish coins. Posting %d entries with %d ledger slots available."):format(
            info.bonus,info.entries,ns.Coins.RaidRoom()))
    return p
end

function K.End()
    local r = D.run
    if not r then return end
    local ok,err=D.Reconcile(true)
    if not ok then K.Act(ok,err) return end
    local info=D.Summary()
    local action = r.practice and "End practice" or "Post & end"
    editor(r.practice and "End practice?" or "Review raid rewards",{
        {key="summary",kind="custom",label="Totals by main, including the finish bonus",
            build=function(parent) return results(parent,info,r.practice) end},
    },function() return D.Finish(info.key) end,action,544)
end

function K.Actions(f, parent)
    local function add(x,y,w,name,fn,tip)
        return K.Button(parent,x,y,w,name,function() fn(f.selected) end,tip)
    end
    f.auction = add(14,224,176,"Start bidding",K.Open)
    f.reserve = add(198,224,162,"Reserve",K.Reserve,"Set this copy aside with a reason. No coins change hands.")
    f.release = add(14,224,176,"Release",function(i) K.Act(D.Release(i)) end)
    f.bid = add(14,224,176,"Show bid card",function() K.ShowCard() end)
    f.roll = add(14,224,176,"Roll off",function() K.Act(D.Roll()) end,"Each tied player gets one roll from 1 to 100.")
    f.retry = add(14,224,176,"Retry settlement",function() K.Act(D.Retry()) end)
    f.cancel = add(198,224,162,"Cancel auction",function(i)
        K.Reason("Cancel auction #"..i,"Cancel bids",function(note)
            if not D.Auction() or D.Auction().index~=i then return false,"Auction changed." end
            return D.Cancel(note)
        end)
    end)
    f.deliver = add(14,224,176,"Mark delivered",function(i) K.Act(D.Deliver(i)) end,
        "Give out the item in WoW first. This button only records delivery.")
    f.undo = add(198,224,162,"Undo charge",function(i)
        K.Reason("Refund purchase #"..i,"Refund",function(note) return D.Undo(i,note) end)
    end)
    f.requeue = add(14,224,176,"Requeue copy",function(i) K.Act(selectCopy(f,D.Requeue(i))) end)
end
