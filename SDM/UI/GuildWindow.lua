-- UI/GuildWindow.lua: an SDM button on the game's own Guild & Communities
-- window, under Blizzard's side tabs (Chat, Roster, Guild Info...). Clicking it
-- opens the SDM window (the same as /sdm).
--
-- After Guild Professions & Recipes' GuildTab.lua by Nedyar (MIT):
--   * it only hooks (hooksecurefunc) and reads Blizzard's frames, and never
--     changes the guild window itself, which would taint it (the game then
--     refuses to change notes or ranks);
--   * other addons' tabs share the list GuildWindowAddonPanels ({ id, order,
--     tab, Close }), so the buttons stack by order instead of overlapping
--     (Guild Professions & Recipes 10, Guild Bank Alts 20, SDM 30).
local _, ns = ...
local UI = ns.UI

local GuildWindow = {}
ns.GuildWindow = GuildWindow

local ID, ORDER = "SDM", 30
local PANELS = "GuildWindowAddonPanels"
local TAB_GAP, TAB_LEVEL = 20, 510
local BLIZZARD_TABS = { "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }

local communities, tab

local function Panels()
    local panels = _G[PANELS]
    if type(panels) ~= "table" then
        panels = {}
        _G[PANELS] = panels
    end
    return panels
end

local function TabAbove()
    local above, aboveOrder
    for _, entry in ipairs(Panels()) do
        if entry.id ~= ID and type(entry.order) == "number" and entry.order < ORDER and entry.tab
                and (not aboveOrder or entry.order > aboveOrder) then
            above, aboveOrder = entry.tab, entry.order
        end
    end
    return above
end

local function OpenSDM()
    -- a button, not a page: it never stays selected
    tab:SetChecked(false)
    if not UI.IsOpen() then
        UI.Open()
    end
end

-- After Blizzard lays out its tabs: ours goes under the lowest, while the
-- window shows the guild.
local function Update()
    local last
    for _, key in ipairs(BLIZZARD_TABS) do
        local other = communities[key]
        if other and other:IsShown() then
            last = other
        end
    end
    local guildInfo = communities.GuildInfoTab
    local show = last ~= nil and guildInfo ~= nil and guildInfo:IsShown()
    tab:SetShown(show)
    if show then
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", TabAbove() or last, "BOTTOMLEFT", 0, -TAB_GAP)
    end
end

local function Setup()
    communities = CommunitiesFrame
    if tab or not (communities and communities.UpdateCommunitiesTabs) then
        return
    end
    tab = CreateFrame("CheckButton", "SDMGuildTab", communities, "RightSideTabTemplate")
    tab:SetFrameLevel(TAB_LEVEL)
    if tab.Icon then
        tab.Icon:SetTexture(ns.MEDIA .. "Tabard64")
    end
    tab.tooltip = "Sonic Death Monkey: open SDM"
    tab:HookScript("OnClick", OpenSDM)
    tab:Hide()
    -- nothing of ours shows inside the guild window, so nothing to close
    table.insert(Panels(), { id = ID, order = ORDER, tab = tab, Close = function() end })
    hooksecurefunc(communities, "UpdateCommunitiesTabs", Update)
    Update()
end

function GuildWindow.Init()
    if EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_Communities", Setup)
    end
end

ns.On("Ready", GuildWindow.Init)
