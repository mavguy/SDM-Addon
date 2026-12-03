-- UI/Gear.lua: a member's gear laid out like the game's character sheet: the
-- left and right columns of slots, the weapons along the bottom, each with its
-- quality border, and their 3D model in the middle while they're in sight
-- (WoW: Forever can only draw another character from a live unit nearby).
local _, ns = ...
local UI = ns.UI
local Lib = LibGuildSync
local C = ns.COLORS

local LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
-- each slot's name (the game's own strings) and empty-slot picture
local LABELS = {
    [1] = "HEADSLOT", [2] = "NECKSLOT", [3] = "SHOULDERSLOT", [4] = "SHIRTSLOT", [5] = "CHESTSLOT", [6] = "WAISTSLOT",
    [7] = "LEGSSLOT", [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT", [11] = "FINGER0SLOT", [12] = "FINGER1SLOT",
    [13] = "TRINKET0SLOT", [14] = "TRINKET1SLOT", [15] = "BACKSLOT", [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT",
    [18] = "RANGEDSLOT", [19] = "TABARDSLOT",
}
local FALLBACK = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket", [15] = "Back",
    [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged", [19] = "Tabard",
}
local EMPTY = {
    [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet",
    [9] = "Wrists", [10] = "Hands", [11] = "Finger", [12] = "Finger", [13] = "Trinket", [14] = "Trinket", [15] = "Chest",
    [16] = "MainHand", [17] = "SecondaryHand", [18] = "Ranged", [19] = "Tabard",
}

local function QualityColor(itemID)
    local quality = C_Item and C_Item.GetItemQualityByID and Lib.Plain(ns.Try(C_Item.GetItemQualityByID, itemID))
    if type(quality) ~= "number" then
        return nil
    end
    local color = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color and color.r then
        return color.r, color.g, color.b
    end
end

-- The unit showing a member right now, if they're in sight.
local function UnitOf(guid)
    if not guid then
        return nil
    end
    if guid == ns.playerGUID then
        return "player"
    end
    local units = { "target", "mouseover", "focus" }
    for i = 1, 4 do
        units[#units + 1] = "party" .. i
    end
    for i = 1, 40 do
        units[#units + 1] = "raid" .. i
    end
    for _, unit in ipairs(units) do
        if Lib.Plain(ns.Try(UnitGUID, unit)) == guid and Lib.Plain(ns.Try(UnitIsVisible, unit)) == true then
            return unit
        end
    end
end

-- size: the slot icons' size. The doll fills its parent's width.
function UI.GearDoll(parent, size)
    size = size or 26
    local gap = 3
    local doll = CreateFrame("Frame", nil, parent)
    doll:SetHeight(#LEFT * (size + gap) + size + 8)
    doll.slots = {}

    local function Slot(slot)
        local button = CreateFrame("Button", nil, doll)
        button:SetSize(size, size)
        button.border = button:CreateTexture(nil, "BACKGROUND")
        button.border:SetPoint("TOPLEFT", -1, 1)
        button.border:SetPoint("BOTTOMRIGHT", 1, -1)
        button.border:SetTexture(UI.WHITE)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button.slot = slot
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.itemID and self.itemID > 0 then
                GameTooltip:SetItemByID(self.itemID)
            else
                local label = _G[LABELS[self.slot]]
                GameTooltip:SetText(type(label) == "string" and label or FALLBACK[self.slot] or "Empty", 0.6, 0.6, 0.6)
            end
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        doll.slots[slot] = button
        return button
    end

    for i, slot in ipairs(LEFT) do
        Slot(slot):SetPoint("TOPLEFT", 0, -(i - 1) * (size + gap))
    end
    for i, slot in ipairs(RIGHT) do
        Slot(slot):SetPoint("TOPRIGHT", 0, -(i - 1) * (size + gap))
    end
    for i, slot in ipairs(BOTTOM) do
        Slot(slot):SetPoint("TOP", (i - 2) * (size + gap), -(#LEFT * (size + gap) + 6))
    end

    -- the middle: the model while they're in sight, else the tabard
    local middle = CreateFrame("Frame", nil, doll)
    middle:SetPoint("TOPLEFT", size + 8, 0)
    middle:SetPoint("BOTTOMRIGHT", -(size + 8), size + 10)
    local watermark = middle:CreateTexture(nil, "ARTWORK")
    watermark:SetTexture(ns.MEDIA .. "Tabard128")
    watermark:SetSize(math.min(110, size * 4), math.min(110, size * 4))
    watermark:SetPoint("CENTER", 0, 10)
    watermark:SetAlpha(0.18)
    local caption = UI.Text(middle, "GameFontHighlightSmall", "dim", "CENTER")
    caption:SetPoint("BOTTOM", 0, 2)
    caption:SetPoint("LEFT", 2, 0)
    caption:SetPoint("RIGHT", -2, 0)
    local ilvl = UI.Text(middle, "GameFontNormal", "acid", "CENTER")
    ilvl:SetPoint("TOP", 0, -2)
    local ok, model = pcall(CreateFrame, "PlayerModel", nil, middle)
    if ok and model then
        model:SetAllPoints()
        model:Hide()
    else
        model = nil
    end

    -- gear: { [slot] = itemID }; guid: whose it is (for the live model).
    function doll:SetGear(gear, guid, itemLevel)
        for slot, button in pairs(self.slots) do
            local id = gear and gear[slot] or 0
            button.itemID = id
            if id > 0 then
                local icon = C_Item and C_Item.GetItemIconByID and ns.Try(C_Item.GetItemIconByID, id) or (GetItemIcon and ns.Try(GetItemIcon, id))
                button.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                button.icon:SetAlpha(1)
                local r, g, b = QualityColor(id)
                button.border:SetVertexColor(r or C.line[1], g or C.line[2], b or C.line[3], 1)
            else
                button.icon:SetTexture("Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (EMPTY[slot] or "Chest"))
                button.icon:SetAlpha(0.55)
                button.border:SetVertexColor(C.line[1], C.line[2], C.line[3], 1)
            end
        end
        ilvl:SetText(itemLevel and itemLevel > 0 and ("Item level " .. itemLevel) or "")
        local unit = UnitOf(guid)
        if model and unit then
            model:Show()
            model:SetUnit(unit)
            watermark:Hide()
            caption:SetText("")
        else
            if model then
                model:Hide()
            end
            watermark:Show()
            caption:SetText(gear and "Their model shows when they're nearby" or "No gear shared yet")
        end
    end
    return doll
end
