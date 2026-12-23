-- RaidCard.lua. Never focus an edit box automatically. No private bid
-- is echoed to chat, another bidder, the raid log or a tooltip.
local _, ns = ...
local D, UI, Lib = ns.DKP, ns.UI, LibGuildSync
local K = UI.DKP
local label,button = K.Label,K.Button
local function build()
    local c=K.Window(336,218,250,95)
    c.icon=K.ItemSlot(c,37,280)
    c.icon:SetPoint("TOPLEFT",12,-12)
    c.mode=label(c,60,10,220,"gold")
    c.name=label(c,60,29,236,"white","GameFontHighlight")
    c.timer=label(c,258,60,66,"acid","GameFontNormalLarge")
    c.wallet=label(c,13,62,237,"gold","GameFontHighlight")
    c.prompt=label(c,13,91,87,"muted")
    c.prompt:SetText("Maximum")
    c.amount=UI.Input(c,81,5)
    c.amount:SetPoint("TOPLEFT",17,-113)
    local function bid(kind)
        local ok,err=D.Bid(kind,tonumber(c.amount:GetText()))
        if not ok then c.status:SetText(ns.Paint("red",err)) else c.amount:ClearFocus() end
    end
    c.ms=button(c,111,89,103,"Main spec",function() bid("MS") end)
    c.os=button(c,220,89,103,"Off spec",function() bid("OS") end)
    c.pass=button(c,111,119,212,"Pass",function() bid("PASS") end,"Withdraw your current bid.")
    c.status=label(c,13,155,310,"acid","GameFontHighlight",30)
    c.hint=label(c,13,187,311,"muted",nil,28)
    c.hint:SetText("Main spec first. Pay up to 1 above the next bid in your group, or the minimum if bidding alone.")
    local mini=K.Window(140,35,250,95)
    c.compact=mini
    -- Over the raid desk, the main window and SDM's editors.
    c:SetFrameStrata("DIALOG")
    mini:SetFrameStrata("DIALOG")
    mini.open=button(mini,4,5,132,"Bid",function() K.ShowCard() end)
    c.mini=button(c,297,8,30,"–",function()
        c.small=true
        c:Hide()
        UI.Present(mini)
    end,"Minimize the bid card.")
    c:SetScript("OnHide",function() c.amount:ClearFocus() end)
    return c
end

local function hide()
    local c=UI.raidCard
    if c then c:Hide() c.compact:Hide() end
end

-- The timer is running, so come up in front. Refreshes of a visible card
-- leave the order alone, or it would jump over a window just clicked.
local function reveal(f,on)
    if on and not f:IsShown() then UI.Present(f) else f:SetShown(on) end
end

local function updateTime(c,item)
    local time=K.Remaining(item)
    if c.lastTime~=time then
        c.lastTime=time
        c.timer:SetText(time)
        c.compact.open:SetText("Bid   ·   "..time)
    end
end

local function refresh()
    local v,item=D.remote,D.Auction()
    if not v or not item or item.state~="open" or v.paused or v.waiting or not item.due
            or Lib.Now()>=item.due or D.Restricted() then
        hide()
        return
    end
    UI.raidCard=UI.raidCard or build()
    local c=UI.raidCard
    if c.raid~=v or c.index~=item.index then
        c.raid,c.index,c.small,c.known=v,item.index,false,nil
        c.amount:SetText(tostring(item.minimum))
        K.ItemIcon(c.icon,item.id,item.label,c.name)
    end
    local mine=v.myBid
    local prompt=v.practice and "PRACTICE" or "MONKEY COINS"
    if D.db.wishes[item.id] then prompt=prompt.."   ·   WANTED" end
    c.mode:SetText(prompt.."   /   #"..item.index)
    c.wallet:SetText(("Min %d   ·   Available %s"):format(item.minimum,v.wallet or "…"))
    local status="Enter a private maximum."
    if mine then
        status="Accepted   ·   "..(mine.kind=="PASS" and "Pass" or mine.kind.."   "..mine.amount.." coins")
        if mine.kind~="PASS" and not c.known then c.amount:SetText(tostring(mine.amount)) end
        c.known=true
    end
    if v.notice then status=v.notice end
    if v.pending then status="Pending   ·   Waiting for the host" end
    if not D.Main(ns.MyGUID()) then status="Ask an officer to check your main link."
    elseif v.wallet==nil then status="Checking your balance…"
    elseif v.wallet<item.minimum and not mine then status="Below the minimum. You can pass." end
    c.status:SetText(status)
    local ready=not v.pending and v.wallet~=nil and D.Main(ns.MyGUID())~=nil
    c.ms:SetEnabled(ready and v.wallet>=item.minimum)
    c.os:SetEnabled(ready and v.wallet>=item.minimum)
    c.pass:SetEnabled(ready)
    updateTime(c,item)
    reveal(c,not c.small)
    reveal(c.compact,c.small)
end

function K.ShowCard()
    if UI.raidCard then UI.raidCard.small=false end
    refresh()
    if UI.raidCard and UI.raidCard:IsShown() then UI.Present(UI.raidCard) end
end

local function notice(title,text)
    if D.Restricted() then return end
    local box=UI.raidNotice
    if not box then
        box=K.Window(362,76,248,228)
        UI.raidNotice=box
        box.title=label(box,12,10,300,"gold","GameFontHighlight")
        box.detail=label(box,12,32,336,"white",nil,38)
        button(box,324,7,30,"×",function() box:Hide() end)
    end
    box.title:SetText(title)
    box.detail:SetText(text)
    box:Show()
    local expires=GetTime()+9
    box.expires=expires
    C_Timer.After(9,function() if box.expires==expires then box:Hide() end end)
end

local last,seen
local function announce()
    local v=D.remote
    if last~=v then
        last,seen=v,{}
        if UI.raidNotice then UI.raidNotice:Hide() end
    end
    if not v or D.Restricted() then return end
    for i=1,v.total do
        local item=v.loot[i]
        if item and seen[i]~=item.state then
            local s=item.state
            if s=="reserved" and item.recipient then
                notice("Reserved   ·   "..item.label,D.RecipientName(item).."   ·   "..(item.reason or "No charge"))
            elseif s=="queued" and D.db.wishes[item.id] then
                notice("Wishlist   ·   "..item.label,"Copy #"..i.." is queued for this raid.")
            elseif s=="paid" or s=="delivered" and not seen[i] and i==v.lastItem then
                local why=item.second>0 and ("Next bid "..item.second.." · capped at the winning maximum") or "Only eligible bid · minimum price"
                notice(item.label,("%s   ·   %s   ·   %d coins\n%s"):format(ns.ColoredName(item.winner),item.kind,item.price,why))
            elseif s=="reversed" or s=="cancelled" or s=="unclaimed" or s=="tie" then
                local why=({reversed="Charge refunded",cancelled="Cancelled",unclaimed="No bids",tie="Tie · waiting for a roll-off"})[s]
                notice(item.label,why)
            end
            if s~="reserved" or item.recipient then seen[i]=s end
        end
    end
end

ns.On("RaidChanged",function() refresh() announce() end)
ns.On("RaidTick",function()
    local c,item=UI.raidCard,D.remote and D.Auction()
    if not item or item.state~="open" then return end
    if D.Restricted() or not item.due or Lib.Now()>=item.due then hide()
    elseif c and (c:IsShown() or c.compact:IsShown()) then updateTime(c,item)
    else refresh() end
end)
