-- RaidAttendance.lua. Encounter evidence is independent of the lifetime
-- first-kill list in News. No combat log, damage or healing data is used.
local _, ns = ...
local Lib, D = LibGuildSync, ns.DKP

-- Collapse characters into one wallet but remember the actual raider.
local function snapshot()
    local r, inside, uncertain, roster = D.run, {}, {}, D.Roster()
    if r.sandbox then
        local me = ns.MyGUID()
        inside[ns.MainOf(me)] = me
    else
        for guid, row in pairs(roster) do
            if row.main then
                if row.presence == "inside" then
                    local prior=inside[row.main]
                    if not prior or guid==row.main or prior~=row.main and guid<prior then inside[row.main]=guid end
                elseif row.presence == "unknown" then
                    uncertain[row.main] = guid
                end
            end
        end
    end
    return inside, uncertain, roster
end

function D.Finishers()
    if not D.run.sandbox and D.Instance() ~= D.run.instance then return {} end
    return snapshot()
end

local function eligible(r, id)
    if not r or not D.Writable() or not D.Count(id,1,10000000) or r.encounters[id] then return false end
    if r.sandbox then return true end
    local instance = D.Instance()
    if not instance or r.instance and instance ~= r.instance then return false end
    r.instance = instance
    return true
end

function D.Standby(guid, add)
    local ok,err = D.Writable()
    if not ok then return false,err end
    local r, main = D.run, D.Main(guid)
    if not main or not r.rules.standby then return false, "Standby is unavailable." end
    if add then
        if r.pull then return false, "Check in before the pull." end
        for _,row in pairs(D.Roster()) do
            if row.main == main then return false, "Already in the raid." end
        end
        if not ns.Members()[guid].on then return false, "Player is offline." end
        r.bench[main] = guid
    else
        r.bench[main] = nil
    end
    D.Log(ns.NameOf(guid) .. (add and " on standby" or " left standby"))
    D.Changed("roster")
    return true
end

local function present(p, guid, now)
    p.first, p.last, p.character = p.first or now, now, guid
end

local function refreshAttendance()
    local r = D.run
    if not r or r.sandbox or r.paused or not D.Writable() then return end
    if not D.Instance() or D.Instance() ~= r.instance then return end
    local inside, _, roster = snapshot()
    if r.pull then
        for main,guid in pairs(r.pull.inside) do
            if inside[main]~=guid then r.pull.lost[main]=true end
        end
    end
    for main, guid in pairs(inside) do
        present(D.Account(main,true),guid,Lib.Now())
    end
    for _,row in pairs(roster) do
        if row.main then r.bench[row.main] = nil end
    end
    r.nextCheck = Lib.Now()+300
    D.Notify()
end

function D.AttendanceTick()
    local r = D.run
    if not r.sandbox and Lib.Now() >= (r.nextCheck or 0) then
        r.nextCheck = Lib.Now()+300
        refreshAttendance()
    end
end

local function begin(r, id, name)
    if not eligible(r,id) then return end
    if r.pull and r.pull.id == id then return end
    local inside, unknown, roster = snapshot()
    local now = Lib.Now()
    if not r.onTime then
        r.onTime,r.firstAlts=inside,{}
        if not r.sandbox then
            for guid,row in pairs(roster) do
                if not row.main and row.presence=="inside" and ns.IsAltRank(guid) then r.firstAlts[guid]=true end
            end
        end
    end
    for main,guid in pairs(inside) do
        present(D.Account(main,true),guid,now)
    end
    for _, row in pairs(roster) do
        if row.main then r.bench[row.main] = nil end
    end
    r.pull = {id=id, name=D.Text(name,48), at=now, inside=inside, unknown=unknown, lost={}}
    D.Notify()
end

local function credit(r, encounter, main, guid, standby)
    if encounter.paid[main] then return end
    local p = D.Account(main,true)
    local amount
    if standby then
        p.standby = p.standby+1
        amount = r.rules.bench
    else
        present(p,guid,encounter.at)
        p.kills = p.kills+1
        amount = r.rules.kill
        if (r.onTime[main] or r.firstAlts and r.firstAlts[guid]) and p.start == nil then
            p.start = r.rules.start
            amount = amount + p.start
        end
    end
    r.links=r.links or {}
    r.links[guid]=main
    p.earned = p.earned+amount
    p.lastCredit = encounter.id
    encounter.paid[main] = {guid=guid, amount=amount, standby=standby}
end

local function issue(r, encounter, main, guid, why)
    r.issues[#r.issues+1] = {id=encounter.id, main=main, guid=guid, why=why}
end

local function summary(r,e)
    if r.lastBoss~=e.id then return end
    local active,bench,review=0,0,0
    for _,row in pairs(e.paid) do
        if row.standby then bench=bench+1 else active=active+1 end
    end
    for _,row in ipairs(r.issues) do
        if row.id==e.id and not row.resolved then review=review+1 end
    end
    r.lastSummary=("%s · %d paid · %d standby · %d review"):format(e.name,active,bench,review)
end

function D.Review(index, award, reason)
    local ok,err = D.Writable(true)
    if not ok then return false,err end
    local r, note = D.run, D.Text(reason,60)
    local row = r.issues[index]
    if not row or row.resolved or note == "" then return false,"An open exception and reason are required." end
    local encounter = r.encounters[row.id]
    if award then
        local main=D.Main(row.guid)
        if not main or row.main and row.main~=main or encounter.paid[main] then
            return false,"Check the main link and existing credit."
        end
        row.main=main
        credit(r,encounter,main,row.guid,false)
    end
    encounter.version,encounter.ack,encounter.retry,r.checkBackup = r.rev+1,nil,nil,0
    row.resolved, row.award, row.note = Lib.Now(),award,note
    summary(r,encounter)
    D.Log((award and "Credited " or "Skipped ")..ns.NameOf(row.guid).." · "..note)
    D.Changed("earn")
    return true
end

local function complete(r, id, name)
    if not eligible(r,id) then return end
    local pull = r.pull
    if pull and pull.id ~= id then return end
    local inside, unknown, roster = snapshot()
    r.checkBackup=0
    local e = {id=id, version=r.rev+1, name=D.Text(name or pull and pull.name,48), at=Lib.Now(), paid={}}
    if e.name == "" then e.name = "Boss "..id end
    r.encounters[id], r.pull, r.kills, r.lastBoss = e, nil, r.kills+1, id
    r.onTime = r.onTime or {}
    local candidates = {}
    if pull then
        for main,guid in pairs(pull.unknown) do candidates[main] = guid end
        for main,guid in pairs(pull.inside) do candidates[main] = guid end
    end
    for main,guid in pairs(unknown) do candidates[main] = candidates[main] or guid end
    for main,guid in pairs(inside) do candidates[main] = candidates[main] or guid end
    for main,guid in pairs(candidates) do
        local overlap=D.Recent(r,id,main)
        if pull and not overlap and not (r.links and r.links[guid] and r.links[guid]~=main) and not pull.lost[main] and pull.inside[main] == guid and inside[main] == guid then
            credit(r,e,main,guid,false)
        else
            local why = overlap and "Recent boss credit · check overlap" or
                r.links and r.links[guid] and r.links[guid]~=main and "Main link changed" or
                not pull and "Missing pull" or not pull.inside[main] and "Late or uncertain" or "Check disconnect"
            issue(r,e,main,guid,why)
        end
    end
    for guid,row in pairs(roster) do
        if row.main then r.bench[row.main]=nil
        elseif not r.sandbox and row.presence=="inside" and ns.IsAltRank(guid) then
            issue(r,e,nil,guid,"Link this alt to an eligible main")
        end
    end
    for main,guid in pairs(r.bench) do
        if pull and not candidates[main] and not D.Recent(r,id,main) and D.Main(guid)==main and ns.Members()[guid].on then
            credit(r,e,main,guid,true)
        end
    end
    summary(r,e)
    D.Log(r.lastSummary)
    D.Changed("earn")
end

-- Officer-entered recovery for a missed boss is deliberately explicit.
-- Take a snapshot for review, never issue automatic points from a name.
function D.MissingBoss(id, name)
    local r = D.run
    if not eligible(r,id) or r.pull then return false,"Check the encounter ID or active pull." end
    complete(r,id,name)
    return true
end

function D.SimulateKill()
    local r = D.run
    if not r or not r.practice or not D.Writable() then return false,"Practice only." end
    local id = 9000000 + r.kills
    begin(r,id,"Practice boss "..(r.kills+1))
    if not r.pull then return false,"Enter the raid first." end
    complete(r,id)
    return true
end

ns.OnGameEvent("ENCOUNTER_START", function(id,name)
    if D.run and not D.run.sandbox then begin(D.run, Lib.Number(id), Lib.Plain(name)) end
end)
ns.OnGameEvent("ENCOUNTER_END", function(id,name,_,_,success)
    local r = D.run
    if not r or r.sandbox then return end
    id,success = Lib.Number(id),Lib.Plain(success)
    if success == 1 or success == true then
        complete(r,id,Lib.Plain(name))
    elseif r.pull and r.pull.id == id then
        r.pull = nil
        D.Notify()
    end
end)
ns.OnGameEvent("BOSS_KILL", function(id,name)
    local r = D.run
    if not r or r.sandbox or not r.pull then return end
    local pull = r.pull
    id,name = Lib.Number(id),Lib.Plain(name)
    if pull.id ~= id or pull.signal then return end
    pull.signal = true
    C_Timer.After(3,function()
        if D.run == r and r.pull == pull then complete(r,id,name) end
    end)
end)
ns.OnGameEvent("GROUP_ROSTER_UPDATE", function()
    if D.run then ns.Debounce("DKPRoster",0.35,refreshAttendance,2) end
end)
