-- Keep SDM's channels scoped to the home guild, including queued messages.
local _, ns = ...

local home, previousKey, matches = ns.HOME_GUILD:lower(), nil, false
function ns.HomeRoster()
    local key = ns.Roster.guildKey
    if key ~= previousKey then
        previousKey = key
        matches = type(key) == "string" and strtrim(key):lower() == home
    end
    return matches
end

function ns.ActiveGuild()
    return ns.ready and ns.outside == false and ns.Roster.ready and ns.HomeRoster()
        and ns.Roster.members[ns.playerGUID] ~= nil and ns.InHomeGuild() == true
end

function ns.GuardChannel(channel)
    local comm = channel.Comm
    local send, receive, hello = comm.Send, comm.handler, channel.Sync.SendHello
    local current = channel.Data.CurrentGuild
    function channel.Data.CurrentGuild(create)
        if ns.outside == false and ns.HomeRoster() then return current(create) end
    end
    local targets = {}
    function comm.Send(payload, kind, target, lane, done)
        if not ns.ActiveGuild() then return false end
        if target then targets[target] = true end
        if channel == ns.F then return ns.Coins.SendLedger(send, payload, kind, target, lane, done) end
        return send(payload, kind, target, lane, done)
    end
    function comm.handler(...)
        if ns.ActiveGuild() then return receive(...) end
    end
    function channel.Sync.SendHello(...)
        if ns.ActiveGuild() then return hello(...) end
    end
    function channel.StopSharing()
        comm.DropTarget(nil) -- guild broadcasts
        for name in pairs(targets) do comm.DropTarget(name) end
        wipe(targets)
        channel.Data.OwnState().sentFP = nil
    end
end
