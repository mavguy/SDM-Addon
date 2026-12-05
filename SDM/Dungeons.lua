-- Dungeons.lua: which boss ends which dungeon or raid.
--
-- Guild News says when a member clears a dungeon or raid for the first time,
-- not every boss on the way. The game has no "cleared" event, so the clear is
-- the first kill of the boss that ends the place. A wing with its own entrance
-- (Scarlet Monastery, Dire Maul, Blackrock Spire) counts on its own, under
-- the name the game's group finder gives it.
--
-- The names are WoW: Forever's own encounter names (the name a kill reports),
-- taken from OpenMap's instance data for builds 1.60.1.70245 and 70888
-- (github.com/openmap-world/openmap, MIT: see CREDITS.md). Which boss is the
-- last one was picked by hand for the original dungeons and raids: the game's
-- list often goes on after it with rare or extra encounters (Stratholme ends
-- on Stonespine there, Molten Core on "The Molten Core"). For the nine
-- dungeons only Forever has, it is the last boss of the game's list.
--
-- A dungeon or raid that isn't here makes no news: add its line.
local _, ns = ...

local Dungeons = {}
ns.Dungeons = Dungeons

-- { the encounter that ends it, the dungeon or raid, raid }
local ENDS = {
    -- the original dungeons, by level
    { "Bazzalan", "Ragefire Chasm" },
    { "Mutanus the Devourer", "Wailing Caverns" },
    { "Edwin VanCleef", "Deadmines" },
    { "Archmage Arugal", "Shadowfang Keep" },
    { "Aku'mai", "Blackfathom Deeps" },
    { "Bazil Thredd", "Stormwind Stockade" },
    { "Mekgineer Thermaplugg", "Gnomeregan" },
    { "Charlga Razorflank", "Razorfen Kraul" },
    { "Bloodmage Thalnos", "Scarlet Monastery - Graveyard" },
    { "Arcanist Doan", "Scarlet Monastery - Library" },
    { "Herod", "Scarlet Monastery - Armory" },
    { "High Inquisitor Whitemane", "Scarlet Monastery - Cathedral" },
    { "Amnennar the Coldbringer", "Razorfen Downs" },
    { "Archaedas", "Uldaman" },
    { "Chief Ukorz Sandscalp", "Zul'Farrak" },
    { "Princess Theradras", "Maraudon" },
    { "Shade of Eranikus", "Sunken Temple" },
    { "Emperor Dagran Thaurissan", "Blackrock Depths" },
    { "Overlord Wyrmthalak", "Lower Blackrock Spire" },
    { "General Drakkisath", "Upper Blackrock Spire" },
    { "Alzzin the Wildshaper", "Dire Maul - East" },
    { "Prince Tortheldrin", "Dire Maul - West" },
    { "King Gordok", "Dire Maul - North" },
    { "Darkmaster Gandling", "Scholomance" },
    { "Baron Rivendare", "Stratholme" },
    -- the dungeons only Forever has (the last boss of the game's list)
    { "Durgen Dirgehammer", "The Hall of Thanes" },
    { "Bjork", "Ruins of Lordaeron" },
    { "Relic Guardian", "Excavation Site: Wetlands" },
    { "Mana Wraith", "City of Dalaran" },
    { "Min'loth the Serpent", "The Drowned City" },
    { "Overseer Mugg", "Krol'dok Stronghold" },
    { "Blazeroar", "Alcaz Prison" },
    { "Unbound Spirit", "Blackmaw Hold" },
    { "Nanaya", "Shaper's Terrace" },
    -- raids
    { "Onyxia", "Onyxia's Lair", true },
    { "Ragnaros", "Molten Core", true },
    { "Nefarian", "Blackwing Lair", true },
    { "Hakkar", "Zul'Gurub", true },
    { "Ossirian the Unscarred", "Ruins of Ahn'Qiraj", true },
    { "C'thun", "Ahn'Qiraj Temple", true },
}

-- Names are matched whole, whatever their capitals and punctuation ("C'Thun"
-- is "C'thun"), and never in part ("Avatar of Hakkar" is not "Hakkar").
local function Key(name)
    return (tostring(name):lower():gsub("[^%w]", ""))
end

local byBoss = {}
for _, entry in ipairs(ENDS) do
    byBoss[Key(entry[1])] = entry
end

-- The dungeon or raid this encounter ends (and whether it is a raid), or nil.
function Dungeons.ClearOf(encounterName)
    if type(encounterName) ~= "string" or encounterName == "" then
        return nil
    end
    local entry = byBoss[Key(encounterName)]
    if entry then
        return entry[2], entry[3] == true
    end
    return nil
end

-- Every { boss, place, raid }, for the tests.
function Dungeons.All()
    return ENDS
end
