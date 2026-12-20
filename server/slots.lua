local core = exports['rsg-core']
local fail = Casino.fail

local total, maxPay = 0, Config.TwoCherries
for _, r in ipairs(Config.Reels) do total = total + r.weight if r.pay > maxPay then maxPay = r.pay end end
local betOk = {}
for _, b in ipairs(Config.SlotBets) do betOk[b] = true end

local function pick()
    local roll = math.random(total)
    for _, r in ipairs(Config.Reels) do
        roll = roll - r.weight
        if roll <= 0 then return r end
    end
    return Config.Reels[1]
end

-- What a result pays, as a multiple of the bet.
local function multiplier(a, b, c)
    if a.id == b.id and b.id == c.id then return a.pay end
    local cherries = (a.id == 'cherry' and 1 or 0) + (b.id == 'cherry' and 1 or 0) + (c.id == 'cherry' and 1 or 0)
    if cherries == 2 then return Config.TwoCherries end
    return 0
end

Callback.register('slotOpen', function(src, index)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    index = math.tointeger(index)
    local spot = index and Config.Slots[index]
    if not spot or not Casino.near(src, spot, Config.InteractDistance + 2.0) then return fail('err_far') end
    return { ok = true, chips = Casino.chips(src) }
end)

Callback.register('slotSpin', function(src, index, bet)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    index, bet = math.tointeger(index), math.tointeger(bet)
    local spot = index and Config.Slots[index]
    if not spot or not bet or not betOk[bet] then return fail('err_amount') end
    if not Casino.near(src, spot, Config.InteractDistance + 2.0) then return fail('err_far') end
    if not Casino.ready(src, Config.SlotCooldown) then return fail('err_busy') end
    local profit = bet * (maxPay - 1)
    if not Casino.reserve(profit) then return fail('err_house') end
    if not Casino.takeChips(src, bet) then Casino.release(profit) return fail('err_chips') end

    local a, b, c = pick(), pick(), pick()
    local mult = multiplier(a, b, c)
    local payout = bet * mult
    Casino.release(profit)
    Casino.settle(bet, payout)
    if payout > 0 then Casino.giveChips(src, payout) end
    Casino.log(src, 'slots', bet, payout, { { name = 'Reels', value = a.id .. ' ' .. b.id .. ' ' .. c.id } })
    return { ok = true, reels = { a.id, b.id, c.id }, win = payout, chips = Casino.chips(src) }
end)
