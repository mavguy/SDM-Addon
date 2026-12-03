-- lua5.1 Tests/run.lua [test names...]   (from the repository's root)
--
-- SDM's tests run outside the game on LibGuildSync's test harness
-- (Tests/harness.lua, by Nedyar, MIT): simulated clients in a simulated guild
-- that talk through a simulated server.
LIB_PATH = "LibGuildSync"
ADDON_PATH = "SDM"
ADDON_NAME = "SDM"
local H = dofile("Tests/harness.lua")

-- The harness has no world map: SDM runs without HereBeDragons here, as it
-- would if the library failed to load (map dots off, everything else on).
for i = #H.FILES, 1, -1 do
    if H.FILES[i]:find("HereBeDragons", 1, true) then
        table.remove(H.FILES, i)
    end
end

local names = { ... }
if #names == 0 then
    names = { "sdm" }
end
for _, name in ipairs(names) do
    local chunk = assert(loadfile("Tests/test_" .. name .. ".lua"))
    local ok, err = xpcall(function()
        chunk(H)
    end, debug.traceback)
    if not ok then
        H.failures = H.failures + 1
        print("CRASH in " .. name .. ": " .. tostring(err))
    end
end
print(("\n%d passed, %d failed"):format(H.passes, H.failures))
os.exit(H.failures == 0 and 0 or 1)
