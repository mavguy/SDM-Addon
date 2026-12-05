-- Board.lua: the officer board, and the welcome kit text officers set.
-- Posts live in their author's record and count only while the author is an
-- officer (Officer+, or a rank that can read officer chat). New and edited
-- posts pop up at login and stay on the Board tab.
--
-- The Board tab is for officers. A post its author also sends to Guild News
-- ("public") is for everyone: it shows in the News tab, and reaches members
-- as a pop-up card or a chat line (each member's own choice, in Options). A
-- post is public while its author's news list holds a "post" item with the
-- post's id (see Record.lua for why it is kept there).
local _, ns = ...
local Lib = LibGuildSync

local Board = {}
ns.Board = Board

local MAX_POSTS = ns.LIMITS.posts
local POST = ns.NEWS.post

ns.DEFAULT_WELCOME = "Welcome to Sonic Death Monkey! Say hi in guild chat, ask anything, and join us on Discord. Be cool to each other, help each other out, and have fun."
ns.DEFAULT_DISCORD = "https://discord.gg/R2hFDhE"

local function Key(author, post)
    return author .. ":" .. post.id
end

-- The ids of a record's posts that are also in Guild News: { [id] = true }.
local function PublicIDs(record)
    local ids
    for _, event in ipairs(record.nw or {}) do
        if event.k == POST then
            ids = ids or {}
            ids[event.a] = true
        end
    end
    return ids
end

-- Valid, unexpired posts: { { key, author, post, public } }, pinned first,
-- newest first. public: also in Guild News, for everyone.
function Board.Posts()
    local list = {}
    local now = Lib.Now()
    for guid, record in pairs(ns.Records()) do
        if ns.IsOfficer(guid) then
            local public = PublicIDs(record)
            for _, post in ipairs(record.bp or {}) do
                if (post.ex or 0) == 0 or post.ex > now then
                    list[#list + 1] = { key = Key(guid, post), author = guid, post = post, public = public ~= nil and public[post.id] == true }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.post.pn ~= b.post.pn then
            return a.post.pn
        end
        return a.post.t > b.post.t
    end)
    return list
end

-- The posts everyone may read (Guild News).
function Board.PublicPosts()
    local list = {}
    for _, item in ipairs(Board.Posts()) do
        if item.public then
            list[#list + 1] = item
        end
    end
    return list
end

-- The posts this player may read: all of them for an officer, the public
-- ones for everyone else.
function Board.Visible()
    return ns.IsOfficer() and Board.Posts() or Board.PublicPosts()
end

-- One post by its key, when this player may read it.
function Board.Find(key)
    for _, item in ipairs(Board.Visible()) do
        if item.key == key then
            return item
        end
    end
    return nil
end

-- Posts this account hasn't dismissed (or that changed since).
function Board.Unseen()
    local list = {}
    for _, item in ipairs(Board.Visible()) do
        local seen = ns.settings.boardSeen[item.key]
        if not seen or seen < item.post.t then
            list[#list + 1] = item
        end
    end
    return list
end

function Board.MarkSeen(items)
    for _, item in ipairs(items) do
        ns.settings.boardSeen[item.key] = item.post.t
    end
    -- forget posts long gone
    local live = {}
    for _, item in ipairs(Board.Posts()) do
        live[item.key] = true
    end
    for key, t in pairs(ns.settings.boardSeen) do
        if not live[key] and t < Lib.Now() - 90 * ns.DAY then
            ns.settings.boardSeen[key] = nil
        end
    end
end

local function Own()
    if not ns.IsOfficer() then
        return nil, "Only officers can post on the board."
    end
    local record = ns.MyRecord()
    if not record then
        return nil, "You aren't in the guild yet."
    end
    record.bp = record.bp or {}
    return record
end

-- Puts one of our posts in Guild News, or takes it out.
local function SetPublic(record, post, public)
    record.nw = record.nw or {}
    for i = #record.nw, 1, -1 do
        if record.nw[i].k == POST and record.nw[i].a == post.id then
            table.remove(record.nw, i)
        end
    end
    if public then
        table.insert(record.nw, 1, { k = POST, t = post.t, a = post.id, s = ns.Clip(post.ti, ns.LIMITS.newsText) })
        ns.News.Trim(record)
    end
end

-- "post" items left without their post (so a later post with the same id
-- can't become public by accident). Returns whether any were dropped.
local function DropStrays(record)
    local live, changed = {}, false
    for _, post in ipairs(record.bp or {}) do
        live[post.id] = true
    end
    for i = #(record.nw or {}), 1, -1 do
        local event = record.nw[i]
        if event.k == POST and not live[event.a] then
            table.remove(record.nw, i)
            changed = true
        end
    end
    return changed
end

-- Posts or edits (id given) a post. expireDays 0: until removed. public:
-- also in Guild News, for everyone (nil when editing: as it was).
function Board.Save(id, title, body, pinned, expireDays, public)
    local record, err = Own()
    if not record then
        return false, err
    end
    title = ns.Clip(strtrim(title or ""), ns.LIMITS.title)
    body = ns.Clip(strtrim(body or ""), ns.LIMITS.body)
    if title == "" then
        return false, "A title is required."
    end
    local now = Lib.Now()
    local post
    for _, existing in ipairs(record.bp) do
        if existing.id == id then
            post = existing
        end
    end
    if not post then
        if #record.bp >= MAX_POSTS then
            return false, ("You can have %d posts up at once. Remove one first."):format(MAX_POSTS)
        end
        local nextID = 1
        for _, existing in ipairs(record.bp) do
            nextID = math.max(nextID, existing.id + 1)
        end
        post = { id = nextID }
        table.insert(record.bp, post)
        public = public == true
    elseif public == nil then
        local ids = PublicIDs(record)
        public = ids ~= nil and ids[post.id] == true
    end
    post.t, post.ti, post.b, post.pn = now, title, body, pinned and true or false
    post.ex = (expireDays and expireDays > 0) and (now + expireDays * ns.DAY) or 0
    SetPublic(record, post, public)
    -- our own post never pops up for us
    ns.settings.boardSeen[ns.MyGUID() .. ":" .. post.id] = now
    ns.Touch(record, "B")
    return true
end

function Board.Remove(id)
    local record, err = Own()
    if not record then
        return false, err
    end
    for i, post in ipairs(record.bp) do
        if post.id == id then
            table.remove(record.bp, i)
            DropStrays(record)
            ns.Touch(record, "B")
            return true
        end
    end
    return false, "That post isn't yours."
end

-- Drops our own expired posts, and what kept them in Guild News.
function Board.Tidy()
    local record = ns.MyRecord()
    if not record or not record.bp then
        return
    end
    local now, changed = Lib.Now(), false
    for i = #record.bp, 1, -1 do
        local post = record.bp[i]
        if (post.ex or 0) > 0 and post.ex < now then
            table.remove(record.bp, i)
            changed = true
        end
    end
    if DropStrays(record) then
        changed = true
    end
    if changed then
        ns.Touch(record, "B")
    end
end

-- The welcome kit ------------------------------------------------------------------------------

-- The newest kit an officer set: { text, discord, by }.
function Board.WelcomeKit()
    local best, by
    for guid, record in pairs(ns.Records()) do
        if record.wk and ns.IsOfficer(guid) and (not best or record.wk.t > best.t) then
            best, by = record.wk, guid
        end
    end
    -- the website and Discord never change, so they aren't editable
    return {
        text = best and best.tx ~= "" and best.tx or ns.DEFAULT_WELCOME,
        discord = ns.DEFAULT_DISCORD,
        by = by,
    }
end

function Board.SetWelcomeKit(text)
    local record, err = Own()
    if not record then
        return false, err
    end
    record.wk = { t = Lib.Now(), tx = ns.Clip(strtrim(text or ""), ns.LIMITS.welcome) }
    ns.Touch(record, "W")
    return true
end

-- Popping up -------------------------------------------------------------------------------------

local loginShown = false
local said = {}     -- [post key] = the post's time once a chat line told of it this session
local offered = {}  -- [post key] = the post's time once a card showed it this session

-- The chat line for a public post: its title is a link that opens it.
function Board.ChatLine(item)
    local plain = (item.post.ti:gsub("[%[%]|]", ""))
    local title = ns.Paint("acid", ns.News.PostLink(item.key, "[" .. plain .. "]"))
    return ("%s posted in Guild News: %s"):format(ns.ColoredName(item.author), title)
end

-- New and changed posts, to whoever may read them:
--   a post in Guild News: as the member chose for "Officer posts" in Options
--     (a pop-up card, a chat line, or nothing more than the feed);
--   a post for officers only: a pop-up card for officers who kept those on.
-- In a dungeon or raid (with "no pop-ups in dungeons and raids" on) the card
-- waits until we are out; a public post gets its chat line meanwhile.
-- A card comes up once for a post (and again when the post changes): closed
-- without "Got it" (Escape), it is back at the next login, not seconds later.
function Board.CheckPopup()
    if not ns.UI or not ns.UI.ShowBoardCard then
        return
    end
    local settings = ns.settings
    local officer = ns.IsOfficer()
    local how = settings.news.show.post
    local busy = settings.news.quietInstances and Lib.Plain(ns.Try(IsInInstance)) == true
    local card, lines, read = {}, {}, {}
    for _, item in ipairs(Board.Unseen()) do
        if item.public then
            if how == "popup" then
                card[#card + 1] = item
                if busy then
                    lines[#lines + 1] = item
                end
            elseif how == "chat" then
                lines[#lines + 1] = item
                read[#read + 1] = item
            end
        elseif officer and settings.board.popups then
            card[#card + 1] = item
        end
    end
    for _, item in ipairs(lines) do
        if said[item.key] ~= item.post.t then
            said[item.key] = item.post.t
            ns.Print(Board.ChatLine(item))
        end
    end
    if #read > 0 then
        Board.MarkSeen(read)
    end
    if #card > 0 and not busy then
        local fresh = false
        for _, item in ipairs(card) do
            fresh = fresh or offered[item.key] ~= item.post.t
        end
        if fresh then
            for _, item in ipairs(card) do
                offered[item.key] = item.post.t
            end
            ns.UI.ShowBoardCard(card)
            ns.PlaySound("board")
        end
    end
end

-- Initiates, for officers to review for promotion -------------------------------------------

-- Is this member in the Initiate rank? A rank named "Initiate", else (when
-- the guild has no rank by that name) the lowest rank, which can't invite.
local function InitiateRankName()
    for _, member in pairs(ns.Members()) do
        if type(member.rk) == "string" and member.rk:lower():find("initiate", 1, true) then
            return true
        end
    end
    return false
end

function Board.IsInitiate(guid, named)
    local member = guid and ns.Members()[guid]
    if not member then
        return false
    end
    if named == nil then
        named = InitiateRankName()
    end
    if named then
        return type(member.rk) == "string" and member.rk:lower():find("initiate", 1, true) ~= nil
    end
    return not ns.IsMemberPlus(guid) and not ns.IsAltRank(guid)
end

-- Everyone in the Initiate rank: { { guid, name, level, age (days, nil:
-- unknown), joined, inviter, online, lo, alt } }, longest in the guild first.
function Board.Initiates()
    local named = InitiateRankName()
    local list = {}
    for guid, member in pairs(ns.Members()) do
        if Board.IsInitiate(guid, named) then
            local joined = ns.Recruit.JoinedAt(guid)
            local inviter
            for _, join in pairs(ns.Recruit.Joins()) do
                if join.g == guid then
                    inviter = join.inv
                end
            end
            local main = ns.MainOf(guid)
            list[#list + 1] = {
                guid = guid, name = member.n or "?", level = member.l, age = ns.Recruit.AgeDays(guid), joined = joined,
                inviter = inviter, online = member.on == true, lo = member.lo, altOf = main ~= guid and main or nil,
            }
        end
    end
    table.sort(list, function(a, b)
        if (a.age or -1) ~= (b.age or -1) then
            return (a.age or -1) > (b.age or -1)
        end
        return a.name < b.name
    end)
    return list
end

ns.On("Ready", function()
    Board.Tidy()
    -- once the first sync has had time to bring posts in
    C_Timer.After(25, function()
        loginShown = true
        Board.CheckPopup()
    end)
end)
ns.On("DataChanged", function()
    if loginShown then
        ns.Debounce("BoardPopup", 5, Board.CheckPopup)
    end
end)
-- out of a dungeon: the cards that waited
ns.OnGameEvent("PLAYER_ENTERING_WORLD", function()
    if loginShown then
        ns.Debounce("BoardPopup", 5, Board.CheckPopup)
    end
end)
