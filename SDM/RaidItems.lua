-- RaidItems.lua. Search the bundled Forever raid facts in memory. No inventory
-- or wishlist data goes over the wire, and no scan requests the whole cache.
local _, ns = ...
local D, Lib = ns.DKP, LibGuildSync
local catalog, byID, encounters
local function clean(s)
    local result=s:lower():gsub("’",""):gsub("'",""):gsub("[%s%p]+"," ")
    return strtrim(result)
end

local function searchFields(row)
    row.key=clean(row.name)
    row.search=clean(table.concat({row.name,row.source or "",row.slot or ""}," "))
    return row
end

local function buildCatalog()
    if catalog then return end
    local sources,rows=D.RaidCatalog(Lib.Plain(ns.Try(UnitFactionGroup,"player"))=="Horde")
    catalog,byID,encounters={},{},sources
    for _,v in ipairs(rows) do
        local first,second=sources[v[5]],sources[v[6]]
        local source=D.RaidNames[first[1]].." · "..first[2]
        if second then
            if first[2]==second[2] then
                source=D.RaidNames[first[1]].." / "..D.RaidNames[second[1]].." · "..first[2]
            else
                source=source.." / "..D.RaidNames[second[1]].." · "..second[2]
            end
        end
        local row=searchFields({id=v[1],quality=v[2],name=v[3],slot=v[4],source=source,
            raid=first[1],boss=first[2],other=second and second[1],otherBoss=second and second[2]})
        catalog[#catalog+1],byID[row.id]=row,row
    end
end

function D.CatalogItem(id)
    buildCatalog()
    return byID[id]
end

function D.RaidBosses(raid)
    buildCatalog()
    local names,seen={},{}
    for _,encounter in ipairs(encounters) do
        local key,boss=unpack(encounter)
        if (not raid or raid==key) and not seen[boss] then
            names[#names+1],seen[boss]=boss,true
        end
    end
    table.sort(names)
    return names
end

local function parse(value)
    local digits=value:match("^%d+$") or value:match("|Hitem:(%d+)[:|]")
        or value:match("^item:(%d+)$") or value:match("^item:(%d+):")
    if not digits then
        local host,path=value:match("^https?://([%w%.%-]+)/(.+)$")
        if host and (host=="wowhead.com" or host:match("%.wowhead%.com$")) then
            local number,tail=("/"..path):match("[/?]item=(%d+)(.*)$")
            if number and (tail=="" or tail:match("^[/?#&]")) then digits=number end
        end
    end
    local id=tonumber(digits)
    if D.Count(id,1,10000000) then
        return id,D.Text(value:match("|h%[(.-)%]|h"),44)
    end
end

local function plainLink(link)
    link=Lib.Plain(link)
    if type(link)=="string" then return parse(link) end
end

local function known(name)
    return name and name~="" and not name:match("^Item #%d+$")
end

local function rowFor(id,name,quality)
    local base=byID[id]
    if base then return base end
    return searchFields({id=id,name=known(name) and D.Text(name,44) or "Item #"..id,quality=quality})
end

-- A recently closed loot window is still useful when the officer starts
-- queuing. Keep one window in memory and never carry it into another run.
local recent,owner
local function lootWindow()
    local count=Lib.Number(ns.Try(GetNumLootItems)) or 0
    local loot={}
    for i=1,math.min(100,count) do
        local id,name=plainLink(ns.Try(GetLootSlotLink,i))
        if id then loot[id]=name end
    end
    return loot
end

local function rememberDrops()
    local r=D.run or D.remote
    if not r or r.sandbox then return end
    local drops=lootWindow()
    if next(drops) then recent,owner=drops,r.id end
end
ns.OnGameEvent("LOOT_READY",rememberDrops)
ns.OnGameEvent("LOOT_OPENED",rememberDrops)
ns.On("LeftHome",function() recent,owner=nil,nil end)

-- A picker takes one snapshot on opening. Filtering it for each keystroke
-- never walks bags or reads hundreds of item descriptions.
function D.ItemSources()
    buildCatalog()
    local r=D.run or D.remote
    local results={}
    local function add(id,name,source,quality)
        if not D.Count(id,1,10000000) then return end
        local entry=results[id]
        if not entry then
            entry={}
            results[id]=entry
        end
        if not entry.row or not known(entry.row.name) and known(name) then
            entry.row=rowFor(id,name,quality)
        end
        entry[source]=true
    end
    local drops=lootWindow()
    if not next(drops) and r and r.id==owner then drops=recent end
    for id,name in pairs(drops or {}) do add(id,name,"loot") end
    if C_Container and C_Container.GetContainerItemInfo then
        for bag=0,4 do
            local slots=Lib.Number(ns.Try(C_Container.GetContainerNumSlots,bag)) or 0
            for slot=1,math.min(slots,100) do
                local info=Lib.Plain(ns.Try(C_Container.GetContainerItemInfo,bag,slot))
                if type(info)=="table" then
                    local id,name=plainLink(info.hyperlink)
                    add(id or Lib.Number(info.itemID),name,"bags",Lib.Number(info.quality))
                end
            end
        end
    end
    for id,name in pairs(D.db and D.db.wishes or {}) do add(id,name,"wishes") end
    for _,item in pairs(r and r.loot or {}) do add(item.id,item.label,"queue") end
    return results
end

local function matches(row,words)
    for _,word in ipairs(words) do
        if not row.search:find(word,1,true) then return false end
    end
    return true
end

local function byName(a,b)
    return a.key<b.key or a.key==b.key and a.id<b.id
end

-- Returns the visible results and a safe default for submission. Never
-- pick the first of several items with the same name (e.g. quest books).
function D.SearchItems(input,filter,snapshot,boss)
    buildCatalog()
    input=strtrim(tostring(input or ""))
    filter=filter or "all"
    local id,name=parse(input)
    if id then
        local entry=snapshot and snapshot[id]
        local row=known(name) and searchFields({id=id,name=name}) or entry and entry.row or rowFor(id)
        return {row},row
    end
    local key=clean(input)
    if input~="" and (key=="" or input:match("^%d+$")) then return {} end
    local words,results={},{}
    for word in key:gmatch("%S+") do words[#words+1]=word end
    local exact,ambiguous
    local function consider(row)
        if not matches(row,words) then return end
        results[#results+1]=row
        if row.key==key then
            if exact then ambiguous=true end
            exact=row
        end
    end
    if filter=="all" or filter=="raids" or D.RaidNames[filter] then
        for _,row in ipairs(catalog) do
            local any=filter=="all" or filter=="raids"
            if (any or row.raid==filter) and (not boss or row.boss==boss)
                    or row.other and (any or row.other==filter) and (not boss or row.otherBoss==boss) then
                consider(row)
            end
        end
    end
    if filter=="all" or filter=="loot" or filter=="bags" or filter=="wishes" then
        for item,entry in pairs(snapshot or D.ItemSources()) do
            if filter=="all" and not byID[item] or entry[filter] then consider(entry.row) end
        end
        if filter=="all" and not exact and key~="" then
            local found=Lib.Number(ns.Try(C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant,input))
            if D.Count(found,1,10000000) then
                local row=rowFor(found,input)
                local seen=false
                for _,v in ipairs(results) do if v.id==found then row,seen=v,true break end end
                if not seen then results[#results+1]=row end
                exact=row
            end
        end
        table.sort(results,byName)
    end
    if key~="" and not ambiguous then
        if exact then return results,exact end
        if #results==1 then return results,results[1] end
    end
    return results
end

function D.Item(input)
    local id,name
    if type(input)=="table" then
        id,name=input.id,D.Text(input.name,44)
    else
        input=strtrim(tostring(input or ""))
        if input=="" then return end
        id,name=parse(input)
        if not id then
            local _,match=D.SearchItems(input)
            if not match then return end
            id,name=match.id,match.name
        end
    end
    if not D.Count(id,1,10000000) then return end
    if not known(name) then
        local data=D.CatalogItem(id)
        name=data and data.name or Lib.Plain(ns.Try(C_Item and C_Item.GetItemInfo or GetItemInfo,id))
    end
    name=D.Text(name,44)
    return id,name~="" and name or "Item #"..id
end
