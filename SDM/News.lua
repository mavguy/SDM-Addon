-- News.lua: the guild news feed. Each member's addon notes their own level
-- milestones (every 10th level: 10, 20, 30...), deaths, epics, first boss
-- kills and profession milestones in their record (only the kinds they chose
-- to share); joins come from the guild log and chat; officers' board posts
-- they chose to show to everyone ("post": see Board.lua, which also pops
-- them up); and officers' polls ("poll": see Polls.lua, which tells members
-- of new ones). How each kind shows up is each member's own choice:
--   Show me: "popup" (a card), "chat" (a line in chat), "feed" (only in the
--            News tab) or "off" (hidden, even in the feed; not for posts);
--   Share mine: whether their own events of that kind go out at all.
-- The combat log is closed to addons on WoW: Forever, so everything here
-- comes from the player's own events.
local _, ns = ...
local Lib = LibGuildSync

local News = {}
ns.News = News

local NEWS = ns.NEWS
local MAX_FEED = 150
local FRESH = 15 * 60  -- events older than this when they arrive are not announced

local function Plain(value)
    return Lib.Plain(value)
end

-- Our own events ---------------------------------------------------------------------------

function News.AddOwn(kindName, a, s)
    if not ns.settings.news.share[kindName] then
        return
    end
    local record = ns.Data.GetOwnRecord(true)
    if not record then
        return
    end
    record.nw = record.nw or {}
    table.insert(record.nw, 1, { k = NEWS[kindName], t = Lib.Now(), a = a or 0, s = s and ns.Clip(s, ns.LIMITS.newsText) or nil })
    News.Trim(record)
    ns.Touch(record, "N")
end

-- Keeps a record's news within its limit: the oldest goes first, but never a
-- "post" item, which is what keeps a board post in Guild News.
function News.Trim(record)
    local list = record.nw
    local i = #list
    while #list > ns.LIMITS.news and i >= 1 do
        if list[i].k ~= NEWS.post then
            table.remove(list, i)
        end
        i = i - 1
    end
    while #list > ns.LIMITS.news do
        table.remove(list)
    end
end

local function Zone()
    local inside = ns.Try(IsInInstance)
    if Plain(inside) then
        local name = Plain(ns.Try(GetInstanceInfo))
        if type(name) == "string" then
            return name
        end
    end
    local zone = Plain(ns.Try(GetRealZoneText)) or Plain(ns.Try(GetZoneText))
    return type(zone) == "string" and zone or nil
end

-- Level news is for the round numbers only: 10, 20, 30... (An older SDM noted
-- every level; those don't show either.)
function News.IsMilestoneLevel(level)
    return type(level) == "number" and level > 0 and level % 10 == 0
end

-- A boss kill is news when it clears a dungeon or raid: the kill of the boss
-- that ends it (Dungeons.lua). The item itself is unchanged since 0.2.0 (the
-- encounter's ID and name), so older SDMs still read it, and theirs for every
-- other boss don't show here.
function News.IsClear(event)
    return type(event.s) == "string" and ns.Dungeons.ClearOf(event.s) ~= nil
end

-- Does this event of a member's record count as news? (A "post" item only
-- marks a board post as public: the feed takes those from the board.)
local function Counts(kind, event)
    if kind == nil or kind == "post" then
        return false
    elseif kind == "ding" then
        return News.IsMilestoneLevel(event.a)
    elseif kind == "boss" then
        return News.IsClear(event)
    end
    return true
end

ns.OnGameEvent("PLAYER_LEVEL_UP", function(level)
    level = Plain(level)
    if News.IsMilestoneLevel(level) then
        News.AddOwn("ding", level)
    end
end)

-- Our own levels in between and our kills of bosses on the way, noted by an
-- older SDM, make room for real news.
function News.Tidy()
    local record = ns.MyRecord()
    if not record or not record.nw then
        return
    end
    local changed = false
    for i = #record.nw, 1, -1 do
        local event = record.nw[i]
        if (event.k == NEWS.ding and not News.IsMilestoneLevel(event.a)) or (event.k == NEWS.boss and not News.IsClear(event)) then
            table.remove(record.nw, i)
            changed = true
        end
    end
    if changed then
        ns.Touch(record, "N")
    end
end

-- PLAYER_DEAD can come more than once for one death (on release, or logging
-- in dead): counted once until alive again.
local deadLatch, lastDeath = false, -1000
ns.OnGameEvent("PLAYER_ENTERING_WORLD", function()
    deadLatch = Plain(ns.Try(UnitIsDeadOrGhost, "player")) == true
end)
ns.OnGameEvent("PLAYER_UNGHOST", function()
    deadLatch = false
end)
ns.OnGameEvent("PLAYER_ALIVE", function()
    if Plain(ns.Try(UnitIsDeadOrGhost, "player")) ~= true then
        deadLatch = false
    end
end)
ns.OnGameEvent("PLAYER_DEAD", function()
    if deadLatch or GetTime() - lastDeath < 15 then
        return
    end
    deadLatch, lastDeath = true, GetTime()
    local level = Plain(ns.Try(UnitLevel, "player"))
    News.AddOwn("death", type(level) == "number" and level or 0, Zone())
end)

ns.OnGameEvent("ENCOUNTER_END", function(encounterID, encounterName, _, _, success)
    encounterID, encounterName, success = Plain(encounterID), Plain(encounterName), Plain(success)
    if (success ~= 1 and success ~= true) or type(encounterID) ~= "number" or not ns.playerGUID then
        return
    end
    local kills = ns.state.kills[ns.playerGUID] or {}
    ns.state.kills[ns.playerGUID] = kills
    if kills[encounterID] then
        return
    end
    kills[encounterID] = Lib.Now()
    -- every first kill is remembered; the one that clears the place is news
    if type(encounterName) == "string" and ns.Dungeons.ClearOf(encounterName) then
        News.AddOwn("boss", encounterID, encounterName)
    end
end)

ns.On("ProfessionMilestone", function(skillLine, milestone, name)
    News.AddOwn("prof", milestone, name)
end)

-- Epics: an epic (or better) that arrives in the bags or is equipped for the
-- first time. The first look after login only notes what is already there.
local EPIC = (Enum and Enum.ItemQuality and Enum.ItemQuality.Epic) or 4
local primed = false

local function ScanEpics()
    if not ns.playerGUID then
        return
    end
    local seen = ns.state.seenEpics[ns.playerGUID]
    local first = seen == nil
    seen = seen or {}
    ns.state.seenEpics[ns.playerGUID] = seen
    local found = {}
    local bags = NUM_BAG_SLOTS or 4
    if C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, bags do
            local slots = Plain(ns.Try(C_Container.GetContainerNumSlots, bag)) or 0
            for slot = 1, slots do
                local info = ns.Try(C_Container.GetContainerItemInfo, bag, slot)
                local quality, itemID = type(info) == "table" and Plain(info.quality), type(info) == "table" and Plain(info.itemID)
                if type(quality) == "number" and quality >= EPIC and type(itemID) == "number" then
                    found[itemID] = true
                end
            end
        end
    end
    for slot = 1, 19 do
        local itemID = Plain(ns.Try(GetInventoryItemID, "player", slot))
        local quality = Plain(ns.Try(GetInventoryItemQuality, "player", slot))
        if type(itemID) == "number" and type(quality) == "number" and quality >= EPIC then
            found[itemID] = true
        end
    end
    for itemID in pairs(found) do
        if not seen[itemID] then
            seen[itemID] = true
            if primed and not first then
                News.AddOwn("epic", itemID)
            end
        end
    end
    primed = true
end
News.ScanEpics = ScanEpics

for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
    ns.OnGameEvent(event, function()
        ns.Debounce("ScanEpics", 2, ScanEpics)
    end)
end
ns.On("Ready", function()
    C_Timer.After(5, ScanEpics)
    News.Tidy()
end)

-- The feed ------------------------------------------------------------------------------------

-- Every item: { who = GUID or nil, name, kind = "ding"..., t, a, s, by = inviter }.
-- Officers' public posts ({ kind = "post", a = id, s = title, key, post,
-- pinned }) are always in it: pinned ones on top, the rest by time. So are
-- their polls ({ kind = "poll", s = question, key, open, waiting }).
function News.Feed(includeHidden)
    local items = {}
    local show = ns.settings.news.show
    for guid, record in pairs(ns.Records()) do
        for _, event in ipairs(record.nw or {}) do
            local kind = ns.NEWS_NAME[event.k]
            if Counts(kind, event) and (includeHidden or show[kind] ~= "off") then
                items[#items + 1] = { who = guid, kind = kind, t = event.t, a = event.a, s = event.s }
            end
        end
    end
    if includeHidden or show.join ~= "off" then
        for _, join in pairs(ns.Recruit and ns.Recruit.Joins() or {}) do
            if join.j and join.j > Lib.Now() - 30 * ns.DAY then
                items[#items + 1] = { who = join.g, name = join.n, kind = "join", t = join.j, by = join.inv, byGuid = join.ig }
            end
        end
    end
    for _, view in ipairs(ns.Polls and ns.Polls.All() or {}) do
        items[#items + 1] = { who = view.author, kind = "poll", t = view.t, s = view.q, key = view.key, open = view.open, waiting = view.open and view.mine == 0 }
    end
    table.sort(items, function(a, b)
        return a.t > b.t
    end)
    while #items > MAX_FEED do
        table.remove(items)
    end
    local posts = ns.Board and ns.Board.PublicPosts() or {}
    if #posts > 0 then
        for _, item in ipairs(posts) do
            items[#items + 1] = { who = item.author, kind = "post", t = item.post.t, a = item.post.id, s = item.post.ti, key = item.key, post = item.post, pinned = item.post.pn == true }
        end
        table.sort(items, function(a, b)
            if (a.pinned == true) ~= (b.pinned == true) then
                return a.pinned == true
            end
            return a.t > b.t
        end)
    end
    return items
end

-- The summary covers time away from the guild. Rebuild its contents as
-- records arrive, but keep the same boundaries across /reload and quick
-- character switches. A first login has no previous visit.
ns.On("Ready", function()
    local visit, now = ns.state.visit, ns.loginServerTime or Lib.Now()
    if type(visit.left) == "number" and now - visit.left >= 300 then
        visit.since, visit.through, visit.dismissed = visit.left, now, nil
    end
end)

ns.OnGameEvent("PLAYER_LOGOUT", function()
    if ns.ready and ns.HomeRoster() then ns.state.visit.left = Lib.Now() end
end)

function News.SinceLastVisit(feed)
    local visit = ns.state.visit
    if not ns.ActiveGuild() or visit.dismissed or type(visit.since) ~= "number" or type(visit.through) ~= "number"
            or visit.since >= visit.through or visit.through > Lib.Now() then return nil end
    local function New(t)
        return t and t > visit.since and t <= visit.through
    end
    local summary = { posts = {}, polls = {}, events = {}, joined = {}, updates = {} }
    local show = ns.settings.news.show
    local now, refreshAt = Lib.Now()
    local function Expires(at)
        if at and at > now and (not refreshAt or at < refreshAt) then refreshAt = at end
    end
    -- Board.Visible checks officer permissions as well as expiry.
    if show.post ~= "off" then
        for _, item in ipairs(ns.Board.Visible()) do
            if New(item.post.t) then
                table.insert(summary.posts, item)
                Expires(item.post.ex)
            end
        end
    end
    if show.poll ~= "off" then
        for _, view in ipairs(ns.Polls.All()) do
            if view.open and New(view.t) then
                table.insert(summary.polls, view)
                Expires(view.closeAt)
            end
        end
    end
    for _, item in ipairs(ns.Events.All()) do
        if item.gig.at > now and New(item.gig.t) then
            table.insert(summary.events, item)
            Expires(item.gig.at)
        end
    end
    if show.join ~= "off" then
        summary.joined = ns.Recruit.RecentInitiates(visit.since, visit.through)
        for _, recruit in ipairs(summary.joined) do Expires(recruit.expires) end
    end
    for _, item in ipairs(feed or News.Feed()) do
        if item.kind ~= "post" and item.kind ~= "poll" and item.kind ~= "join" and show[item.kind] ~= "off" and New(item.t) then
            table.insert(summary.updates, item)
        end
    end
    for _, group in pairs(summary) do
        if #group > 0 then return summary, refreshAt end
    end
end

-- An item's link, or nil while the game hasn't loaded the item (it is asked
-- for, and the window redraws once it arrives).
local waiting = {}
function News.ItemLink(itemID)
    local _, link = ns.Try(C_Item and C_Item.GetItemInfo or GetItemInfo, itemID)
    link = Plain(link)
    if type(link) == "string" then
        return link
    end
    if not waiting[itemID] then
        waiting[itemID] = true
        if C_Item and C_Item.RequestLoadItemDataByID then
            ns.Try(C_Item.RequestLoadItemDataByID, itemID)
        end
    end
    return nil
end

local function ItemArrived(itemID)
    itemID = Plain(itemID)
    if itemID and waiting[itemID] then
        waiting[itemID] = nil
        ns.Debounce("ItemsLoaded", 0.3, function()
            ns.Fire("ItemsLoaded")
        end)
    end
end
ns.OnGameEvent("ITEM_DATA_LOAD_RESULT", ItemArrived)
ns.OnGameEvent("GET_ITEM_INFO_RECEIVED", ItemArrived)

-- A member's name as a link to their Roster profile, for SDM's own windows
-- (the News tab opens the profile on a click). Checked in the WoW: Forever
-- client on 2026-12-03: a frame with hyperlinks enabled gets the click on
-- the name, and only that.
News.MEMBER_LINK = "addon:SDM:member:"
function News.MemberLink(guid)
    return ns.Paint(ns.ClassColor(ns.ClassOf(guid)), ("|H%s%s|h%s|h"):format(News.MEMBER_LINK, guid, ns.NameOf(guid)))
end

-- The member a link points at, when they are (still) in the guild.
function News.LinkedMember(link)
    if type(link) ~= "string" or link:sub(1, #News.MEMBER_LINK) ~= News.MEMBER_LINK then
        return nil
    end
    local guid = link:sub(#News.MEMBER_LINK + 1)
    return ns.Members()[guid] and guid or nil
end

-- An officer's public post as a link (the News tab, and the chat line for a
-- new one): a click opens it to read.
News.POST_LINK = "addon:SDM:post:"
function News.PostLink(key, text)
    return ("|H%s%s|h%s|h"):format(News.POST_LINK, key, text)
end

-- The post's key (author GUID:id) a link points at, or nil.
function News.LinkedPost(link)
    if type(link) ~= "string" or link:sub(1, #News.POST_LINK) ~= News.POST_LINK then
        return nil
    end
    local key = link:sub(#News.POST_LINK + 1)
    return key:match("^[^:|]+:%d+$") and key or nil
end

-- The text of a feed item: "Alice hit level 42!" linked: members' names
-- are links to their Roster profile (the News tab; chat and pop-ups stay plain).
function News.Text(item, linked)
    local who
    if item.who and ns.Members()[item.who] then
        who = linked and News.MemberLink(item.who) or ns.ColoredName(item.who)
    else
        who = ns.Paint("white", item.name or (item.who and ns.NameOf(item.who)) or "Someone")
    end
    if item.kind == "ding" then
        return ("%s hit level %s!"):format(who, ns.Paint("acid", item.a))
    elseif item.kind == "death" then
        if item.s then
            return ("%s died at level %d in %s."):format(who, item.a, item.s)
        end
        return ("%s died at level %d."):format(who, item.a)
    elseif item.kind == "epic" then
        local link = News.ItemLink(item.a)
        return link and ("%s got an epic: %s"):format(who, link) or ("%s got an epic item."):format(who)
    elseif item.kind == "boss" then
        local place = ns.Dungeons.ClearOf(item.s)
        if place then
            return ("%s cleared %s for the first time."):format(who, ns.Paint("gold", place))
        end
        return ("%s killed %s for the first time."):format(who, ns.Paint("gold", item.s or "a boss"))
    elseif item.kind == "prof" then
        return ("%s reached %d in %s."):format(who, item.a, item.s or "a profession")
    elseif item.kind == "post" then
        local title = ns.Paint("gold", item.s ~= nil and item.s ~= "" and item.s or "a post")
        return ("%s posted: %s"):format(who, (linked and item.key) and News.PostLink(item.key, title) or title)
    elseif item.kind == "poll" then
        local question = ns.Paint("gold", item.s ~= nil and item.s ~= "" and item.s or "a question")
        local state = item.open == false and ns.Paint("grey", " (closed)") or ""
        return ("%s posted a poll: %s%s"):format(who, (linked and item.key) and ns.Polls.Link(item.key, question) or question, state)
    elseif item.kind == "join" then
        local by = ""
        if item.by then
            -- the inviter, when they are still in the guild, is a link too
            local inviter = linked and ((item.byGuid and ns.Members()[item.byGuid] and item.byGuid) or ns.FindMember(item.by))
            by = (" (invited by %s)"):format(inviter and News.MemberLink(inviter) or item.by)
        end
        return ("%s joined Sonic Death Monkey%s."):format(who, by)
    end
    return who
end

News.ICONS = {
    ding = "Interface\\Icons\\Spell_Holy_SurgeOfLight",
    death = "Interface\\Icons\\Ability_Rogue_FeignDeath",
    epic = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02",
    boss = "Interface\\Icons\\Achievement_Boss_Ragnaros",
    prof = "Interface\\Icons\\Trade_BlackSmithing",
    join = ns.MEDIA .. "Tabard64",
    post = "Interface\\Icons\\INV_Misc_Note_01",
    poll = "Interface\\Icons\\INV_Scroll_03",
}

-- Announcing other members' events ---------------------------------------------------------------

local announced = {}  -- [GUID] = time of the newest event announced this session

-- How an event shows for us: "popup", "chat", "feed" or "off".
function News.HowToShow(item)
    local settings = ns.settings.news
    local how = settings.show[item.kind] or "feed"
    if how == "popup" and settings.quietInstances and Plain(ns.Try(IsInInstance)) == true then
        how = "chat"
    end
    return how
end

function News.Announce(item)
    -- an epic waits (a few seconds at most) for the game to load the item
    if item.kind == "epic" and not News.ItemLink(item.a) and (item.tries or 0) < 4 then
        item.tries = (item.tries or 0) + 1
        C_Timer.After(1.5, function()
            News.Announce(item)
        end)
        return
    end
    local how = News.HowToShow(item)
    if how == "chat" then
        ns.Print(News.Text(item))
    elseif how == "popup" then
        if ns.UI and ns.UI.Toast then
            ns.UI.Toast(News.ICONS[item.kind], News.Text(item))
        else
            ns.Print(News.Text(item))
        end
        ns.PlaySound(item.kind == "epic" and "epic" or "ding")
    end
end

local function OnRecord(guid, record)
    if guid == ns.playerGUID or not record or not record.nw then
        return
    end
    local now = Lib.Now()
    local since = announced[guid] or math.max((ns.loginServerTime or now) - 60, now - FRESH)
    local newest = since
    for i = #record.nw, 1, -1 do
        local event = record.nw[i]
        local kind = ns.NEWS_NAME[event.k]
        if Counts(kind, event) and event.t > since and event.t > now - FRESH then
            News.Announce({ who = guid, kind = kind, t = event.t, a = event.a, s = event.s })
        end
        newest = math.max(newest, event.t)
    end
    announced[guid] = newest
end
ns.On("RecordChanged", OnRecord)
