-- UI/TabPolls.lua: the Polls tab. On the left the polls, open ones first; on
-- the right the picked poll: its question, its answers as bars to click (a
-- click votes, a second click takes the vote back), how it stands, and for
-- officers New poll, Close now, Remove and the two guild chat buttons.
local _, ns = ...
local UI = ns.UI
local C = ns.COLORS
local Polls

local LIST_WIDTH = 270
local ROW_HEIGHT, ROW_GAP = 28, 3
local DAYS_LABEL = { [1] = "1 day", [3] = "3 days", [7] = "1 week", [14] = "2 weeks" }

local wanted -- a poll to pick the next time the tab is drawn (UI.ShowPoll)

-- New poll (officers) -----------------------------------------------------------------------------

local function NewPollDialog(panel)
    local inputs = {}
    local function BuildAnswers(parent)
        local frame = CreateFrame("Frame", nil, parent)
        frame:SetSize(350, Polls.MAX_OPTIONS * 26)
        for i = 1, Polls.MAX_OPTIONS do
            local number = UI.Text(frame, "GameFontHighlightSmall", "muted", "RIGHT")
            number:SetPoint("TOPLEFT", 0, -(i - 1) * 26 - 4)
            number:SetWidth(12)
            number:SetText(i)
            local input = UI.Input(frame, 322, Polls.OPTION_MAX)
            input:SetPoint("TOPLEFT", 22, -(i - 1) * 26)
            -- Tab goes down the answers
            input:SetScript("OnTabPressed", function()
                local nextInput = inputs[i % Polls.MAX_OPTIONS + 1]
                if nextInput then
                    nextInput:SetFocus()
                end
            end)
            inputs[i] = input
        end
        return frame
    end
    local days = {}
    for i, n in ipairs(Polls.DAYS) do
        days[i] = { n, DAYS_LABEL[n] or (n .. " days") }
    end
    panel.dialogInputs = inputs
    UI.Dialog("New poll", {
        { key = "question", label = "Question", width = 344, max = Polls.QUESTION_MAX },
        {
            key = "answers", label = ("Answers (%d to %d; leave the rest empty)"):format(Polls.MIN_OPTIONS, Polls.MAX_OPTIONS),
            kind = "custom", build = BuildAnswers, height = Polls.MAX_OPTIONS * 26,
            get = function()
                local list = {}
                for i, input in ipairs(inputs) do
                    list[i] = input:GetText()
                end
                return list
            end,
        },
        { key = "multi", label = "Each member picks", kind = "choice", width = 200, default = 0, options = { { 0, "One answer" }, { 1, "As many as they like" } } },
        { key = "days", label = "Open for", kind = "choice", width = 200, default = Polls.DEFAULT_DAYS, options = days },
        { key = "secret", label = "Who voted for what", kind = "choice", width = 200, default = 0, options = { { 0, "Shown to everyone" }, { 1, "Hidden: totals only" } } },
    }, function(values)
        local ok, result = Polls.Create(values.question, values.answers, { multi = values.multi == 1, days = values.days, secret = values.secret == 1 })
        if not ok then
            return false, result
        end
        panel.selected = result
        UI.Refresh()
        return true
    end, { ok = "Post poll", width = 390 })
end

-- The picked poll -----------------------------------------------------------------------------------

-- Who picked an answer, on hover (unless the poll shows totals only).
local function AnswerTooltip(row)
    local view, index = row.view, row.index
    if not view then
        return
    end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(view.options[index], 1, 1, 1, 1, true)
    local voters = view.voters[index] or {}
    if view.secret then
        GameTooltip:AddLine("Totals only: nobody is shown who voted for what.", 0.63, 0.65, 0.6, true)
    elseif #voters == 0 then
        GameTooltip:AddLine("Nobody yet.", 0.63, 0.65, 0.6)
    else
        for i, guid in ipairs(voters) do
            if i > 20 then
                GameTooltip:AddLine(("and %d more"):format(#voters - 20), 0.63, 0.65, 0.6)
                break
            end
            local color = ns.ClassColor(ns.ClassOf(guid))
            GameTooltip:AddLine(ns.NameOf(guid), color[1], color[2], color[3])
        end
    end
    if view.open then
        GameTooltip:AddLine(Polls.Has(view.mine, index) and "Click to take your vote back." or "Click to vote for it.", 0.72, 0.91, 0.36)
    end
    GameTooltip:Show()
end

local function AnswerRow(parent, index, panel)
    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetHeight(ROW_HEIGHT)
    UI.Backdrop(row, C.bg, C.line)
    row.index = index
    -- the bar, and on it (so they stay above it) the answer and its votes
    local bar = CreateFrame("StatusBar", nil, row)
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(UI.WHITE)
    bar:SetMinMaxValues(0, 1)
    row.bar = bar
    row.label = UI.Text(bar, "GameFontHighlight")
    row.label:SetPoint("LEFT", 10, 0)
    row.label:SetPoint("RIGHT", -96, 0)
    row.label:SetWordWrap(false)
    row.count = UI.Text(bar, "GameFontHighlightSmall", "white", "RIGHT")
    row.count:SetPoint("RIGHT", -10, 0)
    row.count:SetWidth(84)
    row:SetScript("OnEnter", function(self)
        if self.view and self.view.open then
            self:SetBackdropBorderColor(C.acid[1], C.acid[2], C.acid[3], 1)
        end
        AnswerTooltip(self)
    end)
    row:SetScript("OnLeave", function(self)
        local border = self.picked and C.acid or C.line
        self:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self)
        local view = self.view
        if not view or not view.open then
            return
        end
        local ok, err = Polls.Pick(view.key, self.index)
        if not ok and err then
            ns.Print(err)
        end
        UI.Refresh()
        if self.IsMouseOver and self:IsMouseOver() then
            AnswerTooltip(self)
        end
    end)
    return row
end

local function ShowPoll(panel, view)
    local d = panel.detail
    d:SetShown(view ~= nil)
    if not view then
        return
    end
    local now = LibGuildSync.Now()
    local officer = ns.IsOfficer()
    local mine = view.author == ns.MyGUID()
    d.question:SetText(view.q)
    if view.open then
        d.meta:SetText(("%s · %s · closes in %s (%s)"):format(ns.ColoredName(view.author), ns.When(view.t), Polls.Span(view.closeAt - now), ns.When(view.closeAt)))
    else
        local by = view.closedBy and (" by " .. ns.NameOf(view.closedBy)) or ""
        d.meta:SetText(("%s · %s · %s"):format(ns.ColoredName(view.author), ns.When(view.t), ns.Paint("gold", ("closed %s%s"):format(ns.When(view.closeAt), by))))
    end
    local rule
    if not view.open then
        rule = "This poll is closed."
    elseif view.multi then
        rule = "Pick as many as you like. Click an answer again to take it back."
    else
        rule = "Pick one. Click it again to take your vote back."
    end
    d.rule:SetText(rule .. (view.secret and " Totals only: nobody is shown who voted for what." or " Hover an answer to see who picked it."))

    local most = 0
    for index in ipairs(view.options) do
        most = math.max(most, view.counts[index])
    end
    for index, row in ipairs(d.rows) do
        local option = view.options[index]
        row:SetShown(option ~= nil)
        if option then
            local count = view.counts[index]
            local share = view.total > 0 and count / view.total or 0
            local picked = Polls.Has(view.mine, index)
            row.view, row.picked, row.share = view, picked, share
            row.label:SetText((picked and (UI.READY .. " ") or "") .. (picked and ns.Paint("acid", option) or option))
            row.count:SetText(("%d · %d%%"):format(count, math.floor(share * 100 + 0.5)))
            row.bar:SetValue(share)
            local color = picked and C.acid or (count > 0 and count == most and C.gold or C.lineHover)
            row.bar:SetStatusBarColor(color[1], color[2], color[3], picked and 0.32 or 0.45)
            local border = picked and C.acid or C.line
            row:SetBackdropBorderColor(border[1], border[2], border[3], 1)
        else
            row.view = nil
        end
    end
    local last = d.rows[#view.options]
    d.total:ClearAllPoints()
    d.total:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 2, -10)
    d.total:SetPoint("RIGHT", d, "RIGHT", -12, 0)
    local parts = { ("%d voted"):format(view.total) }
    if view.whispered > 0 then
        parts[#parts + 1] = ("%d by whisper"):format(view.whispered)
    end
    parts[#parts + 1] = ("%d members have polls (SDM 0.5.6 or newer)"):format(Polls.Reach())
    local total = table.concat(parts, " · ")
    if view.mine > 0 then
        total = total .. "\n" .. ns.Paint("acid", "Your vote: " .. Polls.AnswerText(view, view.mine))
    elseif view.open then
        total = total .. "\n" .. ns.Paint("gold", "You haven't voted yet.")
    end
    d.total:SetText(total)

    d.announce:SetShown(mine and view.open)
    d.results:SetShown(officer and view.total > 0)
    d.close:SetShown(officer and view.open)
    d.remove:SetShown(officer)
    -- the buttons sit left to right, whichever are shown
    local x = 10
    for _, button in ipairs({ d.announce, d.results, d.close, d.remove }) do
        if button:IsShown() then
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", x, 10)
            x = x + button.width + 6
        end
    end
end

local function Build(panel)
    Polls = ns.Polls

    local header = UI.Header(panel, "Polls")
    header:SetPoint("TOPLEFT", 4, -2)
    local hint = UI.Text(panel, "GameFontHighlightSmall", "grey")
    hint:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    hint:SetText("The officers ask, the guild answers. One vote each: your alts count as you.")
    panel.new = UI.Button(panel, "New poll", 100, function()
        NewPollDialog(panel)
    end)
    panel.new:SetPoint("TOPRIGHT", -4, 0)

    panel.list = UI.List(panel, 40, function(row)
        row.title = UI.Text(row, "GameFontHighlight")
        row.title:SetPoint("TOPLEFT", 8, -5)
        row.title:SetPoint("RIGHT", -44, 0)
        row.title:SetWordWrap(false)
        row.meta = UI.Text(row, "GameFontHighlightSmall", "grey")
        row.meta:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
        row.meta:SetPoint("RIGHT", -44, 0)
        row.meta:SetWordWrap(false)
        row.flag = UI.Text(row, "GameFontNormalSmall", "acid", "RIGHT")
        row.flag:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function(self)
            panel.selected = self.item.key
            UI.Refresh()
        end)
    end, function(row, view)
        local now = LibGuildSync.Now()
        row.title:SetText(view.open and view.q or ns.Paint("muted", view.q))
        if view.open then
            row.meta:SetText(("%d voted · closes in %s"):format(view.total, Polls.Span(view.closeAt - now)))
            row.flag:SetText(view.mine == 0 and "VOTE" or UI.READY)
        else
            row.meta:SetText(("Closed · %d voted"):format(view.total))
            row.flag:SetText("")
        end
        UI.Shade(row, panel.selected == view.key)
    end)
    panel.list:SetPoint("TOPLEFT", 0, -44)
    panel.list:SetPoint("BOTTOMLEFT", 0, 0)
    panel.list:SetWidth(LIST_WIDTH)

    local d = UI.Panel(panel)
    d:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 8, 0)
    d:SetPoint("BOTTOMRIGHT", 0, 0)
    panel.detail = d
    d.question = UI.Text(d, "GameFontNormalLarge", "white")
    d.question:SetPoint("TOPLEFT", 12, -12)
    d.question:SetPoint("RIGHT", -12, 0)
    d.question:SetWordWrap(true)
    d.question:SetSpacing(2)
    d.meta = UI.Text(d, "GameFontHighlightSmall", "muted")
    d.meta:SetPoint("TOPLEFT", d.question, "BOTTOMLEFT", 0, -6)
    d.meta:SetPoint("RIGHT", -12, 0)
    d.meta:SetWordWrap(true)
    d.rule = UI.Text(d, "GameFontHighlightSmall", "grey")
    d.rule:SetPoint("TOPLEFT", d.meta, "BOTTOMLEFT", 0, -4)
    d.rule:SetPoint("RIGHT", -12, 0)
    d.rule:SetWordWrap(true)
    d.rows = {}
    for index = 1, Polls.MAX_OPTIONS do
        local row = AnswerRow(d, index, panel)
        if index == 1 then
            row:SetPoint("TOPLEFT", d.rule, "BOTTOMLEFT", -2, -10)
        else
            row:SetPoint("TOPLEFT", d.rows[index - 1], "BOTTOMLEFT", 0, -ROW_GAP)
        end
        row:SetPoint("RIGHT", d, "RIGHT", -10, 0)
        d.rows[index] = row
    end
    d.total = UI.Text(d, "GameFontHighlightSmall", "white")
    d.total:SetWordWrap(true)
    d.total:SetSpacing(3)

    local function Act(button, width, onClick)
        local made = UI.Button(d, button, width, onClick)
        made.width = width
        return made
    end
    -- both say it in guild chat, for the members without SDM: the question and
    -- how to vote by whisper (its author only), and how it stands or ended
    d.announce = Act("Announce in chat", 124, function()
        local view = Polls.Find(panel.selected)
        if not view then
            return
        end
        local lines = Polls.ChatLines(view)
        UI.Confirm(("Say this poll in guild chat? (%d lines)"):format(#lines), function()
            local ok, err = Polls.Announce(view.key)
            if ok then
                ns.Print("Said in guild chat. A vote whispered to you counts while you're online.")
            elseif err then
                ns.Print(err)
            end
        end, "Say it")
    end)
    d.results = Act("Results in chat", 112, function()
        local view = Polls.Find(panel.selected)
        if not view then
            return
        end
        UI.Confirm(view.open and "Say how it stands in guild chat?" or "Say the results in guild chat?", function()
            local ok, err = Polls.AnnounceResults(view.key)
            if not ok and err then
                ns.Print(err)
            end
        end, "Say it")
    end)
    d.close = Act("Close now", 84, function()
        local key = panel.selected
        UI.Confirm("Close this poll now? Its results stay.", function()
            local ok, err = Polls.Close(key)
            if not ok and err then
                ns.Print(err)
            end
            UI.Refresh()
        end, "Close poll")
    end)
    d.remove = Act("Remove", 72, function()
        local key = panel.selected
        UI.Confirm("Remove this poll and its votes?", function()
            local ok, err = Polls.Remove(key)
            if not ok and err then
                ns.Print(err)
            end
            panel.selected = nil
            UI.Refresh()
        end, "Remove")
    end)
end

local function Refresh(panel)
    local officer = ns.IsOfficer()
    local list = Polls.All()
    panel.new:SetShown(officer)
    panel.list.emptyMessage = officer and "No polls right now. New poll asks the guild something." or "No polls right now. When the officers ask something, it shows up here."
    if wanted then
        panel.selected, wanted = wanted, nil
    end
    local picked
    for _, view in ipairs(list) do
        if view.key == panel.selected then
            picked = view
        end
    end
    if not picked then
        -- the first one still waiting for our vote, else the first
        for _, view in ipairs(list) do
            if view.open and view.mine == 0 then
                picked = view
                break
            end
        end
        picked = picked or list[1]
        panel.selected = picked and picked.key or nil
    end
    panel.list:SetItems(list, true)
    ShowPoll(panel, picked)
end

-- Opens the Polls tab on one poll (a click in Guild News, on its link in
-- chat, or on a new poll's card).
function UI.ShowPoll(key)
    if not ns.Polls.Find(key) then
        ns.Print("That poll was removed.")
        return false
    end
    wanted = key
    UI.Show("polls")
    return true
end

UI.RegisterTab("polls", "Polls", Build, Refresh, {
    order = 35,
    count = function()
        return #ns.Polls.Waiting()
    end,
})
