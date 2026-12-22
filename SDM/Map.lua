-- Map.lua: guildmates on the world map and minimap ("Monkey dots").
--
-- The game doesn't say where guild members are, so each member's addon sends
-- its own position over the hidden guild channel, only while someone needs
-- it (after Guildon's design, MIT): members with the world map open say so
-- every minute ("W" 0), members showing minimap dots say which zone they're
-- in ("W" mapID). Positions go out at most every 5 s while moving and every
-- 60 s standing still; never from dungeons, raids or battlegrounds; and as
-- each member chose: to the guild, to their group only, or not at all.
--
-- Dots are drawn with HereBeDragons-Pins, so they show on Blizzard's map,
-- OpenMap and other map addons that draw inside the game's map window, and on
-- the minimap. Members without the addon show as zone badges from the roster.
local _, ns = ...
local Lib = LibGuildSync

local Map = {}
ns.Map = Map

local HBD = LibStub and LibStub("HereBeDragons-2.0", true)
local Pins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
Map.available = HBD ~= nil and Pins ~= nil

local T_POS, T_WATCH, T_HIDE, T_RALLY = string.byte("PWXY", 1, 4)
local SEND_MOVING, SEND_STILL = 5, 60
local WATCH_EVERY, WATCH_KEEP, POS_KEEP = 60, 150, 150
local RALLY_KEEP, RALLY_GAP = 120, 15
local SCALE = 10000

local live = {}       -- [GUID] = { map, x, y, at = GetTime() }
local watchers = {}   -- [GUID] = { scope, at }
local rallies = {}    -- [GUID] = { map, x, y, at }
local openMapSeen = {} -- [GUID] = GetTime() of their last OpenMap position

local function Plain(value)
    return Lib.Plain(value)
end

local function InInstance()
    local inside, kind = ns.Try(IsInInstance)
    inside, kind = Plain(inside), Plain(kind)
    return inside == true and kind ~= "none"
end

-- Sending -------------------------------------------------------------------------------------

local function Message(kind, fill)
    local writer = ns.Sync.Begin(kind)
    if fill then
        fill(writer)
    end
    return writer:Result()
end

-- Match the actual characters, even when names or linked mains overlap.
-- Use the full raid, including people outside the player's own subgroup.
local function GroupGuildmates()
    local group = {}
    local raid = Plain(ns.Try(IsInRaid)) == true
    local count
    if not raid then count = Lib.Number(ns.Try(GetNumSubgroupMembers)) end
    count = count or Lib.Number(ns.Try(GetNumGroupMembers)) or 0
    local members = ns.Members()
    for i = 1, math.min(count, raid and 40 or 4) do
        local guid = Plain(ns.Try(UnitGUID, raid and ("raid" .. i) or ("party" .. i)))
        if guid and guid ~= ns.playerGUID and members[guid] then
            group[guid] = true
        end
    end
    return group
end

local last = { at = -1000, map = nil, x = 0, y = 0, hidden = true }
local pending = 0
local function SendPosition(payload, target)
    local function Sent(ok)
        pending = pending - 1
        if ok then last.at = GetTime() end
    end
    if ns.Comm.Send(payload, target and "WHISPER" or "GUILD", target, "control", Sent) then
        pending = pending + 1
    end
end

local function Hide()
    if not last.hidden then
        last.hidden = true
        ns.Comm.Send(Message(T_HIDE), "GUILD", nil, "control")
    end
end

local function Watched(mapID)
    local now = GetTime()
    for guid, watch in pairs(watchers) do
        if now - watch.at > WATCH_KEEP then
            watchers[guid] = nil
        elseif guid ~= ns.playerGUID and (watch.scope == 0 or watch.scope == mapID) then
            return true
        end
    end
    return false
end

function Map.Tick()
    if not Map.available or not ns.ActiveGuild() then return end
    if ns.settings.map.share == "off" or InInstance() then
        Hide()
        return
    end
    -- Don't let a paused or throttled queue build up a trail of old positions.
    if pending > 0 or ns.Comm.IsPaused() or ns.Try(C_ChatInfo.InChatMessagingLockdown) then return end
    local x, y, mapID = HBD:GetPlayerZonePosition()
    if not (x and y and mapID) then
        Hide()
        return
    end
    local group = ns.settings.map.share == "group" and GroupGuildmates()
    if (group and not next(group)) or (not group and not Watched(mapID)) then return end
    local now = GetTime()
    local moved = mapID ~= last.map or math.abs(x - last.x) + math.abs(y - last.y) > 0.002
    if (moved and now - last.at >= SEND_MOVING) or now - last.at >= SEND_STILL or last.hidden then
        local payload = Message(T_POS, function(w)
            w:UInt(mapID)
            w:UInt(math.floor(x * SCALE + 0.5))
            w:UInt(math.floor(y * SCALE + 0.5))
        end)
        if ns.settings.map.share == "guild" then
            SendPosition(payload)
        elseif group then
            for guid in pairs(group) do SendPosition(payload, ns.NameOf(guid)) end
        end
        if pending > 0 then last.map, last.x, last.y, last.hidden = mapID, x, y, false end
    end
end

-- We need positions: the world map is open (scope 0) or our minimap shows
-- dots in this zone (scope = its map).
local lastWatch = { [0] = -1000 }
local function SendWatch(scope)
    local now = GetTime()
    if now - (lastWatch[scope] or -1000) < WATCH_EVERY - 1 then
        return
    end
    lastWatch[scope] = now
    ns.Comm.Send(Message(T_WATCH, function(w)
        w:UInt(scope)
    end), "GUILD", nil, "control")
end

function Map.Watch()
    if not Map.available or not ns.ActiveGuild() or ns.Comm.IsPaused() or ns.Try(C_ChatInfo.InChatMessagingLockdown) then
        return
    end
    if WorldMapFrame and WorldMapFrame:IsShown() and ns.settings.map.worldmap then
        SendWatch(0)
    end
    if ns.settings.map.minimap and not InInstance() then
        local _, _, mapID = HBD:GetPlayerZonePosition()
        if mapID then
            SendWatch(mapID)
        end
    end
end

-- Rally point: Alt+click on the world map.
local lastRally = -1000
function Map.SendRally(mapID, x, y)
    if not ns.ActiveGuild() then return end
    if GetTime() - lastRally < RALLY_GAP then
        ns.Print("Wait a few seconds between rally points.")
        return
    end
    lastRally = GetTime()
    local payload = Message(T_RALLY, function(w)
        w:UInt(mapID)
        w:UInt(math.floor(x * SCALE + 0.5))
        w:UInt(math.floor(y * SCALE + 0.5))
    end)
    if ns.settings.map.share == "group" then
        for guid in pairs(GroupGuildmates()) do
            ns.Comm.Send(payload, "WHISPER", ns.NameOf(guid), "control")
        end
    else
        ns.Comm.Send(payload, "GUILD", nil, "control")
    end
    rallies[ns.playerGUID] = { map = mapID, x = x, y = y, at = GetTime() }
    Map.Refresh()
end

-- Receiving ------------------------------------------------------------------------------------

local function ReadPosition(reader)
    local mapID, x, y = reader:UInt(), reader:UInt() / SCALE, reader:UInt() / SCALE
    if mapID <= 0 or x > 1.5 or y > 1.5 then
        return nil
    end
    return mapID, x, y
end

ns.Sync.handlers[T_POS] = function(reader, sender)
    local guid = ns.Roster.GUIDOfSender(sender)
    if not guid or guid == ns.playerGUID then
        return
    end
    local mapID, x, y = ReadPosition(reader)
    if mapID then
        live[guid] = { map = mapID, x = x, y = y, at = GetTime() }
        ns.Debounce("MapRefresh", 0.3, Map.Refresh)
    end
end

ns.Sync.handlers[T_WATCH] = function(reader, sender)
    local guid = ns.Roster.GUIDOfSender(sender)
    if guid then
        watchers[guid] = { scope = reader:UInt(), at = GetTime() }
        -- A request never advances the broadcast clock. The first watcher
        -- gets a position on the next tick when the previous one is stale.
    end
end

ns.Sync.handlers[T_HIDE] = function(_, sender)
    local guid = ns.Roster.GUIDOfSender(sender)
    if guid and live[guid] then
        live[guid] = nil
        ns.Debounce("MapRefresh", 0.3, Map.Refresh)
    end
end

ns.Sync.handlers[T_RALLY] = function(reader, sender)
    local guid = ns.Roster.GUIDOfSender(sender)
    if not guid or guid == ns.playerGUID then
        return
    end
    local previous = rallies[guid]
    if previous and GetTime() - previous.at < RALLY_GAP then
        return
    end
    local mapID, x, y = ReadPosition(reader)
    if mapID then
        rallies[guid] = { map = mapID, x = x, y = y, at = GetTime() }
        local info = C_Map and ns.Try(C_Map.GetMapInfo, mapID)
        ns.Print("%s set a rally point%s. Open your map to see it.", ns.ColoredName(guid), type(info) == "table" and info.name and (" in " .. info.name) or "")
        Map.Refresh()
    end
end

-- OpenMap shows guildmates who share their place through it; with the option
-- on we leave those to it so nobody shows twice on the world map.
ns.OnGameEvent("CHAT_MSG_ADDON", function(prefix, _, _, sender)
    if Plain(prefix) == "OpenMapLoc" then
        local guid = ns.Roster.GUIDOfSender(Plain(sender))
        if guid then
            openMapSeen[guid] = GetTime()
        end
    end
end)

-- Drawing ----------------------------------------------------------------------------------------

local worldPins, miniPins, badgePins, rallyPins = {}, {}, {}, {}

-- A guild member's live position is a plain class-coloured dot, drawn the way
-- OpenMap (MIT) draws its guild and friend dots, so both addons' dots look
-- the same: the game's own raid-blip circle, 12 across, tinted with the class
-- colour, with a soft lift on mouseover and nothing around it. (Until 0.5.4
-- it was a monkey face, ringed for a Fresh Monkey. The tooltip still says who
-- is one.)
Map.DOT_ATLAS, Map.DOT_TEXTURE, Map.DOT_SIZE = "WhiteCircle-RaidBlips", "Interface\\Minimap\\PartyRaidBlips", 12

local function Blip(texture)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetVertexColor(1, 1, 1, 1)
    -- the atlas where the client has it, else the texture it is cut from
    local known = true
    if C_Texture and C_Texture.GetAtlasInfo then
        known = ns.Try(C_Texture.GetAtlasInfo, Map.DOT_ATLAS) ~= nil
    end
    if known and texture.SetAtlas then
        texture:SetAtlas(Map.DOT_ATLAS)
    else
        texture:SetTexture(Map.DOT_TEXTURE)
    end
end

function Map.MakeDot()
    local button = CreateFrame("Button", nil, UIParent)
    button:SetSize(Map.DOT_SIZE, Map.DOT_SIZE)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    Blip(icon)
    button.icon = icon
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    Blip(highlight)
    highlight:SetBlendMode("ADD")
    highlight:SetAlpha(0.3)
    button.highlight = highlight
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    return button
end

-- The class colour of the member the dot stands for.
function Map.PaintDot(button, guid)
    local color = ns.ClassColor(ns.ClassOf(guid))
    button.icon:SetVertexColor(color[1], color[2], color[3], 1)
    button.highlight:SetVertexColor(color[1], color[2], color[3], 1)
end

local function Waypoint(mapID, x, y, title)
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and ns.Try(C_Map.CanSetUserWaypointOnMap, mapID) then
        ns.Try(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            ns.Try(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
    end
    if TomTom and TomTom.AddWaypoint then
        ns.Try(TomTom.AddWaypoint, TomTom, mapID, x, y, { title = title, from = "SDM" })
    end
end

local function DotTooltip(button)
    local guid = button.guid
    local member = ns.Members()[guid]
    if not member then
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:AddLine(ns.ColoredName(guid))
    local class = member.c and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[member.c]) or member.c or ""
    GameTooltip:AddLine(("Level %s %s · %s"):format(member.l or "?", class, member.rk or ""), 0.8, 0.8, 0.8)
    local spot = live[guid]
    local info = spot and C_Map and ns.Try(C_Map.GetMapInfo, spot.map)
    if type(info) == "table" and info.name then
        GameTooltip:AddLine(info.name, 0.7, 0.7, 0.7)
    end
    if ns.Recruit.IsFresh(guid) then
        GameTooltip:AddLine("Fresh Monkey! Go say hi.", ns.COLORS.green[1], ns.COLORS.green[2], ns.COLORS.green[3])
    end
    GameTooltip:AddLine("Click: whisper · Shift-click: invite to group · Right-click: waypoint", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

local function DotClick(button, mouse)
    local guid = button.guid
    local name = ns.NameOf(guid)
    if mouse == "RightButton" then
        local spot = live[guid]
        if spot then
            Waypoint(spot.map, spot.x, spot.y, name)
        end
    elseif IsShiftKeyDown() then
        ns.InviteToGroup(name)
    else
        ns.OpenWhisper(name)
    end
end

local function Dot(pool, guid)
    local button = pool[guid]
    if not button then
        button = Map.MakeDot()
        button.guid = guid
        button:SetScript("OnEnter", DotTooltip)
        button:SetScript("OnLeave", GameTooltip_Hide)
        button:SetScript("OnClick", DotClick)
        pool[guid] = button
    end
    Map.PaintDot(button, guid)
    return button
end

-- Zones by name, for the badges: [zone name] = uiMapID.
local zoneIndex
local function ZoneIndex()
    if zoneIndex or not (C_Map and C_Map.GetMapChildrenInfo) then
        return zoneIndex or {}
    end
    zoneIndex = {}
    local top = ns.Try(C_Map.GetBestMapForUnit, "player")
    for _ = 1, 10 do
        local info = top and ns.Try(C_Map.GetMapInfo, top)
        if type(info) ~= "table" or not info.parentMapID or info.parentMapID == 0 then
            break
        end
        top = info.parentMapID
    end
    local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
    local cityType = Enum and Enum.UIMapType and Enum.UIMapType.City or 3
    for _, child in ipairs(top and ns.Try(C_Map.GetMapChildrenInfo, top, nil, true) or {}) do
        if (child.mapType == zoneType or child.mapType == cityType) and child.name and not zoneIndex[child.name] then
            zoneIndex[child.name] = child.mapID
        end
    end
    return zoneIndex
end

-- Group members already have Blizzard pins, even without live SDM data.
function Map.ZoneCounts(group)
    local byZone = {}
    if not GetNumGuildMembers then
        return byZone
    end
    group = group or GroupGuildmates()
    local total = Plain(ns.Try(GetNumGuildMembers)) or 0
    local now = GetTime()
    for i = 1, total do
        local _, _, _, _, _, zone, _, _, online, _, _, _, _, _, _, _, guid = ns.Try(GetGuildRosterInfo, i)
        zone, online, guid = Plain(zone), Plain(online), Plain(guid)
        if online and guid and guid ~= ns.playerGUID and not group[guid] and type(zone) == "string" and zone ~= "" then
            local spot = live[guid]
            if not spot or now - spot.at > POS_KEEP then
                byZone[zone] = byZone[zone] or {}
                table.insert(byZone[zone], guid)
            end
        end
    end
    return byZone
end

local function Badge(zone)
    local badge = badgePins[zone]
    if not badge then
        badge = CreateFrame("Frame", nil, UIParent)
        badge:SetSize(22, 22)
        local icon = badge:CreateTexture(nil, "ARTWORK")
        icon:SetAllPoints()
        icon:SetTexture(ns.MEDIA .. "Tabard64")
        local count = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        count:SetPoint("LEFT", badge, "RIGHT", 1, 0)
        badge.count = count
        badge:EnableMouse(true)
        badge:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(("%d %s in %s"):format(#self.guids, #self.guids == 1 and "Monkey" or "Monkeys", self.zone), ns.COLORS.gold[1], ns.COLORS.gold[2], ns.COLORS.gold[3])
            for _, guid in ipairs(self.guids) do
                local member = ns.Members()[guid]
                GameTooltip:AddLine(ns.ColoredName(guid) .. (member and member.l and (" (" .. member.l .. ")") or ""))
            end
            GameTooltip:Show()
        end)
        badge:SetScript("OnLeave", GameTooltip_Hide)
        badgePins[zone] = badge
    end
    return badge
end

local function RallyPin(guid)
    local pin = rallyPins[guid]
    if not pin then
        pin = CreateFrame("Frame", nil, UIParent)
        pin:SetSize(26, 26)
        local ring = pin:CreateTexture(nil, "BACKGROUND")
        ring:SetAllPoints()
        ring:SetTexture(ns.MEDIA .. "Ring64")
        local icon = pin:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER")
        icon:SetSize(18, 18)
        icon:SetTexture(ns.MEDIA .. "Tabard64")
        pin:EnableMouse(true)
        pin:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Rally point")
            GameTooltip:AddLine("Set by " .. ns.ColoredName(self.guid))
            GameTooltip:Show()
        end)
        pin:SetScript("OnLeave", GameTooltip_Hide)
        rallyPins[guid] = pin
    end
    pin.guid = guid
    return pin
end

ns.On("LeftHome", function()
    wipe(live)
    wipe(watchers)
    wipe(rallies)
    wipe(openMapSeen)
    lastWatch = { [0] = -1000 }
    last.at, last.map, last.hidden, lastRally = -1000, nil, true, -1000
    if not Map.available then return end
    for _, pool in ipairs({ worldPins, badgePins, rallyPins }) do
        for _, pin in pairs(pool) do Pins:RemoveWorldMapIcon(Map, pin) end
    end
    for _, pin in pairs(miniPins) do Pins:RemoveMinimapIcon(Map, pin) end
end)

function Map.Refresh()
    if not Map.available or not ns.ActiveGuild() then
        return
    end
    local now = GetTime()
    local settings = ns.settings.map
    local members = ns.Members()
    for guid, spot in pairs(live) do
        if now - spot.at > POS_KEEP or not members[guid] or members[guid].on == false then
            live[guid] = nil
        end
    end
    -- Leave the live positions intact so a fresh dot can return immediately
    -- after leaving the group. Rally points are independent of player pins.
    local group = GroupGuildmates()
    for guid, button in pairs(worldPins) do
        if not live[guid] or group[guid] or not settings.worldmap then
            Pins:RemoveWorldMapIcon(Map, button)
        end
    end
    for guid, button in pairs(miniPins) do
        if not live[guid] or group[guid] or not settings.minimap then
            Pins:RemoveMinimapIcon(Map, button)
        end
    end
    for guid, spot in pairs(live) do
        if not group[guid] then
            if settings.worldmap then
                local hide = settings.hideOpenMapDupes and OpenMapAPI and openMapSeen[guid] and now - openMapSeen[guid] < POS_KEEP
                if not hide then
                    Pins:AddWorldMapIconMap(Map, Dot(worldPins, guid), spot.map, spot.x, spot.y, HBD_PINS_WORLDMAP_SHOW_WORLD or 3)
                elseif worldPins[guid] then
                    Pins:RemoveWorldMapIcon(Map, worldPins[guid])
                end
            end
            if settings.minimap then
                Pins:AddMinimapIconMap(Map, Dot(miniPins, guid), spot.map, spot.x, spot.y, false, true)
            end
        end
    end
    -- zone badges
    for zone, badge in pairs(badgePins) do
        Pins:RemoveWorldMapIcon(Map, badge)
        badge.guids = {}
    end
    if settings.badges and settings.worldmap then
        local index = ZoneIndex()
        for zone, guids in pairs(Map.ZoneCounts(group)) do
            local mapID = index[zone]
            if mapID then
                local badge = Badge(zone)
                badge.zone, badge.guids = zone, guids
                badge.count:SetText(#guids)
                Pins:AddWorldMapIconMap(Map, badge, mapID, 0.5, 0.5, HBD_PINS_WORLDMAP_SHOW_CONTINENT or 2)
            end
        end
    end
    -- rally points
    for guid, rally in pairs(rallies) do
        local pin = RallyPin(guid)
        if now - rally.at > RALLY_KEEP then
            Pins:RemoveWorldMapIcon(Map, pin)
            Pins:RemoveMinimapIcon(Map, pin)
            rallies[guid] = nil
        else
            Pins:AddWorldMapIconMap(Map, pin, rally.map, rally.x, rally.y, HBD_PINS_WORLDMAP_SHOW_WORLD or 3)
        end
    end
end

-- The rally click: Alt+left-click on the world map (OpenMap's stitched map too).
local function MapCursor()
    local OM = OpenMapAPI
    if OM and OM.major == 1 and (OM.version or 0) >= 3 and OM.IsStitched() then
        local u, v = OM.CursorPosition()
        local mapID = u and OM.MapAt(u, v)
        if mapID then
            local x, y = OM.MapFromWorld(mapID, u, v)
            return mapID, x, y
        end
        return nil
    end
    local mapID = WorldMapFrame:GetMapID()
    local x, y = WorldMapFrame:GetNormalizedCursorPosition()
    return mapID, x, y
end

local function HookWorldMap()
    if not WorldMapFrame then
        return
    end
    WorldMapFrame:HookScript("OnShow", function()
        lastWatch[0] = -1000
        Map.Watch()
        Map.Refresh()
    end)
    local container = WorldMapFrame.ScrollContainer
    if container then
        container:HookScript("OnMouseUp", function(_, button)
            if button == "LeftButton" and IsAltKeyDown() and not IsShiftKeyDown() and not IsControlKeyDown() then
                local mapID, x, y = MapCursor()
                if mapID and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
                    Map.SendRally(mapID, x, y)
                end
            end
        end)
    end
end

ns.On("Ready", function()
    if not Map.available then
        ns.Debug("HereBeDragons missing: no map dots")
        return
    end
    HookWorldMap()
    C_Timer.NewTicker(2, Map.Tick)
    C_Timer.NewTicker(15, function()
        Map.Watch()
        if WorldMapFrame and WorldMapFrame:IsShown() then
            Map.Refresh()
        end
    end)
    C_Timer.NewTicker(30, Map.Refresh)
end)
ns.OnGameEvent("ZONE_CHANGED_NEW_AREA", function()
    lastWatch = { [0] = lastWatch[0] or -1000 }
    C_Timer.After(2, Map.Watch)
end)
ns.OnGameEvent("GROUP_ROSTER_UPDATE", function()
    if Map.available and ns.ready then ns.Debounce("MapGroup", 0.1, Map.Refresh, 0.3) end
end)
ns.On("RosterUpdated", function()
    ns.Debounce("MapRefresh", 1, Map.Refresh)
end)
