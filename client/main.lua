local labels = LocaleTable()
local mode, isOpen = nil, false -- mode is 'cage', 'slots' or 'table'
local slotIndex, tableId = nil, nil
local blip

local function notify(msg) exports['rsg-core']:Notify(msg) end

---------------------------------------------------------------- screen
-- Keeps push-to-talk working while the screen has the mouse: the game ignores every other control meanwhile.
local function holdControls()
    CreateThread(function()
        while isOpen do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsEntityDead(PlayerPedId()) then TriggerEvent('rsg-casino:client:close') end
            Wait(0)
        end
    end)
end

local function hide()
    if not isOpen then return end
    isOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'hide' })
end

local closing = false
local function close()
    if not isOpen or closing then return end
    closing = true
    if mode == 'table' then Callback.await('leave') end
    mode, slotIndex, tableId = nil, nil, nil
    hide()
    closing = false
end
AddEventHandler('rsg-casino:client:close', close)

local function show(payload)
    payload.action = 'open'
    payload.labels = labels
    payload.chipItem = 'casino_chip'
    isOpen = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    holdControls()
    SendNUIMessage(payload)
end

local function canOpen()
    local ped = PlayerPedId()
    return not isOpen and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false) and IsScreenFadedIn()
end

local function openCage()
    if not canOpen() then return end
    local res = Callback.await('cageOpen')
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic')) end
    mode = 'cage'
    show({ mode = 'cage', cage = res })
end

-- Symbols and pays for the pay table in the slot window (the reel weights are not sent).
local function slotPays()
    local out = {}
    for i, r in ipairs(Config.Reels) do out[i] = { id = r.id, pay = r.pay } end
    return out
end

local function openSlots(index)
    if not canOpen() then return end
    local res = Callback.await('slotOpen', index)
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic')) end
    mode, slotIndex = 'slots', index
    show({ mode = 'slots', slot = { index = index, bets = Config.SlotBets, chips = res.chips, pays = slotPays(), two = Config.TwoCherries, sound = Config.SlotSound.Enabled, volume = Config.SlotSound.Volume } })
end

local function openTable(id)
    if not canOpen() then return end
    local res = Callback.await('join', id)
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic')) end
    mode, tableId = 'table', id
    show({ mode = 'table', table = res.table })
end

-- Pushed by the server whenever the table changes; nil means the player was stood up.
RegisterNetEvent('rsg-casino:client:table', function(v)
    if mode ~= 'table' then return end
    if not v then
        mode, tableId = nil, nil
        hide()
        notify(L('left_table'))
        return
    end
    dealerReact(v)
    SendNUIMessage({ action = 'table', table = v })
end)

---------------------------------------------------------------- NUI callbacks
RegisterNUICallback('close', function(_, cb) close() cb({}) end)
RegisterNUICallback('cageBuy', function(d, cb) cb(Callback.await('cageBuy', tonumber(d and d.amount)) or { ok = false, err = 'err_generic' }) end)
RegisterNUICallback('cageCash', function(d, cb) cb(Callback.await('cageCash', tonumber(d and d.amount)) or { ok = false, err = 'err_generic' }) end)
RegisterNUICallback('slotSpin', function(d, cb)
    if mode ~= 'slots' then return cb({ ok = false, err = 'err_generic' }) end
    cb(Callback.await('slotSpin', slotIndex, tonumber(d and d.bet)) or { ok = false, err = 'err_generic' })
end)
RegisterNUICallback('bet', function(d, cb)
    if mode ~= 'table' then return cb({ ok = false, err = 'err_generic' }) end
    cb(Callback.await('bet', tostring(d and d.key or 'main'), tonumber(d and d.amount)) or { ok = false, err = 'err_generic' })
end)
RegisterNUICallback('clear', function(_, cb) cb(mode == 'table' and Callback.await('clear') or { ok = false }) end)
RegisterNUICallback('act', function(d, cb)
    if mode ~= 'table' then return cb({ ok = false, err = 'err_generic' }) end
    cb(Callback.await('act', tostring(d and d.action or '')) or { ok = false, err = 'err_generic' })
end)

---------------------------------------------------------------- dealers
-- A casino dealer behind each blackjack table, spawned locally when the player is near and removed when they leave.
-- The animations are the game's own (anim_casino_b@amb@casino@games@...); a missing one is skipped quietly.
local DICT_SHARED = 'anim_casino_b@amb@casino@games@shared@dealer@'
local DICT_BJ = 'anim_casino_b@amb@casino@games@blackjack@dealer'
local dealers = {} -- [table id] = { ped = entity, prefix = '' or 'female_' }

local function loadDict(dict)
    if not DoesAnimDictExist(dict) then return false end
    RequestAnimDict(dict)
    local n = 0
    while not HasAnimDictLoaded(dict) and n < 60 do Wait(50) n = n + 1 end
    return HasAnimDictLoaded(dict)
end

local function playDealer(d, dict, name, flag)
    if not d or not DoesEntityExist(d.ped) or not loadDict(dict) then return end
    TaskPlayAnim(d.ped, dict, d.prefix .. name, 4.0, -4.0, -1, flag, 0.0, false, false, false)
end

local function spawnDealer(t)
    local female = math.random(10) > 3
    local model = GetHashKey(female and Config.Dealers.Model or Config.Dealers.ModelMale)
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local n = 0
    while not HasModelLoaded(model) and n < 60 do Wait(50) n = n + 1 end
    if not HasModelLoaded(model) then return end
    local c = t.dealer.coords
    local ped = CreatePed(26, model, c.x, c.y, c.z, t.dealer.heading, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return end
    SetEntityCoordsNoOffset(ped, c.x, c.y, c.z, false, false, false)
    SetEntityHeading(ped, t.dealer.heading)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedDefaultComponentVariation(ped)
    dealers[t.id] = { ped = ped, prefix = female and 'female_' or '' }
    playDealer(dealers[t.id], DICT_SHARED, 'idle', 1)
end

local function removeDealer(id)
    local d = dealers[id]
    if d and DoesEntityExist(d.ped) then DeleteEntity(d.ped) end
    dealers[id] = nil
end

CreateThread(function()
    if not Config.Dealers.Enabled then return end
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, t in ipairs(Config.Tables) do
            if t.dealer then
                local near = #(pos - t.dealer.coords) <= Config.Dealers.SpawnDistance
                local d = dealers[t.id]
                if near and not d then spawnDealer(t)
                elseif not near and d then removeDealer(t.id)
                elseif d and DoesEntityExist(d.ped) and not IsEntityPlayingAnim(d.ped, DICT_SHARED, d.prefix .. 'idle', 3) and not d.busy then
                    playDealer(d, DICT_SHARED, 'idle', 1) -- back to the idle after a one-off animation
                end
            end
        end
        Wait(1500)
    end
end)

-- The dealer checks the hole card when the dealer's turn starts at the table the player sits at.
local lastPhase
local function dealerReact(v)
    if v.game ~= 'blackjack' or v.phase == lastPhase then return end
    lastPhase = v.phase
    local d = dealers[v.id]
    if d and v.phase == 'dealer' then
        d.busy = true
        playDealer(d, DICT_BJ, 'check_card', 0)
        SetTimeout(3500, function() d.busy = false end)
    end
end

---------------------------------------------------------------- spots
-- Every place the player can use: the cage, the slot machines and the tables.
local spots = {}
spots[#spots + 1] = { coords = Config.Cage.coords, label = 'target_cage', icon = 'fa-solid fa-coins', run = openCage, name = 'cage' }
for i, c in ipairs(Config.Slots) do
    spots[#spots + 1] = { coords = c, label = 'target_slots', icon = 'fa-solid fa-dice', run = function() openSlots(i) end, name = 'slot' .. i }
end
for _, t in ipairs(Config.Tables) do
    spots[#spots + 1] = { coords = t.coords, label = 'target_' .. t.game, icon = 'fa-solid fa-diamond', run = function() openTable(t.id) end, name = 'table_' .. t.id }
end

local zones = {}
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function registerTargets()
    if not useTarget() then return end
    for _, id in ipairs(zones) do exports['rsg-target']:removeZone(id) end
    zones = {}
    for _, s in ipairs(spots) do
        zones[#zones + 1] = exports['rsg-target']:addSphereZone({
            coords = s.coords, radius = Config.TargetRadius, name = 'rsg-casino:' .. s.name,
            options = { { name = 'casino_' .. s.name, label = L(s.label), icon = s.icon, distance = Config.InteractDistance + 1.0, onSelect = s.run } },
        })
    end
end

AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then registerTargets() end end)
CreateThread(function()
    local waited = 0
    while GetResourceState('rsg-target') ~= 'started' and waited < 100 do Wait(100) waited = waited + 1 end
    registerTargets()
end)

CreateThread(function()
    local b = Config.Blip
    local c = Config.Cage.coords
    blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(blip, b.sprite)
    SetBlipColour(blip, b.colour)
    SetBlipScale(blip, b.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L('blip_casino'))
    EndTextCommandSetBlipName(blip)

    local marker = Config.Marker
    while true do
        local wait = 1000
        if not isOpen and not useTarget() then
            local pos = GetEntityCoords(PlayerPedId())
            for _, s in ipairs(spots) do
                local dist = #(pos - s.coords)
                if dist <= Config.MarkerDistance then
                    wait = 0
                    DrawMarker(marker.type, s.coords.x, s.coords.y, s.coords.z + 0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                        marker.size, marker.size, marker.size, marker.r, marker.g, marker.b, marker.a, true, false, 2, false, nil, nil, false)
                    if dist <= Config.InteractDistance then
                        BeginTextCommandDisplayHelp('STRING')
                        AddTextComponentSubstringPlayerName(L('prompt', L(s.label)))
                        EndTextCommandDisplayHelp(0, false, true, -1)
                        if IsControlJustPressed(0, Config.OpenKey) then s.run() end
                    end
                end
            end
        elseif isOpen then
            wait = 500
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) end
    if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    for id in pairs(dealers) do removeDealer(id) end
end)
