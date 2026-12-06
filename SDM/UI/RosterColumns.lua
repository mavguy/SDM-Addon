-- UI/RosterColumns.lua: SDM's columns in the game's own guild roster (the
-- Guild & Communities window's Roster tab, expanded view): SDM installed
-- (a tick or a cross), spec, Age (days in the guild) and Monkey Coins.
--
-- Adapted from Guild Professions & Recipes' RosterColumn.lua by Nedyar (MIT):
-- Blizzard keeps its column layout in local tables, so the columns are added
-- from outside: after Blizzard lays out the headers and each row, the Note
-- column is made narrower and SDM's fill the space it gave up (or, while
-- Blizzard shows an extra column, replace the Note column). Everything only
-- hooks (hooksecurefunc) and reads Blizzard's frames, so the roster's own
-- actions (invite, promote, remove, notes) are left untouched.
local _, ns = ...
local UI = ns.UI
local Lib = LibGuildSync

local RosterColumns = {}
ns.RosterColumns = RosterColumns

-- our columns, left to right: { width, justify }
local COLUMNS = {
    { key = "sdm", label = "SDM", width = 26, justify = "CENTER" },
    { key = "spec", label = "Spec", width = 80, justify = "LEFT" },
    { key = "age", label = "Age", width = 32, justify = "RIGHT" },
    { key = "coins", label = "Coins", width = 36, justify = "RIGHT" },
}
local GAP = 4
local WIDTH = 0
for i, column in ipairs(COLUMNS) do
    WIDTH = WIDTH + column.width + (i > 1 and GAP or 0)
end
local HEADER_MARGIN, HEADER_RIGHT, ROW_RIGHT, NOTE_RIGHT, FACTION_PADDING = 6, 28, 12, 4, 24

local memberList, header
local holders = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })

local function IsGuildClub(list)
    local info = list.GetSelectedClubInfo and list:GetSelectedClubInfo()
    return type(info) == "table" and Lib.Plain(info.clubType) == (Enum and Enum.ClubType and Enum.ClubType.Guild)
end

local function Cells(parent, font)
    local cells, x = {}, 0
    for i, column in ipairs(COLUMNS) do
        local cell = UI.Text(parent, font or "GameFontHighlightSmall", "white", column.justify)
        cell:SetPoint("LEFT", x, 0)
        cell:SetWidth(column.width)
        cell:SetWordWrap(false)
        cells[i] = cell
        x = x + column.width + GAP
    end
    return cells
end

-- What the columns show for a member.
function RosterColumns.Values(guid)
    local record = guid and ns.Records()[guid]
    local hasAddon = record ~= nil and (record.t or 0) > 0
    local member = ns.Members()[guid]
    local age = ns.Recruit.AgeDays(guid)
    local main = ns.MainOf(guid)
    local coins = ns.IsMain(main) and ns.IsMemberPlus(main) and ns.Coins.Balance(main) or nil
    return {
        hasAddon and UI.READY or UI.MISSING,
        hasAddon and (ns.Profile.SpecName(record, member and member.c) or "") or "",
        age and (age .. "d") or "",
        coins and tostring(coins) or "",
    }
end

local function UpdateRow(row)
    local holder = holders[row]
    local memberInfo = row.GetMemberInfo and row:GetMemberInfo()
    local show = row.expanded and not row.isInvitation and type(memberInfo) == "table"
        and not (row.ProfessionHeader and row.ProfessionHeader:IsShown()) and IsGuildClub(memberList)
    if not show then
        if holder then
            holder:Hide()
            if holder.noteMoved and row.guildColumnIndex == nil and row.Note then
                row.Note:SetPoint("RIGHT", row, "RIGHT", -NOTE_RIGHT, 0)
                holder.noteMoved = false
            end
        end
        return
    end
    if not holder then
        holder = CreateFrame("Frame", nil, row)
        holder:SetSize(WIDTH, 16)
        holder.cells = Cells(holder)
        holders[row] = holder
    end
    holder:ClearAllPoints()
    if row.guildColumnIndex ~= nil and row.Rank then
        holder:SetPoint("LEFT", row.Rank, "RIGHT", 8, 0)
        if row.Note then
            row.Note:Hide()
        end
    else
        local padding = (row.FactionButton and row.FactionButton:IsShown()) and FACTION_PADDING or ROW_RIGHT
        holder:SetPoint("RIGHT", row, "RIGHT", -padding, 0)
        if row.Note then
            row.Note:SetPoint("RIGHT", holder, "LEFT", -HEADER_MARGIN, 0)
        end
        holder.noteMoved = true
    end
    local values = RosterColumns.Values(Lib.Plain(memberInfo.guid))
    for i, cell in ipairs(holder.cells) do
        cell:SetText(values[i])
    end
    holder:Show()
end

local function HookRow(row)
    if hooked[row] or not row.RefreshExpandedColumns then
        return
    end
    hooked[row] = true
    -- every path that redraws a row ends in RefreshExpandedColumns
    hooksecurefunc(row, "RefreshExpandedColumns", UpdateRow)
end

local function UpdateHeader(list)
    local columns = list.ColumnDisplay
    if not columns then
        return
    end
    if not header then
        header = CreateFrame("Button", nil, columns, "ColumnDisplayButtonNoScriptsTemplate")
        header:SetWidth(WIDTH + 2 * HEADER_MARGIN)
        header:SetText("")
        local holder = CreateFrame("Frame", nil, header)
        holder:SetPoint("LEFT", HEADER_MARGIN, 0)
        holder:SetSize(WIDTH, 16)
        for i, cell in ipairs(Cells(holder, "GameFontNormalSmall")) do
            cell:SetText(COLUMNS[i].label)
        end
        header:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Sonic Death Monkey", 1, 1, 1)
            GameTooltip:AddLine("SDM: the addon installed (" .. UI.READY .. ") or missing (" .. UI.MISSING .. ")", nil, nil, nil, true)
            GameTooltip:AddLine("Spec, Age (days in the guild) and Monkey Coins, from SDM.", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        header:SetScript("OnLeave", GameTooltip_Hide)
    end
    local show = list.expandedDisplay and columns:IsShown() and IsGuildClub(list)
    header:SetShown(show and true or false)
    if not show or not columns.columnHeaders then
        return
    end
    local noteID = type(list.columnInfo) == "table" and #list.columnInfo or 6
    local note
    for other in columns.columnHeaders:EnumerateActive() do
        if other:GetID() == noteID then
            note = other
        end
    end
    header:ClearAllPoints()
    if not note then
        header:SetPoint("BOTTOMRIGHT", columns, "BOTTOMRIGHT", -HEADER_RIGHT, 1)
    elseif list.GetGuildColumnIndex and list:GetGuildColumnIndex() ~= nil then
        header:SetPoint("BOTTOMLEFT", note, "BOTTOMLEFT")
        header:SetPoint("BOTTOMRIGHT", note, "BOTTOMRIGHT")
        note:Hide()
    else
        header:SetWidth(WIDTH + 2 * HEADER_MARGIN)
        header:SetPoint("BOTTOMRIGHT", columns, "BOTTOMRIGHT", -HEADER_RIGHT, 1)
        note:SetPoint("BOTTOMRIGHT", header, "BOTTOMLEFT", 2, 0)
    end
end

local function RefreshVisible()
    if memberList and CommunitiesFrame and CommunitiesFrame:IsVisible() then
        memberList.ScrollBox:ForEachFrame(UpdateRow)
    end
end

local function Setup()
    if memberList or not (CommunitiesFrame and CommunitiesFrame.MemberList and CommunitiesFrame.MemberList.ScrollBox) then
        return
    end
    memberList = CommunitiesFrame.MemberList
    hooksecurefunc(memberList, "RefreshLayout", UpdateHeader)
    if ScrollUtil and ScrollUtil.AddAcquiredFrameCallback then
        ScrollUtil.AddAcquiredFrameCallback(memberList.ScrollBox, function(_, row)
            HookRow(row)
        end, RosterColumns, false)
    end
    memberList.ScrollBox:ForEachFrame(function(row)
        HookRow(row)
        UpdateRow(row)
    end)
    UpdateHeader(memberList)
end

for _, event in ipairs({ "DataChanged", "RosterUpdated", "CoinsChanged", "RecruitsChanged" }) do
    ns.On(event, function()
        ns.Debounce("RosterColumnsRefresh", 0.5, RefreshVisible)
    end)
end
ns.On("Ready", function()
    if EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_Communities", Setup)
    end
end)
