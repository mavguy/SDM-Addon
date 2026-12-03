-- UI/LinkAlts.lua: linking alts to a main. Type an alt's name and the guild
-- roster's matches drop down as you type, like the mail window; Tab, Enter or
-- a click links it. Each linked alt shows whether the link counts yet, with a
-- Remove button.
--   * On your own main the links are yours. An alt that runs SDM agrees first:
--     by itself when it's on the same account, or it's asked when it logs in.
--   * Officers can do the same for anyone's main; their links win.
local _, ns = ...
local UI = ns.UI

local ROWS = 9

-- Guild members whose name starts with the text (or a word of it does).
local function Matches(text, mainGUID, exclude)
    text = (text or ""):lower()
    local list = {}
    for guid, member in pairs(ns.Members()) do
        local name = member.n or ""
        local lower = name:lower()
        local full = lower:sub(1, #text) == text
        local word = full or lower:find(" " .. text, 1, true) ~= nil
        if word and guid ~= mainGUID and not exclude[guid] then
            list[#list + 1] = { guid = guid, name = name, full = full, online = member.on == true }
        end
    end
    table.sort(list, function(a, b)
        if a.full ~= b.full then
            return a.full
        end
        if a.online ~= b.online then
            return a.online
        end
        return a.name < b.name
    end)
    for _, match in ipairs(list) do
        local member = ns.Members()[match.guid]
        local main = ns.MainOf(match.guid)
        local extra = main ~= match.guid and ("alt of " .. ns.NameOf(main)) or ("level " .. (member.l or "?"))
        match.label = ns.ColoredName(match.guid) .. ns.Paint("dim", "  " .. extra)
    end
    return list
end

local STATE_TEXT = {
    waiting = "runs SDM: counts once they agree (next login)",
    theirMain = "said no, or set as their own main",
    otherMain = "says they're an alt of %s",
    officer = "an officer linked them to %s",
    claimed = "%s linked them first",
}

-- mainGUID: the main to link alts to (default: this character).
function UI.LinkAlts(mainGUID)
    local me = ns.MyGUID()
    mainGUID = mainGUID or me
    local own = mainGUID == me
    if not own and not ns.IsOfficer() then
        return
    end
    local holder

    local function Alts()
        local list, seen = {}, {}
        local record = own and ns.MyRecord()
        for _, alt in ipairs(record and record.ma or {}) do
            if ns.Members()[alt.a] then
                seen[alt.a] = true
                list[#list + 1] = { guid = alt.a, mine = true }
            end
        end
        for _, guid in ipairs(ns.AltsOf(mainGUID)) do
            if not seen[guid] then
                seen[guid] = true
                list[#list + 1] = { guid = guid }
            end
        end
        table.sort(list, function(a, b)
            return ns.NameOf(a.guid) < ns.NameOf(b.guid)
        end)
        return list, seen
    end

    local function Link(guid, text)
        local ok, err
        if not guid then
            guid = ns.FindMember(text)
        end
        if not guid then
            ok, err = false, ("Nobody in the guild is called %s."):format(text)
        elseif own then
            ok, err = ns.Profile.LinkAlt(guid)
        else
            ok, err = ns.Profile.OfficerLink(guid, mainGUID)
        end
        holder.error:SetText(ok and "" or (err or ""))
        holder:Refresh()
    end

    local function Unlink(guid)
        if own then
            ns.Profile.UnlinkAlt(guid)
        else
            ns.Profile.OfficerLink(guid, guid)
        end
        holder:Refresh()
    end

    local function Build(parent)
        holder = CreateFrame("Frame", nil, parent)
        holder:SetSize(360, 44 + ROWS * 24 + 16)
        local hint = UI.Text(holder, "GameFontHighlightSmall", "muted")
        hint:SetPoint("TOPLEFT")
        hint:SetText("Type an alt's name, then Tab, Enter or click to link it.")
        holder.box = UI.NameBox(holder, 230, function(text)
            local _, linked = Alts()
            return Matches(text, mainGUID, linked)
        end, Link)
        holder.box:SetPoint("TOPLEFT", 6, -18)
        holder.error = UI.Text(holder, "GameFontHighlightSmall", "red")
        holder.error:SetPoint("LEFT", holder.box, "RIGHT", 10, 0)
        holder.error:SetPoint("RIGHT", 0, 0)
        holder.error:SetWordWrap(false)
        holder.rows = {}
        for i = 1, ROWS do
            local row = CreateFrame("Frame", nil, holder)
            row:SetSize(360, 22)
            row:SetPoint("TOPLEFT", 0, -44 - (i - 1) * 24)
            row.name = UI.Text(row, "GameFontHighlight", "white")
            row.name:SetPoint("LEFT", 2, 0)
            row.name:SetWidth(150)
            row.name:SetWordWrap(false)
            row.state = UI.Text(row, "GameFontHighlightSmall", "muted")
            row.state:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
            row.state:SetPoint("RIGHT", -74, 0)
            row.state:SetWordWrap(false)
            row.remove = UI.FlatButton(row, "Remove", 66, 20)
            row.remove:SetPoint("RIGHT", 0, 0)
            holder.rows[i] = row
        end
        holder.empty = UI.Text(holder, "GameFontHighlightSmall", "dim")
        holder.empty:SetPoint("TOPLEFT", 2, -48)
        holder.empty:SetText("No alts linked yet.")
        holder.more = UI.Text(holder, "GameFontHighlightSmall", "dim")
        holder.more:SetPoint("TOPLEFT", 2, -44 - ROWS * 24)

        function holder:Refresh()
            local alts = Alts()
            self.empty:SetShown(#alts == 0)
            self.more:SetText(#alts > ROWS and ("and %d more"):format(#alts - ROWS) or "")
            for i, row in ipairs(self.rows) do
                local alt = alts[i]
                row:SetShown(alt ~= nil)
                if alt then
                    row.name:SetText(ns.ColoredName(alt.guid))
                    local state, other = ns.Profile.AltState(mainGUID, alt.guid)
                    if state == "linked" then
                        row.state:SetText(ns.Paint("acid", "linked"))
                    else
                        row.state:SetText(ns.Paint("gold", STATE_TEXT[state]:format(other and ns.NameOf(other) or "")))
                    end
                    -- your own links, or any link for officers
                    row.remove:SetShown(alt.mine or ns.IsOfficer())
                    row.remove:SetScript("OnClick", function()
                        Unlink(alt.guid)
                    end)
                end
            end
        end
        holder:Refresh()
        return holder
    end

    local title = own and "Link alts to this main" or ("Link alts to " .. ns.NameOf(mainGUID))
    UI.Dialog(title, {
        { key = "alts", label = own and "This character is your main. Its alts share its Flea Points." or "Officer: these links win over everyone else's.", kind = "custom", build = Build, height = 44 + ROWS * 24 + 16 },
    }, function()
        return true
    end, { ok = "Done", cancel = false })
    UI.linkAlts = holder
    holder.box:SetFocus()
    return holder
end
