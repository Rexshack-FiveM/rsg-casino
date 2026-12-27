local core = exports['rsg-core']
local inv = exports['rsg-inventory']
math.randomseed(os.time() + GetGameTimer())

Casino = { funds = 0, exposed = 0 }
local stamps = {}

function Casino.fail(err) return { ok = false, err = err } end
local fail = Casino.fail

---------------------------------------------------------------- helpers shared with slots.lua and tables.lua
-- Returns the citizenid, or nil and an error key.
function Casino.ctx(src)
    local dead = core:IsDead(src)
    if dead == nil then return nil, 'err_invalid' end
    if dead then return nil, 'err_dead' end
    return core:GetCitizenId(src)
end

function Casino.name(src)
    local d = core:GetPlayerData(src)
    local c = d and d.charinfo
    if c and c.firstname then return (c.firstname .. ' ' .. (c.lastname or '')):sub(1, 30) end
    return (GetPlayerName(src) or '?'):sub(1, 30)
end

function Casino.near(src, coords, dist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - coords) <= dist
end

-- A per-player pause between actions. Cleared when the player leaves (Enhanced reuses server ids).
function Casino.ready(src, ms)
    local now = GetGameTimer()
    if stamps[src] and now - stamps[src] < (ms or Config.Cooldown) then return false end
    stamps[src] = now
    return true
end
AddEventHandler('playerDropped', function() stamps[source] = nil end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) stamps[src] = nil end)

function Casino.chips(src) return inv:GetItemCount(src, Config.ChipItem) or 0 end

function Casino.takeChips(src, n)
    n = math.tointeger(n)
    if not n or n < 1 or Casino.chips(src) < n then return false end
    return inv:RemoveItem(src, Config.ChipItem, n) == true
end

-- Pays chips out. When the inventory cannot hold them the winnings go to the bank instead, so nothing is lost.
function Casino.giveChips(src, n)
    n = math.tointeger(n)
    if not n or n < 1 then return true end
    if inv:AddItem(src, Config.ChipItem, n) then return true end
    core:AddMoney(src, 'bank', n * Config.ChipValue, 'casino:payout')
    exports['rsg-core']:Notify(src, { description = L('paid_bank', n * Config.ChipValue), type = 'success', icon = 'money' })
    return false
end

function Casino.notify(src, text, kind) exports['rsg-core']:Notify(src, text, kind) end

---------------------------------------------------------------- house bankroll
local dirty = false
local function saveFunds()
    dirty = false
    MySQL.update('INSERT INTO rsg_casino_state (name, value) VALUES (?, ?) ON DUPLICATE KEY UPDATE value = VALUES(value)', { 'funds', Casino.funds })
end

-- Every bet changes the funds, so the write is batched: at most one every 5 seconds, and on stop.
function Casino.setFunds(v)
    Casino.funds = math.max(0, math.floor(v))
    if dirty then return end
    dirty = true
    SetTimeout(5000, function() if dirty then saveFunds() end end)
end
AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and dirty then saveFunds() end
end)

-- Can the house pay a win this big, on top of what other open bets could win?
function Casino.reserve(profit)
    if Casino.funds - Casino.exposed < profit then return false end
    Casino.exposed = Casino.exposed + profit
    return true
end
function Casino.release(profit) Casino.exposed = math.max(0, Casino.exposed - profit) end

-- staked chips went to the house, payout chips (stake included) came back out of it.
function Casino.settle(staked, payout) Casino.setFunds(Casino.funds + staked - payout) end

function Casino.log(src, game, staked, payout, extra)
    local net = payout - staked
    if math.abs(net) < Config.LogWin then return end
    local fields = { { name = 'Game', value = game }, { name = 'Staked', value = tostring(staked) }, { name = 'Paid out', value = tostring(payout) }, { name = 'Net for player', value = tostring(net) } }
    for _, f in ipairs(extra or {}) do fields[#fields + 1] = f end
    core:Log('casino', 'result', { src = src, title = net > 0 and 'Casino win' or 'Casino loss', level = math.abs(net) >= Config.LogAlert and 'alert' or (net > 0 and 'success' or 'info'), fields = fields })
end

---------------------------------------------------------------- the cage
local function atCage(src) return Casino.near(src, Config.Cage.coords, Config.InteractDistance + 2.0) end

Callback.register('cageOpen', function(src)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if not atCage(src) then return fail('err_far') end
    local d = core:GetPlayerData(src)
    return { ok = true, cash = d and d.money.cash or 0, bank = d and d.money.bank or 0, chips = Casino.chips(src), value = Config.ChipValue, min = Config.MinBuy, max = Config.MaxBuy }
end)

Callback.register('cageBuy', function(src, amount)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if not atCage(src) then return fail('err_far') end
    amount = type(amount) == 'number' and math.tointeger(amount) or nil
    if not amount or amount < 1 then return fail('err_amount') end
    if amount < Config.MinBuy then return fail('err_min') end
    if amount > Config.MaxBuy then return fail('err_max') end
    if not Casino.ready(src, 800) then return fail('err_busy') end
    if not inv:CanCarryItem(src, Config.ChipItem, amount) then return fail('err_inventory') end
    local cost = amount * Config.ChipValue
    local d = core:GetPlayerData(src)
    local paid
    for _, acc in ipairs(Config.PayFrom) do
        if d and (d.money[acc] or 0) >= cost and core:RemoveMoney(src, acc, cost, 'casino:chips') then paid = acc break end
    end
    if not paid then return fail('err_funds') end
    if not inv:AddItem(src, Config.ChipItem, amount) then
        core:AddMoney(src, paid, cost, 'refund:casino')
        return fail('err_inventory')
    end
    if amount >= Config.LogCage then
        core:Log('casino', 'buy', { src = src, title = 'Chips bought', level = 'info', fields = { { name = 'Chips', value = tostring(amount) }, { name = 'Paid', value = '$' .. cost .. ' (' .. paid .. ')' } } })
    end
    local fresh = core:GetPlayerData(src) or d
    return { ok = true, cash = fresh.money.cash or 0, bank = fresh.money.bank or 0, chips = Casino.chips(src), msg = L('bought', amount) }
end)

Callback.register('cageCash', function(src, amount)
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if not atCage(src) then return fail('err_far') end
    amount = type(amount) == 'number' and math.tointeger(amount) or nil
    if not amount or amount < 1 then return fail('err_amount') end
    if not Casino.ready(src, 800) then return fail('err_busy') end
    if not Casino.takeChips(src, amount) then return fail('err_chips') end
    local value = amount * Config.ChipValue
    if not core:AddMoney(src, 'cash', value, 'casino:cashout') then
        Casino.giveChips(src, amount)
        return fail('err_generic')
    end
    if amount >= Config.LogCage then
        core:Log('casino', 'cashout', { src = src, title = 'Chips cashed out', level = 'info', fields = { { name = 'Chips', value = tostring(amount) }, { name = 'Paid', value = '$' .. value } } })
    end
    local fresh = core:GetPlayerData(src)
    return { ok = true, cash = fresh and fresh.money.cash or 0, bank = fresh and fresh.money.bank or 0, chips = Casino.chips(src), msg = L('cashed', amount) }
end)

---------------------------------------------------------------- staff command: /casinofunds [add|remove|set] [amount]
RegisterCommand('casinofunds', function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(src, 'rsg.admin') then return end
    local function say(msg) if src == 0 then print('[rsg-casino] ' .. msg) else Casino.notify(src, msg) end end
    local op, n = args[1], math.tointeger(tonumber(args[2]))
    if op == 'add' and n and n > 0 then Casino.setFunds(Casino.funds + n)
    elseif op == 'remove' and n and n > 0 then Casino.setFunds(Casino.funds - n)
    elseif op == 'set' and n and n >= 0 then Casino.setFunds(n)
    elseif op then return say('/casinofunds [add|remove|set] [amount]') end
    say(('House funds: %d chips'):format(Casino.funds))
    if op then core:Log('casino', 'funds', { src = src ~= 0 and src or nil, title = 'Casino funds changed', level = 'admin', fields = { { name = 'Action', value = tostring(op) }, { name = 'Amount', value = tostring(n) }, { name = 'Funds now', value = tostring(Casino.funds) } } }) end
end, false)

exports('GetFunds', function() return Casino.funds end)
-- Read-only, for the rsg-phone Casino app.
exports('GetChipInfo', function() return { item = Config.ChipItem, value = Config.ChipValue } end)
exports('GetTables', function()
    local list = {}
    for _, tb in ipairs(Config.Tables) do list[#list + 1] = { id = tb.id, game = tb.game, label = tb.label, seats = tb.seats, min = tb.min, max = tb.max } end
    return list
end)

---------------------------------------------------------------- start up
CreateThread(function()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'sql/rsg-casino.sql')
    for statement in (raw or ''):gmatch('[^;]+') do
        if statement:find('%S') then MySQL.query.await(statement) end
    end
    local v = MySQL.scalar.await('SELECT value FROM rsg_casino_state WHERE name = ?', { 'funds' })
    if v == nil then Casino.setFunds(Config.StartFunds) else Casino.funds = tonumber(v) or 0 end
    -- The chip item is created the first time the resource runs.
    Wait(1500)
    local ok, row = pcall(MySQL.scalar.await, 'SELECT name FROM rsg_items WHERE name = ?', { Config.ChipItem })
    if ok and not row then
        inv:AddItemDefinition(Config.ChipItem, { label = 'Casino chip', weight = 1, stack = 100000, description = 'A chip for the Diamond Casino. Cash it out at the cage.' })
    end
end)

---------------------------------------------------------------- teleport (street <-> casino)
local function held(src)
    if GetResourceState('rsg-police') ~= 'started' then return false end
    local ok, yes = pcall(function() return exports['rsg-police']:IsCuffed(src) or exports['rsg-police']:IsJailed(src) end)
    return ok and yes == true
end
-- The client only says which door it uses ('in' from the street, 'out' from the casino); the destination comes from the config.
Callback.register('teleport', function(src, dir)
    local tp = Config.Teleport
    if not tp or not tp.enabled or (dir ~= 'in' and dir ~= 'out') then return fail('err_invalid') end
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if dir == 'in' and held(src) then return fail('err_generic') end -- no way to get away from the police
    if not Casino.ready(src, tp.cooldown) then return fail('err_busy') end
    local from = dir == 'in' and tp.outside or tp.inside
    local to = dir == 'in' and tp.inside or tp.outside
    if not Casino.near(src, vector3(from.x, from.y, from.z), tp.maxDistance) then
        if GetResourceState('rsg-anticheat') == 'started' then
            exports['rsg-anticheat']:Flag(src, 'casino_teleport', 'used the ' .. dir .. ' door from too far away', 1)
        end
        return fail('err_far')
    end
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0 then return fail('err_teleport_vehicle') end
    if GetResourceState('rsg-anticheat') == 'started' then exports['rsg-anticheat']:Grace(src, 10) end
    return { ok = true, x = to.x, y = to.y, z = to.z, h = to.w }
end)
