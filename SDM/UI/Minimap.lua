-- UI/Minimap.lua: the tabard button on the minimap (drag it around the edge),
-- and an entry in the addon compartment where the game has one.
local _, ns = ...
local UI = ns.UI

local button

local function Place()
    local angle = math.rad(ns.settings.minimap.angle or 205)
    local radius = (Minimap:GetWidth() / 2) + 6
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Tooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("Sonic Death Monkey", ns.COLORS.gold[1], ns.COLORS.gold[2], ns.COLORS.gold[3])
    if ns.IsMemberPlus() then
        GameTooltip:AddLine(("Your Monkey Coins: %d"):format(ns.Coins.Balance(ns.MyGUID())), ns.COLORS.green[1], ns.COLORS.green[2], ns.COLORS.green[3])
    end
    local waiting = #ns.Polls.Waiting()
    if waiting > 0 then
        GameTooltip:AddLine(waiting == 1 and "1 poll is waiting for your vote" or ("%d polls are waiting for your vote"):format(waiting), ns.COLORS.acid[1], ns.COLORS.acid[2], ns.COLORS.acid[3])
    end
    local fresh = #ns.Recruit.FreshMonkeys()
    if fresh > 0 then
        GameTooltip:AddLine(("%d Fresh Monkey%s"):format(fresh, fresh == 1 and "" or "s"), 0.8, 0.8, 0.8)
    end
    GameTooltip:AddLine("Click: open SDM · Right-click: options · Drag: move", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function OnClick(_, mouse)
    if mouse == "RightButton" then
        UI.Toggle("options")
    else
        UI.Toggle()
    end
end

function UI.CreateMinimapButton()
    if button or not Minimap then
        return
    end
    button = CreateFrame("Button", "SDM", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local background = button:CreateTexture(nil, "BACKGROUND")
    background:SetSize(22, 22)
    background:SetPoint("CENTER")
    background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("CENTER")
    icon:SetTexture(ns.MEDIA .. "Tabard64")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", GameTooltip_Hide)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local cx, cy = Minimap:GetCenter()
            ns.settings.minimap.angle = math.deg(math.atan2(y / scale - cy, x / scale - cx))
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)
    Place()
    UI.UpdateMinimapButton()

    if AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon then
        ns.Try(AddonCompartmentFrame.RegisterAddon, AddonCompartmentFrame, {
            text = "Sonic Death Monkey",
            icon = ns.MEDIA .. "Tabard64",
            notCheckable = true,
            func = function()
                UI.Toggle()
            end,
        })
    end
end

function UI.UpdateMinimapButton()
    if button then
        button:SetShown(not ns.settings.minimap.hide and not ns.outside)
    end
end
