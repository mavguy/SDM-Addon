-- UI/Widgets.lua: SDM's look, after sdmguild.com (charcoal surfaces, thin
-- lines, bone-white text, one acid-green accent), and the small widgets
-- every tab builds from.
local _, ns = ...

local UI = {}
ns.UI = UI

local C = ns.COLORS
UI.WHITE = ns.MEDIA .. "White8"
UI.FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
UI.READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
UI.MISSING = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14|t"

-- Fonts in the site's colours, made from the game's own.
local fonts = {}
local function Font(name, base, color)
    if fonts[name] then
        return fonts[name]
    end
    local font = CreateFont(name)
    font:CopyFontObject(base)
    font:SetTextColor(color[1], color[2], color[3])
    fonts[name] = font
    return font
end
function UI.Fonts()
    return {
        normal = Font("SDMFontButton", GameFontHighlight, C.white),
        hover = Font("SDMFontButtonHover", GameFontHighlight, C.acid),
        disabled = Font("SDMFontButtonDisabled", GameFontHighlight, C.dim),
        small = Font("SDMFontButtonSmall", GameFontHighlightSmall, C.white),
        smallHover = Font("SDMFontButtonSmallHover", GameFontHighlightSmall, C.acid),
    }
end

function UI.Backdrop(frame, bg, border, alpha)
    if not frame.SetBackdrop then
        Mixin(frame, BackdropTemplateMixin)
    end
    frame:SetBackdrop(UI.FLAT)
    bg = bg or C.bg
    border = border or C.line
    frame:SetBackdropColor(bg[1], bg[2], bg[3], alpha or 0.97)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], 1)
end

function UI.Panel(parent, bg, border)
    local frame = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    UI.Backdrop(frame, bg or C.surface, border or C.line)
    return frame
end

function UI.Text(parent, font, color, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    local c = C[color or "white"] or color
    text:SetTextColor(c[1], c[2], c[3])
    text:SetJustifyH(justify or "LEFT")
    return text
end

function UI.Icon(parent, size, texture)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    if texture then
        icon:SetTexture(texture)
    end
    return icon
end

-- A thin line, like the site's dividers.
function UI.Line(parent)
    local line = parent:CreateTexture(nil, "BORDER")
    line:SetTexture(UI.WHITE)
    line:SetVertexColor(C.line[1], C.line[2], C.line[3], 1)
    line:SetHeight(1)
    return line
end

-- A flat, square button: surface, thin line, bone-white text that turns
-- acid on hover. Selected: an acid bar on the left and acid text.
function UI.FlatButton(parent, label, width, height, onClick)
    local fonts = UI.Fonts()
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(width or 100, height or 22)
    UI.Backdrop(button, C.surface, C.line)
    local text = button:CreateFontString(nil, "OVERLAY")
    text:SetPoint("CENTER")
    button:SetFontString(text)
    button:SetNormalFontObject(fonts.normal)
    button:SetHighlightFontObject(fonts.hover)
    button:SetDisabledFontObject(fonts.disabled)
    button:SetText(label or "")
    button.text = text
    local bar = button:CreateTexture(nil, "ARTWORK")
    bar:SetTexture(UI.WHITE)
    bar:SetVertexColor(C.acid[1], C.acid[2], C.acid[3], 1)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetWidth(3)
    bar:Hide()
    button.bar = bar
    button:SetScript("OnEnter", function(self)
        if self:IsEnabled() then
            self:SetBackdropBorderColor(C.acid[1], C.acid[2], C.acid[3], 1)
        end
    end)
    button:SetScript("OnLeave", function(self)
        local border = self.selected and C.lineHover or C.line
        self:SetBackdropBorderColor(border[1], border[2], border[3], 1)
    end)
    function button:SetSelected(selected)
        self.selected = selected
        self.bar:SetShown(selected and true or false)
        self:SetNormalFontObject(selected and fonts.hover or fonts.normal)
        local bg = selected and C.raised or C.surface
        self:SetBackdropColor(bg[1], bg[2], bg[3], 0.97)
    end
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    return button
end

UI.Button = function(parent, label, width, onClick)
    return UI.FlatButton(parent, label, width, 22, onClick)
end

-- A small square button with an icon in place of a word. button.tip: its
-- tooltip (what the word would have said).
function UI.IconButton(parent, texture, size, onClick)
    size = size or 22
    local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
    button:SetSize(size, size)
    UI.Backdrop(button, C.surface, C.line)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER")
    icon:SetSize(size - 6, size - 6)
    icon:SetTexture(texture)
    button.icon = icon
    button:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(C.acid[1], C.acid[2], C.acid[3], 1)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    button:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(C.line[1], C.line[2], C.line[3], 1)
        GameTooltip:Hide()
    end)
    if onClick then
        button:SetScript("OnClick", onClick)
    end
    return button
end

-- The whisper button of a list row: the game's own whisper icon, so it takes
-- the room of an icon, not of the word. button:SetName(name) says who.
UI.WHISPER_ICON = "Interface\\ChatFrame\\UI-ChatWhisperIcon"
function UI.WhisperButton(parent, size)
    local button = UI.IconButton(parent, UI.WHISPER_ICON, size or 22, function(self)
        if self.name then
            ns.OpenWhisper(self.name)
        end
    end)
    function button:SetName(name)
        self.name = name
        self.tip = name and ("Whisper " .. name) or nil
    end
    return button
end

-- Refresh a time-sensitive tab at its next deadline. A hidden tab has
-- nothing to do until UI.Show refreshes it again.
local function CancelRefresh(panel)
    if panel.wakeTimer then panel.wakeTimer:Cancel() end
    panel.wakeTimer, panel.wakeAt = nil, nil
end

function UI.RefreshAt(panel, at)
    if panel.wakeAt == at then return end
    CancelRefresh(panel)
    if not at then return end
    if not panel.wakeHook then
        panel:HookScript("OnHide", CancelRefresh)
        panel.wakeHook = true
    end
    panel.wakeAt = at
    panel.wakeTimer = C_Timer.NewTimer(math.max(1, at - LibGuildSync.Now()), function()
        panel.wakeTimer, panel.wakeAt = nil, nil
        if panel:IsVisible() and UI.IsOpen() then UI.Refresh() end
    end)
end

-- A short label stays on the button. Longer, row-specific text goes here.
function UI.Tip(button, title, body)
    button:HookScript("OnEnter", function(self)
        local heading, detail = title, body
        if type(heading) == "function" then heading = heading(self) end
        if type(detail) == "function" then detail = detail(self) end
        if not heading then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(heading, 1, 1, 1, 1, true)
        if detail and detail ~= "" then GameTooltip:AddLine(detail, 0.86, 0.86, 0.82, true) end
        GameTooltip:Show()
    end)
    button:HookScript("OnLeave", GameTooltip_Hide)
end

function UI.Check(parent, label, get, set)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    local text = UI.Text(check, "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 2, 0)
    text:SetText(label)
    check.label = text
    check:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
    end)
    function check:Refresh()
        self:SetChecked(get() and true or false)
    end
    check:Refresh()
    return check
end

-- A dropdown: options = { { value, label } }; get() is the value picked now,
-- set(value) takes a new one. SDM draws it itself: a button, and a list of
-- rows under it while it is open. It does not use the game's own dropdown and
-- menu frames (0.5.4 and before did). Those frames are shared with the game's
-- right-click menus, and the game refuses its protected entries there (target
-- markers are one) once it finds an addon's mark on what they run through,
-- naming that addon ("SDM has been blocked from an action only available to
-- the Blizzard UI"). SDM's own frames can't leave a mark there.
local CHOICE_ROW, CHOICE_ROWS = 20, 14
local chooser

-- Colour codes and textures don't take room in a label.
local function PlainLength(label)
    label = tostring(label or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    return #label
end

local function Chooser()
    if chooser then
        return chooser
    end
    -- everything outside the list: a click there closes it
    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(90)
    catcher:RegisterForClicks("AnyUp")
    catcher:Hide()
    local list = CreateFrame("Frame", nil, catcher, "BackdropTemplate")
    UI.Backdrop(list, C.bg, C.lineHover)
    list:SetFrameLevel(100)
    list:EnableMouse(true)
    list:EnableMouseWheel(true)
    list.catcher, list.rows, list.offset = catcher, {}, 0
    -- measures labels; never seen (a hidden text can report no width)
    local measure = UI.Text(list, "GameFontHighlight")
    measure:SetPoint("TOPLEFT", 0, 0)
    measure:SetAlpha(0)

    function list:Close()
        self.owner = nil
        catcher:Hide()
    end
    catcher:SetScript("OnClick", function()
        list:Close()
    end)

    local function Pick(row)
        local owner = list.owner
        list:Close()
        if owner and row.option then
            owner.set(row.option[1])
            if owner.Refresh then
                owner:Refresh()
            end
        end
    end

    function list:Fill()
        local owner = self.owner
        if not owner then
            return
        end
        local options = owner.options or {}
        local shown = math.min(#options, CHOICE_ROWS)
        self.offset = math.max(0, math.min(self.offset, #options - shown))
        local current = owner.get()
        for i = 1, math.max(shown, #self.rows) do
            local row = self.rows[i]
            local option = i <= shown and options[i + self.offset] or nil
            if option and not row then
                row = UI.FlatButton(self, "", 100, CHOICE_ROW)
                row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * CHOICE_ROW)
                row.text:ClearAllPoints()
                row.text:SetPoint("LEFT", 9, 0)
                row:SetScript("OnClick", Pick)
                self.rows[i] = row
            end
            if row then
                row.option = option
                row:SetShown(option ~= nil)
                if option then
                    row:SetWidth(self.rowWidth)
                    row:SetText(option[2])
                    row:SetSelected(option[1] == current)
                end
            end
        end
        self:SetSize(self.rowWidth + 8, 8 + CHOICE_ROW * shown)
        self.shown = shown
    end

    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - (delta or 0)
        self:Fill()
    end)

    function list:Open(owner)
        self.owner = owner
        local options = owner.options or {}
        -- as wide as the button, or as the longest label
        local width = owner:GetWidth() or 100
        for _, option in ipairs(options) do
            measure:SetText(option[2])
            local needed = (measure.GetStringWidth and measure:GetStringWidth() or 0)
            if not needed or needed <= 0 then
                needed = PlainLength(option[2]) * 7
            end
            width = math.max(width, needed + 26)
        end
        self.rowWidth = math.floor(width - 8 + 0.5)
        -- start with the choice made now in view
        self.offset = 0
        local current = owner.get()
        for i, option in ipairs(options) do
            if option[1] == current then
                self.offset = math.max(0, i - CHOICE_ROWS)
            end
        end
        -- the list is drawn at the button's size, whatever its window's scale
        local scale = 1
        if owner.GetEffectiveScale and UIParent.GetEffectiveScale then
            local mine, screen = owner:GetEffectiveScale(), UIParent:GetEffectiveScale()
            if mine and screen and mine > 0 and screen > 0 then
                scale = mine / screen
            end
        end
        self:SetScale(scale)
        catcher:Show()
        self:Fill()
        -- under the button, or over it when there's no room below
        self:ClearAllPoints()
        local bottom = owner.GetBottom and owner:GetBottom()
        if bottom and bottom < (self:GetHeight() or 0) + 6 then
            self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 2)
        else
            self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
        end
    end

    chooser = list
    return list
end

-- The open dropdown's list, if one is open (and for the tests).
function UI.OpenChoice()
    return chooser and chooser.owner and chooser or nil
end

function UI.Choice(parent, width, options, get, set)
    local button = UI.FlatButton(parent, "", width, 22)
    button.options, button.get, button.set = options, get, set
    button.text:ClearAllPoints()
    button.text:SetPoint("LEFT", 8, 0)
    button.text:SetPoint("RIGHT", -18, 0)
    button.text:SetJustifyH("LEFT")
    if button.text.SetWordWrap then
        button.text:SetWordWrap(false)
    end
    local arrow = UI.Text(button, "GameFontHighlightSmall", "muted")
    arrow:SetPoint("RIGHT", -7, 1)
    arrow:SetText("v")
    button.arrow = arrow

    function button:Refresh()
        local current, label = self.get(), nil
        for _, option in ipairs(self.options) do
            if option[1] == current then
                label = option[2]
            end
        end
        if not label and self.options[1] then
            label = self.options[1][2]
        end
        self:SetText(label or "")
        if chooser and chooser.owner == self then
            chooser:Fill()
        end
    end
    function button:SetOptions(list)
        self.options = list
        self:Refresh()
    end
    -- value: one of the options' values, as a click on its row would pick it
    function button:Pick(value)
        self.set(value)
        self:Refresh()
    end
    button:SetScript("OnClick", function(self)
        local list = Chooser()
        if list.owner == self then
            list:Close()
        else
            list:Open(self)
        end
    end)
    button:SetScript("OnHide", function(self)
        if chooser and chooser.owner == self then
            chooser:Close()
        end
    end)
    button:Refresh()
    return button
end
UI.Cycle = UI.Choice

function UI.Input(parent, width, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 160, 20)
    box:SetAutoFocus(false)
    if maxLetters then
        box:SetMaxLetters(maxLetters)
    end
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    return box
end

-- A search box with grey hint text while it's empty.
function UI.Search(parent, width, hint, onChange)
    local box = UI.Input(parent, width)
    local label = UI.Text(box, "GameFontHighlightSmall", "dim")
    label:SetPoint("LEFT", 2, 0)
    label:SetText(hint)
    box:SetScript("OnTextChanged", function(self)
        label:SetShown(self:GetText() == "")
        onChange(self:GetText())
    end)
    return box
end

-- A multi-line text box in a scroll frame.
function UI.MultiInput(parent, width, height, maxLetters)
    local holder = UI.Panel(parent, C.bg)
    holder:SetSize(width, height)
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject("ChatFontNormal")
    box:SetWidth(width - 34)
    if maxLetters then
        box:SetMaxLetters(maxLetters)
    end
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    scroll:SetScrollChild(box)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function()
        box:SetFocus()
    end)
    holder.box = box
    return holder
end

-- A scrolling area for content taller than the window: returns the frame to
-- fill; set its height to what it holds.
function UI.ScrollArea(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(600, 10)
    scroll:SetScrollChild(child)
    scroll:SetScript("OnSizeChanged", function(self, width)
        child:SetWidth(width or 600)
    end)
    return child, scroll
end

-- How wide a list's "nothing here" message may be: 360 at most, and never
-- wider than the list itself (less a margin), so that in a narrow list (Polls,
-- Events) it wraps instead of running over what is beside the list.
function UI.EmptyTextWidth(listWidth)
    if type(listWidth) ~= "number" or listWidth <= 0 then
        return 360 -- not laid out yet
    end
    return math.max(80, math.min(360, listWidth - 24))
end

-- A scrolling list of rows. build(row) makes a row's parts once; fill(row,
-- item, index) shows an item in it. list:SetItems(items).
function UI.List(parent, rowHeight, build, fill)
    local list = CreateFrame("Frame", nil, parent)
    list.rows, list.items, list.offset, list.rowHeight = {}, {}, 0, rowHeight
    list:EnableMouseWheel(true)

    local track = list:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(UI.WHITE)
    track:SetVertexColor(C.line[1], C.line[2], C.line[3], 0.8)
    track:SetWidth(3)
    track:SetPoint("TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", 0, 0)
    local thumb = list:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture(UI.WHITE)
    thumb:SetVertexColor(C.acid[1], C.acid[2], C.acid[3], 0.8)
    thumb:SetWidth(3)

    local empty = UI.Text(list, "GameFontHighlight", "muted", "CENTER")
    empty:SetPoint("TOP", 0, -30)
    empty:SetWidth(360)
    list.emptyText = empty

    function list:Visible()
        local height = self:GetHeight() or 0
        if height <= 0 then
            return 10
        end
        return math.max(1, math.floor(height / rowHeight))
    end

    function list:Update()
        local visible = self:Visible()
        local maxOffset = math.max(0, #self.items - visible)
        self.offset = math.max(0, math.min(self.offset, maxOffset))
        for i = 1, visible do
            local row = self.rows[i]
            if not row then
                row = CreateFrame("Button", nil, self)
                row:SetHeight(rowHeight)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                row:SetPoint("RIGHT", -8, 0)
                local shade = row:CreateTexture(nil, "BACKGROUND")
                shade:SetAllPoints()
                shade:SetTexture(UI.WHITE)
                row.shade = shade
                local hl = row:CreateTexture(nil, "HIGHLIGHT")
                hl:SetAllPoints()
                hl:SetTexture(UI.WHITE)
                hl:SetVertexColor(C.acid[1], C.acid[2], C.acid[3], 0.07)
                build(row)
                self.rows[i] = row
            end
            local index = self.offset + i
            local item = self.items[index]
            if item then
                UI.Shade(row, false)
                row.item, row.index = item, index
                fill(row, item, index)
                row:Show()
            else
                row:Hide()
            end
        end
        for i = visible + 1, #self.rows do
            self.rows[i]:Hide()
        end
        local total = #self.items
        if total > visible then
            local height = self:GetHeight() or 0
            local size = math.max(16, height * visible / total)
            thumb:SetHeight(size)
            thumb:ClearAllPoints()
            thumb:SetPoint("TOPRIGHT", 0, -(height - size) * (self.offset / maxOffset))
            thumb:Show()
            track:Show()
        else
            thumb:Hide()
            track:Hide()
        end
        empty:SetShown(total == 0 and self.emptyMessage ~= nil)
        empty:SetWidth(UI.EmptyTextWidth(self:GetWidth()))
        empty:SetText(self.emptyMessage or "")
    end

    function list:SetItems(items, keepOffset)
        self.items = items or {}
        if not keepOffset then
            self.offset = 0
        end
        self:Update()
    end

    list:SetScript("OnMouseWheel", function(self, delta)
        self.offset = self.offset - delta * 3
        self:Update()
    end)
    list:SetScript("OnSizeChanged", function(self)
        self:Update()
    end)
    return list
end

-- A list row's background: every other row a touch lighter, the selected one
-- in the raised surface colour.
function UI.Shade(row, selected)
    if selected then
        row.shade:SetVertexColor(C.raised[1], C.raised[2], C.raised[3], 1)
    else
        row.shade:SetVertexColor(1, 1, 1, (row.index or 1) % 2 == 0 and 0.025 or 0)
    end
end

-- Date picker -------------------------------------------------------------------------------------

-- A month calendar under anchor. onPick(year, month, day). Days before today
-- (in the time shown: server time unless the player chose their own) can't
-- be picked.
local picker

local function BuildPicker()
    picker = CreateFrame("Frame", "SDMDatePicker", UIParent, "BackdropTemplate")
    UI.Backdrop(picker, C.bg, C.lineHover)
    picker:SetSize(232, 214)
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:EnableMouse(true)
    picker.title = UI.Text(picker, "GameFontNormal", "white", "CENTER")
    picker.title:SetPoint("TOP", 0, -10)
    picker.prev = UI.FlatButton(picker, "<", 24, 20, function()
        picker:Step(-1)
    end)
    picker.prev:SetPoint("TOPLEFT", 8, -7)
    picker.next = UI.FlatButton(picker, ">", 24, 20, function()
        picker:Step(1)
    end)
    picker.next:SetPoint("TOPRIGHT", -8, -7)
    local names = { "Su", "Mo", "Tu", "We", "Th", "Fr", "Sa" }
    for i, name in ipairs(names) do
        local label = UI.Text(picker, "GameFontHighlightSmall", "muted", "CENTER")
        label:SetPoint("TOPLEFT", 10 + (i - 1) * 30, -34)
        label:SetWidth(30)
        label:SetText(name)
    end
    picker.days = {}
    for i = 1, 42 do
        local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
        local button = UI.FlatButton(picker, "", 28, 22)
        button:SetPoint("TOPLEFT", 10 + col * 30, -50 - row * 26)
        button:SetScript("OnClick", function(self)
            picker:Hide()
            picker.onPick(picker.year, picker.month, self.day)
        end)
        picker.days[i] = button
    end
    tinsert(UISpecialFrames, "SDMDatePicker")

    function picker:Step(delta)
        local month = self.month + delta
        local year = self.year
        if month < 1 then
            year, month = year - 1, 12
        elseif month > 12 then
            year, month = year + 1, 1
        end
        self.year, self.month = year, month
        self:Fill()
    end

    function picker:Fill()
        local today = ns.Clock(LibGuildSync.Now())
        self.title:SetText(date("!%B", ns.UTCTime(self.year, self.month, 1, 12, 0)) .. " " .. self.year)
        local first = ns.Weekday(self.year, self.month, 1)
        local count = ns.DaysInMonth(self.year, self.month)
        local beforeToday = self.year < today.year or (self.year == today.year and self.month <= today.month)
        self.prev:SetEnabled(not beforeToday)
        for i, button in ipairs(self.days) do
            local day = i - first + 1
            if day >= 1 and day <= count then
                button.day = day
                button:SetText(day)
                button:Show()
                local past = self.year < today.year or (self.year == today.year and (self.month < today.month or (self.month == today.month and day < today.day)))
                button:SetEnabled(not past)
                button:SetSelected(self.selected and self.selected[1] == self.year and self.selected[2] == self.month and self.selected[3] == day)
                local isToday = self.year == today.year and self.month == today.month and day == today.day
                local border = isToday and C.acid or C.line
                button:SetBackdropBorderColor(border[1], border[2], border[3], 1)
            else
                button:Hide()
            end
        end
    end
end

function UI.PickDate(anchor, year, month, day, onPick)
    if not picker then
        BuildPicker()
    end
    picker.year, picker.month = year, month
    picker.selected = { year, month, day }
    picker.onPick = onPick
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    picker:Fill()
    picker:Show()
    return picker
end

-- Dialogs ----------------------------------------------------------------------------------------------

-- Shows one of SDM's pop-ups in front of the others. The game brings a
-- window forward when it is clicked, not when it is shown: a pop-up opened
-- from a click in another one (Invite on Run scout) would come up underneath
-- it, and so could one that opens by itself over a card clicked earlier. The
-- game raises its own pop-ups the same way as they open.
function UI.Present(frame)
    frame:Show()
    if frame.Raise then
        frame:Raise()
    end
end

-- A small editor window. fields = { { key, label, kind = "text" | "multi" |
-- "number" | "choice" | "check" | "date" | "time", default, options, max,
-- width, height, hint } }. A date is { year, month, day }; a time { hour
-- (0-23), min }. onAccept(values) returns ok, err; it closes on ok.
local dialog

local function BuildDialog()
    local frame = CreateFrame("Frame", "SDMDialog", UIParent, "BackdropTemplate")
    UI.Backdrop(frame, C.bg, C.lineHover)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetPoint("CENTER", 0, 80)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    local icon = UI.Icon(frame, 32, ns.MEDIA .. "Tabard64")
    icon:SetPoint("TOPLEFT", 10, -8)
    frame.title = UI.Text(frame, "GameFontNormalLarge", "white")
    frame.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    local line = UI.Line(frame)
    line:SetPoint("TOPLEFT", 1, -46)
    line:SetPoint("TOPRIGHT", -1, -46)
    frame.error = UI.Text(frame, "GameFontHighlightSmall", "red")
    frame.ok = UI.Button(frame, OKAY or "OK", 100)
    frame.cancel = UI.Button(frame, CANCEL or "Cancel", 100, function()
        frame:Hide()
    end)
    frame.ok:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -4, 12)
    frame.cancel:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 4, 12)
    -- an optional third button on the left (Remove event, Remove sign-up)
    frame.extra = UI.Button(frame, "", 120)
    frame.extra:SetPoint("BOTTOMLEFT", 12, 12)
    frame.extra:Hide()
    frame.error:SetPoint("BOTTOMLEFT", 14, 40)
    frame.error:SetPoint("BOTTOMRIGHT", -14, 40)
    frame.widgets = {}
    frame:SetScript("OnHide", function()
        if picker then
            picker:Hide()
        end
    end)
    tinsert(UISpecialFrames, "SDMDialog")
    return frame
end

local HOURS, MINUTES = {}, {}
for hour = 1, 12 do
    HOURS[hour] = { hour, tostring(hour) }
end
for i, minute in ipairs({ 0, 15, 30, 45 }) do
    MINUTES[i] = { minute, (":%02d"):format(minute) }
end
local HALVES = { { "AM", "AM" }, { "PM", "PM" } }

-- fields: { { key, label, kind, default, ... } } (kinds: text (default),
-- number, multi, choice, check, date, time, segment, custom). onAccept(values)
-- returns false and a message to keep the dialog open. options: { ok = OK
-- text, cancel = Cancel text (false: none), onCancel, extra = { label,
-- onClick, confirm } (a button on the left; confirm: ask first), width }.
function UI.Dialog(title, fields, onAccept, options)
    options = options or {}
    dialog = dialog or BuildDialog()
    for _, widget in ipairs(dialog.widgets) do
        widget:Hide()
    end
    dialog.widgets = {}
    dialog.title:SetText(title)
    dialog.error:SetText("")
    local y, width = -56, options.width or 380
    local getters = {}
    local function Keep(widget)
        table.insert(dialog.widgets, widget)
        return widget
    end
    for _, field in ipairs(fields) do
        local label = Keep(UI.Text(dialog, "GameFontHighlightSmall", "muted"))
        label:SetPoint("TOPLEFT", 16, y)
        label:SetText(field.label)
        y = y - 16
        local widget
        if field.kind == "multi" then
            widget = UI.MultiInput(dialog, field.width or 350, field.height or 90, field.max)
            widget.box:SetText(field.default or "")
            getters[field.key] = function()
                return widget.box:GetText()
            end
            widget:SetPoint("TOPLEFT", 16, y)
            y = y - (field.height or 90) - 8
        elseif field.kind == "segment" then
            -- one of a few big buttons: options = { { value, label, note } }
            local value = field.default
            widget = UI.Segment(dialog, field.options, function()
                return value
            end, function(v)
                value = v
            end, field.width or 340)
            getters[field.key] = function()
                return value
            end
            widget:SetPoint("TOPLEFT", 16, y)
            y = y - (widget:GetHeight() + 8)
        elseif field.kind == "custom" then
            -- build(parent) returns a frame (with its height set); get() its value
            widget = field.build(dialog)
            getters[field.key] = field.get or function() end
            widget:SetPoint("TOPLEFT", 16, y)
            y = y - (field.height or widget:GetHeight()) - 8
        elseif field.kind == "choice" or field.kind == "cycle" then
            local value = field.default
            widget = UI.Choice(dialog, field.width or 160, field.options, function()
                return value
            end, function(v)
                value = v
            end)
            getters[field.key] = function()
                return value
            end
            widget:SetPoint("TOPLEFT", 16, y)
            y = y - 30
        elseif field.kind == "check" then
            local value = field.default and true or false
            widget = UI.Check(dialog, field.text or "", function()
                return value
            end, function(v)
                value = v
            end)
            getters[field.key] = function()
                return value
            end
            widget:SetPoint("TOPLEFT", 12, y + 2)
            y = y - 28
        elseif field.kind == "date" then
            local value = field.default
            widget = UI.FlatButton(dialog, "", field.width or 170, 22)
            local function Show()
                widget:SetText(ns.FormatDay(ns.MakeTime(value[1], value[2], value[3], 12, 0)) .. " " .. value[1])
            end
            Show()
            widget:SetScript("OnClick", function(self)
                UI.PickDate(self, value[1], value[2], value[3], function(yy, mm, dd)
                    value = { yy, mm, dd }
                    Show()
                end)
            end)
            getters[field.key] = function()
                return value
            end
            widget:SetPoint("TOPLEFT", 16, y)
            y = y - 30
        elseif field.kind == "time" then
            local hour24, minute = field.default[1], field.default[2]
            local hour12, half = hour24 % 12 == 0 and 12 or hour24 % 12, hour24 < 12 and "AM" or "PM"
            local minuteOptions = MINUTES
            if minute % 15 ~= 0 then
                -- Preserve an existing start time outside the usual quarter hours.
                minuteOptions = { unpack(MINUTES) }
                table.insert(minuteOptions, math.floor(minute / 15) + 2, { minute, (":%02d"):format(minute) })
            end
            widget = UI.Choice(dialog, 64, HOURS, function()
                return hour12
            end, function(v)
                hour12 = v
            end)
            local minutes = Keep(UI.Choice(dialog, 70, minuteOptions, function()
                return minute
            end, function(v)
                minute = v
            end))
            local halves = Keep(UI.Choice(dialog, 64, HALVES, function()
                return half
            end, function(v)
                half = v
            end))
            widget:SetPoint("TOPLEFT", 16, y)
            minutes:SetPoint("LEFT", widget, "RIGHT", 4, 0)
            halves:SetPoint("LEFT", minutes, "RIGHT", 4, 0)
            getters[field.key] = function()
                local hour = hour12 % 12 + (half == "PM" and 12 or 0)
                return { hour, minute }
            end
            y = y - 30
        else
            widget = UI.Input(dialog, field.width or 220, field.max)
            widget:SetText(field.default and tostring(field.default) or "")
            if field.kind == "number" then
                getters[field.key] = function()
                    return tonumber(widget:GetText())
                end
            else
                getters[field.key] = function()
                    return widget:GetText()
                end
            end
            widget:SetPoint("TOPLEFT", 22, y)
            y = y - 30
        end
        if field.hint then
            local hint = Keep(UI.Text(dialog, "GameFontHighlightSmall", "dim"))
            hint:SetPoint("TOPLEFT", 16 + (field.hintX or ((field.width or 220) + 20)), y + 24)
            hint:SetText(field.hint)
        end
        Keep(widget)
    end
    dialog:SetSize(width + 10, -y + 70)
    dialog.ok:SetText(options.ok or OKAY or "OK")
    dialog.cancel:SetText(options.cancel or CANCEL or "Cancel")
    dialog.cancel:SetShown(options.cancel ~= false)
    dialog.cancel:SetScript("OnClick", function()
        dialog:Hide()
        if options.onCancel then
            options.onCancel()
        end
    end)
    dialog.ok:ClearAllPoints()
    if options.cancel == false then
        dialog.ok:SetPoint("BOTTOMRIGHT", -12, 12)
    else
        dialog.ok:SetPoint("BOTTOMRIGHT", dialog, "BOTTOM", -4, 12)
    end
    local extra = options.extra
    dialog.extra:SetShown(extra ~= nil)
    if extra then
        dialog.extra:SetText(extra.label)
        dialog.extra:SetWidth(extra.width or 120)
        -- with a third button the pair moves right to make room
        dialog.ok:ClearAllPoints()
        dialog.ok:SetPoint("BOTTOMRIGHT", dialog, "BOTTOMRIGHT", -116, 12)
        dialog.cancel:ClearAllPoints()
        dialog.cancel:SetPoint("BOTTOMRIGHT", -12, 12)
        dialog.cancel:SetWidth(96)
        dialog.ok:SetWidth(96)
        dialog:SetWidth(math.max(width + 10, 360))
        dialog.extra:SetScript("OnClick", function()
            if extra.confirm then
                local again = extra
                UI.Dialog(extra.confirm, {}, function()
                    return again.onClick()
                end, { ok = extra.label, onCancel = options.onCancel })
            else
                local ok, err = extra.onClick()
                if ok == false then
                    dialog.error:SetText(err or "Something's not right.")
                else
                    dialog:Hide()
                end
            end
        end)
    else
        dialog.ok:SetWidth(100)
        dialog.cancel:SetWidth(100)
        dialog.cancel:ClearAllPoints()
        dialog.cancel:SetPoint("BOTTOMLEFT", dialog, "BOTTOM", 4, 12)
    end
    dialog.ok:SetScript("OnClick", function()
        local values = {}
        for key, get in pairs(getters) do
            values[key] = get()
        end
        local ok, err = onAccept(values)
        if ok == false then
            dialog.error:SetText(err or "Something's not right.")
        else
            dialog:Hide()
        end
    end)
    UI.Present(dialog)
    return dialog
end

function UI.Confirm(text, onYes, yesText)
    return UI.Dialog(text, {}, function()
        onYes()
        return true
    end, { ok = yesText })
end

function UI.DialogShown()
    return dialog ~= nil and dialog:IsShown()
end

-- A row of big toggle buttons, one of them picked: options = { { value,
-- label, note } } (note: small grey text under the label).
function UI.Segment(parent, options, get, set, width)
    local holder = CreateFrame("Frame", nil, parent)
    local count = #options
    local gap = 6
    local each = math.floor(((width or 340) - gap * (count - 1)) / count)
    local tall = false
    for _, option in ipairs(options) do
        tall = tall or option[3] ~= nil
    end
    local height = tall and 38 or 26
    holder:SetSize(width or 340, height)
    holder.buttons = {}
    for i, option in ipairs(options) do
        local button = UI.FlatButton(holder, option[2], each, height)
        button:SetPoint("LEFT", (i - 1) * (each + gap), 0)
        if option[3] then
            button.text:ClearAllPoints()
            button.text:SetPoint("TOP", 0, -6)
            button.note = UI.Text(button, "GameFontHighlightSmall", "dim", "CENTER")
            button.note:SetPoint("BOTTOM", 0, 5)
            button.note:SetText(option[3])
        end
        button.value = option[1]
        button:SetScript("OnClick", function(self)
            set(self.value)
            holder:Refresh()
        end)
        holder.buttons[i] = button
    end
    function holder:Refresh()
        for _, button in ipairs(self.buttons) do
            button:SetSelected(get() == button.value)
        end
    end
    holder:Refresh()
    return holder
end

-- A name box that suggests guild members as you type, like the mail
-- window: the best match is filled in (Tab or Enter takes it), and a list of
-- matches drops down to click. source(text) returns { { guid, label } };
-- onPick(guid, text) after a name is taken (guid nil: no member matched).
function UI.NameBox(parent, width, source, onPick)
    local box = UI.Input(parent, width or 220, 48)
    local list = CreateFrame("Frame", nil, box, "BackdropTemplate")
    UI.Backdrop(list, C.bg, C.lineHover)
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
    list:SetWidth((width or 220) + 12)
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:Hide()
    box.list = list
    box.rows = {}
    box.matches = {}
    box.pick = 1
    -- A click on a suggestion: the game takes the focus from the box before
    -- the row hears of the click (seen in the WoW: Forever client, 2026-12-04:
    -- focus lost, then mouse down, then the click). So the list stays for a
    -- moment after the focus goes, the row acts on the press, and the box
    -- gets the focus back for the next name.
    local function Press(self)
        if self.match and list:IsShown() then
            box:Take(self.match, true)
        end
    end
    for i = 1, 8 do
        local row = UI.FlatButton(list, "", (width or 220) + 4, 18)
        row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 19)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", 8, 0)
        row:SetScript("OnMouseDown", Press)
        row:SetScript("OnClick", Press)
        row:Hide()
        box.rows[i] = row
    end

    function box:ShowMatches()
        for i, row in ipairs(self.rows) do
            local match = self.matches[i]
            row.match = match
            row:SetShown(match ~= nil)
            if match then
                row:SetText(match.label)
                row:SetSelected(i == self.pick)
            end
        end
        list:SetHeight(8 + 19 * math.min(#self.matches, #self.rows))
        list:SetShown(#self.matches > 0 and self:HasFocus())
    end

    function box:Take(match, refocus)
        local text = strtrim(self:GetText() or "")
        match = match or self.matches[self.pick]
        list:Hide()
        self:SetText("")
        self.typed = ""
        self.matches = {}
        for _, row in ipairs(self.rows) do
            row.match = nil
        end
        if match or text ~= "" then
            onPick(match and match.guid, match and match.name or text)
        end
        if refocus and self:IsVisible() then
            self:SetFocus()
        end
    end

    box:SetScript("OnTextChanged", function(self, userInput)
        if not userInput then
            return
        end
        -- what was typed, before the filled-in part
        local before = self.typed or ""
        local text = self:GetText() or ""
        local cursor = self:GetCursorPosition() or #text
        self.typed = text:sub(1, cursor)
        self.matches = self.typed ~= "" and source(self.typed) or {}
        self.pick = 1
        local first = self.matches[1]
        -- The rest of the best match is filled in while typing forward only.
        -- After a Backspace (what is left is the start of what was typed)
        -- nothing is filled in: or the filled-in part would come straight
        -- back, and a mistyped letter could never be taken away (seen in the
        -- WoW: Forever client, 2026-12-04).
        local deleting = before:sub(1, #self.typed) == self.typed
        if not deleting and first and first.name and first.name:lower():sub(1, #self.typed) == self.typed:lower() and #first.name > #self.typed then
            self:SetText(self.typed .. first.name:sub(#self.typed + 1))
            self:SetCursorPosition(#self.typed)
            self:HighlightText(#self.typed, -1)
        end
        self:ShowMatches()
    end)
    box:SetScript("OnTabPressed", function(self)
        self:Take()
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:Take()
    end)
    box:SetScript("OnArrowPressed", function(self, key)
        if #self.matches == 0 then
            return
        end
        if key == "UP" then
            self.pick = self.pick > 1 and self.pick - 1 or #self.matches
        elseif key == "DOWN" then
            self.pick = self.pick < math.min(#self.matches, #self.rows) and self.pick + 1 or 1
        else
            return
        end
        local match = self.matches[self.pick]
        self:SetText(match.name)
        self:HighlightText(#(self.typed or ""), -1)
        self:ShowMatches()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        -- not at once: a click on a suggestion takes the focus first
        C_Timer.After(0.3, function()
            if not self:HasFocus() then
                list:Hide()
            end
        end)
    end)
    box:SetScript("OnEscapePressed", function(self)
        list:Hide()
        self:ClearFocus()
    end)
    return box
end

-- Text to select and copy (Ctrl+C), that typing can't change: a link. How to
-- copy it is its tooltip (UI.COPY_TIP), not a line beside it.
UI.COPY_TIP = "Click, then Ctrl+C to copy."

function UI.CopyBox(parent, width, text)
    local box = UI.Input(parent, width or 220)
    box.fixed = text
    box:SetText(text)
    box:SetCursorPosition(0)
    box:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(UI.COPY_TIP, 0.72, 0.91, 0.36)
        GameTooltip:Show()
    end)
    box:SetScript("OnLeave", GameTooltip_Hide)
    box:SetScript("OnTextChanged", function(self)
        if self:GetText() ~= self.fixed then
            self:SetText(self.fixed)
            self:HighlightText()
        end
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self:HighlightText()
    end)
    box:SetScript("OnMouseUp", function(self)
        self:HighlightText()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:HighlightText(0, 0)
        self:SetCursorPosition(0)
    end)
    box:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    function box:SetFixed(value)
        self.fixed = value
        self:SetText(value)
        self:SetCursorPosition(0)
    end
    return box
end

-- A tab's title, in the site's heading style.
function UI.Header(parent, text)
    local header = UI.Text(parent, "GameFontNormalLarge", "white")
    header:SetText(text)
    return header
end

-- A small uppercase label in acid, like the site's "eyebrow" labels.
function UI.Eyebrow(parent, text)
    local label = UI.Text(parent, "GameFontNormalSmall", "acid")
    label:SetText(text:upper())
    return label
end

-- Sortable column headers: columns = { { key, label, x, w, justify } }.
-- sort = { key, desc }; onSort(key) after a click.
function UI.ColumnHeaders(parent, columns, sort, onSort)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(18)
    holder.buttons = {}
    for _, column in ipairs(columns) do
        local button = CreateFrame("Button", nil, holder)
        button:SetSize(column.w, 18)
        button:SetPoint("LEFT", column.x, 0)
        local text = UI.Text(button, "GameFontHighlightSmall", "muted", column.justify)
        text:SetAllPoints()
        button.text = text
        button.column = column
        if column.key then
            button:SetScript("OnClick", function()
                onSort(column.key)
            end)
            button:SetScript("OnEnter", function()
                text:SetTextColor(C.acid[1], C.acid[2], C.acid[3])
            end)
            button:SetScript("OnLeave", function()
                holder:Refresh()
            end)
        end
        holder.buttons[#holder.buttons + 1] = button
    end
    function holder:Refresh()
        for _, button in ipairs(self.buttons) do
            local column = button.column
            local active = column.key and column.key == sort.key
            local arrow = active and (sort.desc and " v" or " ^") or ""
            button.text:SetText(column.label .. arrow)
            local color = active and C.acid or C.muted
            button.text:SetTextColor(color[1], color[2], color[3])
        end
    end
    holder:Refresh()
    return holder
end
