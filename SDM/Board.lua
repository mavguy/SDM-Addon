-- Board.lua: the officer board, and the welcome kit text officers set.
-- Posts live in their author's record and count only while the author is an
-- officer (Officer+, or a rank that can read officer chat). New and edited
-- posts pop up at login and stay on the Board tab.
local _, ns = ...
local Lib = LibGuildSync

local Board = {}
ns.Board = Board

local MAX_POSTS = ns.LIMITS.posts

ns.DEFAULT_WELCOME = "Welcome to Sonic Death Monkey! Say hi in guild chat, ask anything, and join us on Discord. Be cool to each other, help each other out, and have fun."
ns.DEFAULT_DISCORD = "https://discord.gg/R2hFDhE"

local function Key(author, post)
    return author .. ":" .. post.id
end

-- Valid, unexpired posts: { { key, author, post } }, pinned first, newest first.
function Board.Posts()
    local list = {}
    local now = Lib.Now()
    for guid, record in pairs(ns.Records()) do
        if ns.IsOfficer(guid) then
            for _, post in ipairs(record.bp or {}) do
                if (post.ex or 0) == 0 or post.ex > now then
                    list[#list + 1] = { key = Key(guid, post), author = guid, post = post }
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

-- Posts this account hasn't dismissed (or that changed since).
function Board.Unseen()
    local list = {}
    for _, item in ipairs(Board.Posts()) do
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

-- Posts or edits (id given) a post. expireDays 0: until removed.
function Board.Save(id, title, body, pinned, expireDays)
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
    end
    post.t, post.ti, post.b, post.pn = now, title, body, pinned and true or false
    post.ex = (expireDays and expireDays > 0) and (now + expireDays * ns.DAY) or 0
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
            ns.Touch(record, "B")
            return true
        end
    end
    return false, "That post isn't yours."
end

-- Drops our own expired posts.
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

function Board.CheckPopup()
    -- the board is for officers only
    if not ns.settings.board.popups or not ns.UI or not ns.UI.ShowBoardCard or not ns.IsOfficer() then
        return
    end
    local unseen = Board.Unseen()
    if #unseen > 0 then
        ns.UI.ShowBoardCard(unseen)
        ns.PlaySound("board")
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
