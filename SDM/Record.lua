-- Record.lua: what each member shares, how it is packed for the wire and the
-- saved variables, and how a received copy is checked.
--
-- A record (besides LibGuildSync's t, av, n, rl):
--   mn  main GUID: the owner's own GUID once they set this character as a main
--       ("" or nil: not said)
--   ma  alts the owner linked to this main { { a = alt GUID, t } }
--   tp  talent points per tree { a, b, c }; tn tree names { "Arms", ... }
--   sp  spec picked by hand (0: from the points, 1-3: that tree, 4: Feral Tank)
--   il  average item level; gr equipped item IDs by slot (1-19, 0 empty)
--   pr  professions { { sl, r, m, nm, k = sorted recipe IDs or nil } }
--   bi, pt  unused since 0.2.0 (Notes are the guild's own public note now)
--   nw  news { { k = kind, t, a, s } }: the newest NEWS_MAX of the owner's.
--       Kind 6 ("post") marks one of the owner's board posts as also in Guild
--       News: a = the post's id, s = its title. It lives here, not in bp,
--       because an older SDM passing a record on keeps news kinds it doesn't
--       know but would drop a new field of a post.
--   bp  board posts (officers) { { id, t, ex, pn, ti, b } }
--   wk  legacy board field, retained only when relaying older profiles
--   gg  Events { { id, t, at, kd, cx, T, H, D, ti, d, ad = { GUIDs } } }
--   su  sign-ups { { g = gig key, r = role, s = status, t } }
--   ri  invites sent { { nm, g, t, w } }
--   jt  join dates the owner's addon knows (officers) { { g, j } }
--   jm  join dates an officer set by hand, for members whose join SDM never
--       saw { { g, j (0: taken back), t } }; the newest change wins
--   al  alt links officers set { { a = alt GUID, m = main GUID (a itself: a main;
--       "": the officers' links were taken back), t } }
--   eo  officers' changes to other members' Events { { g = Event key, t, x = 1
--       removed, ti, at, kd, T, H, D, d } }
--   gx  the owner's Events in the game's calendar { { id, cl, cv = { { g, n, s } } } }:
--       cl 1 once put in the calendar; cv the answers given there (read by
--       the creator's addon, so members without SDM show up too)
--
-- Change kinds for Data.TouchOwn: P profile, R recipes, N news, B board,
-- G Events, S sign-ups, I invites, J join dates, C calendar, L alt links
-- (officers' and the main's own), E officers' changes to Events. News, board, Events,
-- sign-ups and invites are announced within seconds; the rest once things
-- are quiet.
local _, ns = ...
local Lib = LibGuildSync
local Pack, Data = ns.Pack, ns.Data

local FORMAT = 1

ns.LIMITS = {
    guid = 40, name = 48, treeName = 24, profName = 32, bio = 240, playTimes = 60,
    newsText = 60, title = 60, body = 600, welcome = 600, discord = 120, gigDesc = 240,
    where = 48, gigKey = 60,
    news = 20, posts = 8, gigs = 8, attendance = 40, signups = 24, invites = 30, recipes = 2000, professions = 8, joinDates = 400, joinFixes = 200, calendarAnswers = 40, altLinks = 300, alts = 20, eventChanges = 30,
}
local LIM = ns.LIMITS
Pack.LIMITS = { text = 64, list = LIM.recipes }

ns.NEWS = { ding = 1, death = 2, epic = 3, boss = 4, prof = 5, post = 6 }
ns.NEWS_NAME = { "ding", "death", "epic", "boss", "prof", "post" }
ns.ROLES = { "T", "H", "D" }          -- 1 tank, 2 healer, 3 DPS
ns.STATUS = { yes = 1, maybe = 2, no = 3 }
ns.EVENT_KINDS = { "Raid", "Dungeon", "Social", "PvP", "Other" }

for _, kind in ipairs({ "N", "B", "G", "S", "I", "E", "L" }) do
    ns.Sync.QUICK_KINDS[kind] = true
end

-- Writing ------------------------------------------------------------------------------

local function Section(writer, fill)
    local body = Pack.Writer()
    fill(body)
    writer:Str(body:Result())
end

local function Bool(writer, value)
    writer:Byte(value and 1 or 0)
end

function Pack.WriteRecord(writer, guid, record)
    local w = Pack.Writer()
    w:Str(guid)
    w:Str(record.n or "")
    w:UInt(record.t)
    w:UInt(record.av or 0)
    w:Str(record.rl or "")
    w:Byte(FORMAT)

    Section(w, function(s) -- profile
        s:Str(record.mn or "")
        local tp, tn = record.tp or {}, record.tn or {}
        Bool(s, record.tp ~= nil)
        for i = 1, 3 do
            s:UInt(tp[i] or 0)
            s:Str(tn[i] or "")
        end
        s:Byte(record.sp or 0)
        s:UInt(record.il or 0)
        local gear = record.gr or {}
        s:UInt(record.gr and 19 or 0)
        if record.gr then
            for slot = 1, 19 do
                s:UInt(gear[slot] or 0)
            end
        end
        s:Str(record.bi or "")
        s:Str(record.pt or "")
    end)

    Section(w, function(s) -- professions and recipes
        local list = record.pr or {}
        s:UInt(#list)
        for _, prof in ipairs(list) do
            s:UInt(prof.sl)
            s:UInt(prof.r or 0)
            s:UInt(prof.m or 0)
            s:Str(prof.nm or "")
            Bool(s, prof.k ~= nil)
            if prof.k then
                Pack.WriteList(s, prof.k)
            end
        end
    end)

    Section(w, function(s) -- news
        local list = record.nw or {}
        s:UInt(#list)
        for _, item in ipairs(list) do
            s:Byte(item.k)
            s:UInt(item.t)
            s:UInt(item.a or 0)
            s:Str(item.s or "")
        end
    end)

    Section(w, function(s) -- board posts and optional legacy data
        local list = record.bp or {}
        s:UInt(#list)
        for _, post in ipairs(list) do
            s:UInt(post.id)
            s:UInt(post.t)
            s:UInt(post.ex or 0)
            Bool(s, post.pn)
            s:Str(post.ti or "")
            s:Str(post.b or "")
        end
        local kit = record.wk
        Bool(s, kit ~= nil)
        if kit then
            s:UInt(kit.t)
            s:Str(kit.tx or "")
            s:Str(kit.dc or "")
        end
    end)

    Section(w, function(s) -- Events
        local list = record.gg or {}
        s:UInt(#list)
        for _, gig in ipairs(list) do
            s:UInt(gig.id)
            s:UInt(gig.t)
            s:UInt(gig.at)
            s:Byte(gig.kd or 1)
            Bool(s, gig.cx)
            s:Byte(gig.T or 0)
            s:Byte(gig.H or 0)
            s:Byte(gig.D or 0)
            s:Str(gig.ti or "")
            s:Str(gig.d or "")
            local attended = gig.ad or {}
            s:UInt(#attended)
            for _, who in ipairs(attended) do
                s:Str(who)
            end
        end
    end)

    Section(w, function(s) -- sign-ups
        local list = record.su or {}
        s:UInt(#list)
        for _, signup in ipairs(list) do
            s:Str(signup.g)
            s:Byte(signup.r or 3)
            s:Byte(signup.s or 1)
            s:UInt(signup.t)
        end
    end)

    Section(w, function(s) -- invites sent
        local list = record.ri or {}
        s:UInt(#list)
        for _, invite in ipairs(list) do
            s:Str(invite.nm)
            s:Str(invite.g or "")
            s:UInt(invite.t)
            s:Str(invite.w or "")
        end
    end)

    Section(w, function(s) -- join dates
        local list = record.jt or {}
        s:UInt(#list)
        for _, item in ipairs(list) do
            s:Str(item.g)
            s:UInt(item.j)
        end
    end)

    Section(w, function(s) -- alt links (officers)
        local list = record.al or {}
        s:UInt(#list)
        for _, link in ipairs(list) do
            s:Str(link.a)
            s:Str(link.m)
            s:UInt(link.t)
        end
    end)

    Section(w, function(s) -- Events in the calendar
        local list = record.gx or {}
        s:UInt(#list)
        for _, extra in ipairs(list) do
            s:UInt(extra.id)
            s:Byte(extra.cl or 0)
            local answers = extra.cv or {}
            s:UInt(#answers)
            for _, answer in ipairs(answers) do
                s:Str(answer.g or "")
                s:Str(answer.n or "")
                s:Byte(answer.s)
            end
        end
    end)

    Section(w, function(s) -- alts linked by this main
        local list = record.ma or {}
        s:UInt(#list)
        for _, alt in ipairs(list) do
            s:Str(alt.a)
            s:UInt(alt.t)
        end
    end)

    Section(w, function(s) -- officers' changes to Events
        local list = record.eo or {}
        s:UInt(#list)
        for _, change in ipairs(list) do
            s:Str(change.g)
            s:UInt(change.t)
            s:Byte(change.x and 1 or 0)
            s:Str(change.ti or "")
            s:UInt(change.at or 0)
            s:Byte(change.kd or 1)
            s:Byte(change.T or 0)
            s:Byte(change.H or 0)
            s:Byte(change.D or 0)
            s:Str(change.d or "")
        end
    end)

    Section(w, function(s) -- join dates set by hand (officers)
        local list = record.jm or {}
        s:UInt(#list)
        for _, item in ipairs(list) do
            s:Str(item.g)
            s:UInt(item.j)
            s:UInt(item.t)
        end
    end)

    writer:Str(w:Result())
end

-- Reading ------------------------------------------------------------------------------

local function Blank(text)
    if text == "" then
        return nil
    end
    return text
end

local function ReadSection(reader, read)
    if reader:AtEnd() then
        return
    end
    local section = reader:Sub(reader:UInt())
    read(section)
end

function Pack.ReadRecord(reader)
    reader = reader:Sub(reader:UInt())
    local guid = reader:Str(LIM.guid)
    local record = {
        n = Blank(reader:Str(LIM.name)),
        t = reader:UInt(),
        av = reader:UInt(),
        rl = Blank(reader:Str()),
    }
    local format = reader:Byte()
    if format < 1 then
        return guid, record
    end

    ReadSection(reader, function(s)
        record.mn = Blank(s:Str(LIM.guid))
        local hasTalents = s:Byte() == 1
        local tp, tn = {}, {}
        for i = 1, 3 do
            tp[i] = s:UInt()
            tn[i] = s:Str(LIM.treeName)
        end
        if hasTalents then
            record.tp, record.tn = tp, tn
        end
        record.sp = s:Byte()
        record.il = s:UInt()
        local slots = s:UInt()
        if slots > 0 then
            if slots > 19 then
                error("too many slots", 0)
            end
            record.gr = {}
            for slot = 1, slots do
                record.gr[slot] = s:UInt()
            end
        end
        record.bi = Blank(s:Str(LIM.bio))
        record.pt = Blank(s:Str(LIM.playTimes))
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.professions then
            error("too many professions", 0)
        end
        record.pr = {}
        for i = 1, count do
            local prof = { sl = s:UInt(), r = s:UInt(), m = s:UInt(), nm = Blank(s:Str(LIM.profName)) }
            if s:Byte() == 1 then
                prof.k = Pack.ReadList(s, LIM.recipes)
            end
            record.pr[i] = prof
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.news then
            error("too much news", 0)
        end
        record.nw = {}
        for i = 1, count do
            record.nw[i] = { k = s:Byte(), t = s:UInt(), a = s:UInt(), s = Blank(s:Str(LIM.newsText)) }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.posts then
            error("too many posts", 0)
        end
        record.bp = {}
        for i = 1, count do
            record.bp[i] = { id = s:UInt(), t = s:UInt(), ex = s:UInt(), pn = s:Byte() == 1, ti = s:Str(LIM.title), b = s:Str(LIM.body) }
        end
        if not s:AtEnd() and s:Byte() == 1 then
            record.wk = { t = s:UInt(), tx = s:Str(LIM.welcome), dc = Blank(s:Str(LIM.discord)) }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.gigs then
            error("too many Events", 0)
        end
        record.gg = {}
        for i = 1, count do
            local gig = {
                id = s:UInt(), t = s:UInt(), at = s:UInt(), kd = s:Byte(), cx = s:Byte() == 1,
                T = s:Byte(), H = s:Byte(), D = s:Byte(), ti = s:Str(LIM.title), d = s:Str(LIM.gigDesc),
            }
            local attended = s:UInt()
            if attended > LIM.attendance then
                error("too many attendees", 0)
            end
            gig.ad = {}
            for j = 1, attended do
                gig.ad[j] = s:Str(LIM.guid)
            end
            record.gg[i] = gig
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.signups then
            error("too many sign-ups", 0)
        end
        record.su = {}
        for i = 1, count do
            record.su[i] = { g = s:Str(LIM.gigKey), r = s:Byte(), s = s:Byte(), t = s:UInt() }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.invites then
            error("too many invites", 0)
        end
        record.ri = {}
        for i = 1, count do
            record.ri[i] = { nm = s:Str(LIM.name), g = Blank(s:Str(LIM.guid)), t = s:UInt(), w = Blank(s:Str(LIM.where)) }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.joinDates then
            error("too many join dates", 0)
        end
        record.jt = {}
        for i = 1, count do
            record.jt[i] = { g = s:Str(LIM.guid), j = s:UInt() }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.altLinks then
            error("too many alt links", 0)
        end
        record.al = {}
        for i = 1, count do
            record.al[i] = { a = s:Str(LIM.guid), m = s:Str(LIM.guid), t = s:UInt() }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.gigs then
            error("too many calendar Events", 0)
        end
        record.gx = {}
        for i = 1, count do
            local extra = { id = s:UInt(), cl = s:Byte(), cv = {} }
            local answers = s:UInt()
            if answers > LIM.calendarAnswers then
                error("too many calendar answers", 0)
            end
            for j = 1, answers do
                extra.cv[j] = { g = Blank(s:Str(LIM.guid)), n = Blank(s:Str(LIM.name)), s = s:Byte() }
            end
            record.gx[i] = extra
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.alts then
            error("too many alts", 0)
        end
        record.ma = {}
        for i = 1, count do
            record.ma[i] = { a = s:Str(LIM.guid), t = s:UInt() }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.eventChanges then
            error("too many Event changes", 0)
        end
        record.eo = {}
        for i = 1, count do
            record.eo[i] = {
                g = s:Str(LIM.gigKey), t = s:UInt(), x = s:Byte() == 1, ti = s:Str(LIM.title), at = s:UInt(),
                kd = s:Byte(), T = s:Byte(), H = s:Byte(), D = s:Byte(), d = s:Str(LIM.gigDesc),
            }
        end
    end)

    ReadSection(reader, function(s)
        local count = s:UInt()
        if count > LIM.joinFixes then
            error("too many join dates set by hand", 0)
        end
        record.jm = {}
        for i = 1, count do
            record.jm[i] = { g = s:Str(LIM.guid), j = s:UInt(), t = s:UInt() }
        end
    end)

    return guid, record
end

-- Checking -----------------------------------------------------------------------------

local function Num(value, max)
    if type(value) ~= "number" or value ~= value or value < 0 or value > (max or 4294967295) then
        return nil
    end
    return math.floor(value)
end

local function Text(value, maxLength)
    if type(value) ~= "string" or value == "" then
        return nil
    end
    return ns.Clip(value, maxLength)
end

local function List(value, max)
    if type(value) ~= "table" then
        return {}
    end
    local out = {}
    for _, item in ipairs(value) do
        if #out >= max then
            break
        end
        if type(item) == "table" then
            out[#out + 1] = item
        end
    end
    return out
end

local function GUIDText(value)
    if Lib.IsGUID and Lib.IsGUID(value) then
        return value
    end
    if type(value) == "string" and value:match("^Player%-%d+%-%x+$") and #value <= LIM.guid then
        return value
    end
    return nil
end

local function SortedIDs(list)
    if type(list) ~= "table" then
        return nil
    end
    local out, previous = {}, 0
    for _, id in ipairs(list) do
        if type(id) ~= "number" or id ~= math.floor(id) or id <= previous then
            return nil
        end
        out[#out + 1] = id
        previous = id
        if #out > LIM.recipes then
            return nil
        end
    end
    return out
end

function Data.CleanRecord(record, now)
    local clean = Data.CleanBase(record, now)
    if not clean then
        return nil
    end
    clean.mn = GUIDText(record.mn)
    if type(record.tp) == "table" then
        clean.tp, clean.tn = {}, {}
        for i = 1, 3 do
            clean.tp[i] = Num(record.tp[i], 200) or 0
            clean.tn[i] = Text(type(record.tn) == "table" and record.tn[i], LIM.treeName) or ""
        end
    end
    clean.sp = Num(record.sp, 4) or 0
    clean.il = Num(record.il, 2000) or 0
    if type(record.gr) == "table" then
        clean.gr = {}
        for slot = 1, 19 do
            clean.gr[slot] = Num(record.gr[slot]) or 0
        end
    end
    clean.bi = Text(record.bi, LIM.bio)
    clean.pt = Text(record.pt, LIM.playTimes)

    clean.pr = {}
    for _, prof in ipairs(List(record.pr, LIM.professions)) do
        local sl = Num(prof.sl)
        if sl then
            clean.pr[#clean.pr + 1] = { sl = sl, r = Num(prof.r, 1000) or 0, m = Num(prof.m, 1000) or 0, nm = Text(prof.nm, LIM.profName), k = SortedIDs(prof.k) }
        end
    end

    clean.nw = {}
    for _, item in ipairs(List(record.nw, LIM.news)) do
        local k, t = Num(item.k, 255), Num(item.t)
        if k and t and (not now or t <= now + 300) then
            clean.nw[#clean.nw + 1] = { k = k, t = t, a = Num(item.a) or 0, s = Text(item.s, LIM.newsText) }
        end
    end

    clean.bp = {}
    for _, post in ipairs(List(record.bp, LIM.posts)) do
        local id, t = Num(post.id), Num(post.t)
        if id and t then
            clean.bp[#clean.bp + 1] = { id = id, t = t, ex = Num(post.ex) or 0, pn = post.pn == true, ti = Text(post.ti, LIM.title) or "", b = Text(post.b, LIM.body) or "" }
        end
    end
    if type(record.wk) == "table" and Num(record.wk.t) then
        clean.wk = { t = Num(record.wk.t), tx = Text(record.wk.tx, LIM.welcome) or "", dc = Text(record.wk.dc, LIM.discord) }
    end

    clean.gg = {}
    for _, gig in ipairs(List(record.gg, LIM.gigs)) do
        local id, t, at = Num(gig.id), Num(gig.t), Num(gig.at)
        if id and t and at then
            local attended = {}
            for _, who in ipairs(type(gig.ad) == "table" and gig.ad or {}) do
                if GUIDText(who) and #attended < LIM.attendance then
                    attended[#attended + 1] = who
                end
            end
            clean.gg[#clean.gg + 1] = {
                id = id, t = t, at = at, kd = Num(gig.kd, #ns.EVENT_KINDS) or 1, cx = gig.cx == true,
                T = Num(gig.T, 40) or 0, H = Num(gig.H, 40) or 0, D = Num(gig.D, 40) or 0,
                ti = Text(gig.ti, LIM.title) or "", d = Text(gig.d, LIM.gigDesc) or "", ad = attended,
            }
        end
    end

    clean.su = {}
    for _, signup in ipairs(List(record.su, LIM.signups)) do
        local g, t = Text(signup.g, LIM.gigKey), Num(signup.t)
        local role, status = Num(signup.r, 3), Num(signup.s, 3)
        if g and t and role and role >= 1 and status and status >= 1 then
            clean.su[#clean.su + 1] = { g = g, r = role, s = status, t = t }
        end
    end

    clean.ri = {}
    for _, invite in ipairs(List(record.ri, LIM.invites)) do
        local name, t = Text(invite.nm, LIM.name), Num(invite.t)
        if name and t then
            clean.ri[#clean.ri + 1] = { nm = name, g = GUIDText(invite.g), t = t, w = Text(invite.w, LIM.where) }
        end
    end

    if type(record.jt) == "table" then
        clean.jt = {}
        for _, item in ipairs(List(record.jt, LIM.joinDates)) do
            local g, j = GUIDText(item.g), Num(item.j)
            if g and j and (not now or j <= now + 300) then
                clean.jt[#clean.jt + 1] = { g = g, j = j }
            end
        end
    end

    if type(record.al) == "table" then
        clean.al = {}
        for _, link in ipairs(List(record.al, LIM.altLinks)) do
            -- m "": the officers' links for this character were taken back
            local a, m, t = GUIDText(link.a), link.m == "" and "" or GUIDText(link.m), Num(link.t)
            if a and m and t then
                clean.al[#clean.al + 1] = { a = a, m = m, t = t }
            end
        end
    end

    if type(record.gx) == "table" then
        clean.gx = {}
        for _, extra in ipairs(List(record.gx, LIM.gigs)) do
            local id = Num(extra.id)
            if id then
                local answers = {}
                for _, answer in ipairs(List(extra.cv, LIM.calendarAnswers)) do
                    local status = Num(answer.s, 3)
                    local name = Text(answer.n, LIM.name)
                    if status and status >= 1 and (name or GUIDText(answer.g)) then
                        answers[#answers + 1] = { g = GUIDText(answer.g), n = name, s = status }
                    end
                end
                clean.gx[#clean.gx + 1] = { id = id, cl = Num(extra.cl, 1) or 0, cv = answers }
            end
        end
    end

    if type(record.ma) == "table" then
        clean.ma = {}
        for _, alt in ipairs(List(record.ma, LIM.alts)) do
            local a, t = GUIDText(alt.a), Num(alt.t)
            if a and t then
                clean.ma[#clean.ma + 1] = { a = a, t = t }
            end
        end
    end

    if type(record.eo) == "table" then
        clean.eo = {}
        for _, change in ipairs(List(record.eo, LIM.eventChanges)) do
            local g, t = Text(change.g, LIM.gigKey), Num(change.t)
            if g and t then
                clean.eo[#clean.eo + 1] = {
                    g = g, t = t, x = change.x == true, ti = Text(change.ti, LIM.title) or "", at = Num(change.at) or 0,
                    kd = Num(change.kd, #ns.EVENT_KINDS) or 1, T = Num(change.T, 40) or 0, H = Num(change.H, 40) or 0,
                    D = Num(change.D, 40) or 0, d = Text(change.d, LIM.gigDesc) or "",
                }
            end
        end
    end

    if type(record.jm) == "table" then
        clean.jm = {}
        for _, item in ipairs(List(record.jm, LIM.joinFixes)) do
            local g, j, t = GUIDText(item.g), Num(item.j), Num(item.t)
            if g and j and t and (not now or (j <= now + 300 and t <= now + 300)) then
                clean.jm[#clean.jm + 1] = { g = g, j = j, t = t }
            end
        end
    end
    return clean
end

Data.STATS = 2

-- How complete a copy is: profile known, then how much it holds.
function Data.Stats(record)
    local items = #(record.pr or {}) + #(record.nw or {}) + #(record.bp or {}) + #(record.gg or {}) + #(record.su or {}) + #(record.ri or {})
    return record.tp and 1 or 0, items
end

function Data.NewOwnRecord()
    return { t = 0, pr = {}, nw = {}, bp = {}, gg = {}, su = {}, ri = {} }
end

local CARRIED = { "mn", "bi", "pt" }
local CARRIED_LISTS = { "pr", "nw", "bp", "gg", "su", "ri", "ma", "al", "eo", "jm" }

-- A copy of our own record from someone else (a reinstall, another PC):
-- take what ours lacks, so board posts, Events and notes are not lost.
function Data.AdoptOwn(own, record)
    local took = false
    for _, key in ipairs(CARRIED) do
        if own[key] == nil and record[key] ~= nil then
            own[key] = record[key]
            took = true
        end
    end
    for _, key in ipairs(CARRIED_LISTS) do
        if (own[key] == nil or #own[key] == 0) and type(record[key]) == "table" and #record[key] > 0 then
            own[key] = record[key]
            took = true
        end
    end
    return took
end

function Data.CarryMissing(kept, other)
    local took = false
    if kept.tp == nil and other.tp ~= nil then
        kept.tp, kept.tn = other.tp, other.tn
        took = true
    end
    return took
end

-- Ready to announce once the guild and roster are known (Main.lua).
function ns.Sync.OwnReady()
    return ns.ready == true and not ns.outside
end
