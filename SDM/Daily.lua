-- Daily.lua: the day as the whole guild counts it, and what each day's games
-- are dealt from.
local _, ns = ...
local Lib = LibGuildSync

local Daily = {}
ns.Daily = Daily

-- The realm's day: the same number for every member, new at the realm's
-- midnight (days since 1 January 1970 on the realm's calendar).
function Daily.Today(now)
    return math.floor(((now or Lib.Now()) + ns.ServerOffset()) / ns.DAY)
end

local FIRST = 20794
local M, A, B, C = 11881376, 9727665, 4190233, 918273
local T = {
    7591577, 8593704, 875777, 2636516, 8305870, 9580862, 11870493, 2158224, 10191624, 11648302,
    5576677, 1059795, 3757631, 9345744, 7537986, 4178497, 4960998, 10901363, 2318223, 3091021,
    6498793, 5013197, 4502114, 8393976, 5731065, 5092318, 8625628, 4878701, 5731188, 7698311,
    255860, 9332420, 10462481, 7732573, 1907876, 7175962, 8881609, 9782266, 11121943, 394076,
    9726040, 5338795, 7428164, 11607031, 1263709, 10444206, 11318336, 5101612, 4149366, 3188139,
}
Daily.FIRST, Daily.COUNT = FIRST, #T

-- A day's deal for the game of that kind (1: five letters). The table is gone
-- through again when it runs out.
function Daily.Deal(kind, day)
    if kind ~= 1 or type(day) ~= "number" then
        return nil
    end
    local i = (day - FIRST) % #T + 1
    local n = ((T[i] - B - i * C) % M) * A % M
    local letters = {}
    for k = 1, 5 do
        letters[k] = string.char(65 + n % 26)
        n = math.floor(n / 26)
    end
    return table.concat(letters)
end
