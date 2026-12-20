-- Shared tables. Each table runs its own round loop while somebody sits at it. Chips are taken from the player when a bet is
-- placed and held by the table; the round pays winners back out of the house bankroll (see Casino.settle in main.lua).
local core = exports['rsg-core']
local fail = Casino.fail
local R = Config.Timing

local tables, seatOf = {}, {} -- tables[id], seatOf[src] = the table a player sits at
for _, c in ipairs(Config.Tables) do
    tables[c.id] = { cfg = c, seats = {}, order = {}, phase = 'idle', deadline = 0, history = {}, running = false }
end

local RANK = { 'A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K' }
local SUIT = { 'S', 'H', 'D', 'C' }
local function cardText(c) return RANK[c.r] .. SUIT[c.s] end

local function shuffled()
    local deck = {}
    for _ = 1, 4 do
        for r = 1, 13 do for s = 1, 4 do deck[#deck + 1] = { r = r, s = s } end end
    end
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

local function texts(cards)
    local out = {}
    for i, c in ipairs(cards or {}) do out[i] = cardText(c) end
    return out
end

---------------------------------------------------------------- hands
local function bjTotal(cards)
    local sum, aces = 0, 0
    for _, c in ipairs(cards) do
        if c.r == 1 then aces = aces + 1 sum = sum + 11 elseif c.r >= 10 then sum = sum + 10 else sum = sum + c.r end
    end
    while sum > 21 and aces > 0 do sum = sum - 10 aces = aces - 1 end
    return sum
end

-- Three card poker. rank: 6 straight flush, 5 three of a kind, 4 straight, 3 flush, 2 pair, 1 high card.
local HAND = { 'h_high', 'h_pair', 'h_flush', 'h_straight', 'h_trips', 'h_sflush' }
local function evalHand(cards)
    local v = {}
    for i, c in ipairs(cards) do v[i] = c.r == 1 and 14 or c.r end
    table.sort(v, function(a, b) return a > b end)
    local flush = cards[1].s == cards[2].s and cards[2].s == cards[3].s
    local straight, high = false, v[1]
    if v[1] - v[2] == 1 and v[2] - v[3] == 1 then straight = true
    elseif v[1] == 14 and v[2] == 3 and v[3] == 2 then straight, high = true, 3 end
    if straight and flush then return { rank = 6, key = { high } } end
    if v[1] == v[2] and v[2] == v[3] then return { rank = 5, key = { v[1] } } end
    if straight then return { rank = 4, key = { high } } end
    if flush then return { rank = 3, key = v } end
    if v[1] == v[2] then return { rank = 2, key = { v[1], v[3] } } end
    if v[2] == v[3] then return { rank = 2, key = { v[2], v[1] } } end
    return { rank = 1, key = v }
end

local function compareHands(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank and 1 or -1 end
    for i = 1, math.max(#a.key, #b.key) do
        local x, y = a.key[i] or 0, b.key[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

-- Roulette (single zero).
local REDS = {}
for _, n in ipairs({ 1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36 }) do REDS[n] = true end

-- Inside bets that cover several numbers: split (2), street (3), corner (4), six line (6) and the ones that include the zero. The key is
-- 'm:' and the numbers, lowest first (m:5,6 / m:1,2,3 / m:4,5,7,8 / m:1,2,3,4,5,6 / m:0,2,3). Only these exact sets exist.
local COMBOS = {}
do
    local function add(...)
        local l = { ... }
        table.sort(l)
        local set = {}
        for _, n in ipairs(l) do set[n] = true end
        COMBOS['m:' .. table.concat(l, ',')] = { count = #l, set = set }
    end
    for n = 1, 36 do
        if n % 3 ~= 0 then add(n, n + 1) end -- up and down inside a column
        if n <= 33 then add(n, n + 3) end -- along a row
        if n % 3 == 1 then add(n, n + 1, n + 2) end -- street
        if n % 3 ~= 0 and n <= 32 then add(n, n + 1, n + 3, n + 4) end -- corner
        if n % 3 == 1 and n <= 31 then add(n, n + 1, n + 2, n + 3, n + 4, n + 5) end -- six line
    end
    add(0, 1) add(0, 2) add(0, 3) add(0, 1, 2) add(0, 2, 3) add(0, 1, 2, 3)
end

-- Returns what a winning chip on this bet turns into (stake included), or nil when the bet does not exist.
local function rouletteReturn(key)
    if type(key) ~= 'string' then return nil end
    local n = key:match('^n:(%d+)$')
    if n then n = tonumber(n) return n <= 36 and 36 or nil end
    if key == 'red' or key == 'black' or key == 'odd' or key == 'even' or key == 'low' or key == 'high' then return 2 end
    if key == 'd1' or key == 'd2' or key == 'd3' or key == 'c1' or key == 'c2' or key == 'c3' then return 3 end
    local m = COMBOS[key]
    if m then return 36 // m.count end
    return nil
end

local function rouletteWins(key, r)
    local m = COMBOS[key]
    if m then return m.set[r] == true end
    local n = key:match('^n:(%d+)$')
    if n then return tonumber(n) == r end
    if r == 0 then return false end
    if key == 'red' then return REDS[r] == true end
    if key == 'black' then return not REDS[r] end
    if key == 'odd' then return r % 2 == 1 end
    if key == 'even' then return r % 2 == 0 end
    if key == 'low' then return r <= 18 end
    if key == 'high' then return r >= 19 end
    local d = key:match('^d(%d)$')
    if d then return math.ceil(r / 12) == tonumber(d) end
    local c = key:match('^c(%d)$')
    if c then return (r - 1) % 3 == tonumber(c) - 1 end
    return false
end

---------------------------------------------------------------- what each player sees
local function view(t, viewer)
    local c = t.cfg
    local reveal = t.phase == 'show' or t.phase == 'dealer' or t.phase == 'result' or t.phase == 'spin'
    local v = {
        id = c.id, game = c.game, label = c.label, min = c.min, max = c.max, phase = t.phase,
        remaining = math.max(0, t.deadline - os.time()), turn = t.turn, you = viewer, chips = Casino.chips(viewer), seats = {},
    }
    for _, src in ipairs(t.order) do
        local s = t.seats[src]
        if not s.left then
            local row = { src = src, slot = s.slot, name = s.name, bet = s.bet or 0, status = s.status, result = s.result, won = s.won }
            if c.game == 'blackjack' then
                row.cards, row.total = texts(s.cards), s.cards and #s.cards > 0 and bjTotal(s.cards) or nil
            elseif c.game == 'threecard' then
                row.play = s.decision == 'play'
                row.decided = s.decision ~= nil
                if src == viewer or t.phase == 'show' or t.phase == 'result' then
                    row.cards = texts(s.cards)
                    row.hand = s.hand and HAND[s.hand.rank] or nil
                elseif s.cards and #s.cards > 0 then
                    row.cards = { '??', '??', '??' }
                end
            elseif c.game == 'roulette' then
                row.bet = s.total or 0
                row.bets = s.bets -- the chips lie on the layout for everyone to see
            end
            v.seats[#v.seats + 1] = row
        end
    end
    if c.game == 'blackjack' and t.dealer then
        local show = t.phase == 'dealer' or t.phase == 'result'
        v.dealer = { cards = show and texts(t.dealer) or { cardText(t.dealer[1]), '??' }, total = show and bjTotal(t.dealer) or nil }
    elseif c.game == 'threecard' and t.dealer then
        if t.phase == 'show' or t.phase == 'result' then
            v.dealer = { cards = texts(t.dealer), hand = HAND[evalHand(t.dealer).rank], qualifies = t.qualifies }
        else
            v.dealer = { cards = { '??', '??', '??' } }
        end
    elseif c.game == 'roulette' then
        v.history = t.history
        v.result = (t.phase == 'spin' or t.phase == 'result') and t.result or nil
    end
    return v
end

local function push(t)
    for _, src in ipairs(t.order) do
        if not t.seats[src].left then TriggerClientEvent('rsg-casino:client:table', src, view(t, src)) end
    end
end

---------------------------------------------------------------- seats and money
local function removeSeat(t, src)
    t.seats[src] = nil
    for i, s in ipairs(t.order) do if s == src then table.remove(t.order, i) break end end
end

-- Gives the chips back (the bet phase only).
local function refund(seat)
    Casino.release(seat.exp or 0)
    seat.exp = 0
    if (seat.staked or 0) > 0 then Casino.giveChips(seat.src, seat.staked) end
    seat.staked, seat.bet, seat.total, seat.bets, seat.decision = 0, 0, 0, {}, nil
end

local function forfeit(seat)
    Casino.release(seat.exp or 0)
    seat.exp = 0
    if (seat.staked or 0) > 0 then Casino.settle(seat.staked, 0) end
    seat.staked, seat.bet, seat.total, seat.bets = 0, 0, 0, {}
end

-- Ends a seat's round: the house keeps the stake and pays `payout` chips back (stake included).
local function finish(seat, game, payout, extra)
    Casino.release(seat.exp or 0)
    seat.exp = 0
    local staked = seat.staked or 0
    if seat.gone then payout = 0 end
    Casino.settle(staked, payout)
    if payout > 0 then Casino.giveChips(seat.src, payout) end
    if staked > 0 and not seat.gone then Casino.log(seat.src, game, staked, payout, extra) end
    seat.won = payout - staked
    seat.staked = 0
end

local function leaveSeat(t, src)
    local seat = t.seats[src]
    if not seat or seat.left then return end
    seatOf[src] = nil
    if t.phase == 'bet' or t.phase == 'idle' then
        if seat.gone then forfeit(seat) else refund(seat) end
        removeSeat(t, src)
    else
        seat.left = true
        if seat.gone then seat.done = true seat.decision = seat.decision or 'fold' end
    end
    if not seat.gone then TriggerClientEvent('rsg-casino:client:table', src, nil) end
    push(t)
end

local function cleanup(t)
    for i = #t.order, 1, -1 do
        local src = t.order[i]
        local s = t.seats[src]
        if s and s.left then table.remove(t.order, i) t.seats[src] = nil end
    end
end

local function prune(t)
    for i = #t.order, 1, -1 do
        local src = t.order[i]
        local s = t.seats[src]
        if s and not s.left then
            if not GetPlayerName(src) then s.gone = true leaveSeat(t, src)
            elseif core:IsDead(src) ~= false or not Casino.near(src, t.cfg.coords, Config.TableDistance) then leaveSeat(t, src) end
        end
    end
end

-- Waits up to `secs`, or until done() says so. Returns false when everybody left.
local function waitFor(t, secs, done)
    t.deadline = os.time() + secs
    push(t)
    local limit = GetGameTimer() + secs * 1000
    while GetGameTimer() < limit do
        Wait(250)
        prune(t)
        if #t.order == 0 then return false end
        if done and done() then break end
    end
    return true
end

local function active(t)
    local list = {}
    for _, src in ipairs(t.order) do
        local s = t.seats[src]
        if s and not s.left then list[#list + 1] = s end
    end
    return list
end

local function resetSeat(s)
    s.bet, s.total, s.bets, s.cards, s.status, s.result, s.won, s.done, s.decision, s.hand = 0, 0, {}, {}, nil, nil, nil, false, nil, nil
end

---------------------------------------------------------------- blackjack
local function bjRound(t)
    t.phase, t.dealer, t.turn, t.deck = 'bet', nil, nil, nil
    for _, s in ipairs(active(t)) do resetSeat(s) end
    if not waitFor(t, R.Bet, function() for _, s in ipairs(active(t)) do if s.bet == 0 then return false end end return true end) then return end

    local players = {}
    for _, s in ipairs(active(t)) do if s.bet > 0 then players[#players + 1] = s end end
    if #players == 0 then return end

    t.deck = shuffled()
    local deck = t.deck
    t.dealer = { table.remove(deck), table.remove(deck) }
    for _, s in ipairs(players) do s.cards = { table.remove(deck), table.remove(deck) } end
    local dealerBJ = bjTotal(t.dealer) == 21
    for _, s in ipairs(players) do
        if bjTotal(s.cards) == 21 then s.status, s.done = 'blackjack', true end
    end
    -- the dealer deals with the game's own animations, which take a while: nobody can act until that is done
    t.phase = 'deal'
    waitFor(t, R.BjDealBase + R.BjDealSeat * #players)
    if #t.order == 0 then return end
    t.phase = 'play'
    push(t)

    if not dealerBJ then
        for _, s in ipairs(players) do
            if not s.done and not s.left then
                t.turn = s.src
                waitFor(t, R.Turn, function() return s.done or s.left end)
                if not s.done then s.done, s.status = true, s.status or 'stand' end
                if #t.order == 0 then return end
            end
        end
    end
    t.turn = nil

    t.phase = 'dealer'
    push(t)
    Wait(R.BjReveal * 1000) -- the dealer turns the hole card
    local anyLive = false
    for _, s in ipairs(players) do if s.status ~= 'bust' and s.status ~= 'blackjack' then anyLive = true end end
    if anyLive and not dealerBJ then
        while bjTotal(t.dealer) < 17 do
            t.dealer[#t.dealer + 1] = table.remove(deck)
            push(t)
            Wait(R.BjHit * 1000)
        end
    end

    local dt = bjTotal(t.dealer)
    for _, s in ipairs(players) do
        local pt = bjTotal(s.cards)
        local payout, result = 0, 'lose'
        if pt > 21 then result = 'bust'
        elseif s.status == 'blackjack' and not dealerBJ then payout, result = s.bet + math.floor(s.bet * 1.5), 'blackjack'
        elseif dealerBJ then
            if s.status == 'blackjack' then payout, result = s.bet, 'push' end
        elseif dt > 21 or pt > dt then payout, result = s.bet * 2, 'win'
        elseif pt == dt then payout, result = s.bet, 'push' end
        s.result = result
        finish(s, 'blackjack', payout, { { name = 'Table', value = t.cfg.id } })
    end
    t.phase = 'result'
    waitFor(t, R.Pause)
end

---------------------------------------------------------------- three card poker
local function tcRound(t)
    t.phase, t.dealer, t.qualifies = 'bet', nil, nil
    for _, s in ipairs(active(t)) do resetSeat(s) end
    if not waitFor(t, R.Bet, function() for _, s in ipairs(active(t)) do if s.bet == 0 then return false end end return true end) then return end

    local players = {}
    for _, s in ipairs(active(t)) do if s.bet > 0 then players[#players + 1] = s end end
    if #players == 0 then return end

    local deck = shuffled()
    t.dealer = { table.remove(deck), table.remove(deck), table.remove(deck) }
    for _, s in ipairs(players) do s.cards = { table.remove(deck), table.remove(deck), table.remove(deck) } s.hand = evalHand(s.cards) end
    -- the dealer deals with the game's own animations, which take a while: nobody can act until that is done
    t.phase = 'deal'
    waitFor(t, R.PokerDealBase + R.PokerDealSeat * #players)
    if #t.order == 0 then return end
    t.phase = 'decide'
    waitFor(t, R.Decision, function()
        for _, s in ipairs(players) do if not s.decision and not s.left then return false end end
        return true
    end)
    if #t.order == 0 then return end

    t.phase = 'show'
    local dh = evalHand(t.dealer)
    t.qualifies = dh.rank > 1 or dh.key[1] >= 12
    waitFor(t, R.PokerRevealBase + R.PokerRevealSeat * #players) -- the dealer turns every hand over

    for _, s in ipairs(players) do
        local payout, result = 0, 'fold'
        if s.decision == 'play' then
            local ph = s.hand
            local bonus = ph.rank == 4 and s.bet or ph.rank == 5 and s.bet * 4 or ph.rank == 6 and s.bet * 5 or 0
            if not t.qualifies then payout, result = s.bet * 3, 'win' -- ante pays 1:1, the play bet is returned
            else
                local cmp = compareHands(ph, dh)
                if cmp > 0 then payout, result = s.bet * 4, 'win'
                elseif cmp == 0 then payout, result = s.bet * 2, 'push'
                else result = 'lose' end
            end
            payout = payout + bonus
        end
        s.result = result
        finish(s, 'threecard', payout, { { name = 'Table', value = t.cfg.id } })
    end
    t.phase = 'result'
    waitFor(t, R.Pause)
end

---------------------------------------------------------------- roulette
local function rlRound(t)
    t.phase = 'bet'
    for _, s in ipairs(active(t)) do resetSeat(s) end
    if not waitFor(t, R.RouletteBet) then return end

    local players = {}
    for _, s in ipairs(active(t)) do if (s.total or 0) > 0 then players[#players + 1] = s end end
    if #players == 0 then return end

    t.result = math.random(0, 36)
    t.phase = 'spin'
    waitFor(t, R.Spin)
    if #t.order == 0 then return end

    for _, s in ipairs(players) do
        local payout = 0
        for key, amount in pairs(s.bets) do
            if rouletteWins(key, t.result) then payout = payout + amount * rouletteReturn(key) end
        end
        s.result = payout > 0 and 'win' or 'lose'
        finish(s, 'roulette', payout, { { name = 'Table', value = t.cfg.id }, { name = 'Number', value = tostring(t.result) } })
    end
    table.insert(t.history, 1, t.result)
    while #t.history > 12 do table.remove(t.history) end
    t.phase = 'result'
    waitFor(t, R.Pause)
end

local rounds = { blackjack = bjRound, threecard = tcRound, roulette = rlRound }

local function loop(t)
    if t.running then return end
    t.running = true
    CreateThread(function()
        while #t.order > 0 do
            local ok, err = pcall(rounds[t.cfg.game], t)
            if not ok then
                print('^1[rsg-casino] table ' .. t.cfg.id .. ' error: ' .. tostring(err) .. '^0')
                for _, s in ipairs(active(t)) do refund(s) end -- nobody loses a bet to a bug
                Wait(2000)
            end
            cleanup(t)
            Wait(100)
        end
        t.running, t.phase, t.dealer, t.turn = false, 'idle', nil, nil
    end)
end

---------------------------------------------------------------- callbacks
Callback.register('join', function(src, id)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    local t = type(id) == 'string' and tables[id]
    if not t then return fail('err_table') end
    if not Casino.near(src, t.cfg.coords, Config.InteractDistance + 3.0) then return fail('err_far') end
    if seatOf[src] or t.seats[src] then return fail('err_seated') end
    if #t.order >= t.cfg.seats then return fail('err_full') end
    -- a fixed chair number, so the dealer and the player's chair stay in step when others leave
    local used = {}
    for _, o in pairs(t.seats) do if o.slot then used[o.slot] = true end end
    local slot = 1
    while used[slot] do slot = slot + 1 end
    local seat = { src = src, cid = cid, name = Casino.name(src), staked = 0, exp = 0, slot = slot }
    resetSeat(seat)
    t.seats[src] = seat
    t.order[#t.order + 1] = src
    seatOf[src] = t
    loop(t)
    push(t)
    return { ok = true, table = view(t, src) }
end)

Callback.register('leave', function(src)
    local t = seatOf[src]
    if t then leaveSeat(t, src) end
    return { ok = true }
end)

-- Places a bet. blackjack and three card poker take key 'main'; roulette takes the bet name (n:17, red, d2, c3 ...).
Callback.register('bet', function(src, key, amount)
    local t = seatOf[src]
    local seat = t and t.seats[src]
    if not seat or seat.left then return fail('err_table') end
    if t.phase ~= 'bet' then return fail('err_phase') end
    amount = type(amount) == 'number' and math.tointeger(amount) or nil
    if not amount or amount < 1 then return fail('err_amount') end
    if amount < t.cfg.min then return fail('err_min') end
    if amount > t.cfg.max then return fail('err_max') end
    if not Casino.ready(src) then return fail('err_busy') end
    local game = t.cfg.game
    local profit
    if game == 'roulette' then
        local ret = rouletteReturn(key)
        if not ret then return fail('err_amount') end
        if (seat.total or 0) + amount > t.cfg.max then return fail('err_max') end
        profit = amount * (ret - 1)
    else
        if seat.bet and seat.bet > 0 then refund(seat) end -- a new bet replaces the old one
        profit = amount * Config.Exposure[game]
    end
    if not Casino.reserve(profit) then return fail('err_house') end
    if not Casino.takeChips(src, amount) then Casino.release(profit) return fail('err_chips') end
    seat.exp = (seat.exp or 0) + profit
    seat.staked = (seat.staked or 0) + amount
    if game == 'roulette' then
        seat.bets[key] = (seat.bets[key] or 0) + amount
        seat.total = (seat.total or 0) + amount
    else
        seat.bet = amount
    end
    push(t)
    return { ok = true }
end)

-- Takes back the chips on one roulette bet (right click on the layout); the rest of the bets stay.
Callback.register('unbet', function(src, key)
    local t = seatOf[src]
    local seat = t and t.seats[src]
    if not seat or seat.left then return fail('err_table') end
    if t.phase ~= 'bet' or t.cfg.game ~= 'roulette' then return fail('err_phase') end
    local ret = rouletteReturn(key)
    local amount = ret and seat.bets and seat.bets[key]
    if not amount or amount < 1 then return { ok = true } end
    local profit = amount * (ret - 1)
    Casino.release(profit)
    seat.exp = math.max(0, (seat.exp or 0) - profit)
    seat.staked = math.max(0, (seat.staked or 0) - amount)
    seat.total = math.max(0, (seat.total or 0) - amount)
    seat.bets[key] = nil
    Casino.giveChips(src, amount)
    push(t)
    return { ok = true }
end)

Callback.register('clear', function(src)
    local t = seatOf[src]
    local seat = t and t.seats[src]
    if not seat or seat.left then return fail('err_table') end
    if t.phase ~= 'bet' then return fail('err_phase') end
    refund(seat)
    push(t)
    return { ok = true }
end)

-- Blackjack: hit, stand, double. Three card poker: play, fold.
Callback.register('act', function(src, action)
    local t = seatOf[src]
    local seat = t and t.seats[src]
    if not seat or seat.left then return fail('err_table') end
    if not Casino.ready(src, 250) then return fail('err_busy') end
    local game = t.cfg.game
    if game == 'blackjack' then
        if t.phase ~= 'play' or t.turn ~= src or seat.done then return fail('err_phase') end
        if action == 'hit' then
            seat.cards[#seat.cards + 1] = table.remove(t.deck)
            local total = bjTotal(seat.cards)
            if total > 21 then seat.status, seat.done = 'bust', true elseif total == 21 then seat.done = true end
        elseif action == 'stand' then
            seat.done = true
        elseif action == 'double' then
            if #seat.cards ~= 2 then return fail('err_phase') end
            if not Casino.takeChips(src, seat.bet) then return fail('err_chips') end
            seat.staked = seat.staked + seat.bet
            seat.bet = seat.bet * 2
            seat.cards[#seat.cards + 1] = table.remove(t.deck)
            seat.status, seat.done = bjTotal(seat.cards) > 21 and 'bust' or 'stand', true
        else
            return fail('err_phase')
        end
    elseif game == 'threecard' then
        if t.phase ~= 'decide' or seat.bet == 0 or seat.decision then return fail('err_phase') end
        if action == 'play' then
            if not Casino.takeChips(src, seat.bet) then return fail('err_chips') end
            seat.staked = seat.staked + seat.bet
            seat.decision = 'play'
        elseif action == 'fold' then
            seat.decision = 'fold'
        else
            return fail('err_phase')
        end
    else
        return fail('err_phase')
    end
    push(t)
    return { ok = true }
end)

local function gone(src)
    local t = seatOf[src]
    local seat = t and t.seats[src]
    if seat then seat.gone = true leaveSeat(t, src) end
end
AddEventHandler('playerDropped', function() gone(source) end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) gone(src) end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    -- Bets still held by a table are given back so a restart never swallows chips.
    for _, t in pairs(tables) do
        for _, src in ipairs(t.order) do
            local s = t.seats[src]
            if s and (s.staked or 0) > 0 and GetPlayerName(src) and t.phase ~= 'result' then Casino.giveChips(src, s.staked) end
        end
    end
end)
