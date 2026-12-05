-- Blocked.lua: when the game stops a protected action and names SDM.
--
-- The game then shows its own window ("SDM has been blocked from an action
-- only available to the Blizzard UI"). That window says neither which action
-- was stopped nor what led to it. SDM keeps both: the action's name, and the
-- lines of the game's own code that were running (the call stack), for
-- /sdm blocked. With those the cause can be found and fixed.
--
-- Two actions are SDM's own to ask for: a guild invite and a public note.
-- Where the game refuses those to addons, SDM remembers it and stops asking
-- (the invite becomes a line to type; the note is edited in the guild window).
local ADDON_NAME, ns = ...
local Lib = LibGuildSync

local Blocked = { said = {} }
ns.Blocked = Blocked

local KEEP = 6       -- reports kept, newest first (also between sessions)
local STACK = 1800   -- characters of call stack kept with each
local QUIET = 30     -- seconds before the same action is announced again

local function Build()
    if type(GetBuildInfo) == "function" then
        local ok, version, build = pcall(GetBuildInfo)
        if ok and version then
            return tostring(version), tostring(build or "?")
        end
    end
    return "?", "?"
end

local function Reports()
    local state = ns.state
    if not state then
        return {}
    end
    if type(state.blocked) ~= "table" then
        state.blocked = {}
    end
    return state.blocked
end

-- What the game has refused SDM's own calls: { build, invite, note }. A new
-- game build gets a fresh try.
local function RefusedTable()
    local state = ns.state
    if not state then
        return {}
    end
    local _, build = Build()
    if type(state.refused) ~= "table" or state.refused.build ~= build then
        state.refused = { build = build }
    end
    return state.refused
end

function Blocked.Refused(what)
    return RefusedTable()[what] == true
end

-- Runs one of SDM's own protected calls ("invite", "note"). True when the
-- game took it; false when it raised or the game refused it (then it is
-- remembered, see Refused).
function Blocked.During(what, fn, ...)
    local before = Blocked.own
    Blocked.own, Blocked.refusedNow = what, nil
    local ok = pcall(fn, ...)
    local refused = Blocked.refusedNow
    Blocked.own, Blocked.refusedNow = before, nil
    return ok and not refused, refused == true
end

local function Stack()
    if type(debugstack) ~= "function" then
        return ""
    end
    local ok, text = pcall(debugstack, 3, 30, 10)
    if not ok or type(text) ~= "string" then
        return ""
    end
    text = text:gsub("Interface[/\\]AddOns[/\\]", ""):gsub("%s+$", "")
    return text:sub(1, STACK)
end

-- What carries an addon's mark right now, as far as SDM can see. The game
-- stops a protected action when something the action ran through carries
-- one; this is the list to find it in:
--   * the game's own global variables that carry SDM's mark (not SDM's own);
--   * the marked fields of whatever is under the mouse and its parents (a
--     click that was just stopped went through those), with who marked them;
--   * what was targeted, and whether in a group or in combat.
local MARKS = 700 -- characters kept

local function Marked()
    if type(issecurevariable) ~= "function" then
        return ""
    end
    local parts = {}
    local names = {}
    for key in pairs(_G) do
        if type(key) == "string" and key:sub(1, 3) ~= "SDM" and key ~= "SLASH_SDM1" and key ~= "GuildWindowAddonPanels" then
            local _, by = issecurevariable(key)
            if by == ADDON_NAME then
                names[#names + 1] = key
            end
        end
    end
    table.sort(names)
    if #names > 0 then
        parts[#parts + 1] = "globals: " .. table.concat(names, " ", 1, math.min(#names, 14)) .. (#names > 14 and (" +" .. (#names - 14)) or "")
    end
    local foci = {}
    if type(GetMouseFoci) == "function" then
        foci = GetMouseFoci() or {}
    elseif type(GetMouseFocus) == "function" then
        foci = { GetMouseFocus() }
    end
    for i = 1, math.min(#foci, 2) do
        local frame, depth = foci[i], 0
        while type(frame) == "table" and depth < 4 do
            local marks = {}
            for key in pairs(frame) do
                if type(key) == "string" then
                    local _, by = issecurevariable(frame, key)
                    if by then
                        marks[#marks + 1] = key .. (by ~= ADDON_NAME and ("(" .. tostring(by) .. ")") or "")
                    end
                end
            end
            local name = frame.GetDebugName and frame:GetDebugName() or "?"
            if #marks > 0 then
                table.sort(marks)
                parts[#parts + 1] = ("%s: %s%s"):format(tostring(name), table.concat(marks, " ", 1, math.min(#marks, 10)), #marks > 10 and (" +" .. (#marks - 10)) or "")
            elseif depth == 0 then
                parts[#parts + 1] = tostring(name) .. ": no marked fields"
            end
            frame = frame.GetParent and frame:GetParent()
            depth = depth + 1
        end
    end
    local target = "no target"
    if type(UnitExists) == "function" and Lib.Plain(UnitExists("target")) then
        target = Lib.Plain(UnitIsUnit("target", "player")) and "self targeted" or (Lib.Plain(UnitIsPlayer("target")) and "a player targeted" or "an NPC targeted")
    end
    parts[#parts + 1] = target .. ((type(IsInGroup) == "function" and Lib.Plain(IsInGroup())) and ", in a group" or "")
    return table.concat(parts, "; "):sub(1, MARKS)
end

function Blocked.Record(event, addon, action)
    addon, action = Lib.Plain(addon), Lib.Plain(action)
    -- SDM, or the sync library it ships with
    if addon ~= ADDON_NAME and addon ~= "LibGuildSync" then
        return
    end
    action = type(action) == "string" and action ~= "" and action or "an action"
    local own = Blocked.own
    local reports = Reports()
    table.insert(reports, 1, {
        t = type(time) == "function" and time() or 0,
        e = event == "ADDON_ACTION_BLOCKED" and "blocked" or "forbidden",
        a = ns.Clip and ns.Clip(action, 80) or action,
        s = Stack(),
        v = ns.VERSION,
        lib = addon ~= ADDON_NAME and addon or nil,
        own = own,
        c = type(InCombatLockdown) == "function" and InCombatLockdown() and true or nil,
    })
    while #reports > KEEP do
        table.remove(reports)
    end
    if own then
        -- SDM asked for this itself: the caller says what to do instead
        Blocked.refusedNow = true
        RefusedTable()[own] = true
        return
    end
    local now = type(GetTime) == "function" and GetTime() or 0
    if Blocked.said[action] and now - Blocked.said[action] < QUIET then
        return
    end
    Blocked.said[action] = now
    -- what was marked at that moment (a look through the game's globals: not
    -- done for every repeat)
    local ok, marks = pcall(Marked)
    reports[1].m = ok and marks ~= "" and marks or nil
    ns.Print("The game stopped %s and named " .. addon .. ". Type |cffffffff/reload|r to clear it for now, then |cffffffff/sdm blocked|r: it shows what led to it, to report on the guild Discord or to an officer.", action)
end

local function When(t)
    if type(date) == "function" and (t or 0) > 0 then
        local ok, text = pcall(date, "%d %b %H:%M", t)
        if ok and text then
            return text
        end
    end
    return "?"
end

-- Everything kept, as text to copy.
function Blocked.Text()
    local version, build = Build()
    local lines = { ("SDM %s, game %s (%s)"):format(tostring(ns.VERSION), version, build) }
    for i, report in ipairs(Reports()) do
        lines[#lines + 1] = ""
        lines[#lines + 1] = ("%d. %s %s, %s, SDM %s%s%s"):format(i, tostring(report.a), report.e == "blocked" and "blocked" or "refused", When(report.t),
            tostring(report.v or "?"), report.c and ", in combat" or "", (report.own and (", SDM's own " .. report.own) or "") .. (report.lib and (", named " .. report.lib) or ""))
        lines[#lines + 1] = (report.s and report.s ~= "") and report.s or "(the game gave no call stack)"
        if report.m then
            lines[#lines + 1] = "marked: " .. report.m
        end
    end
    return table.concat(lines, "\n")
end

-- /sdm blocked
function Blocked.Show()
    local reports = Reports()
    if #reports == 0 then
        ns.Print("The game hasn't stopped anything and named SDM.")
        return
    end
    ns.Print("%d stopped action%s kept; the newest: %s (%s).", #reports, #reports == 1 and "" or "s", tostring(reports[1].a), When(reports[1].t))
    local UI = ns.UI
    if not (UI and UI.Dialog) then
        return
    end
    return UI.Dialog("Actions the game stopped", {
        { key = "text", label = "Click in the box, press Ctrl+A then Ctrl+C, and paste it on the guild Discord or to an officer:", kind = "multi", width = 500, height = 220, default = Blocked.Text() },
    }, function()
        return true
    end, {
        ok = CLOSE or "Close", cancel = false, width = 530,
        extra = { label = "Forget these", width = 120, onClick = function()
            ns.state.blocked = {}
            return true
        end },
    })
end

-- /sdm blocked forget
function Blocked.Forget()
    if ns.state then
        ns.state.blocked = {}
        ns.state.refused = nil
    end
    ns.Print("Forgotten. SDM will ask the game for invites and notes again.")
end

-- A line only the player may send (a guild invite): shown to copy and type,
-- never put in the chat box for them (a line an addon writes there is refused
-- the same way).
function Blocked.OfferLine(line, title, why)
    ns.Print("%s Type it yourself: |cffffffff%s|r", why or "The game only takes this typed by hand.", line)
    local UI = ns.UI
    if not (UI and UI.Dialog and UI.CopyBox) then
        return
    end
    return UI.Dialog(title or "Type this yourself", {
        {
            key = "line", label = "Click the line, press Ctrl+C, close this, then press Enter and Ctrl+V:", kind = "custom", height = 24,
            build = function(parent)
                local box = UI.CopyBox(parent, 340, line)
                Blocked.box = box
                return box
            end,
        },
    }, function()
        return true
    end, { ok = CLOSE or "Close", cancel = false })
end

local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_FORBIDDEN")
pcall(frame.RegisterEvent, frame, "ADDON_ACTION_BLOCKED")
frame:SetScript("OnEvent", function(_, event, addon, action)
    pcall(Blocked.Record, event, addon, action)
end)
