-- UI/TabCrafters.lua: the crafter directory: what SDM can make, and who.
--   * The profession dropdown shows that profession's recipes.
--   * Each recipe's name is in the colour of the item it makes (poor to
--     legendary), with the level needed to use that item.
--   * The quality dropdown keeps only rare, epic or legendary items.
--   * "Usable" keeps only what the character you're on can use: its level,
--     and the armour and weapons its class can wear and wield.
--   * Pick a recipe to see, on the right, what it takes (its materials) and
--     who can make it, and whisper them (the chat icon).
local _, ns = ...
local UI = ns.UI

-- the game's item quality colours
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "00ccff" }

-- the quality filter: every recipe, or only items of one quality
local RARE, EPIC, LEGENDARY = 3, 4, 5
local QUALITIES = {
    { 0, "All qualities" },
    { RARE, ("|cff%sRare|r"):format(QUALITY[RARE]) },
    { EPIC, ("|cff%sEpic|r"):format(QUALITY[EPIC]) },
    { LEGENDARY, ("|cff%sLegendary|r"):format(QUALITY[LEGENDARY]) },
}
local QUALITY_NAME = { [RARE] = "rare", [EPIC] = "epic", [LEGENDARY] = "legendary" }

local COLUMNS = {
    { key = "name", label = "Recipe", x = 4, w = 232 },
    { key = "level", label = "Req. level", x = 240, w = 64, justify = "RIGHT" },
    { key = "crafters", label = "Crafters", x = 312, w = 62, justify = "RIGHT" },
}

local function ProfessionOptions()
    local options = { { 0, "All professions" } }
    for _, prof in ipairs(ns.Crafters.Professions()) do
        options[#options + 1] = { prof.sl, ("%s (%d)"):format(prof.nm, prof.crafters) }
    end
    return options
end

local function Colored(item)
    local color = item.quality and QUALITY[item.quality] or (item.itemID and "ffffff" or "ceb579")
    return ("|cff%s%s|r"):format(color, item.name)
end

local function Build(panel)
    local header = UI.Header(panel, "Crafters")
    header:SetPoint("TOPLEFT", 4, -2)
    panel.search = UI.Search(panel, 160, "Search recipes", function()
        ns.Debounce("CrafterSearch", 0.25, UI.Refresh)
    end)
    panel.search:SetPoint("LEFT", header, "RIGHT", 20, 0)
    panel.prof = 0
    panel.profButton = UI.Choice(panel, 180, ProfessionOptions(), function()
        return panel.prof
    end, function(value)
        panel.prof = value
        UI.Refresh()
    end)
    panel.profButton:SetPoint("LEFT", panel.search, "RIGHT", 10, 0)
    panel.quality = 0
    panel.qualityButton = UI.Choice(panel, 124, QUALITIES, function()
        return panel.quality
    end, function(value)
        panel.quality = value
        UI.Refresh()
    end)
    panel.qualityButton:SetPoint("LEFT", panel.profButton, "RIGHT", 6, 0)
    panel.usable = false
    panel.usableCheck = UI.Check(panel, "Usable", function()
        return panel.usable
    end, function(value)
        panel.usable = value
        UI.Refresh()
    end)
    panel.usableCheck:SetPoint("LEFT", panel.qualityButton, "RIGHT", 8, 0)
    panel.usableCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Usable", 1, 1, 1)
        GameTooltip:AddLine("Only what this character can use now.", nil, nil, nil, true)
        GameTooltip:Show()
    end)
    panel.usableCheck:SetScript("OnLeave", GameTooltip_Hide)
    local note = UI.Text(panel, "GameFontHighlightSmall", "muted")
    note:SetPoint("TOPLEFT", 4, -30)
    note:SetText("Open a profession window once to share its recipes.")

    panel.sort = { key = "name", desc = false }
    panel.columns = UI.ColumnHeaders(panel, COLUMNS, panel.sort, function(key)
        if panel.sort.key == key then
            panel.sort.desc = not panel.sort.desc
        else
            panel.sort.key, panel.sort.desc = key, key ~= "name"
        end
        panel.columns:Refresh()
        UI.Refresh()
    end)
    panel.columns:SetPoint("TOPLEFT", 0, -48)
    panel.columns:SetWidth(380)

    panel.list = UI.List(panel, 24, function(row)
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", COLUMNS[1].x, 0)
        row.name:SetWidth(COLUMNS[1].w)
        row.name:SetWordWrap(false)
        row.level = UI.Text(row, "GameFontHighlightSmall", "white", "RIGHT")
        row.level:SetPoint("LEFT", COLUMNS[2].x, 0)
        row.level:SetWidth(COLUMNS[2].w)
        row.who = UI.Text(row, "GameFontHighlightSmall", "grey", "RIGHT")
        row.who:SetPoint("LEFT", COLUMNS[3].x, 0)
        row.who:SetWidth(COLUMNS[3].w)
        row.who:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            panel.selected = self.item
            UI.Refresh()
        end)
        row:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if self.item.itemID then
                GameTooltip:SetItemByID(self.item.itemID)
            else
                ns.Try(GameTooltip.SetHyperlink, GameTooltip, "spell:" .. self.item.recipeID)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", GameTooltip_Hide)
    end, function(row, item)
        row.name:SetText(Colored(item))
        local level = item.level and item.level > 1 and tostring(item.level) or ns.Paint("dim", "-")
        row.level:SetText(item.usable and level or ns.Paint("red", item.level and tostring(item.level) or "-"))
        row.who:SetText(item.online > 0 and ("%d " .. ns.Paint("green", "(%d on)")):format(item.count, item.online) or tostring(item.count))
        UI.Shade(row, panel.selected and panel.selected.recipeID == item.recipeID)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -68)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    panel.list:SetWidth(380)

    local d = UI.Panel(panel)
    d:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 20)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.detail = d
    d.title = UI.Text(d, "GameFontNormalLarge", "white")
    d.title:SetPoint("TOPLEFT", 10, -10)
    d.title:SetWidth(210)
    d.qty = UI.Input(d, 40, 3)
    d.qty:SetPoint("TOPRIGHT", -14, -10)
    d.qtyLabel = UI.Text(d, "GameFontHighlightSmall", "muted", "RIGHT")
    d.qtyLabel:SetPoint("RIGHT", d.qty, "LEFT", -9, 0)
    d.qtyLabel:SetText("Qty")
    UI.Tip(d.qty, "Requested quantity", "How many items to ask for. Materials below are for one craft.")
    d.sub = UI.Text(d, "GameFontHighlightSmall", "grey")
    d.sub:SetPoint("TOPLEFT", d.title, "BOTTOMLEFT", 0, -4)
    d.sub:SetWidth(240)
    d.list = UI.List(d, 34, function(row)
        -- Keep a blank whisper available alongside the prefilled request.
        row.whisper = UI.WhisperButton(row, 22)
        row.whisper:SetPoint("RIGHT", -2, 0)
        row.ask = UI.Button(row, "Ask", 46, function()
            if not row.item or not row.recipeID or not panel.selected or panel.selected.recipeID ~= row.recipeID
                    or panel.lastText ~= (panel.search:GetText() or "") then return end
            local ok, message = ns.Crafters.Request(row.item.guid, row.recipeID, d.qty:GetText())
            if not ok and message then ns.Print("%s", message) end
        end)
        row.ask:SetPoint("RIGHT", row.whisper, "LEFT", -5, 0)
        UI.Tip(row.ask, "Ask for a craft", "Open a whisper with this recipe and quantity. Edit it before sending.")
        row.name = UI.Text(row, "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 4, -3)
        row.name:SetPoint("TOPRIGHT", -81, -3)
        row.name:SetWordWrap(false)
        row.skill = UI.Text(row, "GameFontHighlightSmall", "grey")
        row.skill:SetPoint("TOPLEFT", 4, -18)
        row.skill:SetPoint("TOPRIGHT", -81, -18)
        row.skill:SetWordWrap(false)
    end, function(row, crafter)
        local name = ns.NameOf(crafter.guid)
        row.name:SetText(crafter.online and ns.ColoredName(crafter.guid) or ns.Paint("grey", name))
        local skill = crafter.rank and ("Skill " .. crafter.rank) or ""
        if crafter.spec then
            skill = tostring(crafter.rank) .. " · " .. ns.Paint("acid", crafter.spec)
        end
        row.skill:SetText(skill .. (crafter.online and "" or " · Offline"))
        row.whisper:SetName(name)
        row.recipeID = d.recipeID
        row.ask:SetShown(row.recipeID ~= nil and crafter.guid ~= ns.MyGUID())
        row.ask:SetEnabled(crafter.online)
    end)
    d.list:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", -2, -8)
    d.list:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -8, 8)

    -- What the picked recipe takes, between its name and who can make it:
    -- one line per material ("4 x Light Leather" in the item's colour, with
    -- its tooltip). The crafter list moves down to make room.
    d.matsHeader = UI.Eyebrow(d, "Materials")
    d.matsHeader:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", 0, -10)
    d.matsHeader:Hide()
    d.whoHeader = UI.Eyebrow(d, "Who can make it")
    d.whoHeader:Hide()
    d.mats = {}
end

local MAT_ROW, MAT_MAX = 16, 10

-- "4 x [icon] Light Leather", the name in the item's quality colour.
local function MaterialText(material)
    local name, quality, icon = ns.Crafters.ItemLabel(material.itemID)
    local label = name and ("|cff%s%s|r"):format(QUALITY[quality or 1] or "ffffff", name) or ns.Paint("dim", "loading...")
    return ("%d \195\151 %s%s"):format(material.count, icon and ("|T%s:13|t "):format(tostring(icon)) or "", label)
end

-- Lays out the right-hand pane for a recipe's materials (nil: none to show).
local function ShowMaterials(d, materials)
    local list = materials and materials.list or {}
    local shown = math.min(#list, MAT_MAX)
    for i = 1, math.max(shown, #d.mats) do
        local row = d.mats[i]
        local material = i <= shown and list[i] or nil
        if material and not row then
            row = CreateFrame("Button", nil, d)
            row:SetHeight(MAT_ROW)
            row:SetPoint("TOPLEFT", d.matsHeader, "BOTTOMLEFT", 0, -4 - (i - 1) * MAT_ROW)
            row:SetPoint("RIGHT", d, "RIGHT", -10, 0)
            row.text = UI.Text(row, "GameFontHighlightSmall", "white")
            row.text:SetPoint("LEFT", 0, 0)
            row.text:SetPoint("RIGHT", 0, 0)
            row.text:SetWordWrap(false)
            row:SetScript("OnEnter", function(self)
                if self.itemID then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(self.itemID)
                    GameTooltip:Show()
                end
            end)
            row:SetScript("OnLeave", GameTooltip_Hide)
            d.mats[i] = row
        end
        if row then
            row.itemID = material and material.itemID or nil
            row:SetShown(material ~= nil)
            if material then
                row.text:SetText(MaterialText(material))
            end
        end
    end
    d.matsShown = shown
    d.matsHeader:SetShown(shown > 0)
    d.whoHeader:SetShown(shown > 0)
    -- everything hangs from the line above it, so a name or a line that
    -- wraps pushes the rest down instead of running into it
    d.list:ClearAllPoints()
    if shown > 0 then
        d.whoHeader:ClearAllPoints()
        d.whoHeader:SetPoint("TOPLEFT", d.mats[shown], "BOTTOMLEFT", 0, -10)
        d.list:SetPoint("TOPLEFT", d.whoHeader, "BOTTOMLEFT", -2, -4)
    else
        d.list:SetPoint("TOPLEFT", d.sub, "BOTTOMLEFT", -2, -8)
    end
    d.list:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -8, 8)
end

local function Refresh(panel)
    local options = ProfessionOptions()
    local valid = false
    for _, option in ipairs(options) do
        if option[1] == panel.prof then
            valid = true
        end
    end
    if not valid then
        panel.prof = 0
    end
    panel.profButton:SetOptions(options)
    panel.qualityButton:Refresh()
    panel.usableCheck:Refresh()
    panel.columns:Refresh()

    local text = panel.search:GetText() or ""
    local skillLine = panel.prof ~= 0 and panel.prof or nil
    local quality = panel.quality ~= 0 and panel.quality or nil
    local keep = panel.lastText == text and panel.lastSkill == skillLine and panel.lastQuality == quality and panel.lastUsable == panel.usable
    panel.lastText, panel.lastSkill, panel.lastQuality, panel.lastUsable = text, skillLine, quality, panel.usable
    local ready = ns.Crafters.Prepare()
    local items = ready and ns.Crafters.Search(text, skillLine, nil, { usable = panel.usable, quality = quality, sort = panel.sort }) or {}
    if not ready then
        panel.list.emptyMessage = "Loading recipes..."
    elseif strtrim(text) ~= "" then
        panel.list.emptyMessage = "No recipe matches that."
    elseif quality then
        panel.list.emptyMessage = ("No %s items here%s."):format(QUALITY_NAME[quality], panel.usable and " that this character can use" or "")
    elseif panel.usable then
        panel.list.emptyMessage = "Nothing here this character can use yet."
    else
        panel.list.emptyMessage = skillLine and "Nobody has shared this profession's recipes yet." or "No recipes shared yet."
    end
    local d, selected = panel.detail
    if panel.selected and ready then
        for _, item in ipairs(items) do
            if item.recipeID == panel.selected.recipeID then
                selected = item
                break
            end
        end
    end
    if ready then panel.selected = selected end
    panel.list:SetItems(items, keep)

    local id = selected and selected.recipeID
    if id and d.recipeID ~= id then d.qty:SetText("1") end
    d.recipeID = id
    d.qty:SetShown(id ~= nil)
    d.qtyLabel:SetShown(id ~= nil)
    if selected and selected.recipeID then
        d.title:SetText(Colored(selected))
        local parts = { selected.prof or "" }
        if selected.level and selected.level > 1 then
            parts[#parts + 1] = "requires level " .. selected.level
        end
        local materials = ns.Crafters.Materials(selected.recipeID)
        if materials and materials.max > 1 then
            parts[#parts + 1] = materials.min == materials.max and ("makes %d"):format(materials.max) or ("makes %d-%d"):format(materials.min, materials.max)
        end
        d.sub:SetText(table.concat(parts, " · "))
        ShowMaterials(d, materials)
        d.list:SetItems(ns.Crafters.CraftersOf(selected))
    elseif ready and skillLine and strtrim(text) == "" and not quality and not panel.usable then
        -- no recipe picked: who has this profession, by skill
        local crafters = {}
        for _, entry in ipairs(ns.Crafters.WithProfession(skillLine)) do
            crafters[#crafters + 1] = { guid = entry.guid, online = entry.online, spec = entry.spec, rank = ("%d/%d"):format(entry.rank, entry.max) }
        end
        local name = ""
        for _, option in ipairs(options) do
            if option[1] == skillLine then
                name = option[2]:gsub(" %(%d+%)$", "")
            end
        end
        d.title:SetText(name)
        d.sub:SetText("Who has it, by skill")
        ShowMaterials(d, nil)
        d.list:SetItems(crafters)
    else
        d.title:SetText("Pick a recipe")
        d.sub:SetText("")
        ShowMaterials(d, nil)
        d.list:SetItems({})
    end
end

UI.RegisterTab("crafters", "Crafters", Build, Refresh)
