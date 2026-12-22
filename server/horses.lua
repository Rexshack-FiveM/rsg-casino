-- Inside Track (single event): the server draws the six horses, the finishing order and the times, takes the bet and pays it when the race is over.
-- The client only shows the race on the game's own screens. Odds, silks and the weighted draw follow am_mp_casino.
local core = exports['rsg-core']
local fail = Casino.fail
local sessions = {} -- [src] = { horses = {id x6}, state = 'bet'|'run', ... }

local function byOdds(lo, hi)
    local list = {}
    for id, h in pairs(HorseData) do
        if h[1] >= lo and h[1] <= hi then list[#list + 1] = id end
    end
    table.sort(list)
    return list
end

local function drawTwo(list, out)
    for _ = 1, 2 do
        local i = math.random(#list)
        out[#out + 1] = table.remove(list, i)
    end
end

-- two favourites, two mid-field horses and two long shots, shown cheapest odds first (like the game's board)
local function drawHorses()
    local H = Config.Horse
    local out = {}
    drawTwo(byOdds(0, H.favouriteOdds), out)
    drawTwo(byOdds(H.favouriteOdds + 1, H.longshotOdds - 1), out)
    drawTwo(byOdds(H.longshotOdds, 999), out)
    table.sort(out, function(a, b) return HorseData[a][1] < HorseData[b][1] end)
    return out
end

local function steps(amount)
    if amount < 1000 then return amount % 100 == 0 end
    return amount % 500 == 0
end

-- A draw without replacement where each horse's weight is 1 / odds (the game does the same); skip leaves a slot out.
local function weightedOrder(horses, skip)
    local pool, order = {}, {}
    for i, id in ipairs(horses) do
        if i ~= skip then pool[#pool + 1] = { slot = i, w = 1 / HorseData[id][1] } end
    end
    while #pool > 0 do
        local total = 0
        for _, p in ipairs(pool) do total = total + p.w end
        local roll, pick = math.random() * total, #pool
        for i, p in ipairs(pool) do
            roll = roll - p.w
            if roll <= 0 then pick = i break end
        end
        order[#order + 1] = table.remove(pool, pick).slot
    end
    return order
end

-- Six horses at these odds pay the player more than they cost, so the win is decided first: the bet wins with probability
-- (1 - edge) / (odds + 1), which gives the house exactly its edge at the odds shown. The rest of the field is drawn by the game's weights.
local function drawOrder(horses, slot, win)
    if win then
        local order = weightedOrder(horses, slot)
        table.insert(order, 1, slot)
        return order
    end
    local order = weightedOrder(horses, slot)
    table.insert(order, math.random(2, 6), slot)
    return order
end

Callback.register('horseOpen', function(src)
    if not (Config.Horse and Config.Horse.enabled) then return fail('err_generic') end
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    local near = false
    for _, c in ipairs(Config.Horse.consoles) do
        if Casino.near(src, c, Config.Horse.radius + 2.0) then near = true break end
    end
    if not near then return fail('err_far') end
    if sessions[src] and sessions[src].state == 'run' then return fail('err_busy') end
    local horses = drawHorses()
    sessions[src] = { horses = horses, state = 'bet' }
    local odds = {}
    for i, id in ipairs(horses) do odds[i] = HorseData[id][1] end
    return { ok = true, horses = horses, odds = odds, chips = Casino.chips(src), min = Config.Horse.min, max = Config.Horse.max, name = Casino.name(src) }
end)

Callback.register('horseBet', function(src, slot, amount)
    local H = Config.Horse
    local s = sessions[src]
    if not (H and H.enabled and s and s.state == 'bet') then return fail('err_phase') end
    slot, amount = math.tointeger(slot), math.tointeger(amount)
    if not slot or slot < 1 or slot > 6 or not amount then return fail('err_invalid') end
    if amount < H.min then return fail('err_min') end
    if amount > H.max then return fail('err_max') end
    if not steps(amount) then return fail('err_amount') end
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if not Casino.ready(src, 1000) then return fail('err_busy') end
    local odds = HorseData[s.horses[slot]][1]
    local profit = amount * odds
    if not Casino.reserve(profit) then return fail('err_house') end
    if not Casino.takeChips(src, amount) then Casino.release(profit) return fail('err_chips') end

    -- the result is fixed now; the client only plays it
    local win = math.random() < (1 - (H.edge or 0.1)) / (odds + 1)
    local order = drawOrder(s.horses, slot, win)
    local D = H.race
    local times = {}
    for i = 1, 6 do times[i] = math.random(math.floor(D * 0.75), D) end
    table.sort(times)
    local duration = times[6]
    s.state, s.amount, s.profit, s.win, s.slot, s.odds = 'run', amount, profit, win, slot, odds
    local token = {}
    s.token = token
    local settle = function()
        if sessions[src] ~= s or s.token ~= token then return end
        Casino.release(profit)
        local payout = win and (amount + profit) or 0
        Casino.settle(amount, payout)
        if payout > 0 then Casino.giveChips(src, payout) end
        Casino.log(src, 'inside track', amount, payout, { { name = 'Horse', value = 'No. ' .. s.horses[slot] .. ' (' .. odds .. '/1)' } })
        sessions[src] = nil
        TriggerClientEvent('rsg-casino:client:horseDone', src, { win = win, payout = payout, amount = amount, chips = Casino.chips(src) })
    end
    SetTimeout(duration + 3500, settle)
    return { ok = true, order = order, duration = duration, seed = math.random(1, 2000000000), payout = amount + profit, chips = Casino.chips(src) }
end)

-- A restart in the middle of a race gives the stake back (it is only counted as the house's when the race ends).
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src, s in pairs(sessions) do
        if s.state == 'run' and GetPlayerName(src) then
            s.token = nil
            Casino.giveChips(src, s.amount)
        end
    end
end)

-- A player who leaves mid race forfeits the bet (the house already holds it); the reservation is released with the race.
AddEventHandler('playerDropped', function()
    local s = sessions[source]
    if s and s.state == 'run' then
        Casino.release(s.profit)
        Casino.settle(s.amount, 0)
    end
    sessions[source] = nil
end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src)
    local s = sessions[src]
    if s and s.state == 'run' then
        Casino.release(s.profit)
        Casino.settle(s.amount, 0)
    end
    sessions[src] = nil
end)
