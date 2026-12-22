-- PunchRace.lua. Pure keystroke and scoring rules. Never accumulate a typed string.
local _, ns = ...
local P = ns.Punch
P.MIN_MS, P.MAX_MS, P.MAX_ERRORS = 5000, 25*60*60*1000, 65535

function P.New(day)
    local text, theme = P.Deal(day)
    return { day=day, text=text, theme=theme, pos=0, errors=0 }
end

-- Five characters make one standard word. Round once for display and ranking.
function P.Speed(ms, chars)
    if ms <= 0 then return 0 end
    return math.floor((chars or P.LENGTH) * 120000 / ms + .5) / 10
end

function P.Accuracy(pos, errors)
    if errors == 0 then return 100 end
    return math.floor(100 * pos / (pos + errors) + .5)
end

function P.Printable(c)
    return type(c) == "string" and #c == 1 and c:byte() >= 32 and c:byte() <= 126
end

-- A miss costs time and keeps the cursor on the expected character.
function P.Key(r, c, now)
    if r.ms or r.invalid or not P.Printable(c) then return "ignored" end
    r.start = r.start or now
    local nextPos = r.pos + 1
    if c:lower() ~= r.text:sub(nextPos,nextPos):lower() then
        r.errors = math.min(P.MAX_ERRORS, r.errors + 1)
        return "miss"
    end
    r.pos = nextPos
    if nextPos < #r.text then return "correct" end
    local ms = math.floor((now - r.start) * 1000 + .5)
    if ms < P.MIN_MS or ms > P.MAX_MS then
        r.invalid = true
        return "invalid"
    end
    r.ms = ms
    return "finished"
end
