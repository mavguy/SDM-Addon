-- RaidSession.lua. One local officer owns the run. Per-character journals
-- survive /reload. Unposted earnings are spendable only with this host.
local _, ns = ...
local Lib, D, Coins = LibGuildSync, ns.DKP, ns.Coins
local function plain(fn, ...) return Lib.Plain(ns.Try(fn, ...)) end

-- Only solo practice is local. Network and group callers always check chat.
function D.Restricted(sandbox)
    if plain(InCombatLockdown) == true then return true, "Wait until combat ends." end
    if sandbox == true then return false end
    if ns.Comm.IsPaused() or plain(C_ChatInfo.InChatMessagingLockdown) == true
        or plain(C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) == true then
        return true, "Add-on messages are paused. Try again shortly."
    end
    return false
end

function D.InRaid()
    return plain(IsInRaid) == true
end

function D.Main(guid)
    local main = ns.Members()[guid] and ns.MainOf(guid)
    if main and ns.Members()[main] and ns.IsMain(main) and ns.IsMemberPlus(main) then return main end
end

-- A map ID alone cannot prove a player is in the instance. Use the actual
-- raid roster and online state. Unavailable zone data goes to review.
function D.Instance()
    local place, kind, difficulty, _, _, _, _, map = ns.Try(GetInstanceInfo)
    if Lib.Plain(kind) == "raid" and Lib.Number(map) and map>0 and Lib.Number(difficulty) then
        return map .. ":" .. difficulty, Lib.Plain(place)
    end
end

function D.Roster()
    local byGUID, allGuild, total = {}, true, 0
    if not D.InRaid() then return byGUID, false, 0 end
    local count = math.min(40, Lib.Number(ns.Try(GetNumGroupMembers)) or 0)
    local _, place = D.Instance()
    local zone = plain(GetRealZoneText) or plain(GetZoneText)
    for i = 1, count do
        local unit = "raid" .. i
        local guid = plain(UnitGUID, unit)
        if guid and ns.Members()[guid] then
            local _, rank, _, _, _, _, loc, online = ns.Try(GetRaidRosterInfo, i)
            loc, online = Lib.Plain(loc), Lib.Plain(online)
            local connected = plain(UnitIsConnected, unit)
            if connected ~= nil then online = connected end
            local known = type(loc) == "string" and loc ~= "" and loc ~= UNKNOWNOBJECT
            local same = known and (loc == place or loc == zone)
            local presence = online == false and "offline" or
                (not online or not known) and "unknown" or same and "inside" or "away"
            byGUID[guid] = {guid=guid, main=D.Main(guid), index=i, presence=presence, rank=Lib.Number(rank)}
            total = total + 1
        else
            allGuild = false
        end
    end
    return byGUID, allGuild and total > 0, total
end

local function masterIndex()
    local method, _, index = ns.Try(C_PartyInfo and C_PartyInfo.GetLootMethod or GetLootMethod)
    local master = Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter or 2
    method = Lib.Plain(method)
    if method == master or method == "master" then return Lib.Number(index) end
end

-- Roster already intersects current raid units with the guild. Keep the
-- actual character here, even when another character owns the wallet.
function D.Recipients(roster)
    local r = D.run or D.remote
    if not r then return {} end
    if r.sandbox then return {[ns.MyGUID()]=true} end
    return roster or D.Roster()
end

function D.CanReserve(guid,roster)
    local row = (roster or D.Roster())[guid]
    return row~=nil and (ns.IsOfficer(guid) or masterIndex()==row.index)
end

function D.Preflight()
    local roster,_,guild=D.Roster()
    local info={mains=0,duplicates=0,unlinked=0,connected=0,guild=guild,slots=Coins.RaidRoom(),
        count=Lib.Number(ns.Try(GetNumGroupMembers)) or 0}
    local master,seen=masterIndex(),{}
    for guid,row in pairs(roster) do
        if row.index==master then info.master=guid end
        if D.Net.Ready(guid) then info.connected=info.connected+1 end
        if not row.main then info.unlinked=info.unlinked+1
        elseif seen[row.main] then info.duplicates=info.duplicates+1
        else info.mains,seen[row.main]=info.mains+1,true end
    end
    return info
end

function D.History()
    return D.db and D.db.history or {}
end

function D.Notify()
    ns.Fire("RaidChanged")
end

-- Record each response immediately but paint a burst of replies together.
function D.ReplyChanged()
    ns.Debounce("DKPReplies",0.08,D.Notify,0.2)
end

function D.Changed(what)
    local run = D.run
    if run then
        run.rev = run.rev + 1
        if D.Net and not run.sandbox then D.Net.Change(what) end
    end
    D.Notify()
end

function D.Log(text)
    local run = D.run
    if not run then return end
    run.log[#run.log+1] = {at=Lib.Now(), text=D.Text(text,160)}
    if #run.log > 200 then table.remove(run.log,1) end
end

function D.Writable(allowPaused)
    local r,roster = D.run,nil
    if not r or not ns.ActiveGuild() or r.host ~= ns.MyGUID() then return false, "No hosted raid." end
    if not r.sandbox then
        if not ns.IsOfficer() then return false, "Officer required." end
        if not allowPaused then
            roster=D.Roster()
            if not roster[r.host] then return false,"Rejoin the raid first." end
        end
        if r.conflict then return false, "Another host is active." end
        if r.readyAt and Lib.Now() < r.readyAt then return false, "Checking for another host." end
    end
    if r.paused and not allowPaused then return false, "Resume the raid first." end
    return true,nil,roster
end

local clock
local function Tick()
    if not D.run and not D.remote and not (D.Net and D.Net.Pending()) then
        if clock then clock:Cancel() end
        clock = nil
        return
    end
    local r = D.run
    if r and ns.ActiveGuild() then
        if not r.paused and not r.sandbox and (not D.InRaid() or not ns.IsOfficer()) then
            D.Pause("Check roster and officer rank.")
        end
        if D.CheckAuction then D.CheckAuction() end
        if not r.paused and D.AttendanceTick then D.AttendanceTick() end
    end
    if D.Net then D.Net.Tick() end
    ns.Fire("RaidTick")
end

function D.Wake()
    if not clock then clock = C_Timer.NewTicker(0.25, Tick) end
end

local defaults = { start=1, kill=2, finish=1, bench=1, minimum=1, seconds=30 }
function D.Start(opts)
    opts = opts or {}
    if not ns.ActiveGuild() or not D.db then return false, "Wait for the guild roster." end
    if D.run or D.remote then return false, "There is already a raid." end
    local sandbox = opts.sandbox == true
    local blocked, why = D.Restricted(sandbox)
    if blocked then return false, why end
    local practice = sandbox or opts.practice == true
    if not sandbox then
        if not ns.IsOfficer() or not D.InRaid() then return false, "Join a raid as an SDM officer." end
        if D.Net and D.Net.Busy() then return false, "Another officer is hosting." end
        local list = D.Roster()
        if not list[ns.MyGUID()] then return false, "Wait for the raid roster." end
        if not practice then
            local needed, seen = 3, {}
            for _, row in pairs(list) do
                if row.main and not seen[row.main] then
                    needed, seen[row.main] = needed + 1, true
                end
            end
            if Coins.RaidRoom() < needed then return false, "Too little space in the officer ledger." end
        end
    end
    local rules = {}
    for k, value in pairs(defaults) do
        local n = opts[k] == nil and value or opts[k]
        local min = k == "seconds" and 10 or k == "minimum" and 1 or 0
        local max = k == "seconds" and 120 or k == "minimum" and D.MAX_COINS or 100
        if not D.Count(n,min,max) then return false, "Invalid rate or timer." end
        rules[k] = n
    end
    rules.standby = opts.standby == true
    local now, host = Lib.Now(), ns.MyGUID()
    local sequence = (D.db.serial or 0) + 1
    local id = ("%x.%x.%d"):format(now,ns.Pack.Hash(host),sequence)
    local name = D.Text(opts.name, 36)
    if name == "" then name = sandbox and "Practice" or D.Text(select(2,D.Instance()),36) end
    local r = { id=id, name=name ~= "" and name or "Monkey Coin raid", host=host, started=now,
        event=opts.event, readyAt=now + (sandbox and 0 or 3), rev=0, practice=practice, sandbox=sandbox,
        rules=rules, accounts={}, count=0, kills=0, encounters={}, issues={}, loot={}, log={}, bench={},
        instance=not sandbox and D.Instance() or nil }
    D.run = r
    if not sandbox then
        D.db.serial, D.db.active = sequence, r
    end
    D.Wake()
    D.Log(practice and "Practice started" or "Raid started")
    D.Changed("start")
    return true
end

function D.Pause(reason)
    local r = D.run
    if not r or r.paused then return false, "Already paused." end
    if D.HoldTimer then D.HoldTimer() end
    r.paused, r.pull = D.Text(reason or "Paused by officer",72), nil
    D.Log(r.paused)
    D.Changed("pause")
    return true
end

function D.Resume()
    local ok, err = D.Writable(true)
    if not ok then return false, err end
    local r = D.run
    if not r.paused then return false, "Raid already running." end
    local blocked, why = D.Restricted(r.sandbox)
    if blocked then return false, why end
    if not r.sandbox and not D.InRaid() then return false, "Rejoin the raid first." end
    if r.instance and r.instance ~= D.Instance() then return false, "Return to the original raid." end
    ok,err=D.Reconcile()
    if not ok then return false,err end
    r.paused = nil
    if D.RestartTimer then D.RestartTimer() end
    D.Log("Resumed")
    D.Changed("resume")
    return true
end

-- Keep credits separate from posts. Replaying a posted boundary after a
-- reload yields the very same receipt, even if it was subsequently undone.
function D.Account(main, create)
    local r = D.run
    local p = r and r.accounts[main]
    if not p and r and main and create then
        r.count = r.count + 1
        p = { main=main, index=r.count, kills=0, earned=0, posted=0, spent=0, standby=0 }
        r.accounts[main] = p
    end
    return p
end

function D.Available(guid)
    local r, main = D.run, ns.MainOf(guid)
    local p = D.Account(main)
    if r and r.practice then return 65 + (p and p.earned - p.spent or 0) end
    if not r and D.remote and guid == ns.MyGUID() and D.remote.wallet then return D.remote.wallet end
    return Coins.Balance(main) + (p and p.earned - p.posted or 0)
end

function D.ReservedSlots()
    local r = D.run
    if not r or r.practice then return 0 end
    local n,seen = 1,{} -- keep room for a reversal
    local function reserve(main)
        if main and not seen[main] then n,seen[main]=n+1,true end
    end
    for main,p in pairs(r.accounts) do
        if p.earned > p.posted or p.kills > 0 then reserve(main) end
    end
    for _,row in pairs(D.Roster()) do reserve(row.main) end
    for main in pairs(r.bench) do reserve(main) end
    return n
end

function D.Credit(p, total, ending)
    if total > p.posted then
        return { id="D:"..D.run.id..(ending and ":F" or ":C")..p.index..":"..total, m=p.main, a=total-p.posted,
            r=("Raid · %s · %d kills"):format(D.run.name,p.kills) }
    end
end

local function archive(r)
    r.ended, r.pull, r.current = Lib.Now(), nil, nil
    if not r.practice then
        local history = D.db.history
        table.insert(history, 1, r)
        if #history > 20 then table.remove(history) end
    end
    D.Changed("end")
    D.db.active, D.run = nil,nil
    D.Notify()
end

-- Shared projections keep the confirmation and final entries in lockstep.
-- The rows contain a frozen main and actual values, never a second debit.
function D.Summary()
    local r=D.run
    if not r then return end
    local eligible=D.Finishers()
    local result={earned=0,spent=0,pending=0,kills=r.kills,sales=0,unconfirmed=0,reserved=0,
        refunds=0,issues=0,rows={},entries=0,bonus=0}
    local stamp={r.id,tostring(r.rev)}
    for main,p in pairs(r.accounts) do
        local bonus=eligible[main] and p.kills>0 and p.kills*2>=r.kills and r.rules.finish or 0
        local total = r.closing and p.posted or p.earned+bonus
        local pending=total-p.posted
        result.rows[#result.rows+1]={main=main,name=ns.NameOf(main),earned=total,
            spent=p.spent,pending=pending,net=total-p.spent,bonus=total-p.earned,kills=p.kills}
        result.earned,result.pending,result.spent = result.earned+total,result.pending+pending,result.spent+p.spent
        if pending>0 then result.entries=result.entries+1 end
        result.bonus=result.bonus+total-p.earned
    end
    table.sort(result.rows,function(a,b) return a.name<b.name or a.name==b.name and a.main<b.main end)
    for _,row in ipairs(result.rows) do
        stamp[#stamp+1]=row.main.."="..row.earned.."/"..row.spent.."/"..row.pending
    end
    for _,item in ipairs(r.loot) do
        if item.state=="paid" or item.state=="delivered" then
            result.sales=result.sales+1
            if not r.practice and not item.synced then result.unconfirmed=result.unconfirmed+1 end
        elseif item.state=="reserved" then result.reserved=result.reserved+1
        elseif item.state=="reversed" then result.refunds=result.refunds+1 end
    end
    for _,issue in ipairs(r.issues) do if not issue.resolved then result.issues=result.issues+1 end end
    result.key=table.concat(stamp,";")
    return result
end

function D.Finish(check)
    local ok, err = D.Writable(true)
    if not ok then return false,err end
    local r = D.run
    if not r.sandbox then
        local blocked, why = D.Restricted()
        if blocked then return false, why end
    end
    ok,err=D.Reconcile(true)
    if not ok then return false,err end
    if r.current then return false, "Finish the current item first." end
    if r.pull then return false, "An encounter is still open." end
    for _,issue in ipairs(r.issues) do
        if not issue.resolved then return false, "Review attendance first." end
    end
    local report=D.Summary()
    if check and report.key~=check then return false,"Raid changed. Reopen to review the new totals." end
    local entries, totals = {}, {}
    for _,row in ipairs(report.rows) do
        totals[row.main]=row.earned
        local credit = D.Credit(r.accounts[row.main],row.earned,true)
        if credit then entries[#entries+1] = credit end
    end
    if not r.practice then
        ok,err = Coins.CommitRaid(entries)
        if not ok then return false,err end
    end
    for main,total in pairs(totals) do
        local p = r.accounts[main]
        p.finish, p.earned, p.posted = total-p.earned,total,total
    end
    D.Log("Raid ended")
    archive(r)
    return true
end

ns.On("HomeReady", function()
    ns.state.raids = type(ns.state.raids) == "table" and ns.state.raids or {}
    local me = ns.MyGUID()
    local db = ns.state.raids[me]
    if type(db) ~= "table" then db = { history={}, wishes={} } ns.state.raids[me] = db end
    D.db = db
    local r = db.active
    if type(r) == "table" and r.host == me and not r.ended then
        D.run = r
        r.pull, r.paused, r.conflict, r.readyAt = nil, "Review the recovered raid, then resume.", nil, nil
        if D.HoldTimer then D.HoldTimer() end
        D.Wake()
    end
end)

ns.On("LeftHome", function()
    if D.run and not D.run.sandbox then
        D.run.paused, D.run.pull = "Check raid membership.", nil
        if D.HoldTimer then D.HoldTimer() end
    end
    D.run, D.remote, D.db = nil,nil,nil
    D.Notify()
end)
