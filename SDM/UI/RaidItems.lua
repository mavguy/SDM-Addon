-- RaidItems.lua. Reuse the row under the mouse so clicking its icon still
-- selects the row. Details and the bid card have a separate hover target.
local _,ns=...
local D,UI,Lib=ns.DKP,ns.UI,LibGuildSync
local K=UI.DKP
local slots,waiting={},{}
local hovered

local function leave(icon)
    if hovered~=icon then return end
    hovered=nil
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(icon.hover)) then
        GameTooltip:Hide()
    end
end

local function tooltip(icon)
    if not icon.id or not GameTooltip then return leave(icon) end
    hovered=icon
    GameTooltip:SetOwner(icon.hover,"ANCHOR_RIGHT")
    local ok=GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID,GameTooltip,icon.id)
    if not ok and GameTooltip.SetHyperlink then
        ok=pcall(GameTooltip.SetHyperlink,GameTooltip,"item:"..icon.id)
    end
    if not ok then GameTooltip:SetText(icon.label or ("Item #"..icon.id)) end
    GameTooltip:Show()
end

function K.ItemSlot(parent,size,width)
    local icon=UI.Icon(parent,size)
    icon:SetTexCoord(.07,.93,.07,.93)
    local border=parent:CreateTexture(nil,"BORDER")
    border:SetTexture(UI.WHITE)
    border:SetPoint("TOPLEFT",icon,"TOPLEFT",-2,2)
    border:SetPoint("BOTTOMRIGHT",icon,"BOTTOMRIGHT",2,-2)
    border:Hide()
    local hover=parent
    if width then
        hover=CreateFrame("Frame",nil,parent)
        hover:SetPoint("TOPLEFT",icon,"TOPLEFT",-2,2)
        hover:SetSize(width,size+4)
        hover:EnableMouse(true)
    end
    hover:SetScript("OnEnter",function() tooltip(icon) end)
    hover:SetScript("OnLeave",function() leave(icon) end)
    hover:SetScript("OnHide",function() leave(icon) end)
    icon.border,icon.hover=border,hover
    slots[#slots+1]=icon
    return icon
end

local function qualityColor(q)
    local color=q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if color and color.r then return color.r,color.g,color.b end
    if q then
        local r,g,b=ns.Try(C_Item and C_Item.GetItemQualityColor or GetItemQualityColor,q)
        if Lib.Number(r) and Lib.Number(g) and Lib.Number(b) then return r,g,b end
    end
    return unpack(ns.COLORS.muted,1,3)
end

local function paint(icon,loaded)
    local id=icon.id
    local label=icon.label
    local r,g,b=unpack(ns.COLORS.white,1,3)
    if not id then
        icon:SetTexture(ns.MEDIA.."Tabard64")
        icon.border:Hide()
    else
        local name,_,quality=ns.Try(C_Item and C_Item.GetItemInfo or GetItemInfo,id)
        name,quality=Lib.Plain(name),Lib.Number(quality)
        local image=Lib.Plain(ns.Try(C_Item and C_Item.GetItemIconByID or GetItemIcon,id))
        icon:SetTexture(image or "Interface\\Icons\\INV_Misc_QuestionMark")
        local data=D.CatalogItem(id)
        if not label or label=="" or label=="Item #"..id then
            label=name or data and data.name or ("Item #"..id)
        end
        r,g,b=qualityColor(quality or icon.fallback or data and data.quality)
        icon.border:SetVertexColor(r,g,b,1)
        icon.border:Show()
        -- Only visible slots need live metadata. Coalesce repeated copies
        -- and don't request again from inside an item completion event.
        if not loaded and (not name or not quality or not image) and not waiting[id] then
            waiting[id]=true
            ns.Try(C_Item and C_Item.RequestLoadItemDataByID,id)
        end
    end
    if icon.caption then
        icon.caption:SetText((icon.prefix or "")..(label or ""))
        icon.caption:SetTextColor(r,g,b)
    end
    if hovered==icon then tooltip(icon) end
end

function K.ItemIcon(icon,id,label,caption,prefix,fallback)
    if icon.id==id and icon.label==label and icon.prefix==prefix and icon.caption==caption
            and icon.fallback==fallback then return end
    icon.id,icon.label,icon.caption,icon.prefix,icon.fallback=id,label,caption,prefix,fallback
    paint(icon)
end

local function itemReady(id,success)
    id=Lib.Number(id)
    if not id or not waiting[id] then return end
    waiting[id]=nil
    if Lib.Plain(success)==false then return end
    for _,icon in ipairs(slots) do
        if icon.id==id then paint(icon,true) end
    end
end
ns.OnGameEvent("ITEM_DATA_LOAD_RESULT",itemReady)
ns.OnGameEvent("GET_ITEM_INFO_RECEIVED",itemReady)

-- Both editors use the same six recycled rows. Filters and selection reset
-- on each opening. Changing the input invalidates the previous selection.
local picker
local function selectRow(p,row)
    p.selected=row
    local wanted=row and D.db and D.db.wishes[row.id]
    local action=p.queue and "Queue" or wanted and "Remove" or "Add"
    p.dialog.ok:SetText(action)
    p.dialog.error:SetText("")
    p.selection:SetText(row and (row.name.."  ·  #"..row.id) or "Choose an item")
end

local function search(p,text,refresh)
    p.query=text
    local rows,selected=D.SearchItems(text,p.filter,p.snapshot,p.boss)
    if refresh then
        -- An open loot window can change underneath a player. Keep an
        -- explicit choice by ID, never replace it with a different item.
        selected=nil
        if p.selected then
            for _,row in ipairs(rows) do
                if row.id==p.selected.id then selected=row break end
            end
        end
    end
    selectRow(p,selected)
    p.count:SetText(#rows==1 and "1 item" or #rows.." items")
    p.list.emptyMessage=({loot="No matching drops. Open a loot window during the raid.",
        wishes="No matching wishes. Find an item under All to add one.",
        bags="No matching items in your bags."})[p.filter] or "No match. Try fewer words, paste a link or drag an item."
    p.list:SetItems(rows,refresh)
end

local function filter(p,key,boss)
    p.filter,p.boss=key,boss
    local raid=D.RaidNames[key] and key or nil
    for name,tab in pairs(p.tabs) do tab:SetSelected(name==key or raid and name=="raids") end
    p.raids:Refresh()
    local options={{"","All bosses"}}
    for _,name in ipairs(D.RaidBosses(raid)) do options[#options+1]={name,name} end
    p.bosses:SetOptions(options)
    search(p,p.box:GetText())
end

local function openPicker()
    return picker and picker:IsShown() and picker.dialog:IsShown() and picker.dialog.widgets[4]==picker
end

local function refreshInventory()
    if not openPicker() then return end
    ns.Debounce("RaidLootPicker",.15,function()
        if not openPicker() then return end
        picker.snapshot=D.ItemSources()
        search(picker,picker.box:GetText(),true)
    end,.45)
end
ns.OnGameEvent("LOOT_READY",refreshInventory)
ns.OnGameEvent("LOOT_OPENED",refreshInventory)
ns.OnGameEvent("BAG_UPDATE_DELAYED",refreshInventory)

local function receive()
    local kind,id,link=ns.Try(GetCursorInfo)
    if Lib.Plain(kind)~="item" or not D.Count(Lib.Number(id),1,10000000) then return end
    link=Lib.Plain(link)
    local value=type(link)=="string" and link:find("|Hitem:"..id.."%D") and link or tostring(id)
    picker.box:SetText(value)
    if picker.query~=value then search(picker,value) end
    if ClearCursor then ClearCursor() end
end

-- The small +/- control saves immediately so a player can mark several
-- drops from one boss without losing their search or scroll position.
local function quickWish(p,row)
    if p.queue or not openPicker() then return end
    if not ns.ActiveGuild() or not D.db or p.raid~=(D.run or D.remote) then
        p.dialog.error:SetText("Raid changed. Reopen this window.")
        return
    end
    local item=row.item
    local ok,why=D.Wish(item)
    if not ok then p.dialog.error:SetText(why) return end
    p.dialog.cancel:SetText("Done")
    p.snapshot=D.ItemSources()
    p.selected=nil
    search(p,p.box:GetText(),true)
    p.selection:SetText((D.db.wishes[item.id] and "Added   ·   " or "Removed   ·   ")..item.name)
end

local function build(parent)
    local p=CreateFrame("Frame",nil,parent)
    p.dialog,p.tabs=parent,{}
    p:SetSize(476,322)
    p.clear=UI.FlatButton(p,"Clear",56,22,function()
        p.box:SetText("")
        if p.query~="" then search(p,"") end
        p.box:SetFocus()
    end)
    local choices={{"raids","All raids"}}
    for _,key in ipairs({"BARROW","HYJAL","ONYXIA"}) do choices[#choices+1]={key,D.RaidNames[key]} end
    p.raids=UI.Choice(p,158,choices,function() return p.filter end,function(key) filter(p,key) end)
    p.raids:SetPoint("TOPLEFT",0,-28)
    p.bosses=UI.Choice(p,214,{},function() return p.boss or "" end,function(boss)
        filter(p,D.RaidNames[p.filter] and p.filter or "raids",boss~="" and boss or nil)
    end)
    p.bosses:SetPoint("TOPLEFT",164,-28)
    for _,v in ipairs({{"all","All",0,66},{"raids","Raid loot",72,102},{"loot","Drops",180,85},
            {"bags","Bags",271,85},{"wishes","Wishlist",362,113}}) do
        local key=v[1]
        local tab=UI.FlatButton(p,v[2],v[4],22,function() filter(p,key) end)
        tab:SetPoint("TOPLEFT",v[3],0)
        p.tabs[key]=tab
    end
    p.list=UI.List(p,39,function(row)
        row.icon=K.ItemSlot(row,29)
        row.icon:SetPoint("LEFT",5,0)
        row.name=K.Label(row,43,3,304,"white","GameFontHighlight")
        row.note=K.Label(row,43,21,387,"muted")
        row.number=K.Label(row,350,4,76,"dim")
        row.wish=UI.FlatButton(row,"+",26,24,function() quickWish(p,row) end)
        row.wish:SetPoint("RIGHT",-5,0)
        UI.Tip(row.wish,function()
            return row.wish.selected and "Remove from wishlist" or "Add to wishlist"
        end,"Save this change and keep browsing.")
        row.number:SetJustifyH("RIGHT")
        row:SetScript("OnClick",function(self)
            selectRow(p,self.item)
            p.list:Update()
        end)
        row:SetScript("OnReceiveDrag",receive)
    end,function(row,item)
        local data=D.CatalogItem(item.id)
        local entry=p.snapshot[item.id]
        local parts={}
        if entry then
            if entry.wishes then parts[#parts+1]=ns.Paint("gold","Wanted") end
            if entry.loot then parts[#parts+1]="Drops" end
            if entry.bags then parts[#parts+1]="Bags" end
            if entry.queue then parts[#parts+1]="Queued" end
        end
        if data then
            parts[#parts+1]=data.source
            if data.slot~="" then parts[#parts+1]=data.slot end
        end
        if #parts==0 then parts[1]="Item link or ID" end
        K.ItemIcon(row.icon,item.id,item.name,row.name,nil,item.quality)
        row.wish:SetShown(not p.queue)
        if not p.queue then
            local wanted=entry and entry.wishes
            row.wish:SetSelected(wanted)
            row.wish:SetText(wanted and "–" or "+")
        end
        row.number:SetText("#"..item.id)
        row.note:SetText(table.concat(parts,"  ·  "))
        UI.Shade(row,item==p.selected)
    end)
    p.list:SetPoint("TOPLEFT",0,-57)
    p.list:SetSize(476,234)
    p.selection=K.Label(p,4,301,467,"acid")
    p.count=K.Label(p,385,33,84,"muted")
    p.count:SetJustifyH("RIGHT")
    p:EnableMouse(true)
    p:SetScript("OnReceiveDrag",receive)
    return p
end

function K.ItemFields()
    return {
        {key="item",label="Search by item, boss, raid or slot  ·  Paste a link or drag an item",width=403,max=512},
        {key="picker",kind="custom",label="Browse loot",build=function(parent)
            picker=picker or build(parent)
            picker:ClearAllPoints()
            picker:Show()
            return picker
        end},
    }
end

function K.BindPicker(dialog,queue)
    local p=picker
    p.box,p.queue,p.snapshot=dialog.widgets[2],queue,D.ItemSources()
    p.raid=D.run or D.remote
    p.clear:ClearAllPoints()
    p.clear:SetPoint("LEFT",p.box,"RIGHT",9,0)
    p.box:SetScript("OnReceiveDrag",receive)
    p.box:SetScript("OnTextChanged",function(self) search(p,self:GetText()) end)
    p.box:SetScript("OnEnterPressed",function() dialog.ok:Click() end)
    filter(p,"all")
end

function K.Picked(input)
    if picker.query~=input then search(picker,input) end
    return picker.selected
end
