-- UI/MemberCard.lua: SDM's profile docked beside the game's own member card
-- (the card that opens when a member is clicked in the guild roster): talents
-- and spec, gear on a character sheet, Notes, Age and Monkey Coins.
--
-- The panel is SDM's own frame, a child of the card so it shows and hides with
-- it; the card is only read, after its own DisplayMember (hooksecurefunc).
local _, ns = ...
local UI = ns.UI
local Lib = LibGuildSync
local C = ns.COLORS

local MemberCard = {}
ns.MemberCard = MemberCard

local WIDTH = 236
local card, panel

local function Build()
    panel = CreateFrame("Frame", nil, card, "BackdropTemplate")
    MemberCard.panel = panel
    UI.Backdrop(panel, C.bg, C.line, 0.97)
    panel:SetWidth(WIDTH)
    panel:EnableMouse(true)
    local tabard = UI.Icon(panel, 22, ns.MEDIA .. "Tabard64")
    tabard:SetPoint("TOPLEFT", 8, -6)
    local title = UI.Eyebrow(panel, "SDM profile")
    title:SetPoint("LEFT", tabard, "RIGHT", 6, 0)
    panel.coins = UI.Text(panel, "GameFontNormal", "acid", "RIGHT")
    panel.coins:SetPoint("TOPRIGHT", -8, -10)
    panel.spec = UI.Text(panel, "GameFontHighlight", "white")
    panel.spec:SetPoint("TOPLEFT", 10, -34)
    panel.spec:SetWidth(WIDTH - 20)
    panel.spec:SetWordWrap(false)
    panel.trees = UI.Text(panel, "GameFontHighlightSmall", "muted")
    panel.trees:SetPoint("TOPLEFT", panel.spec, "BOTTOMLEFT", 0, -3)
    panel.trees:SetWidth(WIDTH - 20)
    panel.trees:SetWordWrap(false)
    panel.age = UI.Text(panel, "GameFontHighlightSmall", "muted")
    panel.age:SetPoint("TOPLEFT", panel.trees, "BOTTOMLEFT", 0, -3)
    panel.age:SetWidth(WIDTH - 20)
    panel.notes = UI.Text(panel, "GameFontHighlightSmall", "white")
    panel.notes:SetPoint("TOPLEFT", panel.age, "BOTTOMLEFT", 0, -6)
    panel.notes:SetWidth(WIDTH - 20)
    panel.doll = UI.GearDoll(panel, 22)
    panel.doll:SetPoint("TOPLEFT", panel.notes, "BOTTOMLEFT", 0, -8)
    panel.doll:SetWidth(WIDTH - 20)
    panel.open = UI.FlatButton(panel, "Open in SDM", 100, 20)
    panel.open:SetPoint("BOTTOMRIGHT", -8, 8)
    panel.missing = UI.Text(panel, "GameFontHighlightSmall", "muted")
    panel.missing:SetPoint("BOTTOMLEFT", 10, 12)
    panel.missing:SetPoint("RIGHT", panel.open, "LEFT", -6, 0)
end

-- Beside the card, on whichever side has room.
local function Place()
    panel:ClearAllPoints()
    local right = card.GetRight and card:GetRight()
    local screen = UIParent.GetRight and UIParent:GetRight()
    if right and screen and right + WIDTH > screen then
        panel:SetPoint("TOPRIGHT", card, "TOPLEFT", -2, 0)
    else
        panel:SetPoint("TOPLEFT", card, "TOPRIGHT", 2, 0)
    end
    panel:SetHeight(math.max(card:GetHeight() or 0, 420))
end

function MemberCard.Show(memberInfo)
    if not card then
        return
    end
    local guid = type(memberInfo) == "table" and Lib.Plain(memberInfo.guid)
    local member = guid and ns.Members()[guid]
    if not member then
        if panel then
            panel:Hide()
        end
        return
    end
    if not panel then
        Build()
    end
    Place()
    local record = ns.Records()[guid]
    local main = ns.MainOf(guid)
    panel.coins:SetText(ns.IsMain(main) and ns.IsMemberPlus(main) and ns.CoinsText(ns.Coins.Balance(main)) or "")
    if record and record.tp then
        panel.spec:SetText(ns.Profile.SpecName(record, member.c) or "No points spent")
        panel.trees:SetText(("%s  (%s)"):format(ns.Profile.TalentText(record), table.concat(record.tn or {}, " / ")))
    else
        panel.spec:SetText(record and "Talents not shared yet" or (UI.MISSING .. " SDM Addon Missing"))
        panel.trees:SetText("")
    end
    local age = ns.Recruit.AgeDays(guid)
    local altOf = main ~= guid and (" · alt of " .. ns.NameOf(main)) or ""
    panel.age:SetText((age and ns.InGuildText(age) or "Join date unknown") .. altOf)
    local note = ns.Profile.Note(guid)
    panel.notes:SetText(ns.Paint("acid", "NOTES  ") .. (note or ns.Paint("dim", "none")))
    panel.doll:SetGear(record and record.gr, guid, record and record.il)
    panel.missing:SetText(record and "" or "Ask them to install SDM.")
    panel.open:SetScript("OnClick", function()
        UI.ShowMember(guid)
    end)
    panel:Show()
end

local function Setup()
    local communities = CommunitiesFrame
    card = communities and communities.GuildMemberDetailFrame
    if not card or not card.DisplayMember or MemberCard.hooked then
        return
    end
    MemberCard.hooked = true
    hooksecurefunc(card, "DisplayMember", function(_, _, memberInfo)
        Lib.SafeCall(MemberCard.Show, memberInfo)
    end)
end

ns.On("Ready", function()
    if EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_Communities", Setup)
    end
end)
