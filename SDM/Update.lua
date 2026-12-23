-- Update.lua: "a newer SDM is out" for members on an older version.
--
-- Addons can't reach the internet, so the news travels through the guild:
-- every member's record carries the published version of SDM (record.av,
-- LibGuildSync). When a newer one is in use, this client says so:
--   * one chat line per session, shortly after login and again if a still
--     newer version turns up;
--   * an "Update available" button in the SDM window's header, for as long as
--     this copy is behind;
--   * /sdm update (and that button) show the download link to copy.
-- The newest version seen is remembered, so the notice comes at login even
-- when nobody newer is online.
--
-- A version only counts when an officer runs it or at least two members do,
-- so one member with a made-up version can't keep everyone "out of date".
-- After Gooner Journeys' and Boogie's Guild Suite's update reminders (ideas
-- only).
local _, ns = ...
local Lib = LibGuildSync

local Update = {}
ns.Update = Update

Update.URL = "https://github.com/mavguy/SDM-Addon"
local MAX_VERSION = 1000000 -- as LibGuildSync: nothing above 99.99.99

-- Raise this only when preparing a public release. The installed build stays
-- visible in /sdm status. LibGuildSync uses VERSION_NUM for both login hellos
-- and new records, including those written by the individual game channels.
local PUBLISHED_VERSION = "1.0.2"
ns.BUILD_NUM = ns.VERSION_NUM
local published = math.min(ns.BUILD_NUM, Lib.VersionNumber(PUBLISHED_VERSION))

local function GuildVersion(version)
    if version == ns.BUILD_NUM then return published end
    return version
end

local cached, cachedNewest

-- The newest trusted version in use in the guild (a number), whether or not
-- it is newer than ours.
function Update.NewestInGuild()
    if cachedNewest then
        return cachedNewest
    end
    local members = ns.Members()
    local count, trusted = {}, {}
    for guid, record in pairs(ns.Records()) do
        local version = GuildVersion(record.av)
        if members[guid] and type(version) == "number" and version > 0 and version < MAX_VERSION then
            count[version] = (count[version] or 0) + 1
            if ns.IsOfficer(guid) then
                trusted[version] = true
            end
        end
    end
    local newest = 0
    for version, users in pairs(count) do
        if (trusted[version] or users >= 2) and version > newest then
            newest = version
        end
    end
    cachedNewest = newest
    return newest
end

local function Forget()
    cached, cachedNewest = nil, nil
end

-- The version to update to (a number), or nil when this copy is current.
function Update.Available()
    if cached == nil then
        local newest = math.max(Update.NewestInGuild(), ns.state.newestSeen or 0)
        if newest >= MAX_VERSION then
            newest = 0
        end
        -- remembered for the next login; forgotten once we have caught up
        ns.state.newestSeen = newest > ns.BUILD_NUM and newest or nil
        cached = ns.state.newestSeen or false
    end
    return cached or nil
end

-- Members on an older SDM than the newest in use: { [GUID] = true }, for
-- officers to nudge (Roster > SDM out of date).
function Update.IsBehind(guid)
    local record = ns.Records()[guid]
    local newest = math.max(Update.NewestInGuild(), ns.VERSION_NUM)
    return record ~= nil and (record.av or 0) > 0 and record.av < newest
end

local told = 0

-- One chat line per session for each newer version.
function Update.Notify()
    local available = Update.Available()
    if not available or available <= told then
        return
    end
    told = available
    ns.Print("%s is out (you have %s). Type %s for the download link.", ns.Paint("acid", "SDM " .. Lib.VersionString(available)),
        ns.VERSION, ns.Paint("acid", "/sdm update"))
    if ns.UI and ns.UI.Refresh then
        ns.UI.Refresh()
    end
end

-- The link to copy, and how to install.
function Update.Show()
    local UI = ns.UI
    local available = Update.Available()
    local title = available and ("SDM %s is out (you have %s)"):format(Lib.VersionString(available), ns.VERSION)
        or ("SDM %s: you have the newest version in the guild"):format(ns.VERSION)
    return UI.Dialog(title, {
        {
            key = "link", label = "Copy this link and open it in your browser:", kind = "custom", height = 24,
            build = function(parent)
                local box = UI.CopyBox(parent, 340, Update.URL)
                Update.box = box
                return box
            end,
        },
        {
            -- one line of how (the page has the rest); it is the field's label
            key = "how", label = "Then replace both folders, SDM and LibGuildSync, and type /reload.", kind = "custom", height = 1,
            build = function(parent)
                local spacer = CreateFrame("Frame", nil, parent)
                spacer:SetSize(1, 1)
                return spacer
            end,
        },
    }, function()
        return true
    end, { ok = "Close", cancel = false, width = 390 })
end

-- LibGuildSync prints its own line when it hears a newer version (one for
-- each of SDM's channels): ours takes their place, with the link.
local function Quiet(namespace)
    local texts = Lib.TextsFor and Lib.TextsFor(namespace)
    local theirs = texts and texts["a newer version of %s (%s) is in use in your guild."]
    local print = namespace.Print
    if not theirs or not print then
        return
    end
    namespace.Print = function(message, ...)
        if message == theirs then
            ns.Debounce("UpdateNotice", 5, function()
                Forget()
                Update.Notify()
            end)
            return
        end
        return print(message, ...)
    end
end

function Update.Configure(channel)
    Quiet(channel)
    if published == ns.BUILD_NUM then return end
    channel.VERSION_NUM = published

    -- A cached alt or relayed record can still carry the original preview
    -- stamp. Only change that stamp in the serialized copy, never the source.
    local pack = channel.Pack
    local write = pack.WriteRecord
    function pack.WriteRecord(writer, guid, record, ...)
        if record.av == ns.BUILD_NUM then
            local copy = {}
            for k, v in pairs(record) do copy[k] = v end
            copy.av = published
            record = copy
        end
        return write(writer, guid, record, ...)
    end
end

ns.On("DataChanged", Forget)
ns.On("RosterUpdated", Forget)
ns.On("Ready", function()
    -- once the login sync has had time to hear everyone
    C_Timer.After(30, Update.Notify)
end)
