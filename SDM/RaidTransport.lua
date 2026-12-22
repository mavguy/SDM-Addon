-- RaidTransport.lua. Small transient messages on their own prefix. A
-- guild-wide host lease has no bids, balances or item information. Only
-- all-guild raids can use RAID. Mixed rosters get targeted whispers.
local _, ns = ...
local D, Lib = ns.DKP, LibGuildSync
local N = {}
D.Net = N
local PREFIX = "SDMRaid1"
local result = Enum.SendAddonMessageResult or {}
local outbox, nextSend, last, budget = {}, 0, 0, 6

function N.Packet(...)
    local parts = {...}
    for i=1,select("#",...) do
        if parts[i] == nil then parts[i] = "" end
    end
    return table.concat(parts,"~")
end

local function enqueue(channel, guid, raw, key, priority, seconds)
    if #raw > 255 or not ns.ActiveGuild() then return false end
    local now = GetTime()
    for _,e in ipairs(outbox) do
        if e.guid == guid and e.key == key and e.channel == channel then
            e.raw,e.untilTime,e.priority = raw,now+seconds,priority
            return true
        end
    end
    if #outbox >= 256 then return false end
    outbox[#outbox+1] = {raw=raw, key=key, priority=priority, untilTime=now+seconds, channel=channel, guid=guid}
    D.Wake()
    return true
end

-- Priority zero is for private bid acknowledgements and deadline changes.
function N.Whisper(guid,raw,key,priority,seconds)
    if not guid or guid == ns.MyGUID() or not ns.Members()[guid] then return false end
    return enqueue("WHISPER",guid,raw,key,priority or 1,seconds or 15)
end

function N.Lease(raw)
    return enqueue("GUILD",nil,raw,"lease",-2,10)
end

local function fanout(roster,raw,key,priority)
    for guid,row in pairs(roster) do
        if row.presence ~= "offline" then N.Whisper(guid,raw,key,priority,25) end
    end
end

function N.Share(raw,key,priority)
    local roster, allGuild = D.Roster()
    if allGuild then
        enqueue("RAID",nil,raw,key,priority or 1,15)
    else
        fanout(roster,raw,key,priority or 1)
    end
end

function N.Pending() return #outbox > 0 end
function N.Clear()
    wipe(outbox)
    nextSend = 0
end

function N.Flush()
    local now = GetTime()
    if #outbox == 0 or not ns.ActiveGuild() or now < nextSend or D.Restricted() then return end
    budget = math.min(6, budget+math.max(0,now-last)*5)
    last = now
    local roster, allGuild = D.Roster()
    while budget >= 1 and #outbox > 0 do
        local index = 1
        for i=2,#outbox do
            if outbox[i].priority < outbox[index].priority then index = i end
        end
        local e = table.remove(outbox,index)
        local row = roster[e.guid]
        local officerOnly=e.key:sub(1,7)=="journal"
        -- A bid left in the queue during combat must not be transmitted
        -- after the UI has told its owner to resubmit.
        local v=D.remote
        local current=e.key~="bid" or v and v.pending and v.pending.raw==e.raw and not v.waiting and not v.paused
        if current and now < e.untilTime and (not e.guid or row and row.presence ~= "offline")
                and (not officerOnly or ns.IsOfficer() and ns.IsOfficer(e.guid)) then
            if e.channel == "RAID" and not allGuild then
                fanout(roster,e.raw,e.key,e.priority)
            else
                local target = e.guid and ns.Roster.NameOf(e.guid) or nil
                if not e.guid or target then
                    budget = budget-1
                    local code = Lib.Plain(ns.Try(C_ChatInfo.SendAddonMessage,PREFIX,e.raw,e.channel,target))
                    if code == (result.AddonMessageThrottle or 3) or code == (result.ChannelThrottle or 8)
                            or code == (result.AddOnMessageLockdown or 11) then
                        nextSend = now+0.6
                        table.insert(outbox,1,e)
                        break
                    end
                end
            end
        end
    end
end

-- Sender identity and permissions always come from the current rosters.
-- A public message can never act as a bid, result acknowledgment or request.
local private = { B=true,A=true,Q=true,W=true,M=true,V=true,F=true,T=true,J=true,K=true,Y=true }
local shared = { S=true,I=true,R=true }
ns.OnGameEvent("CHAT_MSG_ADDON",function(prefix,raw,channel,sender)
    if Lib.Plain(prefix) ~= PREFIX or not ns.ActiveGuild() then return end
    raw,channel,sender = Lib.Plain(raw),Lib.Plain(channel),Lib.Plain(sender)
    if type(raw) ~= "string" or #raw>255 or raw:find("[%c|]") or type(sender) ~= "string" then return end
    local guid = ns.Roster.GUIDOfSender(sender)
    if not guid or guid == ns.MyGUID() or not ns.Members()[guid] then return end
    local fields = {}
    for field in (raw.."~"):gmatch("([^~]*)~") do
        fields[#fields+1] = field
        if #fields > 35 then return end
    end
    local op, id = fields[1],fields[2]
    if not id or #id>32 or not id:match("^%x+%.%x+%.%d+$") then return end
    if op == "L" then
        if channel ~= "GUILD" or not ns.IsOfficer(guid) then return end
    else
        if channel ~= "WHISPER" and (channel ~= "RAID" or not shared[op]) then return end
        if not private[op] and not shared[op] then return end
        if not D.Roster()[guid] then return end
    end
    N.Receive(guid,op,fields)
end)
ns.On("Ready", function()
    ns.Try(C_ChatInfo.RegisterAddonMessagePrefix,PREFIX)
end)
