-- Export.lua: the optional sdmguild.com link. Addons can't reach the
-- internet, so with "Website export" on, the addon writes a snapshot of the
-- guild's SDM data into its saved variables (SDMExport) at logout, as JSON in
-- Base64. The SDM Uploader (a small program on the member's PC, optional)
-- sends it to the website. Nothing here is needed to use the addon.
local _, ns = ...
local Lib = LibGuildSync

local Export = {}
ns.Export = Export

Export.FORMAT = 1

-- JSON ------------------------------------------------------------------------------------------

local ARRAY = {}
local function Array(list)
    return setmetatable(list or {}, ARRAY)
end
Export.Array = Array

local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function EncodeString(text)
    return '"' .. text:gsub('[%c"\\]', function(c)
        return ESCAPES[c] or ("\\u%04x"):format(c:byte())
    end) .. '"'
end

local function Encode(value, out)
    local kind = type(value)
    if kind == "string" then
        out[#out + 1] = EncodeString(value)
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            out[#out + 1] = "null"
        elseif value == math.floor(value) and math.abs(value) < 1e15 then
            out[#out + 1] = ("%d"):format(value)
        else
            out[#out + 1] = ("%.6g"):format(value)
        end
    elseif kind == "boolean" then
        out[#out + 1] = value and "true" or "false"
    elseif kind == "table" then
        if getmetatable(value) == ARRAY or (#value > 0 and next(value, #value) == nil) then
            out[#out + 1] = "["
            for i, item in ipairs(value) do
                if i > 1 then
                    out[#out + 1] = ","
                end
                Encode(item, out)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for key in pairs(value) do
                keys[#keys + 1] = tostring(key)
            end
            table.sort(keys)
            out[#out + 1] = "{"
            for i, key in ipairs(keys) do
                if i > 1 then
                    out[#out + 1] = ","
                end
                out[#out + 1] = EncodeString(key)
                out[#out + 1] = ":"
                local item = value[key]
                if item == nil then
                    item = value[tonumber(key)]
                end
                Encode(item, out)
            end
            out[#out + 1] = "}"
        end
    else
        out[#out + 1] = "null"
    end
end

function Export.JSON(value)
    local out = {}
    Encode(value, out)
    return table.concat(out)
end

local function Plain(text)
    return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"))
end

local function GUIDs(list, field)
    local out = Array()
    for _, item in ipairs(list) do
        out[#out + 1] = field and item[field] or item
    end
    return out
end

-- The snapshot ------------------------------------------------------------------------------------

function Export.Build()
    local members, records = ns.Members(), ns.Records()
    local Profile = ns.Profile
    local data = {
        format = Export.FORMAT,
        generator = "SDM " .. (ns.VERSION or "?"),
        guild = ns.Roster.guildKey or "",
        exportedAt = Lib.Now(),
        exportedBy = ns.playerName or "",
        members = Array(),
        recipeNames = {},
        events = Array(),
        news = Array(),
        board = Array(),
        recruits = Array(),
        recruiters = Array(),
        monkeyCoins = { standings = Array(), entries = Array() },
    }

    local names = data.recipeNames
    for guid, member in pairs(members) do
        local record = records[guid]
        local entry = {
            guid = guid, name = member.n, class = member.c, level = member.l, rank = member.rk, rankIndex = member.ri,
            lastOnlineDays = member.on and 0 or ns.DaysSince(member.lo), main = ns.MainOf(guid), hasAddon = record ~= nil and record.t > 0,
            fresh = ns.Recruit.IsFresh(guid),
            note = Profile.Note(guid),
            joined = ns.Recruit.JoinedAt(guid),
            ageDays = ns.Recruit.AgeDays(guid),
        }
        if record then
            entry.addonVersion = record.av and Lib.VersionString(record.av) or nil
            entry.updated = record.t
            if record.tp then
                entry.talents = { points = Array({ record.tp[1], record.tp[2], record.tp[3] }), trees = Array({ record.tn[1], record.tn[2], record.tn[3] }), spec = Profile.SpecName(record, member.c) }
            end
            entry.itemLevel = record.il and record.il > 0 and record.il or nil
            entry.gear = record.gr and Array({ unpack(record.gr) }) or nil
            entry.professions = Array()
            for _, prof in ipairs(record.pr or {}) do
                local recipes = Array()
                for _, id in ipairs(prof.k or {}) do
                    recipes[#recipes + 1] = id
                    local name = ns.Crafters.RecipeName(id)
                    if name then
                        names[tostring(id)] = name
                    end
                end
                table.insert(entry.professions, { id = prof.sl, name = prof.nm, skill = prof.r, max = prof.m, recipes = recipes })
            end
        end
        table.insert(data.members, entry)
    end
    table.sort(data.members, function(a, b)
        return (a.name or "") < (b.name or "")
    end)

    local roleKeys = { "tank", "healer", "dps" }
    for _, item in ipairs(ns.Events.All()) do
        local gig, lineup = item.gig, ns.Events.Lineup(item)
        local out = {
            key = item.key, title = gig.ti, kind = ns.EVENT_KINDS[gig.kd] or "Other", start = gig.at, creator = item.creator,
            description = gig.d, slots = { tank = gig.T, healer = gig.H, dps = gig.D },
            lineup = { waitlist = {} }, maybe = GUIDs(lineup.maybe, "guid"),
            attendance = GUIDs(gig.ad or {}),
        }
        for role = 1, 3 do
            out.lineup[roleKeys[role]] = GUIDs(lineup.slots[role], "guid")
            out.lineup.waitlist[roleKeys[role]] = GUIDs(lineup.wait[role], "guid")
        end
        table.insert(data.events, out)
    end

    -- officers' posts never leave the game, not even the ones in Guild News
    -- (data.board stays, empty, for the website's format)
    for _, item in ipairs(ns.News.Feed(true)) do
        if item.kind ~= "post" then
            table.insert(data.news, { t = item.t, kind = item.kind, who = item.who, value = item.a, detail = item.s, text = Plain(ns.News.Text(item)) })
        end
    end

    for _, join in pairs(ns.Recruit.Joins()) do
        table.insert(data.recruits, {
            name = join.n, guid = join.g, joined = join.j, inviter = join.inv, inviterGUID = join.ig, where = join.w,
            stillHere = join.g ~= nil and members[join.g] ~= nil, awarded = join.g ~= nil and ns.Coins.HasRecruitAward(join.g),
        })
    end
    for _, stat in ipairs(ns.Recruit.Stats()) do
        table.insert(data.recruiters, { main = stat.main, name = ns.NameOf(stat.main), invited = stat.invited, joined = stat.joined, stayed7 = stat.stayed7, stayed30 = stat.stayed30, thisMonth = stat.month, places = stat.places })
    end

    local ledger = ns.Coins.Build()
    for _, standing in ipairs(ns.Coins.Standings()) do
        table.insert(data.monkeyCoins.standings, { main = standing.main, name = ns.NameOf(standing.main), coins = standing.coins })
    end
    for id, entry in pairs(ledger.entries) do
        if ledger.valid[id] then
            table.insert(data.monkeyCoins.entries, {
                id = id, kind = ({ "recruit", "adjust", "boss", "spend", "reversal" })[entry.k], member = ns.MainOf(entry.m), amount = entry.a,
                t = entry.t, author = entry.au, reason = Plain(ns.Coins.Describe(entry)), voided = ledger.voided[id] ~= nil,
            })
        end
    end
    table.sort(data.monkeyCoins.entries, function(a, b)
        return a.t > b.t
    end)
    return data
end

-- At logout, before the records are packed for saving.
function Export.Write()
    if not ns.settings or not ns.settings.export or not ns.Roster.guildKey then
        return
    end
    local ok, data = pcall(Export.Build)
    if not ok then
        ns.Debug("export failed: %s", tostring(data))
        return
    end
    local json = Export.JSON(data)
    SDMExport = {
        format = Export.FORMAT,
        guild = data.guild,
        at = data.exportedAt,
        by = data.exportedBy,
        bytes = #json,
        data = ns.Pack.ToBase64(json),
    }
end
