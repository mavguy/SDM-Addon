-- RaidRules.lua. Sealed Monkey Coin auctions. Only the host resolves bids.
local _, ns = ...
local D = {}
ns.DKP = D
D.MAX_COINS = 10000

function D.Count(n, min, max)
    return type(n) == "number" and n >= min and n <= max and n == math.floor(n)
end

function D.Text(value, limit)
    if type(value) ~= "string" then return "" end
    return ns.Clip(strtrim((value:gsub("[%c~]", " "))), limit)
end

-- Index bids by paying main. Keep only the best priority class, including
-- for pricing. A tie stays unresolved until the visible roll-off.
function D.Result(bids, minimum)
    local best, second, kind, top = 0, 0, nil, {}
    for main, bid in pairs(bids) do
        local n = bid.amount
        if (bid.kind == "MS" or bid.kind == "OS" and kind ~= "MS") and D.Count(n, minimum, D.MAX_COINS) then
            if kind ~= bid.kind then
                best, second, kind, top = 0, 0, bid.kind, {}
            end
            if n > best then
                second, best, top = best, n, {main}
            elseif n == best then
                second = n
                top[#top + 1] = main
            elseif n > second then
                second = n
            end
        end
    end
    if not kind then return end
    local result = {kind=kind, price=second > 0 and math.min(best, second + 1) or minimum, second=second}
    if #top == 1 then
        result.winner = top[1]
    else
        table.sort(top)
        result.tied = top
    end
    return result
end
