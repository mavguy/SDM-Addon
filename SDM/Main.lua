-- Main.lua: starting up, saving at logout, and the /sdm commands.
local ADDON_NAME, ns = ...
local Lib = LibGuildSync
local F, P, G = ns.F, ns.P, ns.G

-- SDM only works for characters in Sonic Death Monkey. Sync and everything
-- built on it start once the game says this character is in the guild; on
-- any other character SDM stays switched off (ns.outside), and it switches
-- off again if the character leaves.
local started, initialized = false, false
local channels = { ns, F, P, G, ns.KW, ns.TradeSpecs, ns.Punch }
for _, channel in ipairs(channels) do ns.Update.Configure(channel) end

local function StopSharing()
    ns.outside, ns.ready = true, false
    ns.UI.Hide()
    if started then
        for _, channel in ipairs(channels) do
            channel.StopSharing()
        end
        ns.Fire("LeftHome")
    end
end
local function CheckGuild()
    local home = ns.InHomeGuild()
    if home == nil then
        -- A guild change can arrive before the new name. Don't let a paused
        -- queue drain against an unconfirmed destination in that interval.
        if started and ns.outside == false then
            StopSharing()
            ns.Try(ns.UI.UpdateMinimapButton)
        end
        return
    end
    if home then
        ns.outside = false
        if not started then
            started = true
            for _, channel in ipairs(channels) do
                Lib.Start(channel)
                ns.GuardChannel(channel)
            end
            ns.Try(ns.UI.CreateMinimapButton)
        end
    elseif ns.outside ~= true then
        StopSharing()
    end
    ns.Try(ns.UI.UpdateMinimapButton)
end
ns.CheckGuild = CheckGuild

local function NotInGuild()
    ns.Print("SDM is for members of <%s>. This character isn't in the guild, so SDM is switched off for it.", ns.HOME_GUILD)
end

-- Our records are stamped and announced once the guild roster is known.
local function Ready()
    CheckGuild()
    if ns.outside ~= false or not ns.Roster.ready or not ns.HomeRoster() or not ns.Roster.members[ns.playerGUID] then
        return
    end
    local record = ns.Data.GetOwnRecord(true)
    local ledger = F.Data.GetOwnRecord(true)
    local polls = P.Data.GetOwnRecord(true)
    local games = G.Data.GetOwnRecord(true)
    if not record or not ledger or not polls or not games then
        return
    end
    if record.wk or not ns.Data.IsShareable(record) or record.av ~= ns.VERSION_NUM then
        record.wk = nil -- stop advertising legacy officer text
        ns.Data.TouchOwn(record)
    end
    if not F.Data.IsShareable(ledger) or ledger.av ~= F.VERSION_NUM then
        F.Data.TouchOwn(ledger)
    end
    if not P.Data.IsShareable(polls) or polls.av ~= P.VERSION_NUM then
        P.Data.TouchOwn(polls)
    end
    if not G.Data.IsShareable(games) or games.av ~= G.VERSION_NUM then
        G.Data.TouchOwn(games)
    end
    if not ns.ready then
        -- These channels only have a record after the player uses them.
        -- Correct an earlier preview once, without creating empty records.
        for _, channel in ipairs({ ns.KW, ns.TradeSpecs, ns.Punch }) do
            local data = channel.Data
            local own = data.GetOwnRecord()
            if data.IsShareable(own) and own.av ~= channel.VERSION_NUM then
                data.TouchOwn(own)
            end
        end
        ns.ready = true
        ns.Fire("HomeReady")
        if not initialized then
            initialized = true
            ns.Fire("Ready")
        else
            ns.Fire("DataChanged")
        end
    end
end

ns.On("RosterUpdated", function()
    ns.ForgetRankFlags()
    Ready()
end)
ns.On("GuildChanged", function()
    ns.ForgetRankFlags()
    if initialized and not ns.HomeRoster() and not ns.outside then StopSharing() end
end)
ns.OnGameEvent("GUILD_RANKS_UPDATE", ns.ForgetRankFlags)

local events = CreateFrame("Frame")
ns.RegisterEvents(events, "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_LOGOUT", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE")
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == ADDON_NAME then
        ns.LoadSettings()
        for _, channel in ipairs(channels) do channel.Data.Load() end
    elseif event == "PLAYER_LOGIN" then
        ns.loginServerTime = Lib.Now()
        CheckGuild()
        -- the game can take a moment to say which guild this is
        for _, delay in ipairs({ 2, 5, 10, 20, 40 }) do
            C_Timer.After(delay, CheckGuild)
        end
    elseif event == "PLAYER_GUILD_UPDATE" or event == "GUILD_ROSTER_UPDATE" then
        CheckGuild()
    elseif event == "PLAYER_LOGOUT" then
        -- the export reads the records, so it comes before they are packed
        if started and not ns.outside then
            ns.Try(ns.Export.Write)
        end
        -- A queued ledger may span several minutes without compression.
        -- Logging out discards that queue before any completion callback.
        if started and ns.Coins.syncStatus.pending > 0 then
            F.Data.OwnState().sentFP = nil
        end
        -- Re-announce any changes still in these queues at logout.
        if started then
            for _, channel in ipairs({ G, ns.KW, ns.TradeSpecs, ns.Punch }) do
                if channel.Comm.QueueSize() > 0 then channel.Data.OwnState().sentFP = nil end
            end
        end
        for _, channel in ipairs(channels) do channel.Data.PackForSave(channel.db) end
    end
end)

-- /sdm -------------------------------------------------------------------------------------------

local TABS = { news = "news", board = "board", roster = "roster", events = "events", event = "events", gigs = "events", polls = "polls", poll = "polls", vote = "polls",
    crafters = "crafters", crafts = "crafters",
    monkeys = "monkeys", fresh = "monkeys", recruits = "monkeys", coins = "coins", coin = "coins", monkeycoins = "coins", fleas = "coins", fp = "coins", points = "coins", games = "games", game = "games", play = "games",
    options = "options", config = "options" }

function ns.SyncNow()
    F.Sync.BroadcastOwn()
    for _, channel in ipairs(channels) do channel.Sync.SendHello(true) end
end

local function Status()
    local available = ns.Update.Available()
    ns.Print("SDM %s%s · LibGuildSync %s", ns.VERSION, available and (" (" .. Lib.VersionString(available) .. " is out: /sdm update)") or "", Lib.VERSION)
    if ns.BUILD_NUM ~= ns.VERSION_NUM then
        ns.Print("Local preview · Guild sees SDM %s", Lib.VersionString(ns.VERSION_NUM))
    end
    ns.Print("Guild: %s · roster %s · %d members", tostring(ns.Roster.guildKey), ns.Roster.ready and "read" or "not read yet", ns.Roster.total or 0)
    local records, withAddon = ns.Records(), 0
    for guid in pairs(ns.Members()) do
        if records[guid] and (records[guid].t or 0) > 0 then
            withAddon = withAddon + 1
        end
    end
    ns.Print("Members with SDM: %d · you are %s", withAddon, ns.IsOfficer() and "an officer" or ns.IsMemberPlus() and "a Member+" or "an Initiate")
    ns.Print("Profiles sync: %s", ns.Sync.Describe and ns.Sync.Describe() or "?")
    ns.Print("Monkey Coins sync: %s", F.Sync.Describe and F.Sync.Describe() or "?")
    local ledger = ns.Coins.syncStatus
    ns.Print("Coin ledger sends this session: %d pending, %d failed, %d split", ledger.pending, ledger.failures, ledger.split)
    ns.Print("Polls sync: %s", P.Sync.Describe and P.Sync.Describe() or "?")
    ns.Print("Games sync: %s", G.Sync.Describe and G.Sync.Describe() or "?")
    ns.Print("Typing sync: %s", ns.Punch.Sync.Describe())
    ns.Print("Profession sync: %s", ns.TradeSpecs.Sync.Describe and ns.TradeSpecs.Sync.Describe() or "?")
    local queued = 0
    for _, channel in ipairs(channels) do queued = queued + channel.Comm.QueueSize() end
    ns.Print("Messages waiting: %d%s", queued, (ns.Comm.IsPaused() and " (paused: boss fight or PvP match)") or "")
    ns.Print("Map dots: %s", ns.Map.available and "on" or "off (HereBeDragons didn't load)")
    local stopped = ns.state and ns.state.blocked and #ns.state.blocked or 0
    if stopped > 0 then
        ns.Print("Actions the game stopped and blamed on SDM: %d (/sdm blocked)", stopped)
    end
end

local function Help()
    ns.Print("/sdm: open or close the window")
    ns.Print("/sdm news | board | roster | events | polls | crafters | monkeys | coins | games | options: open a tab")
    ns.Print("/sdm dkp: Monkey Coin raid bidding and practice")
    ns.Print("/sdm fruit: Going Bananas  |  /sdm keg: Keg Wars  |  /sdm punch: Monkey Punching")
    ns.Print("/sdm scout: unguilded players from your last group")
    ns.Print("/sdm sync: ask the guild for anything you're missing")
    ns.Print("/sdm status: sync and version details")
    ns.Print("/sdm perf [on | off | reset]: session timings")
    ns.Print("/sdm update: your version, and where to get the newest")
    ns.Print("/sdm scan: with a profession window open, read its recipes again and say what was found")
    ns.Print("/sdm blocked: what the game stopped and blamed on SDM, to copy and report")
end

SLASH_SDM1 = "/sdm"
SlashCmdList.SDM = function(text)
    CheckGuild()
    local command = strtrim((text or ""):lower())
    -- works anywhere: what the game stopped has to be readable even when
    -- SDM is switched off
    if command == "blocked" then
        ns.Blocked.Show()
        return
    elseif command == "blocked forget" then
        ns.Blocked.Forget()
        return
    end
    if ns.outside ~= false then
        NotInGuild()
        return
    end
    if command == "" then
        ns.UI.Toggle()
    elseif command == "fruit" or command == "bananas" then
        ns.UI.Show("games", "fruit")
    elseif command == "dkp" or command == "bids" then
        ns.UI.OpenRaid()
    elseif command == "keg" or command == "kegwars" then
        ns.UI.Show("games", "keg")
    elseif command == "punch" or command == "punching" then
        ns.UI.Show("games", "punch")
    elseif TABS[command] then
        ns.UI.Open(TABS[command])
    elseif command == "status" then
        Status()
    elseif command == "update" or command == "version" then
        ns.Update.Show()
    elseif command == "scan" then
        ns.Crafters.Report()
    elseif command == "scout" then
        ns.Recruit.ShowLastRun()
    elseif command == "sync" then
        ns.SyncNow()
    elseif command == "perf" or command:match("^perf%s") then
        ns.Perf.Command(strtrim(command:sub(5)))
    elseif command == "debug" then
        ns.debugEnabled = not ns.debugEnabled
        F.debugEnabled = ns.debugEnabled
        P.debugEnabled = ns.debugEnabled
        G.debugEnabled = ns.debugEnabled
        ns.Print("Debug messages %s.", ns.debugEnabled and "on" or "off")
    else
        Help()
    end
end
