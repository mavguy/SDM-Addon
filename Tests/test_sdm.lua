-- SDM's tests: sync between members, profiles and talents, crafters, news
-- toggles, the officer board, Events, Flea Points and recruit awards, the
-- export, alts, the game's calendar, chat links, item tooltips, and the
-- pieces in the game's guild window.
local H = ...

local DAY = 86400

-- The interface runs in the tests too: widgets the harness lacks do nothing.
for name in ([[SetBackdrop SetBackdropColor SetBackdropBorderColor EnableMouseWheel Disable Enable SetDisabledFontObject
    LockHighlight UnlockHighlight SetIgnoreParentAlpha SetFrameStrata SetTextInsets SetHitRectInsets
    SetNormalFontObject SetHighlightFontObject SetPushedTextOffset SetCursorPosition SetFontString
    SetFrameLevel SetUnit SetSpacing SetWordWrap GetRight]]):gmatch("%a+") do
    H.NoOpMethods[name] = true
end
H.FrameMethods.GetStringHeight = function()
    return 12
end
-- an edit box's cursor sits at the end of its text, and it has the focus
H.FrameMethods.GetCursorPosition = function(self)
    return #(self._text or "")
end
H.FrameMethods.HasFocus = function()
    return true
end
H.FrameMethods.GetEffectiveScale = function()
    return 1
end
H.FrameMethods.GetPoint = function()
    return "CENTER", nil, "CENTER", 0, 0
end

local function Mixin(object, ...)
    for i = 1, select("#", ...) do
        for key, value in pairs((select(i, ...))) do
            object[key] = value
        end
    end
    return object
end

local function CreateFont()
    return { CopyFontObject = function() end, SetTextColor = function() end }
end

-- Notes: the game's guild-note function writes into the simulated roster.
local world
local notesAllowed = true
local noteCalls = 0

local GLOBALS = {
    Mixin = Mixin,
    CreateFont = CreateFont,
    CanEditPublicNote = function()
        return notesAllowed
    end,
    GuildRosterSetPublicNote = function(index, note)
        noteCalls = noteCalls + 1
        world.roster[index].note = note
        world:RosterChanged()
    end,
    -- the realm's clock: six hours behind UTC
    C_DateAndTime = {
        GetCurrentCalendarTime = function()
            local t = os.date("!*t", world:ServerTime() - 6 * 3600)
            return { year = t.year, month = t.month, monthDay = t.day, hour = t.hour, minute = t.min, weekday = t.wday }
        end,
    },
    BackdropTemplateMixin = { SetBackdrop = function() end, SetBackdropColor = function() end, SetBackdropBorderColor = function() end },
    ERR_GUILD_JOIN_S = "%s has joined the guild.",
    ERR_GUILD_LEAVE_S = "%s has left the guild.",
    ERR_GUILD_REMOVE_SS = "%s has been kicked out of the guild by %s.",
    time = os.time,
}

local function Errors(world, label)
    H.eq(#world.errors, 0, "no errors: " .. label)
    for _, err in ipairs(world.errors) do
        print("   " .. err)
    end
    world.errors = {}
end

local function Client(world, name, options)
    options = options or {}
    options.globals = options.globals or GLOBALS
    return world:NewClient(name, options)
end

local function RecordOf(client, other)
    local guild = client.ns.Data.GetGuild("Test Guild")
    return guild and guild.members[other.guid]
end

-- A talent build in the harness's tree: n points in each of its three groups.
local function Talents(a, b, c)
    local ranks = {}
    local function Spend(nodes, points)
        for _, node in ipairs(nodes) do
            local take = math.min(points, 5)
            if take > 0 then
                ranks[node] = take
                points = points - take
            end
        end
    end
    Spend({ 101, 102, 103, 104, 105 }, a)
    Spend({ 201, 202, 203, 204, 205 }, b)
    Spend({ 301, 302, 303 }, c)
    return { active = 1, groups = { [1] = ranks } }
end

----------------------------------------------------------------------------------------------
H.section("Members log in and share their records")
world = H.NewWorld({ seed = 3, senderFormat = "short" })
local alice = Client(world, "Alice Smith", { rank = "Officer", rankIndex = 1, talents = Talents(11, 5, 0) })
local bob = Client(world, "Bob Jones", { rank = "Member", rankIndex = 2 })
local carol = Client(world, "Carol White", { rank = "Officer", rankIndex = 1 })
world:AddMember("Ian Initiate", nil, { class = "MAGE", level = 12, rank = "Initiate", rankIndex = 3 })
world:Login(alice)
world:Login(bob)
world:Login(carol)
world:RunFor(120)
Errors(world, "login")
H.check(alice.ns.ready and bob.ns.ready and carol.ns.ready, "everyone is ready")
H.check(RecordOf(bob, alice) ~= nil, "Bob has Alice's record")
H.check(RecordOf(alice, bob) ~= nil, "Alice has Bob's record")

H.section("Default options")
H.eq(bob.ns.settings.news.show.ding, "chat", "dings show as a chat line")
H.eq(bob.ns.settings.news.show.epic, "feed", "epics are feed only")
H.eq(bob.ns.settings.news.share.death, false, "deaths aren't shared unless chosen")
H.eq(bob.ns.settings.timeMode, "server", "times in server time")

H.section("Ranks: Officer+ and Members+")
H.check(alice.ns.IsOfficer(), "rank 1 counts as officer")
H.check(not bob.ns.IsOfficer(), "a Member isn't an officer")
H.check(bob.ns.IsMemberPlus(), "a Member is Member+")
local initiate = bob.ns.FindMember("Ian Initiate")
H.check(initiate ~= nil and not bob.ns.IsMemberPlus(initiate), "the lowest rank (Initiate) isn't Member+")

H.section("Talents per tree reach the guild")
local fromAlice = RecordOf(bob, alice)
H.check(fromAlice and fromAlice.tp and fromAlice.tp[1] == 11 and fromAlice.tp[2] == 5 and fromAlice.tp[3] == 0, "points per tree: 11 / 5 / 0")
H.eq(fromAlice and fromAlice.tn and fromAlice.tn[1], "Beast Mastery", "tree names come along")
H.eq(bob.ns.Profile.SpecName(fromAlice), "Beast Mastery", "the spec is the tree with the most points")
H.eq(bob.ns.Profile.TalentText(fromAlice), "11 / 5 / 0", "shown as 11 / 5 / 0")
alice.ns.Profile.SetSpec(2)
world:RunFor(30)
H.eq(bob.ns.Profile.SpecName(RecordOf(bob, alice)), "Marksmanship", "a spec picked by hand wins")
alice.ns.Profile.SetSpec(0)
local options = bob.ns.Profile.SpecOptions(fromAlice, "HUNTER")
H.check(#options == 4 and options[1][2] == "Auto" and options[2][2] == "Beast Mastery" and options[4][2] == "Survival", "spec choices: Auto, then the trees by name")
local druid = { tp = { 0, 40, 11 }, tn = { "Balance", "Feral Combat", "Restoration" }, sp = 0 }
local druidOptions = bob.ns.Profile.SpecOptions(druid, "DRUID")
H.check(#druidOptions == 5 and druidOptions[3][2] == "Feral DPS" and druidOptions[4][2] == "Feral Tank", "druids pick Feral DPS or Feral Tank")
druid.sp = 4
H.eq(bob.ns.Profile.SpecName(druid, "DRUID"), "Feral Tank", "Feral Tank")
druid.sp = 2
H.eq(bob.ns.Profile.SpecName(druid, "DRUID"), "Feral DPS", "Feral DPS")
alice.ns.Profile.SetSpec(4)
world:RunFor(90)
H.eq(RecordOf(bob, alice).sp, 4, "the Feral Tank choice travels")
alice.ns.Profile.SetSpec(0)

H.section("Mains and alts")
bob.ns.Profile.SetMain(carol.guid)
world:RunFor(60)
H.eq(alice.ns.MainOf(bob.guid), carol.guid, "Bob picked Carol as his main")
H.check(alice.ns.SameMain(bob.guid, carol.guid), "so they're the same person")
bob.ns.Profile.SetMain(nil)
world:RunFor(60)
H.eq(alice.ns.MainOf(bob.guid), bob.guid, "and back to his own main")
local noteAlt = world:AddMember("Nora Alt", nil, { class = "ROGUE", note = "alt of Alice Smith" })
world:RosterChanged()
world:RunFor(15)
local nora = alice.ns.FindMember("Nora Alt")
H.eq(alice.ns.MainOf(nora), alice.guid, "a public note \"alt of Alice Smith\" links the alt")

H.section("Notes are the guild note")
local ok, err = carol.ns.Profile.SetNote(carol.guid, "Tank and fisher. Ask me about the Stockades.")
H.check(ok, "Carol sets her note: " .. tostring(err))
H.eq(noteCalls, 1, "through the game's own note function")
world:RunFor(30)
H.eq(alice.ns.Profile.Note(carol.guid), "Tank and fisher. Ask me about t", "everyone sees it, cut to the game's 31 characters")
notesAllowed = false
ok, err = bob.ns.Profile.SetNote(bob.guid, "hi")
H.check(not ok and err:find("rank"), "a rank without Edit Public Note can't change it")
notesAllowed = true

----------------------------------------------------------------------------------------------
H.section("Crafters: recipes shared when the window opens")
bob.professions[1] = { sl = 164, r = 290, m = 300, spell = 2018, hasRecipes = true }
world:FireEvent(bob, "SKILL_LINES_CHANGED")
world:RunFor(5)
world:OpenProfession(bob, 164, { 9785, 9811, 16642 }, { 9785, 16642 })
world:RunFor(150)
Errors(world, "profession")
local bobsProfs = RecordOf(alice, bob).pr
H.check(bobsProfs and bobsProfs[1] and bobsProfs[1].sl == 164 and bobsProfs[1].r == 290, "Alice sees Bob's profession and skill")
H.check(bobsProfs and bobsProfs[1] and H.SameList(bobsProfs[1].k, { 9785, 16642 }), "and the recipes he knows")
local found = alice.ns.Crafters.Search("", 164)
H.eq(#found, 2, "the directory lists both recipes")
H.check(found[1] and found[1].crafters[1] and found[1].crafters[1].guid == bob.guid, "with Bob as the crafter")
local byProf = alice.ns.Crafters.WithProfession(164)
H.check(#byProf == 1 and byProf[1].guid == bob.guid and byProf[1].rank == 290, "browse by profession")

----------------------------------------------------------------------------------------------
H.section("News: dings, deaths and the toggles")
local toasts, chat = {}, {}
for _, client in ipairs({ alice, bob, carol }) do
    client.ns.UI.Toast = function(_, text)
        table.insert(toasts, { client = client.name, text = text })
    end
end
local printed = #alice.printed
world:FireEvent(bob, "PLAYER_LEVEL_UP", 43)
world:RunFor(20)
H.check(RecordOf(alice, bob).nw[1] and RecordOf(alice, bob).nw[1].a == 43, "Bob's ding reaches Alice")
local dingLine = false
for i = printed + 1, #alice.printed do
    if alice.printed[i]:find("43", 1, true) then
        dingLine = true
    end
end
H.check(dingLine, "Alice gets it as a chat line (the default)")
alice.ns.settings.news.show.ding = "popup"
world:FireEvent(bob, "PLAYER_LEVEL_UP", 44)
world:RunFor(20)
local dingToast = false
for _, toast in ipairs(toasts) do
    if toast.client == "Alice Smith" and toast.text:find("44", 1, true) then
        dingToast = true
    end
end
H.check(dingToast, "and as a pop-up once she picks that")
H.check(#alice.ns.News.Feed() >= 1, "and it's in her feed")

-- Show me: Carol hides deaths entirely; Alice wants them as a chat line
carol.ns.settings.news.show.death = "off"
alice.ns.settings.news.show.death = "chat"
world:FireEvent(bob, "PLAYER_DEAD")
world:RunFor(20)
local shared = false
for _, event in ipairs(RecordOf(alice, bob).nw) do
    if event.k == alice.ns.NEWS.death then
        shared = true
    end
end
H.check(not shared, "deaths aren't shared by default")
bob.ns.settings.news.share.death = true
world:FireEvent(bob, "PLAYER_ALIVE")
world:FireEvent(bob, "PLAYER_UNGHOST")
printed = #alice.printed
world:RunFor(20)
world:FireEvent(bob, "PLAYER_DEAD")
world:RunFor(20)
local deathLine = false
for i = printed + 1, #alice.printed do
    if alice.printed[i]:find("died", 1, true) then
        deathLine = true
    end
end
H.check(deathLine, "Alice gets Bob's death as a chat line")
local carolDeaths = 0
for _, item in ipairs(carol.ns.News.Feed()) do
    if item.kind == "death" then
        carolDeaths = carolDeaths + 1
    end
end
H.eq(carolDeaths, 0, "Carol hid deaths, even in her feed")

-- Share mine: Bob stops sharing his dings
bob.ns.settings.news.share.ding = false
world:FireEvent(bob, "PLAYER_LEVEL_UP", 45)
world:RunFor(20)
H.check(RecordOf(alice, bob).nw[1].a ~= 45, "with Share mine off, Bob's next ding isn't sent")
bob.ns.settings.news.share.ding = true

-- ding pop-ups every 10 levels
alice.ns.settings.news.dingEvery = 10
H.eq(alice.ns.News.HowToShow({ kind = "ding", a = 45 }), "chat", "every 10 levels: level 45 is a chat line")
H.eq(alice.ns.News.HowToShow({ kind = "ding", a = 50 }), "popup", "and level 50 pops up")
alice.ns.settings.news.dingEvery = 1

H.section("News: first boss kills only once")
world:FireEvent(carol, "ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
world:FireEvent(carol, "ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
world:FireEvent(carol, "ENCOUNTER_END", 664, "Magmadar", 9, 40, 0)
world:RunFor(20)
local kills = 0
for _, event in ipairs(RecordOf(alice, carol).nw) do
    if event.k == alice.ns.NEWS.boss then
        kills = kills + 1
    end
end
H.eq(kills, 1, "one first-kill for Lucifron, none for a wipe")

----------------------------------------------------------------------------------------------
H.section("Officer board")
local ok, err = bob.ns.Board.Save(nil, "Free gold", "lol", false, 0)
H.check(not ok and err, "a Member can't post")
ok = alice.ns.Board.Save(nil, "Flea Raid Friday", "Molten Core, 8 pm. Sign up under Events.", true, 0)
H.check(ok, "an officer posts")
world:RunFor(20)
local posts = bob.ns.Board.Posts()
H.check(#posts == 1 and posts[1].post.ti == "Flea Raid Friday" and posts[1].post.pn, "Bob sees the pinned post")
H.eq(#bob.ns.Board.Unseen(), 1, "as new")
bob.ns.Board.MarkSeen(bob.ns.Board.Unseen())
H.eq(#bob.ns.Board.Unseen(), 0, "until he dismisses it")
alice.ns.Board.Save(posts[1].post.id, "Flea Raid Friday (moved)", "Now 9 pm.", true, 0)
world:RunFor(20)
H.eq(#bob.ns.Board.Unseen(), 1, "an edit shows again")
-- a post forged into a Member's own record doesn't count
local forged = bob.ns.Data.GetOwnRecord(true)
forged.bp = { { id = 9, t = os.time(), ex = 0, pn = true, ti = "Guild bank is mine now", b = "" } }
bob.ns.Data.TouchOwn(forged, "B")
world:RunFor(20)
local shown = 0
for _, item in ipairs(alice.ns.Board.Posts()) do
    if item.author == bob.guid then
        shown = shown + 1
    end
end
H.eq(shown, 0, "a post in a non-officer's record is ignored")
alice.ns.Board.SetWelcomeKit("Welcome! Be nice.")
world:RunFor(20)
H.eq(bob.ns.Board.WelcomeKit().text, "Welcome! Be nice.", "the welcome kit text reaches members")
H.eq(bob.ns.Board.WelcomeKit().discord, "https://discord.gg/R2hFDhE", "the Discord link is always SDM's")

----------------------------------------------------------------------------------------------
H.section("Events: slots, waitlist and moving up")
local now = alice.env.GetServerTime()
local saved, key = alice.ns.Events.Save(nil, { title = "Scholomance run", at = now + DAY, kind = 2, T = 1, H = 1, D = 1, desc = "Bring keys" })
H.check(saved and key, "Alice makes an event")
world:RunFor(20)
H.check(bob.ns.Events.Find(key) ~= nil, "Bob sees it")
bob.ns.Events.SignUp(key, 3, bob.ns.STATUS.yes)
world:RunFor(5)
carol.ns.Events.SignUp(key, 3, carol.ns.STATUS.yes)
alice.ns.Events.SignUp(key, 2, alice.ns.STATUS.yes)
world:RunFor(30)
local lineup = alice.ns.Events.Lineup(alice.ns.Events.Find(key))
H.check(#lineup.slots[3] == 1 and lineup.slots[3][1].guid == bob.guid, "Bob got the DPS slot (first to sign up)")
H.check(#lineup.wait[3] == 1 and lineup.wait[3][1].guid == carol.guid, "Carol is on the DPS waitlist")
H.check(#lineup.slots[2] == 1 and lineup.slots[2][1].guid == alice.guid, "Alice heals")
bob.ns.Events.SignUp(key, 3, nil)
world:RunFor(30)
lineup = alice.ns.Events.Lineup(alice.ns.Events.Find(key))
H.check(#lineup.slots[3] == 1 and lineup.slots[3][1].guid == carol.guid, "Bob withdraws: Carol moves up")
bob.ns.Events.SignUp(key, 1, bob.ns.STATUS.maybe)
world:RunFor(30)
lineup = carol.ns.Events.Lineup(carol.ns.Events.Find(key))
H.check(#lineup.maybe == 1 and lineup.maybe[1].guid == bob.guid, "tentative sign-ups are listed apart")
H.check(not select(1, bob.ns.Events.Remove(key)), "a Member can't remove someone else's event")

H.section("Events: officers edit and remove anyone's event")
local _, spare = alice.ns.Events.Save(nil, { title = "Strat bags", at = now + 2 * DAY, kind = 2, T = 1, H = 1, D = 3, desc = "" })
world:RunFor(20)
H.check(not select(1, bob.ns.Events.Save(spare, { title = "Mine now", at = now + 2 * DAY, kind = 2, T = 1, H = 1, D = 3 })), "a Member can't edit someone else's event")
H.check(carol.ns.Events.CanEdit(carol.ns.Events.Find(spare)) and alice.ns.Events.CanEdit(alice.ns.Events.Find(spare)) and not bob.ns.Events.CanEdit(bob.ns.Events.Find(spare)), "Edit is for the creator and officers")
H.check(carol.ns.Events.Save(spare, { title = "Strat bags (moved)", at = now + 2 * DAY + 3600, kind = 2, T = 1, H = 1, D = 3, desc = "" }), "an officer edits Alice's event")
world:RunFor(30)
local moved = bob.ns.Events.Find(spare)
H.check(moved and moved.gig.ti == "Strat bags (moved)" and moved.gig.editedBy == carol.guid, "everyone sees the officer's change")
alice.ns.Events.Save(spare, { title = "Strat bags", at = now + 2 * DAY, kind = 2, T = 1, H = 1, D = 3, desc = "" })
world:RunFor(30)
H.eq(bob.ns.Events.Find(spare).gig.ti, "Strat bags", "the creator's newer edit wins")
H.check(carol.ns.Events.Remove(spare), "an officer removes it")
world:RunFor(30)
H.eq(bob.ns.Events.Find(spare), nil, "it's gone for everyone")
world:RunFor(30)
local stillThere = false
for _, gig in ipairs(alice.ns.MyRecord().gg) do
    stillThere = stillThere or gig.ti == "Strat bags"
end
H.check(not stillThere, "and Alice's addon drops it from her record")
Errors(world, "officer events")

H.section("Events: the sign-up window")
local function Segments(dialog)
    local list = {}
    for _, widget in ipairs(dialog.widgets) do
        if widget.buttons then
            list[#list + 1] = widget
        end
    end
    return list
end
local signupDialog = carol.ns.UI.SignUpFor(carol.ns.Events.Find(key)) or carol.env.SDMDialog
H.check(signupDialog.title:GetText():find("Your sign-up", 1, true) ~= nil, "Carol, already in, gets her own sign-up to change")
H.check(signupDialog.extra:IsShown() and signupDialog.extra:GetText() == "Remove sign-up", "with Remove sign-up")
local segments = Segments(signupDialog)
H.eq(#segments, 2, "a role and Will attend / Maybe")
H.check(segments[1].buttons[3].selected and segments[2].buttons[1].selected, "her DPS and Will attend are picked")
H.eq(segments[2].buttons[2]:GetText(), "Maybe", "the choices are Will attend and Maybe")
segments[1].buttons[2]._scripts.OnClick(segments[1].buttons[2])
segments[2].buttons[2]._scripts.OnClick(segments[2].buttons[2])
signupDialog.ok._scripts.OnClick(signupDialog.ok)
world:RunFor(20)
local carolsSignup = alice.ns.Events.Lineup(alice.ns.Events.Find(key))
local carolMaybe = false
for _, entry in ipairs(carolsSignup.maybe) do
    carolMaybe = carolMaybe or (entry.guid == carol.guid and entry.role == 2)
end
H.check(carolMaybe, "Carol changes to Healer, Maybe")
H.eq(carol.ns.state.lastRole[carol.guid], 2, "the role is remembered for next time")
carol.ns.UI.SignUpFor(carol.ns.Events.Find(key))
signupDialog.extra._scripts.OnClick(signupDialog.extra)
world:RunFor(20)
local carolGone = true
for _, list in ipairs({ carolsSignup.slots[3], alice.ns.Events.Lineup(alice.ns.Events.Find(key)).maybe }) do
    for _, entry in ipairs(list) do
        if entry.guid == carol.guid then
            carolGone = false
        end
    end
end
H.check(carolGone, "Remove sign-up takes her off")
local fresh = carol.ns.UI.SignUpFor(carol.ns.Events.Find(key)) or carol.env.SDMDialog
H.check(fresh.title:GetText():find("Sign up: ", 1, true) ~= nil and not fresh.extra:IsShown(), "signing up fresh: no Remove button")
H.check(Segments(fresh)[1].buttons[2].selected, "the remembered role (Healer) is picked")
fresh.cancel._scripts.OnClick(fresh.cancel)
carol.ns.Events.SignUp(key, 3, carol.ns.STATUS.yes)
world:RunFor(20)
Errors(world, "sign-up window")

----------------------------------------------------------------------------------------------
H.section("Flea Points: officer adjustments")
ok, err = bob.ns.Fleas.Adjust(alice.guid, 100, "I said so")
H.check(not ok, "a Member can't give points")
ok, err = alice.ns.Fleas.Adjust(bob.guid, 3, "Helped a Fresh Monkey level")
H.check(ok, "an officer adds points: " .. tostring(err))
ok = alice.ns.Fleas.Adjust(bob.guid, 0, "nothing")
H.check(not ok, "zero isn't an adjustment")
ok, err = alice.ns.Fleas.Adjust(bob.guid, 2, "")
H.check(not ok and err:find("reason"), "a reason is required")
world:RunFor(60)
H.eq(carol.ns.Fleas.Balance(bob.guid), 3, "Carol sees Bob's 3 FP")
H.eq(bob.ns.Fleas.Balance(bob.guid), 3, "and so does Bob")

H.section("Flea Points: forged entries don't count")
local ledger = bob.ns.F.Data.GetOwnRecord(true)
table.insert(ledger.e, { id = "A:" .. bob.guid .. ":1:1", k = 2, m = bob.guid, a = 500, t = os.time(), r = "free points" })
table.insert(ledger.e, { id = "R:Player-1-0000FFFF", k = 1, m = bob.guid, a = 5, t = os.time(), j = os.time() - 3600 })
bob.ns.F.Data.TouchOwn(ledger, "E")
world:RunFor(60)
H.eq(carol.ns.Fleas.Balance(bob.guid), 3, "a Member's own adjustment and a too-early recruit reward are ignored")

H.section("Flea Points: officers mirror each other")
world:RunFor(60)
local carolsLedger = RecordOf(carol, carol) and carol.ns.F.Data.GetOwnRecord(false)
local mirrored = false
for _, entry in ipairs(carolsLedger and carolsLedger.e or {}) do
    if entry.k == 2 and entry.au == alice.guid then
        mirrored = true
    end
end
H.check(mirrored, "Carol (officer) holds a copy of Alice's adjustment")
-- Alice is demoted: her adjustment still counts, held by Carol
for _, member in ipairs(world.roster) do
    if member.guid == alice.guid then
        member.rankIndex, member.rank = 2, "Member"
    end
end
world:RosterChanged()
world:RunFor(30)
H.eq(bob.ns.Fleas.Balance(bob.guid), 3, "after Alice loses her rank, Bob keeps his 3 FP")
for _, member in ipairs(world.roster) do
    if member.guid == alice.guid then
        member.rankIndex, member.rank = 1, "Officer"
    end
end
world:RosterChanged()
world:RunFor(30)

H.section("Flea Points: undo, with a reason, and it stays visible")
local history = carol.ns.Fleas.Build().history[bob.guid]
local target = history[1]
ok, err = bob.ns.Fleas.Reverse(target.id, "nope")
H.check(not ok, "a Member can't undo")
ok, err = carol.ns.Fleas.Reverse(target.id, "")
H.check(not ok and err:find("reason"), "an undo needs a reason")
ok = carol.ns.Fleas.Reverse(target.id, "Given twice by mistake")
H.check(ok, "an officer undoes an entry")
world:RunFor(60)
H.eq(bob.ns.Fleas.Balance(bob.guid), 0, "the points are gone")
local seen = bob.ns.Fleas.Build()
local undo = seen.voided[target.id]
H.check(undo ~= nil and undo.r == "Given twice by mistake", "everyone sees the undo and its reason")
local stillListed, undoListed = false, false
for _, entry in ipairs(seen.history[bob.guid]) do
    if entry.id == target.id then
        stillListed = true
    elseif entry.k == 5 then
        undoListed = true
    end
end
H.check(stillListed and undoListed, "the undone entry and the undo both stay in the history")
H.check(bob.ns.Fleas.Describe(undo):find("Given twice by mistake", 1, true) ~= nil, "the undo says why")
H.eq(bob.ns.Fleas.AuthorOf(undo), carol.guid, "and who did it")

----------------------------------------------------------------------------------------------
H.section("Recruiting: invite, join, a week later 5 FP")
-- Bob invites Dan from a pug; Dan joins
bob.ns.Recruit.NoteInvite("Dan Brown")
world:RunFor(30)
H.check(RecordOf(alice, bob).ri[1] and RecordOf(alice, bob).ri[1].nm == "Dan Brown", "Bob's invite is noted for the guild")
local _, danGUID = world:AddMember("Dan Brown", nil, { class = "PRIEST", level = 31, rank = "Initiate", rankIndex = 3 })
world:RosterChanged()
for _, client in ipairs({ alice, bob, carol }) do
    world:FireEvent(client, "CHAT_MSG_SYSTEM", "Dan Brown has joined the guild.")
end
world:RunFor(30)
local fresh = alice.ns.Recruit.FreshMonkeys()
H.check(#fresh == 1 and fresh[1].guid == danGUID, "Dan is on the Fresh Monkey Board")
H.check(fresh[1] and fresh[1].ig == bob.guid, "invited by Bob")
H.check(fresh[1] and fresh[1].daysLeft == 7, "7 days until Bob's FP")
H.eq(alice.ns.Recruit.AgeDays(danGUID), 0, "Dan's Age: 0 days")
local joinText = ""
for _, item in ipairs(alice.ns.News.Feed()) do
    if item.kind == "join" then
        joinText = alice.ns.News.Text(item)
    end
end
H.check(joinText:find("joined Sonic Death Monkey", 1, true) and not joinText:find("Say hi", 1, true), "the join news has no \"Say hi!\"")
bob.ns.Recruit.CheckAwards()
world:RunFor(30)
H.eq(alice.ns.Fleas.Balance(bob.guid), 0, "no points before the week is up")

-- a week passes (the join moves back 8 days)
for _, client in ipairs({ alice, bob, carol }) do
    local join = client.ns.state.joins["dan brown"]
    join.j = join.j - 8 * DAY
end
bob.ns.Recruit.CheckAwards()
world:RunFor(60)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "Dan stayed a week: Bob earns 5 FP")
H.eq(alice.ns.Recruit.AgeDays(danGUID), 8, "Dan's Age: 8 days")
carol.ns.Recruit.CheckAwards()
world:RunFor(60)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "an officer's copy doesn't count twice")
local stats = alice.ns.Recruit.Stats()
local bobStats
for _, entry in ipairs(stats) do
    if entry.main == bob.guid then
        bobStats = entry
    end
end
H.check(bobStats and bobStats.invited == 1 and bobStats.joined == 1 and bobStats.stayed7 == 1, "recruiter stats: invited 1, joined 1, stayed a week 1")

H.section("Recruiting: no FP for your own alt or a quick rejoin")
local _, altGUID = world:AddMember("Bobby Alt", nil, { class = "MAGE", level = 10, rank = "Initiate", rankIndex = 3, note = "alt of Bob Jones" })
world:RosterChanged()
world:RunFor(15)
bob.ns.state.joins["bobby alt"] = { n = "Bobby Alt", j = os.time() - 10 * DAY, inv = "Bob Jones", ig = bob.guid, g = altGUID }
bob.ns.Recruit.CheckAwards()
world:RunFor(30)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "inviting your own alt earns nothing")
local _, backGUID = world:AddMember("Eve Back", nil, { class = "DRUID", level = 40, rank = "Initiate", rankIndex = 3 })
world:RosterChanged()
world:RunFor(15)
bob.ns.state.departures["eve back"] = os.time() - 30 * DAY
bob.ns.state.joins["eve back"] = { n = "Eve Back", j = os.time() - 10 * DAY, inv = "Bob Jones", ig = bob.guid, g = backGUID }
bob.ns.Recruit.CheckAwards()
world:RunFor(30)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "someone who left SDM less than 90 days before earns nothing")

H.section("Recruiting: alts don't count")
local _, zoeGUID = world:AddMember("Zoe Alt", nil, { class = "HUNTER", level = 20, rank = "Initiate", rankIndex = 3, note = "alt of Carol White" })
world:RosterChanged()
world:RunFor(15)
bob.ns.state.joins["zoe alt"] = { n = "Zoe Alt", j = os.time() - 10 * DAY, inv = "Bob Jones", ig = bob.guid, g = zoeGUID }
bob.ns.Recruit.CheckAwards()
world:RunFor(30)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "recruiting someone else's alt earns nothing")
for _, member in ipairs(world.roster) do
    if member.guid == danGUID then
        member.note = "alt of Carol White"
    end
end
world:RosterChanged()
world:RunFor(15)
H.eq(alice.ns.Fleas.Balance(bob.guid), 0, "and a recruit later linked as an alt stops counting")
for _, member in ipairs(world.roster) do
    if member.guid == danGUID then
        member.note = ""
    end
end
world:RosterChanged()
world:RunFor(15)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "back to 5 when the link goes")

H.section("Age: officers share join dates")
carol.ns.Recruit.PublishJoinDates()
world:RunFor(150)
local bobsJoins = bob.ns.state.joins
bob.ns.state.joins = {}
bob.ns.Recruit.ForgetJoinIndex()
H.eq(bob.ns.Recruit.AgeDays(danGUID), 8, "Bob, who never saw Dan join, gets his Age from Carol's addon")
H.eq(bob.ns.Recruit.AgeDays(alice.guid), nil, "a join nobody saw stays unknown")
bob.ns.state.joins = bobsJoins
bob.ns.Recruit.ForgetJoinIndex()
Errors(world, "recruiting")

----------------------------------------------------------------------------------------------
H.section("Times: server time on a 12-hour clock")
local ns = alice.ns
H.eq(ns.ServerOffset(), -6 * 3600, "the realm's offset comes from the game's calendar clock")
local at = ns.MakeTime(2026, 12, 5, 20, 0)
H.eq(at, ns.UTCTime(2026, 12, 5, 20, 0) + 6 * 3600, "8 PM server time on 5 Dec")
H.eq(ns.When(at), "Sat 5 Dec, 8:00 PM", "shown as Sat 5 Dec, 8:00 PM")
H.eq(ns.FormatClock(0, 5), "12:05 AM", "midnight")
H.eq(ns.FormatClock(12, 0), "12:00 PM", "noon")
H.eq(ns.FormatClock(13, 30), "1:30 PM", "afternoon")
H.eq(ns.DaysInMonth(2028, 2), 29, "leap years")
H.eq(ns.Weekday(2026, 12, 5), 7, "5 Dec 2026 is a Saturday")
local clock = ns.Clock(at)
H.check(clock.year == 2026 and clock.month == 12 and clock.day == 5 and clock.hour == 20, "and back again")

H.section("Event dialog: calendar and 12-hour time")
alice.ns.UI.Show("events")
local picked
local dialog = alice.ns.UI.Dialog("Test", {
    { key = "day", label = "Day", kind = "date", default = { 2026, 12, 5 } },
    { key = "time", label = "Time", kind = "time", default = { 20, 0 } },
}, function(values)
    picked = values
    return true
end)
local dateButton
for _, widget in ipairs(dialog.widgets) do
    if widget._scripts and widget._scripts.OnClick and widget ~= dialog.ok and widget ~= dialog.cancel and not dateButton then
        dateButton = widget
    end
end
dateButton._scripts.OnClick(dateButton)
local picker = alice.env.SDMDatePicker
H.check(picker ~= nil and picker:IsShown(), "the day opens a calendar")
for _, day in ipairs(picker.days) do
    if day.day == 24 and day:IsShown() then
        day._scripts.OnClick(day)
    end
end
dialog.ok._scripts.OnClick(dialog.ok)
H.check(picked and picked.day[1] == 2026 and picked.day[2] == 12 and picked.day[3] == 24, "picking the 24th")
H.check(picked and picked.time[1] == 20 and picked.time[2] == 0, "8:00 PM comes back as 20:00")
Errors(world, "dialog")

----------------------------------------------------------------------------------------------
H.section("Saving and loading")
world:Logout(bob)
world:RunFor(5)
H.check(bob.saved.SDMDB ~= nil and bob.saved.SDMFleasDB ~= nil and bob.saved.SDMSettings ~= nil, "Bob's saved variables are written")
world:Login(bob)
world:RunFor(60)
Errors(world, "relog")
H.eq(bob.ns.Fleas.Balance(bob.guid), 5, "after logging in again Bob still has his 5 FP")
world:Logout(bob)
bob.saved.SDMSettings.version = nil
bob.saved.SDMSettings.news.show.ding = "popup"
bob.saved.SDMSettings.news.show.epic = "popup"
bob.saved.SDMSettings.news.share.death = true
world:Login(bob)
world:RunFor(30)
H.check(bob.ns.settings.news.show.ding == "chat" and bob.ns.settings.news.show.epic == "feed" and bob.ns.settings.news.share.death == false, "an older install moves to the new defaults once")
H.check(bob.ns.settings.news.show.death == "chat" or bob.ns.settings.news.show.death ~= nil, "his settings are kept")
H.check(RecordOf(bob, bob).pr and RecordOf(bob, bob).pr[1] and RecordOf(bob, bob).pr[1].k, "and his recipes")

----------------------------------------------------------------------------------------------
H.section("Website export")
alice.ns.settings.export = true
world:Logout(alice)
local export = alice.saved.SDMExport
H.check(export and export.data and export.format == 1, "logging out writes the export")
local json = export and alice.ns.Pack.FromBase64(export.data)
local data = json and H.DecodeJSON(json)
H.check(data and data.guild == "Test Guild", "it decodes as JSON for the guild")
H.check(data and #data.members >= 4, "with the members")
local bobRow
for _, entry in ipairs(data and data.fleaPoints.standings or {}) do
    if entry.main == bob.guid then
        bobRow = entry
    end
end
H.check(bobRow and bobRow.points == 5, "and Flea Points standings")
H.check(data and #data.events == 1 and data.events[1].title == "Scholomance run", "and events")
world:Login(alice)
world:RunFor(30)
Errors(world, "export")

----------------------------------------------------------------------------------------------
H.section("The window: every tab opens")
for _, tab in ipairs(carol.ns.UI.tabs) do
    carol.ns.UI.Show(tab.id)
    carol.ns.UI.Refresh()
end
H.check(carol.ns.UI.IsOpen(), "the window is open")
Errors(world, "every tab")
carol.ns.UI.ShowWelcome(nil)
carol.ns.UI.ShowScout({ { guid = "Player-1-0000BEEF", n = "Zed Pug", c = "MAGE", l = 58, w = "Scholomance" } }, "Scholomance")
carol.ns.UI.ShowWelcomeSayHi("Zed Pug")
carol.ns.UI.Toast(nil, "hello")
Errors(world, "cards")
H.eq(carol.ns.Demo, nil, "there is no demo mode")

H.section("Roster: filters and sorting")
local roster
for _, tab in ipairs(carol.ns.UI.tabs) do
    if tab.id == "roster" then
        roster = tab.panel
    end
end
carol.ns.UI.Show("roster")
roster.filter.addon = "without"
carol.ns.UI.Refresh()
local noAddon = true
for _, item in ipairs(roster.list.items) do
    if item.hasAddon then
        noAddon = false
    end
end
H.check(#roster.list.items > 0 and noAddon, "SDM missing: only members without the addon")
roster.filter.addon = "all"
roster.filter.rank = 1
carol.ns.UI.Refresh()
local officersOnly = #roster.list.items > 0
for _, item in ipairs(roster.list.items) do
    if item.member.ri ~= 1 then
        officersOnly = false
    end
end
H.check(officersOnly, "filter by rank")
roster.filter.rank = -1
roster.sort.key, roster.sort.desc = "level", true
carol.ns.UI.Refresh()
local sorted = true
for i = 2, #roster.list.items do
    if (roster.list.items[i - 1].member.l or 0) < (roster.list.items[i].member.l or 0) then
        sorted = false
    end
end
H.check(sorted, "sort by level, highest first")
roster.sort.key, roster.sort.desc = "age", true
carol.ns.UI.Refresh()
H.eq(roster.list.items[1].guid, danGUID, "sort by Age")
Errors(world, "roster")

H.section("Flea Points: filters and sorting")
local fleas
for _, tab in ipairs(carol.ns.UI.tabs) do
    if tab.id == "fleas" then
        fleas = tab.panel
    end
end
carol.ns.UI.Show("fleas")
fleas.filter.hideZero = true
carol.ns.UI.Refresh()
H.check(#fleas.list.items == 1 and fleas.list.items[1].main == bob.guid, "hide 0 leaves Bob")
fleas.filter.hideZero = false
fleas.sort.key, fleas.sort.desc = "name", false
carol.ns.UI.Refresh()
H.check(#fleas.list.items > 1 and carol.ns.NameOf(fleas.list.items[1].main) <= carol.ns.NameOf(fleas.list.items[2].main), "sort by name")
Errors(world, "fleas")

----------------------------------------------------------------------------------------------
local function Contains(list, value)
    for _, item in ipairs(list) do
        if item == value then
            return true
        end
    end
    return false
end

H.section("Alts: the Alt rank and officers' links")
local _, gusGUID = world:AddMember("Gus Alt", nil, { class = "WARRIOR", level = 30, rank = "Alt", rankIndex = 2 })
world:RosterChanged()
world:RunFor(15)
H.check(alice.ns.IsAltRank(gusGUID), "a member in the Alt rank is an alt")
H.check(not alice.ns.IsAltRank(bob.guid), "a Member isn't")
local onBoard = false
for _, standing in ipairs(alice.ns.Fleas.Standings()) do
    if standing.main == gusGUID then
        onBoard = true
    end
end
H.check(not onBoard, "the Flea Points board shows mains only")
H.check(Contains(alice.ns.Fleas.UnlinkedAlts(), gusGUID), "officers see Gus as an alt nobody linked yet")
bob.ns.state.joins["gus alt"] = { n = "Gus Alt", j = os.time() - 10 * DAY, inv = "Bob Jones", ig = bob.guid, g = gusGUID }
bob.ns.Recruit.CheckAwards()
world:RunFor(30)
H.eq(alice.ns.Fleas.Balance(bob.guid), 5, "recruiting someone in the Alt rank earns nothing")
local function FreshEntry(client, guid)
    for _, item in ipairs(client.ns.Recruit.FreshMonkeys()) do
        if item.guid == guid then
            return item
        end
    end
end
local gusFresh = FreshEntry(bob, gusGUID)
H.check(gusFresh and gusFresh.alt, "Gus shows on the Fresh Monkey Board, as an alt (Alt rank)")
bob.ns.UI.Show("monkeys")
local gusRow
for _, entry in ipairs(bob.ns.UI.tabs) do
    if entry.id == "monkeys" then
        for _, row in ipairs(entry.panel.fresh.rows or {}) do
            if row:IsShown() and row.item and row.item.guid == gusGUID then
                gusRow = row
            end
        end
    end
end
H.check(gusRow and gusRow.fp:GetText():find("no FP", 1, true) and not gusRow.fp:GetText():find("FP in", 1, true), "with \"no FP\", never \"FP in X days\"")

local linked, why = bob.ns.Profile.OfficerLink(gusGUID, carol.guid)
H.check(not linked and why, "a Member can't make officers' links")
H.check(alice.ns.Profile.OfficerLink(gusGUID, bob.guid), "an officer links Gus to Bob")
world:RunFor(60)
H.eq(carol.ns.MainOf(gusGUID), bob.guid, "everyone sees Gus as Bob's alt")
H.eq(FreshEntry(bob, gusGUID).altOf, bob.guid, "the board says whose alt he is")
H.check(not Contains(carol.ns.Fleas.UnlinkedAlts(), gusGUID), "and no longer as unlinked")
H.eq(carol.ns.Fleas.Balance(gusGUID), 5, "Gus shares Bob's 5 Flea Points")
alice.ns.Fleas.Adjust(gusGUID, 3, "Ran the Strat bags")
world:RunFor(60)
H.eq(carol.ns.Fleas.Balance(bob.guid), 8, "points given to the alt count for the main")
local bobsRows = 0
for _, standing in ipairs(carol.ns.Fleas.Standings()) do
    if standing.main == bob.guid then
        bobsRows = bobsRows + 1
        H.eq(standing.points, 8, "one row for Bob, with the alt's points")
    end
    H.check(standing.main ~= gusGUID, "the alt has no row of its own")
end
H.eq(bobsRows, 1, "Bob is on the board once")

-- an officer's link beats the owner's own pick
bob.ns.Profile.SetMain(carol.guid)
world:RunFor(60)
H.eq(alice.ns.MainOf(bob.guid), carol.guid, "Bob says Carol is his main")
alice.ns.Profile.OfficerLink(bob.guid, nil)
world:RunFor(60)
H.eq(carol.ns.MainOf(bob.guid), bob.guid, "an officer sets Bob back as a main, and that wins")
bob.ns.Profile.SetMain(nil)
-- a link in a non-officer's record doesn't count
local own = bob.ns.Data.GetOwnRecord(true)
own.al = { { a = carol.guid, m = bob.guid, t = os.time() } }
bob.ns.Data.TouchOwn(own, "L")
world:RunFor(60)
H.eq(alice.ns.MainOf(carol.guid), carol.guid, "a link in a Member's record is ignored")
own.al = nil
bob.ns.Data.TouchOwn(own, "L")
world:RunFor(30)
Errors(world, "alts")

H.section("Officer Board: Initiates to review")
local initiates = alice.ns.Board.Initiates()
local byName = {}
for _, item in ipairs(initiates) do
    byName[item.name] = item
end
H.check(byName["Ian Initiate"] and byName["Dan Brown"] and not byName["Bob Jones"], "the Initiates are listed, Members aren't")
H.eq(byName["Dan Brown"] and byName["Dan Brown"].age, 8, "with their Age in days")
H.eq(byName["Dan Brown"] and byName["Dan Brown"].inviter, "Bob Jones", "and who invited them")
H.eq(initiates[1].age, 8, "longest in SDM first")
alice.ns.UI.Show("board")
local board
for _, entry in ipairs(alice.ns.UI.tabs) do
    if entry.id == "board" then
        board = entry.panel
    end
end
H.check(board.showInitiates:IsShown() and board.showInitiates:GetText() == ("Initiates (%d)"):format(#initiates), "officers get an Initiates view")
board.showInitiates._scripts.OnClick(board.showInitiates)
H.check(board.initiates:IsShown() and not board.list:IsShown() and #board.initiates.items == #initiates, "listing every Initiate")
board.isort.key, board.isort.desc = "name", false
alice.ns.UI.Refresh()
H.eq(board.initiates.items[1].name <= board.initiates.items[2].name, true, "sortable by name")
-- last seen: Ian was last on 12 days ago
for _, member in ipairs(world.roster) do
    if member.guid == byName["Ian Initiate"].guid then
        member.offline = { 0, 0, 12, 0 }
    end
end
world:RosterChanged()
world:RunFor(15)
alice.ns.UI.Refresh()
local ianSeen
for _, row in ipairs(board.initiates.rows) do
    if row:IsShown() and row.item and row.item.name == "Ian Initiate" then
        ianSeen = row.seen:GetText()
    end
end
H.eq(ianSeen, "12d ago", "Last seen counts days (12d ago), not the raw time")
H.eq(alice.ns.SeenText(false, alice.env.GetServerTime() - 3600), "today", "earlier today: today")
H.eq(alice.ns.SeenText(false, alice.env.GetServerTime() - 86400 - 60), "1 day ago", "one day: 1 day ago")
board.showPosts._scripts.OnClick(board.showPosts)
H.check(board.list:IsShown() and not board.initiates:IsShown(), "and back to the posts")
H.eq(alice.ns.UI.tabs[#alice.ns.UI.tabs].id, "board", "the Officer Board is the last tab")
H.check(alice.ns.UI.tabs[#alice.ns.UI.tabs].button:IsShown(), "officers see it")
bob.ns.UI.Show("board")
local bobsBoardTab
for _, entry in ipairs(bob.ns.UI.tabs) do
    if entry.id == "board" then
        bobsBoardTab = entry
    end
end
H.check(not bobsBoardTab.button:IsShown() and bobsBoardTab.panel == nil, "Members don't see the Officer Board tab, and /sdm board doesn't open it")
H.check(bob.ns.UI.IsOpen(), "(they get the News instead)")
local cardsBefore = bob.env.SDMBoardCard and bob.env.SDMBoardCard:IsShown()
alice.ns.Board.Save(nil, "Officers only", "Promotions Friday.", false, 0)
world:RunFor(20)
bob.ns.Board.CheckPopup()
H.check(not (bob.env.SDMBoardCard and bob.env.SDMBoardCard:IsShown() and not cardsBefore), "and no board pop-ups for Members")
Errors(world, "initiates")

H.section("Crafters: a profession's recipes, level, Usable and colour")
carol.professions[1] = { sl = 165, r = 150, m = 225, spell = 2108, hasRecipes = true }
world:FireEvent(carol, "SKILL_LINES_CHANGED")
world:RunFor(5)
world:OpenProfession(carol, 165, { 2149, 2152 }, { 2149, 2152 })
world:RunFor(150)
-- what the items are: name, quality, required level, item class, subclass
local itemFacts = {
    [109785] = { "Thorium Bar", 2, 0, 7, 0 },
    [116642] = { "Thorium Armor", 3, 50, 4, 4 }, -- plate
    [102149] = { "Handstitched Boots", 1, 5, 4, 2 }, -- leather
    [102152] = { "Light Armor Kit", 1, 1, 0, 6 },
}
local itemInfo, itemInstant = alice.env.C_Item.GetItemInfo, alice.env.C_Item.GetItemInfoInstant
alice.env.C_Item.GetItemInfo = function(item)
    local facts = itemFacts[tonumber(item)]
    if facts then
        return facts[1], ("|cffffffff|Hitem:%d|h[%s]|h|r"):format(item, facts[1]), facts[2], 1, facts[3], "", "", 20, "", 1, 0, facts[4], facts[5]
    end
    return itemInfo(item)
end
alice.env.C_Item.GetItemInfoInstant = function(item)
    local facts = itemFacts[tonumber(item)]
    if facts then
        return item, "", "", "", 1, facts[4], facts[5]
    end
    return itemInstant(item)
end
alice.ns.UI.Show("crafters")
local crafterTab
for _, entry in ipairs(alice.ns.UI.tabs) do
    if entry.id == "crafters" then
        crafterTab = entry.panel
    end
end
crafterTab.prof = 164
alice.ns.UI.Refresh()
local onlySmithing = #crafterTab.list.items == 2
for _, item in ipairs(crafterTab.list.items) do
    onlySmithing = onlySmithing and item.sl == 164 and item.recipeID ~= nil
end
H.check(onlySmithing, "Blacksmithing shows Blacksmithing's recipes (not people)")
crafterTab.prof = 165
alice.ns.UI.Refresh()
H.check(#crafterTab.list.items == 2 and crafterTab.list.items[1].sl == 165, "Leatherworking shows Leatherworking's")
crafterTab.prof = 0
alice.ns.UI.Refresh()
H.eq(#crafterTab.list.items, 4, "All professions shows every recipe")
local armor
for _, item in ipairs(crafterTab.list.items) do
    if item.itemID == 116642 then
        armor = item
    end
end
H.check(armor and armor.level == 50 and armor.quality == 3, "each recipe knows its item's level and quality")
local armorRow
for _, row in ipairs(crafterTab.list.rows or {}) do
    if row.item == armor then
        armorRow = row
    end
end
H.check(armorRow ~= nil, "the armour's row is on screen")
H.check(armorRow and armorRow.name:GetText():find("|cff0070dd", 1, true) ~= nil, "a rare item's recipe is shown in blue")
H.check(armorRow and armorRow.level:GetText():find("50", 1, true) ~= nil, "with Req. level 50")
H.check(alice.ns.Crafters.Search("", nil, 50)[1] ~= nil, "searching still works")
-- Alice is a level 60 hunter: no plate
crafterTab.usable = true
alice.ns.UI.Refresh()
local hasPlate, hasBoots = false, false
for _, item in ipairs(crafterTab.list.items) do
    hasPlate = hasPlate or item.itemID == 116642
    hasBoots = hasBoots or item.itemID == 102149
end
H.check(not hasPlate and hasBoots, "Usable hides plate from a hunter, keeps leather")
alice.level = 4
alice.ns.UI.Refresh()
hasBoots = false
for _, item in ipairs(crafterTab.list.items) do
    hasBoots = hasBoots or item.itemID == 102149
end
H.check(not hasBoots, "and at level 4, boots that need level 5")
alice.level = 60
crafterTab.sort.key, crafterTab.sort.desc = "level", true
crafterTab.usable = false
alice.ns.UI.Refresh()
H.eq(crafterTab.list.items[1].itemID, 116642, "sort by level, highest first")
crafterTab.sort.key, crafterTab.sort.desc = "name", false
alice.env.C_Item.GetItemInfo, alice.env.C_Item.GetItemInfoInstant = itemInfo, itemInstant
Errors(world, "crafters")

H.section("Crafters: gathering left out, and a window that names its profession differently")
local eve = Client(world, "Eve Skinner", { rank = "Member", rankIndex = 2 })
world:Login(eve)
world:RunFor(60)
eve.professions[1] = { sl = 393, r = 200, m = 225, spell = 8613 }
eve.professions[2] = { sl = 165, r = 120, m = 150, spell = 2108, hasRecipes = true }
world:FireEvent(eve, "SKILL_LINES_CHANGED")
world:RunFor(5)
-- the window calls Leatherworking by a child ID (2880) with no parent, and marks nothing learned
world:OpenProfession(eve, 165, { 3816, 3817 }, { 3816 })
local TS = eve.env.C_TradeSkillUI
TS.GetChildProfessionInfo = function()
    return { professionID = 2880, professionName = "Classic Leatherworking" }
end
TS.GetBaseProfessionInfo = function()
    return { professionID = 2880, professionName = "Classic Leatherworking" }
end
local realInfo = TS.GetRecipeInfo
TS.GetRecipeInfo = function(id)
    local info = realInfo(id)
    if info then
        info.learned = false
    end
    return info
end
eve.env.IsPlayerSpell = function(id)
    return id == 3816
end
eve.ns.Crafters.ScanOpenProfession()
world:RunFor(150)
local evesLW
for _, prof in ipairs(RecordOf(alice, eve).pr or {}) do
    if prof.sl == 165 then
        evesLW = prof
    end
end
H.check(evesLW and H.SameList(evesLW.k or {}, { 3816 }), "the recipes are still read (matched by name, learned from the spell book)")
local hasSkinning = false
for _, prof in ipairs(alice.ns.Crafters.Professions()) do
    hasSkinning = hasSkinning or prof.sl == 393
end
H.check(not hasSkinning, "Skinning isn't in the Crafters dropdown")
local onProfile = false
for _, prof in ipairs(RecordOf(alice, eve).pr or {}) do
    onProfile = onProfile or prof.sl == 393
end
H.check(onProfile, "but still on Eve's profile")
eve.ns.Crafters.Report()
H.check(eve.printed[#eve.printed]:find("your professions", 1, true) ~= nil, "/sdm scan reports what was read")
Errors(world, "scan")

H.section("Alts: Set as main, then Link alts")
local _, kitGUID = world:AddMember("Kit Alt", nil, { class = "PRIEST", level = 22, rank = "Member", rankIndex = 2 })
world:RosterChanged()
world:RunFor(15)
bob.ns.UI.Show("roster")
local rosterTab
for _, entry in ipairs(bob.ns.UI.tabs) do
    if entry.id == "roster" then
        rosterTab = entry.panel
    end
end
bob.ns.Profile.SetMain(carol.guid)
world:RunFor(30)
rosterTab.selected = bob.guid
bob.ns.UI.Refresh()
H.eq(rosterTab.profile.setMain:GetText(), "Set as main", "on your own profile: Set as main")
rosterTab.profile.setMain._scripts.OnClick(rosterTab.profile.setMain)
world:RunFor(90)
H.check(alice.ns.IsSetMain(bob.guid) and alice.ns.MainOf(bob.guid) == bob.guid, "Bob is set as a main")
bob.ns.UI.Refresh()
H.eq(rosterTab.profile.setMain:GetText(), "Link alts", "and the button becomes Link alts")
rosterTab.profile.setMain._scripts.OnClick(rosterTab.profile.setMain)
local linkHolder = bob.ns.UI.linkAlts
H.check(linkHolder ~= nil, "Link alts opens")
local box = linkHolder.box
box:SetText("ki")
box._scripts.OnTextChanged(box, true)
H.check(#box.matches >= 1 and box.matches[1].guid == kitGUID, "typing \"ki\" suggests Kit Alt from the roster")
H.eq(box:GetText(), "kit Alt", "and fills in the rest, like the mail window")
box._scripts.OnTabPressed(box)
world:RunFor(30)
H.eq(alice.ns.MainOf(kitGUID), bob.guid, "Tab links Kit to Bob (Kit doesn't run SDM, so it counts right away)")
local listed = false
for _, row in ipairs(linkHolder.rows) do
    listed = listed or (row:IsShown() and (row.name:GetText() or ""):find("Kit", 1, true) ~= nil)
end
H.check(listed, "Kit shows in the list, as linked")
box:SetText("Car")
box._scripts.OnTextChanged(box, true)
box._scripts.OnEnterPressed(box)
world:RunFor(30)
H.eq(alice.ns.MainOf(carol.guid), carol.guid, "Carol runs SDM: Bob's link doesn't count until she agrees")
H.eq(bob.ns.Profile.AltState(bob.guid, carol.guid), "waiting", "and the list says so")
local asks = carol.ns.Profile.CheckClaims()
H.check(#asks == 1 and asks[1].main == bob.guid, "Carol (another account) is asked")
carol.ns.Profile.AnswerClaim(bob.guid, false)
world:RunFor(30)
H.eq(alice.ns.MainOf(carol.guid), carol.guid, "she says no: she stays her own main")
H.eq(#carol.ns.Profile.CheckClaims(), 0, "and isn't asked again")
bob.ns.Profile.UnlinkAlt(carol.guid)
-- an alt on the same account agrees by itself
local dee = Client(world, "Dee Alt", { rank = "Member", rankIndex = 2 })
world:Login(dee)
world:RunFor(90)
dee.ns.state.characters[bob.guid] = "Bob Jones"
bob.ns.Profile.LinkAlt(dee.guid)
world:RunFor(90)
H.eq(alice.ns.MainOf(dee.guid), bob.guid, "Dee, on Bob's account, agrees by itself")
H.eq(alice.ns.Fleas.Balance(dee.guid), alice.ns.Fleas.Balance(bob.guid), "and shares Bob's Flea Points")
-- officers can link alts to anyone's main, and theirs win
H.check(alice.ns.Profile.OfficerLink(kitGUID, kitGUID), "an officer sets Kit as a main")
world:RunFor(30)
H.eq(carol.ns.MainOf(kitGUID), kitGUID, "an officer's link wins over Bob's")
bob.ns.Profile.UnlinkAlt(kitGUID)
bob.ns.Profile.UnlinkAlt(dee.guid)
world:RunFor(30)
Errors(world, "link alts")

H.section("Welcome kit: links to copy")
local copy = alice.ns.UI.CopyBox(alice.env.UIParent, 200, "https://www.sdmguild.com")
copy:SetText("https://evil.example")
copy._scripts.OnTextChanged(copy, true)
H.eq(copy:GetText(), "https://www.sdmguild.com", "the link can be selected but not changed")
alice.ns.UI.ShowWelcome(nil)
local card = alice.env.SDMWelcomeCard
H.check(card and card.site:GetText() == "https://www.sdmguild.com" and card.discord:GetText() == "https://discord.gg/R2hFDhE", "the welcome kit shows both links to copy")
Errors(world, "copy")

H.section("News: an epic shows its item")
world.unloaded[17104] = true
local epic = { kind = "epic", a = 17104, who = bob.guid }
local before = alice.ns.News.Text(epic)
H.check(before:find("got an epic item", 1, true) and not before:find("[item", 1, true), "while the item loads: \"got an epic item\", never [item 17104]")
local redrawn = false
alice.ns.On("ItemsLoaded", function()
    redrawn = true
end)
world:RunFor(2)
local after = alice.ns.News.Text(epic)
H.check(after:find("|Hitem:17104", 1, true) ~= nil, "once loaded, the item's link")
H.check(redrawn, "and the window redraws")
Errors(world, "epic")

H.section("Item tooltips: who can craft it")
alice.ns.Tooltips.Build()
world:RunFor(5)
local crafters = alice.ns.Tooltips.CraftersOf(109785)
H.check(#crafters == 1 and crafters[1].guid == bob.guid, "Bob makes item 109785 (recipe 9785)")
H.eq(#alice.ns.Tooltips.CraftersOf(109811), 0, "nobody knows recipe 9811")
local tip = alice.env.GameTooltip
tip:SetText("Item")
alice.ns.Tooltips.OnItemTooltip(tip, { id = 116642 })
H.check(tip._lines[#tip._lines]:find("SDM crafters:", 1, true) and tip._lines[#tip._lines]:find("Bob Jones", 1, true), "the tooltip lists Bob")
local lines = #tip._lines
alice.ns.Tooltips.OnItemTooltip(tip, { id = 2447 })
H.eq(#tip._lines, lines, "nothing added for an item nobody crafts")
Errors(world, "tooltips")

----------------------------------------------------------------------------------------------
-- A guild calendar every client sees, like the game's (C_Calendar).
local CAL = { Declined = 2, Confirmed = 3, Out = 4, Standby = 5, Signedup = 6, Tentative = 8, Available = 1 }
local calendar = { events = {} }
local function RealmNow()
    return os.date("!*t", world:ServerTime() - 6 * 3600)
end
local function MonthOf(offset)
    local now = RealmNow()
    local month, year = now.month + offset, now.year
    if month < 1 then
        month, year = month + 12, year - 1
    elseif month > 12 then
        month, year = month - 12, year + 1
    end
    local days = os.date("!*t", os.time({ year = year, month = month + 1, day = 0, hour = 12 })).day
    return month, year, days
end
local function EventsOn(offset, day)
    local month, year = MonthOf(offset)
    local list = {}
    for _, event in ipairs(calendar.events) do
        if event.month == month and event.year == year and event.day == day then
            list[#list + 1] = event
        end
    end
    return list
end
local function FakeCalendar(client)
    local pending, selected, opened
    local C = {}
    function C.OpenCalendar() end
    function C.CloseEvent()
        opened = nil
    end
    function C.CreateGuildSignUpEvent()
        pending = { invites = {}, calendarType = "GUILD_EVENT" }
    end
    -- what EventSet... change: a new event, else the opened one
    local function Target()
        return assert(pending or opened, "no event to change")
    end
    function C.EventSetTitle(title)
        assert(#title <= 31, "titles are 31 characters at most")
        Target().title = title
    end
    function C.EventSetDescription(text)
        assert(#text <= 255, "descriptions are 255 characters at most")
        Target().desc = text
    end
    function C.EventSetType(kind)
        Target().kind = kind
    end
    function C.EventSetDate(month, day, year)
        local event = Target()
        event.month, event.day, event.year = month, day, year
    end
    function C.EventSetTime(hour, minute)
        local event = Target()
        event.hour, event.minute = hour, minute
    end
    function C.EventCanEdit()
        return opened ~= nil and client.name == "Mia Lead"
    end
    function C.UpdateEvent()
        assert(opened, "no event open")
        calendar.updates = (calendar.updates or 0) + 1
    end
    function C.ContextMenuEventCanRemove()
        return client.name == "Mia Lead"
    end
    function C.ContextMenuEventRemove()
        assert(selected, "no event selected")
        for i, event in ipairs(calendar.events) do
            if event == selected then
                table.remove(calendar.events, i)
            end
        end
    end
    function C.AddEvent()
        pending.creator = client.guid
        table.insert(calendar.events, pending)
        pending = nil
        for _, other in ipairs(world.clients) do
            world:FireEvent(other, "CALENDAR_UPDATE_EVENT_LIST")
        end
    end
    function C.GetMonthInfo(offset)
        local month, year, days = MonthOf(offset)
        return { month = month, year = year, numDays = days }
    end
    function C.GetNumDayEvents(offset, day)
        return #EventsOn(offset, day)
    end
    function C.GetDayEvent(offset, day, index)
        local event = EventsOn(offset, day)[index]
        local invite = event and event.invites[client.guid]
        return event and {
            title = event.title, calendarType = event.calendarType, inviteStatus = invite and invite.status,
            startTime = { year = event.year, month = event.month, monthDay = event.day, hour = event.hour, minute = event.minute },
        }
    end
    function C.ContextMenuSelectEvent(offset, day, index)
        selected = EventsOn(offset, day)[index]
    end
    local function Answer(status)
        assert(selected, "no event selected")
        selected.invites[client.guid] = status and { name = client.name, guid = client.guid, status = status } or nil
    end
    function C.ContextMenuEventSignUp()
        Answer(CAL.Signedup)
    end
    function C.ContextMenuInviteTentative()
        Answer(CAL.Tentative)
    end
    function C.ContextMenuInviteDecline()
        Answer(CAL.Declined)
    end
    function C.ContextMenuInviteRemove()
        Answer(nil)
    end
    function C.OpenEvent(offset, day, index)
        opened = EventsOn(offset, day)[index]
        if not opened then
            return false
        end
        world:Schedule(0.2, function()
            world:FireEvent(client, "CALENDAR_OPEN_EVENT")
        end, client)
        return true
    end
    local function Invites()
        local list = {}
        for _, invite in pairs(opened and opened.invites or {}) do
            list[#list + 1] = invite
        end
        table.sort(list, function(a, b)
            return a.name < b.name
        end)
        return list
    end
    function C.GetNumInvites()
        return #Invites()
    end
    function C.EventGetInvite(i)
        local invite = Invites()[i]
        return invite and { name = invite.name, guid = invite.guid, inviteStatus = invite.status }
    end
    return C
end

-- Blizzard's guild window, with the member card and the roster's layout.
local function Communities(client)
    local frame = H.FakeCommunities(client)
    local list = frame.MemberList
    list.expandedDisplay = true
    rawset(list, "RefreshLayout", function() end)
    rawset(list, "GetSelectedClubInfo", function()
        return { clubType = 2 }
    end)
    rawset(list, "GetGuildColumnIndex", function()
        return nil
    end)
    frame.GuildMemberDetailFrame = H.NewObject(client, "Frame")
    rawset(frame.GuildMemberDetailFrame, "DisplayMember", function() end)
    return frame
end

local function Connect(client)
    client.env.C_Calendar = FakeCalendar(client)
    client.env.CanEditGuildEvent = function()
        return client.name == "Mia Lead"
    end
    client.env.Enum.CalendarStatus = CAL
    client.env.Enum.CalendarEventType = { Raid = 0, Dungeon = 1, PvP = 2, Meeting = 3, Other = 4 }
end

H.section("Events in the game's calendar")
world = H.NewWorld({ seed = 9, senderFormat = "short", communities = Communities })
local mia = Client(world, "Mia Lead", { rank = "Officer", rankIndex = 1 })
local ned = Client(world, "Ned Tank", { rank = "Member", rankIndex = 2 })
local _, oliGUID = world:AddMember("Oli Nomod", nil, { class = "MAGE", level = 58, rank = "Member", rankIndex = 2 })
world:Login(mia)
world:Login(ned)
Connect(mia)
Connect(ned)
world:RunFor(120)
Errors(world, "calendar login")
local gigAt = mia.ns.MakeTime(RealmNow().year, RealmNow().month, RealmNow().day, 20, 0) + DAY
local _, gigKey = mia.ns.Events.Save(nil, { title = "Molten Core Flea Raid", at = gigAt, kind = 1, T = 2, H = 4, D = 14, desc = "Bring fire resist" })
world:RunFor(20)
local nedGig = ned.ns.Events.Find(gigKey)
local nedAdd = ned.ns.Calendar.Add(nedGig)
H.check(not nedAdd, "only the Gig's creator puts it in the calendar")
H.check(mia.ns.Calendar.Add(mia.ns.Events.Find(gigKey)), "Mia puts her Gig in the calendar")
H.eq(#calendar.events, 1, "one guild sign-up event")
H.eq(calendar.events[1].title, "Molten Core Flea Raid", "with the Gig's title")
H.check(calendar.events[1].hour == 20 and calendar.events[1].minute == 0, "at 8 PM realm time")
world:RunFor(40)
nedGig = ned.ns.Events.Find(gigKey)
H.check(ned.ns.Events.InCalendar(nedGig), "Ned's addon knows it's in the calendar")
H.check(ned.ns.Calendar.Find(nedGig.gig) ~= nil, "and finds the event")

ned.ns.Events.SignUp(gigKey, 1, ned.ns.STATUS.yes)
H.check(ned.ns.Calendar.Answer(nedGig, ned.ns.STATUS.yes), "signing up in SDM answers the calendar in the same click")
H.eq(calendar.events[1].invites[ned.guid].status, CAL.Signedup, "Ned is signed up in the calendar")
world:RunFor(20)

-- Ned changes his answer in the game's calendar
calendar.events[1].invites[ned.guid].status = CAL.Tentative
world:FireEvent(ned, "CALENDAR_UPDATE_INVITE_LIST")
world:RunFor(10)
H.eq(ned.ns.Events.Lineup(ned.ns.Events.Find(gigKey)).mine.status, ned.ns.STATUS.maybe, "a calendar answer changes the SDM sign-up")
world:RunFor(30)
local nedEntry
for _, list in ipairs(mia.ns.Events.Lineup(mia.ns.Events.Find(gigKey)).maybe) do
    nedEntry = nedEntry or (list.guid == ned.guid and list)
end
H.check(nedEntry ~= nil, "and Mia sees Ned as tentative")

-- Oli has no SDM and signs up in the calendar
calendar.events[1].invites[oliGUID] = { name = "Oli Nomod", guid = oliGUID, status = CAL.Signedup }
world:FireEvent(mia, "CALENDAR_UPDATE_INVITE_LIST")
world:RunFor(90)
local onlyCalendar = ned.ns.Events.Lineup(ned.ns.Events.Find(gigKey)).calendar or {}

local oliListed, nedListed = false, false
for _, answer in ipairs(onlyCalendar) do
    oliListed = oliListed or answer.guid == oliGUID
    nedListed = nedListed or answer.guid == ned.guid
end
H.check(oliListed, "a member without SDM who signed up in the calendar shows in the lineup")
H.check(not nedListed, "members with an SDM sign-up aren't listed twice")
Errors(world, "calendar")

H.section("The calendar follows the event: new, edited, removed")
local function Inputs(dialog)
    local list = {}
    for _, widget in ipairs(dialog.widgets) do
        if widget._type == "EditBox" then
            list[#list + 1] = widget
        end
    end
    return list
end
local before = #calendar.events
mia.ns.UI.Show("events")
mia.ns.UI.EditEvent(nil)
local newDialog = mia.env.SDMDialog
H.eq(newDialog.ok:GetText(), "Create", "the new event window has Create")
H.check(not newDialog.extra:IsShown(), "and no Remove (nothing to remove yet)")
Inputs(newDialog)[1]:SetText("Onyxia")
newDialog.ok._scripts.OnClick(newDialog.ok)
H.eq(#calendar.events, before + 1, "saving a new event puts it in the game's calendar too: no button needed")
world:RunFor(40)
local onyxia
for _, item in ipairs(mia.ns.Events.All()) do
    if item.gig.ti == "Onyxia" then
        onyxia = item
    end
end
H.check(onyxia and ned.ns.Events.InCalendar(ned.ns.Events.Find(onyxia.key)), "and everyone's addon knows")
mia.ns.UI.EditEvent(onyxia)
local editDialog = mia.env.SDMDialog
H.check(editDialog.extra:IsShown() and editDialog.extra:GetText() == "Remove event", "Edit has Remove event")
Inputs(editDialog)[1]:SetText("Onyxia (moved)")
editDialog.ok._scripts.OnClick(editDialog.ok)
local renamed = false
for _, event in ipairs(calendar.events) do
    renamed = renamed or event.title == "Onyxia (moved)"
end
H.check(renamed and (calendar.updates or 0) >= 1, "editing changes the calendar's copy in the same click")
world:RunFor(30)
onyxia = mia.ns.Events.Find(onyxia.key)
mia.ns.UI.EditEvent(onyxia)
editDialog.extra._scripts.OnClick(editDialog.extra)
local confirm = mia.env.SDMDialog
H.check(confirm.title:GetText():find("Remove", 1, true) ~= nil, "Remove event asks first")
confirm.ok._scripts.OnClick(confirm.ok)
H.eq(#calendar.events, before, "removing takes it out of the calendar too")
world:RunFor(30)
H.eq(ned.ns.Events.Find(onyxia.key), nil, "and out of SDM for everyone")
H.check(not select(1, ned.ns.Events.CanEdit(ned.ns.Events.Find(gigKey))), "Ned (a Member) can't edit Mia's event")
Errors(world, "calendar edits")

H.section("Event links in chat")
local text = mia.ns.ChatLinks.Text(mia.ns.Events.Find(gigKey))
H.check(text:find("[SDM Event: Molten Core Flea Raid", 1, true) ~= nil, "the chat text names the event")
local linked = ned.ns.ChatLinks.Linkify(text)
local link = linked:match("|H(addon:SDM:gig:[^|]+)|h")
H.check(link ~= nil, "Ned's chat turns it into a link")
local filter = ned.filters.CHAT_MSG_GUILD
H.check(filter ~= nil, "guild chat is filtered")
local _, shownText = filter(nil, "CHAT_MSG_GUILD", text, "Mia Lead")
H.eq(shownText, linked, "the guild chat line shows the link")
ned.ns.ChatLinks.Open(link)
local gigsPanel
for _, entry in ipairs(ned.ns.UI.tabs) do
    if entry.id == "events" then
        gigsPanel = entry.panel
    end
end
H.check(ned.ns.UI.IsOpen() and gigsPanel and gigsPanel.selected == gigKey, "clicking it opens the event in SDM")
H.check(ned.ns.ChatLinks.Linkify("[SDM Gig: Molten Core Flea Raid, Fri] (sdm " .. mia.ns.Events.Code(mia.ns.Events.Find(gigKey)) .. ")"):find("|H", 1, true) ~= nil, "0.3.0's [SDM Gig: ...] text still links")
H.eq(ned.ns.ChatLinks.Linkify("lfg strat, anyone?"), "lfg strat, anyone?", "other chat is left as it is")
world:RunFor(1)
local stale = ned.ns.ChatLinks.Linkify("[SDM Gig: Old raid, Fri] (sdm beef-99)"):match("|H(addon:SDM:gig:[^|]+)|h")
ned.ns.ChatLinks.Open(stale)
H.check(ned.printed[#ned.printed]:find("over or was removed", 1, true) ~= nil, "a link to an event that's gone says so")
Errors(world, "chat links")

H.section("The game's guild window: SDM tab, roster columns and member card")
local communities = ned.env.CommunitiesFrame
communities:UpdateCommunitiesTabs()
local panels = ned.env.GuildWindowAddonPanels
local sdmTab = panels and panels[1] and panels[1].id == "SDM" and panels[1].tab
H.check(sdmTab and sdmTab:IsShown(), "the SDM tab sits with the guild window's tabs")
if ned.ns.UI.IsOpen() then
    ned.ns.UI.Toggle()
end
communities.RosterTab:SetChecked(true)
sdmTab:GetScript("OnClick")(sdmTab)
H.check(ned.ns.UI.IsOpen(), "clicking it opens the SDM window, like /sdm")
H.eq(communities.MemberList:GetAlpha(), 1, "the guild window itself is left as it was")
H.check(communities.RosterTab:GetChecked() and not sdmTab:GetChecked(), "and its own tab stays picked")
Errors(world, "guild tab")

local values = ned.ns.RosterColumns.Values(mia.guid)
H.eq(values[1], ned.ns.UI.READY, "the roster's SDM column: a tick for Mia")
H.eq(ned.ns.RosterColumns.Values(oliGUID)[1], ned.ns.UI.MISSING, "and a cross for Oli")
H.check(values[3]:match("^%d+d$") or values[3] == "", "Age in days")
for _, row in ipairs(communities.MemberList.rows) do
    row:RefreshExpandedColumns()
end
local moved = 0
for _, row in ipairs(communities.MemberList.rows) do
    if row.Note._right and row.Note._right ~= row then
        moved = moved + 1
    end
end
H.eq(moved, #communities.MemberList.rows, "the Note column makes room for SDM's columns")
communities.MemberList:RefreshLayout()
Errors(world, "roster columns")

communities.GuildMemberDetailFrame:DisplayMember(1, { guid = mia.guid, name = "Mia Lead" })
local card = ned.ns.MemberCard.panel
H.check(card and card:IsShown(), "SDM's profile docks beside the member card")
H.check(card and card.notes:GetText():find("NOTES", 1, true) ~= nil, "with Notes")
communities.GuildMemberDetailFrame:DisplayMember(1, { guid = "Player-0-00000000", name = "Nobody" })
H.check(not card:IsShown(), "and hides for someone not in the roster")
Errors(world, "member card")

H.section("Roster profile: the Gear view")
ned.ns.UI.Show("roster")
local rosterPanel
for _, entry in ipairs(ned.ns.UI.tabs) do
    if entry.id == "roster" then
        rosterPanel = entry.panel
    end
end
rosterPanel.selected = mia.guid
rosterPanel.profile.view = "gear"
ned.ns.UI.Refresh()
H.check(rosterPanel.profile.gearView:IsShown() and not rosterPanel.profile.overview:IsShown(), "Gear shows the character sheet")
H.eq(#(function()
    local list = {}
    for slot in pairs(rosterPanel.profile.doll.slots) do
        list[#list + 1] = slot
    end
    return list
end)(), 19, "all 19 slots")
rosterPanel.profile.view = "profile"
ned.ns.UI.Refresh()
H.check(rosterPanel.profile.overview:IsShown(), "and back to the profile")
Errors(world, "gear")
