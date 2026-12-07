-- UI/Cards.lua: the pop-ups: news toasts, the officer board at login, a new
-- poll, the Run scout after a group, the welcome kit for new members, and
-- the "say welcome" nudge for the inviter.
local _, ns = ...
local UI = ns.UI
local C = ns.COLORS

-- Toasts -----------------------------------------------------------------------------------------

local toasts = {}
local TOAST_TIME = 8

local function LayoutToasts()
    local y = -120
    for _, toast in ipairs(toasts) do
        toast:ClearAllPoints()
        toast:SetPoint("TOP", UIParent, "TOP", 0, y)
        y = y - toast:GetHeight() - 6
    end
end

function UI.Toast(icon, text)
    local toast
    for _, existing in ipairs(toasts) do
        if not existing:IsShown() then
            toast = existing
        end
    end
    if not toast then
        if #toasts >= 4 then
            toast = toasts[1]
        else
            toast = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
            UI.Backdrop(toast, C.bg, C.lineHover, 0.95)
            toast:SetSize(340, 46)
            toast:SetFrameStrata("HIGH")
            toast.icon = UI.Icon(toast, 34)
            toast.icon:SetPoint("LEFT", 6, 0)
            toast.text = UI.Text(toast, "GameFontHighlight")
            toast.text:SetPoint("LEFT", toast.icon, "RIGHT", 8, 0)
            toast.text:SetPoint("RIGHT", -8, 0)
            toast.text:SetWordWrap(true)
            toast:SetScript("OnClick", function(self)
                self:Hide()
                UI.Open("news")
            end)
            table.insert(toasts, toast)
        end
    end
    toast.icon:SetTexture(icon or (ns.MEDIA .. "Tabard64"))
    toast.text:SetText(text)
    toast:Show()
    toast.hideAt = GetTime() + TOAST_TIME
    LayoutToasts()
    C_Timer.After(TOAST_TIME + 0.1, function()
        if toast.hideAt and GetTime() >= toast.hideAt then
            toast:Hide()
        end
    end)
end

-- A card: a framed window with the tabard, a title and a body. Cards open
-- in the same place, so each is shown with UI.Present: in front of the ones
-- already there.
local function Card(name, width, height)
    local card = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    UI.Backdrop(card, C.bg, C.lineHover)
    card:SetSize(width, height)
    card:SetPoint("CENTER", 0, 120)
    card:SetFrameStrata("DIALOG")
    card:SetToplevel(true)
    card:EnableMouse(true)
    card:SetMovable(true)
    card:RegisterForDrag("LeftButton")
    card:SetScript("OnDragStart", card.StartMoving)
    card:SetScript("OnDragStop", card.StopMovingOrSizing)
    card.tabard = UI.Icon(card, 44, ns.MEDIA .. "Tabard64")
    card.tabard:SetPoint("TOPLEFT", 10, -8)
    card.title = UI.Text(card, "GameFontNormalLarge", "white")
    card.title:SetPoint("LEFT", card.tabard, "RIGHT", 8, 4)
    card.subtitle = UI.Text(card, "GameFontHighlightSmall", "grey")
    card.subtitle:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -3)
    local close = CreateFrame("Button", nil, card, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    -- The X hides the card itself. The click that comes with the game's
    -- button asks the game's panel manager to (HideUIPanel), and in combat
    -- that does nothing for an addon's window but print "Interface action
    -- failed because of an AddOn": until 0.5.8 the X of They joined!, Run
    -- scout and the welcome kit, left on it, did nothing in a fight. A card
    -- can give its X more to do (a post or a poll is also marked read).
    close:SetScript("OnClick", function()
        card:Hide()
    end)
    card.close = close
    if name then
        tinsert(UISpecialFrames, name)
    end
    return card
end

-- Posts: the officer board, and officers' posts in Guild News -------------------------------------

local boardCard

-- items: board posts { { key, author, post, public } }. reading: opened by a
-- click to read (else: new posts popping up).
function UI.ShowBoardCard(items, reading)
    if not boardCard then
        boardCard = Card("SDMBoardCard", 440, 320)
        local scroll = CreateFrame("ScrollFrame", nil, boardCard, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 14, -62)
        scroll:SetPoint("BOTTOMRIGHT", -32, 44)
        local body = CreateFrame("Frame", nil, scroll)
        body:SetSize(390, 10)
        scroll:SetScrollChild(body)
        boardCard.body = body
        boardCard.text = UI.Text(body, "GameFontHighlight")
        boardCard.text:SetPoint("TOPLEFT")
        boardCard.text:SetWidth(390)
        boardCard.text:SetSpacing(3)
        boardCard.ok = UI.Button(boardCard, "Got it", 110)
        boardCard.ok:SetPoint("BOTTOMRIGHT", -12, 12)
        boardCard.open = UI.Button(boardCard, "Open the board", 130)
        boardCard.open:SetPoint("RIGHT", boardCard.ok, "LEFT", -8, 0)
    end
    -- only officers have the board: everyone else goes to Guild News
    local officer = ns.IsOfficer()
    local lines = {}
    for _, item in ipairs(items) do
        local post = item.post
        lines[#lines + 1] = ns.Paint("white", post.ti) .. (post.pn and ns.Paint("acid", "  PINNED") or "")
        local audience = ""
        if officer then
            audience = item.public and " · in Guild News" or " · officers only"
        end
        lines[#lines + 1] = ns.Paint("grey", ("%s · %s%s"):format(ns.NameOf(item.author), ns.When(post.t), audience))
        if post.b ~= "" then
            lines[#lines + 1] = post.b
        end
        lines[#lines + 1] = " "
    end
    boardCard.title:SetText(officer and "Officer Board" or "From the officers")
    if reading then
        boardCard.subtitle:SetText(#items == 1 and "A post" or ("%d posts"):format(#items))
    else
        boardCard.subtitle:SetText(("%d new %s"):format(#items, #items == 1 and "post" or "posts"))
    end
    boardCard.text:SetText(table.concat(lines, "\n"))
    boardCard.body:SetHeight(math.max(10, boardCard.text:GetStringHeight() + 10))
    local function Dismiss()
        ns.Board.MarkSeen(items)
        boardCard:Hide()
    end
    boardCard.ok:SetScript("OnClick", Dismiss)
    boardCard.close:SetScript("OnClick", Dismiss)
    boardCard.open:SetText(officer and "Open the board" or "Open Guild News")
    boardCard.open:SetScript("OnClick", function()
        Dismiss()
        UI.Open(officer and "board" or "news")
    end)
    UI.Present(boardCard)
end

-- Opens one post to read (a click in Guild News, or on its link in chat).
function UI.ShowPost(key)
    local item = ns.Board.Find(key)
    if not item then
        ns.Print("That post was removed, or is for officers only.")
        return false
    end
    UI.ShowBoardCard({ item }, true)
    return true
end

-- A new poll (or several): the question, and a button to go and vote ----------------------------------

local pollCard

-- views: polls from Polls.Unseen().
function UI.ShowPollCard(views)
    if not pollCard then
        pollCard = Card("SDMPollCard", 420, 210)
        pollCard.text = UI.Text(pollCard, "GameFontHighlight")
        pollCard.text:SetPoint("TOPLEFT", 16, -64)
        pollCard.text:SetPoint("RIGHT", -16, 0)
        pollCard.text:SetSpacing(3)
        pollCard.text:SetWordWrap(true)
        pollCard.vote = UI.Button(pollCard, "Vote", 110)
        pollCard.vote:SetPoint("BOTTOMRIGHT", -12, 12)
        pollCard.later = UI.Button(pollCard, "Later", 90)
        pollCard.later:SetPoint("RIGHT", pollCard.vote, "LEFT", -8, 0)
    end
    local now = LibGuildSync.Now()
    local function Who(view)
        return ("%s · closes in %s"):format(ns.NameOf(view.author), ns.Polls.Span(view.closeAt - now))
    end
    local lines = {}
    if #views == 1 then
        -- one poll: who asks under the title, and the question
        lines[1] = ns.Paint("white", views[1].q)
    else
        for i, view in ipairs(views) do
            if i > 3 then
                lines[#lines + 1] = ns.Paint("grey", ("and %d more"):format(#views - 3))
                break
            end
            lines[#lines + 1] = ns.Paint("white", view.q)
            lines[#lines + 1] = ns.Paint("grey", Who(view))
        end
    end
    pollCard.title:SetText(#views == 1 and "A new poll" or ("%d new polls"):format(#views))
    pollCard.subtitle:SetText(#views == 1 and Who(views[1]) or "")
    pollCard.text:SetText(table.concat(lines, "\n"))
    -- as tall as its questions: a long one wraps to three lines
    pollCard:SetHeight(math.max(150, 64 + (pollCard.text:GetStringHeight() or 0) + 56))
    pollCard.views = views
    -- told once: the Polls tab keeps count of what still waits for a vote
    local function Dismiss()
        ns.Polls.MarkSeen(views)
        pollCard:Hide()
    end
    pollCard.later:SetScript("OnClick", Dismiss)
    pollCard.close:SetScript("OnClick", Dismiss)
    pollCard.vote:SetScript("OnClick", function()
        Dismiss()
        UI.ShowPoll(views[1].key)
    end)
    UI.Present(pollCard)
end

-- Run scout ----------------------------------------------------------------------------------------------

local scoutCard

function UI.ShowScout(list, place)
    if not scoutCard then
        scoutCard = Card("SDMScoutCard", 420, 300)
        scoutCard.title:SetText("Run scout")
        scoutCard.note = UI.Text(scoutCard, "GameFontHighlightSmall", "grey")
        scoutCard.note:SetPoint("BOTTOMLEFT", 14, 14)
        scoutCard.note:SetText("Unguilded players from your group.")
        scoutCard.list = UI.List(scoutCard, 26, function(row)
            row.name = UI.Text(row, "GameFontHighlight")
            row.name:SetPoint("LEFT", 4, 0)
            row.name:SetWidth(200)
            row.invite = UI.Button(row, "Invite", 70)
            row.invite:SetHeight(20)
            row.invite:SetPoint("RIGHT", -4, 0)
            row.whisper = UI.Button(row, "Whisper", 74)
            row.whisper:SetHeight(20)
            row.whisper:SetPoint("RIGHT", row.invite, "LEFT", -4, 0)
        end, function(row, person)
            local color = ns.ClassColor(person.c)
            row.name:SetText(ns.Paint(color, person.n) .. ns.Paint("grey", person.l and ("  " .. person.l) or ""))
            row.whisper:SetScript("OnClick", function()
                ns.OpenWhisper(person.n)
            end)
            row.invite:SetScript("OnClick", function(self)
                if ns.InviteToGuild(person.n) then
                    self:SetText("Sent")
                    self:Disable()
                end
            end)
            row.invite:SetText("Invite")
            row.invite:Enable()
        end)
        scoutCard.list:SetPoint("TOPLEFT", 12, -62)
        scoutCard.list:SetPoint("BOTTOMRIGHT", -12, 34)
    end
    scoutCard.subtitle:SetText(place and ("Met in " .. place) or "Your last group")
    scoutCard.list:SetItems(list)
    UI.Present(scoutCard)
end

-- Welcome kit ---------------------------------------------------------------------------------------------

local welcomeCard

function UI.ShowWelcome(join)
    local kit = ns.Board.WelcomeKit()
    if not welcomeCard then
        welcomeCard = Card("SDMWelcomeCard", 520, 430)
        welcomeCard.title:SetText("Welcome to Sonic Death Monkey")
        welcomeCard.subtitle:SetText("Est. 2006 · sdmguild.com")
        local mascot = welcomeCard:CreateTexture(nil, "ARTWORK")
        mascot:SetTexture(ns.MEDIA .. "Mascot256x512")
        mascot:SetSize(150, 300)
        mascot:SetPoint("BOTTOMRIGHT", -6, 6)
        welcomeCard.text = UI.Text(welcomeCard, "GameFontHighlight")
        welcomeCard.text:SetPoint("TOPLEFT", 16, -66)
        welcomeCard.text:SetWidth(330)
        welcomeCard.text:SetSpacing(3)
        -- the links can be selected and copied (Ctrl+C), not changed; their
        -- tooltip says how
        local siteLabel = UI.Text(welcomeCard, "GameFontHighlightSmall", "muted")
        siteLabel:SetPoint("BOTTOMLEFT", 16, 74)
        siteLabel:SetWidth(58)
        siteLabel:SetText("Website")
        welcomeCard.site = UI.CopyBox(welcomeCard, 210, ns.WEBSITE)
        welcomeCard.site:SetPoint("LEFT", siteLabel, "RIGHT", 6, 0)
        local discordLabel = UI.Text(welcomeCard, "GameFontHighlightSmall", "muted")
        discordLabel:SetPoint("BOTTOMLEFT", 16, 50)
        discordLabel:SetWidth(58)
        discordLabel:SetText("Discord")
        welcomeCard.discord = UI.CopyBox(welcomeCard, 210, ns.DEFAULT_DISCORD)
        welcomeCard.discord:SetPoint("LEFT", discordLabel, "RIGHT", 6, 0)
        welcomeCard.ok = UI.Button(welcomeCard, "Let's go", 110, function()
            welcomeCard:Hide()
        end)
        welcomeCard.ok:SetPoint("BOTTOMLEFT", 16, 12)
        welcomeCard.tour = UI.Button(welcomeCard, "Open SDM", 110, function()
            welcomeCard:Hide()
            UI.Open("roster")
        end)
        welcomeCard.tour:SetPoint("LEFT", welcomeCard.ok, "RIGHT", 8, 0)
    end
    local lines = { kit.text }
    if join and join.inv then
        lines[#lines + 1] = " "
        lines[#lines + 1] = ("You were invited by %s. They're your buddy here, so ask them anything."):format(ns.Paint("acid", join.inv))
    end
    welcomeCard.text:SetText(table.concat(lines, "\n"))
    welcomeCard.site:SetFixed(ns.WEBSITE)
    welcomeCard.discord:SetFixed(kit.discord)
    UI.Present(welcomeCard)
end

-- Say welcome (for the inviter, when their recruit joins) ------------------------------------------------

local sayHi

function UI.ShowWelcomeSayHi(name)
    if not sayHi then
        sayHi = Card("SDMSayHiCard", 360, 120)
        sayHi.title:SetText("They joined!")
        sayHi.button = UI.Button(sayHi, "Welcome them in guild chat", 220)
        sayHi.button:SetPoint("BOTTOM", 0, 14)
    end
    local first = name:match("^(%S+)") or name
    sayHi.subtitle:SetText(name .. " is now a Fresh Monkey.")
    sayHi.button:SetScript("OnClick", function()
        ns.SendGuildChat(("Welcome to Sonic Death Monkey, %s!"):format(first))
        sayHi:Hide()
    end)
    UI.Present(sayHi)
end
