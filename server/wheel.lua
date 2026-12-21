-- The Lucky Wheel: the server chooses the prize and enforces one spin per cooldown; the client only plays the animation.
local core = exports['rsg-core']
local inv = exports['rsg-inventory']
local fail = Casino.fail
local busy = {}

local function pick()
    local total = 0
    for _, s in ipairs(Config.Wheel.segments) do total = total + s.weight end
    local roll = math.random() * total
    for i, s in ipairs(Config.Wheel.segments) do
        roll = roll - s.weight
        if roll <= 0 then return i end
    end
    return #Config.Wheel.segments
end

Callback.register('wheelSpin', function(src)
    local W = Config.Wheel
    if not W.enabled then return fail('err_generic') end
    local cid, err = Casino.ctx(src)
    if not cid then return fail(err) end
    if not Casino.near(src, W.stand, W.radius + 2.0) then return fail('err_far') end
    if busy[src] and os.time() < busy[src] then return fail('err_busy') end
    if not Casino.ready(src, 1500) then return fail('err_busy') end
    local now = os.time()
    MySQL.insert.await('INSERT IGNORE INTO rsg_casino_wheel (citizenid, last_spin, spins) VALUES (?, 0, 0)', { cid })
    -- one atomic update: it only succeeds when the cooldown is over
    local changed = MySQL.update.await('UPDATE rsg_casino_wheel SET last_spin = ?, spins = spins + 1 WHERE citizenid = ? AND last_spin <= ?', { now, cid, now - W.cooldown })
    if not changed or changed < 1 then
        local last = MySQL.scalar.await('SELECT last_spin FROM rsg_casino_wheel WHERE citizenid = ?', { cid }) or now
        return { ok = false, err = 'err_wheel_wait', wait = math.max(60, last + W.cooldown - now) }
    end
    busy[src] = now + 40 -- one wheel animation at a time

    local idx = pick()
    local seg = W.segments[idx]
    local given = true
    local carLabel
    if seg.kind == 'car' then
        local P = Config.Podium
        local plate
        -- one car of each model per character: the claim is a row that can only be inserted once
        if GetResourceState('rsg-dealership') == 'started' and (MySQL.update.await('INSERT IGNORE INTO rsg_casino_wheel_cars (citizenid, model, won) VALUES (?, ?, ?)', { cid, P.model, now }) or 0) > 0 then
            plate = exports['rsg-dealership']:GiveVehicle(src, P.model, 'casino wheel')
            if not plate then MySQL.update.await('DELETE FROM rsg_casino_wheel_cars WHERE citizenid = ? AND model = ?', { cid, P.model }) end
        end
        if plate then
            carLabel = P.label or P.model
            seg = { kind = 'car', amount = 1, item = carLabel, plate = plate }
        else
            seg = { kind = W.carFallback.kind, amount = W.carFallback.amount, item = W.carFallback.item }
        end
    end
    if seg.kind == 'cash' then
        given = core:AddMoney(src, 'cash', seg.amount, 'casino:wheel') ~= false
    elseif seg.kind == 'chips' then
        Casino.setFunds(math.max(0, Casino.funds - seg.amount)) -- the chips come out of the house funds
        Casino.giveChips(src, seg.amount)
    elseif seg.kind == 'car' then
        given = true -- handed over above
    elseif seg.kind == 'item' and seg.item then
        given = inv:AddItem(src, seg.item, seg.amount or 1, seg.metadata) == true
        if not given then core:AddMoney(src, 'cash', 500, 'casino:wheel') end
    end
    if Config.LogWheel then
        core:Log('casino', 'wheel', { src = src, title = 'Lucky Wheel spin', level = (seg.amount or 0) >= Config.LogAlert and 'alert' or 'success',
            fields = { { name = 'Segment', value = tostring(idx) }, { name = 'Prize', value = ('%s %s%s'):format(seg.kind, tostring(seg.amount or 1), seg.item and (' ' .. seg.item) or '') } } })
    end
    return { ok = true, seg = idx - 1, kind = seg.kind, amount = seg.amount or 1, item = seg.label or seg.item, big = seg.kind == 'car' or (seg.amount or 0) >= W.big }
end)

AddEventHandler('playerDropped', function() busy[source] = nil end)
AddEventHandler('rsg-core:server:playerUnloaded', function(src) busy[src] = nil end)
