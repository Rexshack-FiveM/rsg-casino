local labels = LocaleTable()
local mode, isOpen = nil, false -- mode is 'cage', 'slots' or 'table'
local slotIndex, tableId = nil, nil
local blip
local tableProps = {} -- the spawned table props, see the table props section
local dealerReact, bjSync -- defined with the dealers below, called from the table event
local slim -- the seated three card poker or blackjack session (nil when not seated), see the seated play section
local slimOpen, slimUpdate, slimClose
local clearTable -- takes the cards off a table the player leaves, see the dealer reactions
local updateChips, clearChips -- the chip props on the poker table, see the chips section

local function notify(msg, kind, icon) exports['rsg-core']:Notify({ description = msg, type = kind, icon = icon }) end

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
    clearChips(tableId)
    clearTable(tableId)
    mode, slotIndex, tableId = nil, nil, nil
    slimClose()
    hide()
    closing = false
end
AddEventHandler('rsg-casino:client:close', close)

local function show(payload)
    payload.action = 'open'
    payload.labels = labels
    payload.chipItem = Config.ChipItem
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
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic'), 'error') end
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
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic'), 'error') end
    mode, slotIndex = 'slots', index
    show({ mode = 'slots', slot = { index = index, bets = Config.SlotBets, chips = res.chips, pays = slotPays(), two = Config.TwoCherries, sound = Config.SlotSound.Enabled, volume = Config.SlotSound.Volume } })
end

local function openTable(id)
    if not canOpen() then return end
    local res = Callback.await('join', id)
    if not res or not res.ok then return notify(L(res and res.err or 'err_generic'), 'error') end
    mode, tableId = 'table', id
    if res.table.game ~= 'slots' then slimOpen(res.table) -- poker and blackjack: sit down, no window
    else show({ mode = 'table', table = res.table }) end
end

-- Pushed by the server whenever the table changes; nil means the player was stood up.
RegisterNetEvent('rsg-casino:client:table', function(v)
    if mode ~= 'table' then return end
    if not v then
        clearChips(tableId)
        clearTable(tableId)
        mode, tableId = nil, nil
        slimClose()
        hide()
        notify(L('left_table'), 'info')
        return
    end
    dealerReact(v)
    bjSync(v)
    updateChips(v)
    if slim then slimUpdate(v) else SendNUIMessage({ action = 'table', table = v }) end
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
-- A casino dealer behind each table that has a dealer (blackjack) or a scene (three card poker), spawned locally when the player is near.
-- The animations, sounds and speech are the game's own, taken from its decompiled casino scripts. Poker uses the game's synchronised scene
-- (origin and heading of the table, like the game does). A missing clip or dictionary is skipped quietly.
local DICT_SHARED = 'anim_casino_b@amb@casino@games@shared@dealer@'
local DICT_BJ = 'anim_casino_b@amb@casino@games@blackjack@dealer'
local DICT_TC = 'anim_casino_b@amb@casino@games@threecardpoker@dealer'
local DICT_RLD = 'anim_casino_b@amb@casino@games@roulette@dealer'
local DICT_RLDF = 'anim_casino_b@amb@casino@games@roulette@dealer_female'
local DICT_RLT = 'anim_casino_b@amb@casino@games@roulette@table' -- the wheel and the ball
local dealers = {} -- [table id] = { ped, prefix = '' or 'female_', scene, token }
local tableCfg = {}
for _, t in ipairs(Config.Tables) do tableCfg[t.id] = t end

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

-- Card props (poker). The game spawns three real card props per hand at the table origin (z + 0.914) with the card's own model and
-- animates them in the same scene as the dealer with the clip name + _card_a/_b/_c. Cards are made locally: your own cards get their real
-- face, the others a random one that lies face down until the show, when they are rebuilt with the real face (the server sends it then).
local SUIT_KEY = { S = 'spd', H = 'hrt', D = 'dia', C = 'club' }
local RANK_KEY = { A = 'ace', J = 'jack', Q = 'queen', K = 'king' }
local RANDOM_SUITS = { 'spd', 'hrt', 'dia', 'club' }
local RANDOM_RANKS = { '02', '03', '04', '05', '06', '07', '08', '09', '10', 'jack', 'queen', 'king', 'ace' }
local function dbg(...) if Config.Debug then print('[rsg-casino]', ...) end end
-- Model names to try for a card: the casino card props, then the older "char" set.
local function cardModels(text)
    local suit, rank
    if type(text) == 'string' and #text >= 2 then
        suit = SUIT_KEY[text:sub(-1)]
        rank = text:sub(1, -2)
        rank = RANK_KEY[rank] or (#rank == 1 and ('0' .. rank)) or rank
    end
    if not suit or not rank or rank:find('%?') then
        suit, rank = RANDOM_SUITS[math.random(4)], RANDOM_RANKS[math.random(13)]
    end
    local alt = ({ ace = 'a_a', jack = 'j_a', queen = 'q_a', king = 'k_a' })[rank] or (rank .. 'a')
    return { ('vw_prop_cas_card_%s_%s'):format(suit, rank), ('vw_prop_vw_%s_char_%s'):format(suit, alt) }
end
local CARD_KEYS = { 'a', 'b', 'c' }

local function spawnCard(names, x, y, z, rot)
    for _, name in ipairs(names) do
        local model = GetHashKey(name)
        if IsModelInCdimage(model) then
            RequestModel(model)
            local n = 0
            while not HasModelLoaded(model) and n < 40 do Wait(50) n = n + 1 end
            if HasModelLoaded(model) then
                local obj = CreateObject(model, x, y, z, false, false, false)
                SetModelAsNoLongerNeeded(model)
                if obj and obj ~= 0 then
                    SetEntityCollision(obj, false, false)
                    if rot then SetEntityRotation(obj, rot.x, rot.y, rot.z, 2, true) end
                    return obj
                end
            end
        else
            dbg('card model not found:', name)
        end
    end
    return nil
end

local function clearCards(d)
    for _, set in pairs(d.cards or {}) do
        for _, p in ipairs(set) do if p.obj and DoesEntityExist(p.obj) then DeleteEntity(p.obj) end end
    end
    d.cards, d.active = {}, nil
end

-- The three props of one hand (key 'p1'..'p4', 'self' or 'deck'); texts are the card texts (nil or '??' = hidden).
local function ensureCards(d, key, texts)
    d.cards = d.cards or {}
    if d.cards[key] then return d.cards[key] end
    local o = d.cfg.scene.coords
    local set = {}
    for i = 1, 3 do
        local obj = spawnCard(cardModels(texts and texts[i]), o.x, o.y, o.z + 0.914)
        if not obj then dbg('card prop not created for', key, i) end
        set[i] = { obj = obj }
    end
    d.cards[key] = set
    return set
end

-- Same hand with the real faces, kept where the cards lie now.
local function reskinCards(d, key, texts)
    local set = d.cards and d.cards[key]
    if not set or not texts then return end
    for i = 1, 3 do
        local p = set[i]
        if p and p.obj and DoesEntityExist(p.obj) and texts[i] and texts[i] ~= '??' then
            local pos, rot = GetEntityCoords(p.obj), GetEntityRotation(p.obj, 2)
            DeleteEntity(p.obj)
            p.obj = spawnCard(cardModels(texts[i]), pos.x, pos.y, pos.z, rot)
            if p.obj then FreezeEntityPosition(p.obj, true) end
        end
    end
end

-- The dealer's own clips start with female_ for the female dealer, the card prop clips do not (checked in the game's script).
local function cardClipsExist(clip)
    return loadDict(DICT_TC) and GetAnimDuration(DICT_TC, clip .. '_card_a') > 0.0
end

-- Cards stay where the finished clip left them: read the pose before the scene ends, put it back after.
local function settleCards(d)
    for _, p in ipairs(d.active or {}) do
        if p.obj and DoesEntityExist(p.obj) then p.pos, p.rot = GetEntityCoords(p.obj), GetEntityRotation(p.obj, 2) end
    end
end
local function restoreCards(d)
    for _, p in ipairs(d.active or {}) do
        if p.obj and DoesEntityExist(p.obj) and p.pos then
            SetEntityCoordsNoOffset(p.obj, p.pos.x, p.pos.y, p.pos.z, false, false, false)
            SetEntityRotation(p.obj, p.rot.x, p.rot.y, p.rot.z, 2, true)
            FreezeEntityPosition(p.obj, true)
        end
    end
    d.active = nil
end

-- Poker: plays a clip in a synchronised scene at the table. cards is a set from ensureCards to animate with it.
-- Returns the clip length in seconds (0 when the clip is missing).
local function playScene(d, clip, loop, cards)
    if not d or not DoesEntityExist(d.ped) or not d.cfg.scene then return 0.0 end
    local dicts = d.cfg.game == 'blackjack' and { DICT_BJ, DICT_SHARED } or d.cfg.game == 'roulette' and { d.prefix ~= '' and DICT_RLDF or DICT_RLD, DICT_SHARED } or { DICT_TC, DICT_SHARED }
    -- roulette clips of the female dealer are in their own dictionary and may or may not carry the prefix
    local names = d.cfg.game == 'roulette' and { clip, d.prefix .. clip } or { d.prefix .. clip }
    for _, dict in ipairs(dicts) do
      for _, name in ipairs(names) do
        if loadDict(dict) and GetAnimDuration(dict, name) > 0.0 then
            local sc = d.cfg.scene
            if d.scene then
                settleCards(d)
                DisposeSynchronizedScene(d.scene)
                d.scene = nil
                restoreCards(d)
            end
            d.scene = CreateSynchronizedScene(sc.coords.x, sc.coords.y, sc.coords.z, 0.0, 0.0, sc.heading + 0.0, 2)
            SetSynchronizedSceneLooped(d.scene, loop == true)
            TaskSynchronizedScene(d.ped, d.scene, dict, name, 1000.0, -8.0, 4, 1, 1148846080, 0)
            if cards and dict == DICT_TC then
                d.active = {}
                for i, key in ipairs(CARD_KEYS) do
                    local p = cards[i]
                    if p and p.obj and DoesEntityExist(p.obj) and GetAnimDuration(dict, clip .. '_card_' .. key) > 0.0 then
                        FreezeEntityPosition(p.obj, false)
                        PlaySynchronizedEntityAnim(p.obj, d.scene, clip .. '_card_' .. key, dict, 1000.0, -1000.0, 0, 1148846080)
                        d.active[#d.active + 1] = p
                    end
                end
            end
            return GetAnimDuration(dict, name)
        end
      end
    end
    return 0.0
end

-- Plays the steps one after another, then goes back to the idle loop. A step is a clip name, or { clip, key, texts = hand text, before = fn }.
-- A new sequence stops the one before it.
local function runSeq(d, steps)
    d.token = (d.token or 0) + 1
    local token = d.token
    d.playing = true
    CreateThread(function()
        local total = 0.0
        for _, step in ipairs(steps) do
            if d.token ~= token or not DoesEntityExist(d.ped) then return end
            if type(step) == 'string' then step = { clip = step } end
            if step.before then step.before() end
            local set
            if step.key and cardClipsExist(step.clip) then set = ensureCards(d, step.key, step.texts) end
            local len = playScene(d, step.clip, false, set)
            total = total + len
            if len > 0.0 then Wait(math.floor(math.min(len, 10.0) * 1000)) end
        end
        if steps.label then dbg(('%s: the dealer needs %.1f s, the server gives %s s'):format(steps.label, total, tostring(steps.allowed))) end
        if d.token == token then d.playing = false end
        if d.token == token and DoesEntityExist(d.ped) then playScene(d, 'idle', true) end
    end)
end

local function say(d, line)
    if not (Config.Dealers.Speech and d and DoesEntityExist(d.ped)) then return end
    -- the female dealer needs her voice named, the ambient speech alone stays silent for her
    if d.prefix ~= '' and d.voice then PlayPedAmbientSpeechWithVoiceNative(d.ped, line, d.voice, 'SPEECH_PARAMS_FORCE_NORMAL', false)
    else PlayPedAmbientSpeechNative(d.ped, line, 'SPEECH_PARAMS_FORCE') end
end

-- Card spots from the game's decompiled blackjack script: offsets from the table origin (x, y, z) and a yaw added to the table heading.
local BJ_CARD = { -- [chair][card number]
    { { 0.5737, 0.2376, 0.948025 }, { 0.562975, 0.2523, 0.94875 }, { 0.553875, 0.266325, 0.94955 }, { 0.5459, 0.282075, 0.9501 }, { 0.536125, 0.29645, 0.95085 }, { 0.524975, 0.30975, 0.9516 }, { 0.515775, 0.325325, 0.95235 } },
    { { 0.2325, -0.1082, 0.94805 }, { 0.23645, -0.0918, 0.949 }, { 0.2401, -0.074475, 0.950225 }, { 0.244625, -0.057675, 0.951125 }, { 0.249675, -0.041475, 0.95205 }, { 0.257575, -0.0256, 0.9532 }, { 0.2601, -0.008175, 0.954375 } },
    { { -0.2359, -0.1091, 0.9483 }, { -0.221025, -0.100675, 0.949 }, { -0.20625, -0.092875, 0.949725 }, { -0.193225, -0.07985, 0.950325 }, { -0.1776, -0.072, 0.951025 }, { -0.165, -0.060025, 0.951825 }, { -0.14895, -0.05155, 0.95255 } },
    { { -0.5765, 0.2229, 0.9482 }, { -0.558925, 0.2197, 0.949175 }, { -0.5425, 0.213025, 0.9499 }, { -0.525925, 0.21105, 0.95095 }, { -0.509475, 0.20535, 0.9519 }, { -0.491775, 0.204075, 0.952825 }, { -0.4752, 0.197525, 0.9543 } },
}
local BJ_YAW = { -- [chair][card number]
    { 69.12, 67.8, 66.6, 70.44, 70.84, 67.88, 69.56 },
    { 22.11, 22.32, 20.8, 19.8, 19.44, 26.28, 22.68 },
    { -21.43, -20.16, -16.92, -23.4, -21.24, -23.76, -19.44 },
    { -67.03, -69.12, -64.44, -67.68, -63.72, -68.4, -64.44 },
}
local BJ_DEALER = { { 0.0356, 0.2105, 0.94885 }, { -0.0436, 0.21205, 0.948875 }, { -0.0636, 0.213825, 0.9496 }, { -0.0806, 0.2137, 0.950225 }, { -0.1006, 0.21125, 0.950875 }, { -0.1256, 0.21505, 0.951875 }, { -0.1416, 0.21305, 0.953 }, { -0.1656, 0.21205, 0.954025 }, { -0.1836, 0.21255, 0.95495 }, { -0.2076, 0.21105, 0.956025 }, { -0.2246, 0.21305, 0.957 } } -- the dealer's cards
local BJ_DEALER_YAW = { 178.92, -180, -178.92, -177.12, 180, 178.56, 180, 178.2, -177.12, 180, 178.56 }
local BJ_CHIP = { -- [chair][bet spot] = { x, y }
    { { 0.712625, 0.170625 }, { 0.6658, 0.218375 }, { 0.756775, 0.292775 }, { 0.701875, 0.3439 } },
    { { 0.278125, -0.2571 }, { 0.280375, -0.190375 }, { 0.397775, -0.208525 }, { 0.39715, -0.1354 } },
    { { -0.30305, -0.2464 }, { -0.257975, -0.19715 }, { -0.186575, -0.2861 }, { -0.141675, -0.237925 } },
    { { -0.72855, 0.17345 }, { -0.652825, 0.177525 }, { -0.6783, 0.0744 }, { -0.604425, 0.082575 } },
}

-- Blackjack: the dealer deals with the game's own clips (deal_card_player_0N, deal_card_self, hit_card_player_0N, turn_card) and every card
-- becomes a real prop on the game's card spot half way through its clip. The cards are queued from what the server shows, so the dealer
-- deals them one after another, and a new round clears the table.
local function bjState(d)
    if not d.bj then d.bj = { q = {}, n = {}, objs = {}, token = 0 } end
    return d.bj
end

local function bjClear(d)
    local b = d.bj
    if not b then return end
    b.token = b.token + 1
    for _, o in pairs(b.objs) do if DoesEntityExist(o) then DeleteEntity(o) end end
    d.bj, d.playing = nil, false
end

-- Puts card number i of a hand (key 'p1'..'p4' or 'self') on its spot; replaces the card that lay there (the hole card turned over).
local function bjCard(d, key, i, text, faceDown)
    local b = bjState(d)
    local tag = key .. ':' .. i
    if b.objs[tag] and DoesEntityExist(b.objs[tag]) then DeleteEntity(b.objs[tag]) end
    b.objs[tag] = nil
    local sc = d.cfg.scene
    local o, h = sc.coords, sc.heading + 0.0
    local at, yaw
    if key == 'self' then
        local n = math.min(i, #BJ_DEALER)
        at, yaw = BJ_DEALER[n], BJ_DEALER_YAW[n]
    else
        local chair = tonumber(key:sub(2))
        local spots = BJ_CARD[chair]
        if not spots then return end
        local n = math.min(i, #spots)
        at, yaw = spots[n], BJ_YAW[chair][n]
    end
    local pos = GetOffsetFromCoordAndHeadingInWorldCoords(o.x, o.y, o.z, h, at[1], at[2], at[3])
    -- the game uses the vw_prop_cas_card_ cards on the table (the vw_prop_vw_..._char_ set is only for its penthouse table)
    local names = cardModels(text)
    local obj = spawnCard(names, pos.x, pos.y, pos.z, { x = faceDown and 180.0 or 0.0, y = 0.0, z = h + yaw })
    if not obj then dbg('blackjack card prop not created:', key, i, text) return end
    -- CreateObject moves a prop by its model offset; these card models have a pivot far from the card, so (like the game's
    -- SET_ENTITY_COORDS_NO_OFFSET) put the pivot exactly on the spot
    SetEntityCoordsNoOffset(obj, pos.x, pos.y, pos.z, false, false, false)
    SetEntityRotation(obj, faceDown and 180.0 or 0.0, 0.0, h + yaw, 2, true)
    dbg(('blackjack card %s #%d %s at %.2f %.2f %.2f'):format(key, i, tostring(text), pos.x, pos.y, pos.z))
    FreezeEntityPosition(obj, true)
    if d.bj ~= b then DeleteEntity(obj) return end -- the table was cleared while the model loaded
    b.objs[tag] = obj
end

-- Plays the queued clips one after another; a card appears half way through its clip. Then the dealer goes back to idle.
local function bjPump(d)
    local b = d.bj
    if not b or b.running then return end
    b.running = true
    local token = b.token
    CreateThread(function()
        local total = 0.0
        d.playing = true
        local ok, err = pcall(function()
            while b.token == token and #b.q > 0 and DoesEntityExist(d.ped) do
                local st = table.remove(b.q, 1)
                local len = 0.0
                for _, clip in ipairs(type(st.clip) == 'table' and st.clip or { st.clip }) do
                    len = playScene(d, clip, false)
                    if len > 0.0 then break end
                end
                total = total + len
                local first = len > 0.0 and math.floor(math.min(len, 6.0) * 500) or 0
                if first > 0 then Wait(first) end
                if b.token ~= token then return end
                if st.run then st.run() end
                local rest = len > 0.0 and (math.floor(math.min(len, 6.0) * 1000) - first) or 300
                if rest > 0 then Wait(rest) end
            end
        end)
        if not ok then print(('[rsg-casino] blackjack dealer: %s'):format(tostring(err))) end
        if b.token == token then
            b.running, d.playing = false, false
            dbg(('blackjack: the dealer needed %.1f s for what was dealt'):format(total))
            if DoesEntityExist(d.ped) then playScene(d, 'idle', true) end
        end
    end)
end

-- Compares what the server shows with what has been queued and queues the difference, in the order of a real deal.
function bjSync(v)
    if v.game ~= 'blackjack' then return end
    local d = dealers[v.id]
    if not d or not d.cfg.scene or not DoesEntityExist(d.ped) then return end
    local b = bjState(d)
    local hands, order = {}, {}
    for _, row in ipairs(v.seats or {}) do
        if row.slot and row.slot <= 4 and row.cards and #row.cards > 0 then
            local k = 'p' .. row.slot
            hands[k] = row.cards
            order[#order + 1] = { k, row.slot }
        end
    end
    table.sort(order, function(a, c) return a[2] < c[2] end)
    local dealt = v.dealer and v.dealer.cards
    -- the hole card is turned over
    if b.down and dealt and dealt[2] and dealt[2] ~= '??' then
        b.down = false
        local text = dealt[2]
        b.q[#b.q + 1] = { clip = 'turn_card', run = function() bjCard(d, 'self', 2, text, false) end }
    end
    local most = dealt and #dealt or 0
    for _, e in ipairs(order) do most = math.max(most, #hands[e[1]]) end
    for i = 1, most do
        for _, e in ipairs(order) do
            local k, slot = e[1], e[2]
            if (b.n[k] or 0) < i and hands[k][i] then
                b.n[k] = i
                local text = hands[k][i]
                b.q[#b.q + 1] = { clip = ((i <= 2) and 'deal_card_player_%02d' or 'hit_card_player_%02d'):format(slot), run = function() bjCard(d, k, i, text, false) end }
            end
        end
        if dealt and (b.n.self or 0) < i and dealt[i] then
            b.n.self = i
            local text = dealt[i]
            local down = text == '??'
            if down then b.down = true end
            b.q[#b.q + 1] = { clip = { i == 2 and 'deal_card_self_second_card' or 'deal_card_self', 'deal_card_self' }, run = function() bjCard(d, 'self', i, text, down) end }
        end
    end
    bjPump(d)
end


---------------------------------------------------------------- roulette (the game's own wheel, ball and layout)
-- The winning number decides the clip: the game's wheel has the American pocket order, exit_<N>_wheel and exit_<N>_ball land the ball in the
-- pocket N (taken from the decompiled script). Our wheel has no 00, so that pocket is never hit.
local RL_EXIT = { [0] = 20, [28] = 21, [9] = 22, [26] = 23, [30] = 24, [11] = 25, [7] = 26, [20] = 27, [32] = 28, [17] = 29, [5] = 30, [22] = 31, [34] = 32,
    [15] = 33, [3] = 34, [24] = 35, [36] = 36, [13] = 37, [1] = 38, [27] = 2, [10] = 3, [25] = 4, [29] = 5, [12] = 6, [8] = 7, [19] = 8, [31] = 9,
    [18] = 10, [6] = 11, [21] = 12, [33] = 13, [16] = 14, [4] = 15, [23] = 16, [35] = 17, [14] = 18, [2] = 19 }
local RL_REDS = { [1] = true, [3] = true, [5] = true, [7] = true, [9] = true, [12] = true, [14] = true, [16] = true, [18] = true, [19] = true,
    [21] = true, [23] = true, [25] = true, [27] = true, [30] = true, [32] = true, [34] = true, [36] = true }
local RL_ROWS = { -- the cursor grid, far row first: three number rows, the dozens, the outside bets
    { 'n:0' }, { 'n:0' }, { 'n:0' }, { 'd1', 'd2', 'd3' }, { 'low', 'even', 'red', 'black', 'odd', 'high' },
}
for col = 1, 12 do
    RL_ROWS[1][#RL_ROWS[1] + 1] = 'n:' .. (col * 3)
    RL_ROWS[2][#RL_ROWS[2] + 1] = 'n:' .. (col * 3 - 1)
    RL_ROWS[3][#RL_ROWS[3] + 1] = 'n:' .. (col * 3 - 2)
end
RL_ROWS[1][#RL_ROWS[1] + 1], RL_ROWS[2][#RL_ROWS[2] + 1], RL_ROWS[3][#RL_ROWS[3] + 1] = 'c3', 'c2', 'c1'
local RL_ROW_Y = { 0.563, 0.397, 0.231 } -- the three number rows (far to near), local y

-- Where the chips of a bet lie: table-local x (along the columns) and y, from the game's layout maths (cells of 0.0813 x 0.083, base
-- offset -0.097, -0.42, height 0.947). The order of the three number rows is the one thing taken on faith: check it in game.
local RL_ZERO_SPOT = { ['m:0,1'] = { 0, 0.231 }, ['m:0,2'] = { 0, 0.397 }, ['m:0,3'] = { 0, 0.563 }, ['m:0,1,2'] = { 0, 0.314 },
    ['m:0,2,3'] = { 0, 0.48 }, ['m:0,1,2,3'] = { 0, 0.148 } }

local function rlNumbers(key)
    local l = {}
    for n in key:sub(3):gmatch('%d+') do l[#l + 1] = tonumber(n) end
    return l
end

local rlSpot
function rlSpot(key)
    local x, y
    if key:sub(1, 2) == 'm:' then
        local z = RL_ZERO_SPOT[key]
        if z then return z[1] - 0.097, z[2] - 0.42 end
        local l = rlNumbers(key)
        local sx, sy = 0, 0
        for _, n in ipairs(l) do
            local px, py = rlSpot('n:' .. n)
            sx, sy = sx + px, sy + py
        end
        x, y = sx / #l + 0.097, sy / #l + 0.42
        if #l == 3 then y = RL_ROW_Y[3] - 0.083 -- a street lies on the near edge of its column
        elseif #l == 6 then y = RL_ROW_Y[3] - 0.083 end
        return x - 0.097, y - 0.42
    end
    local n = key:match('^n:(%d+)$')
    if n then
        n = tonumber(n)
        if n == 0 then x, y = -0.07, 0.2725 -- the single zero lies on the 0 pocket (the 00 pocket is never used)
        else x, y = (math.ceil(n / 3) - 1) * 0.081287 + 0.0406, RL_ROW_Y[3 - (n - 1) % 3] end
    elseif key:match('^c%d$') then x, y = 1.0157, RL_ROW_Y[4 - tonumber(key:sub(2))]
    elseif key:match('^d%d$') then x, y = (tonumber(key:sub(2)) - 1) * 0.325 + 0.1626, 0.111
    else x, y = (({ low = 0, even = 1, red = 2, black = 3, odd = 4, high = 5 })[key] or 0) * 0.1626 + 0.0813, 0.037 end
    return x - 0.097, y - 0.42
end

local function rlWins(key, r)
    if key:sub(1, 2) == 'm:' then
        for _, n in ipairs(rlNumbers(key)) do if n == r then return true end end
        return false
    end
    local n = key:match('^n:(%d+)$')
    if n then return tonumber(n) == r end
    if r == 0 then return false end
    if key == 'red' then return RL_REDS[r] == true end
    if key == 'black' then return not RL_REDS[r] end
    if key == 'odd' then return r % 2 == 1 end
    if key == 'even' then return r % 2 == 0 end
    if key == 'low' then return r <= 18 end
    if key == 'high' then return r >= 19 end
    local dz = key:match('^d(%d)$')
    if dz then return math.ceil(r / 12) == tonumber(dz) end
    local cl = key:match('^c(%d)$')
    if cl then return (r - 1) % 3 == tonumber(cl) - 1 end
    return false
end

local function rlTableEntity(cfg)
    local o = tableProps[cfg.id]
    if o and o ~= -1 and DoesEntityExist(o) then return o end
    local c = cfg.scene.coords
    local e = GetClosestObjectOfType(c.x, c.y, c.z, 1.0, GetHashKey(cfg.prop and cfg.prop.model or 'vw_prop_casino_roulette_01'), false, false, false)
    if e and e ~= 0 and DoesEntityExist(e) then return e end
end

-- The game's roulette script: the ball is its own object that is put on the Roulette_Wheel bone before every clip (the bone moves with
-- the wheel), it stays hidden until the intro clip fires SHOW_BALL, the ball clips use flags 136704 and the wheel (the table prop) 131072
-- followed by a forced animation update. The wheel goes from intro to loop on the clip event default_loop_position, the ball when its intro ends.
local function rlBall(d, tbl)
    if d.ball and DoesEntityExist(d.ball) then DeleteEntity(d.ball) end
    d.ball = nil
    local bone = GetEntityBoneIndexByName(tbl, 'Roulette_Wheel')
    if not bone or bone == -1 then dbg('roulette: the table prop has no Roulette_Wheel bone') return nil end
    local pos, rot = GetWorldPositionOfEntityBone(tbl, bone), GetEntityBoneRotation(tbl, bone)
    local obj = spawnCard({ 'vw_prop_roulette_ball' }, pos.x, pos.y, pos.z, rot)
    if not obj then dbg('roulette: ball model not found') return nil end
    d.ballRot = rot -- the game reads the rotation once and keeps it
    SetEntityVisible(obj, false, false)
    d.ball = obj
    return obj
end

local function rlSnap(d, tbl)
    local ball = d.ball
    if not ball or not DoesEntityExist(ball) then return end
    local bone = GetEntityBoneIndexByName(tbl, 'Roulette_Wheel')
    if not bone or bone == -1 then return end
    local pos, rot = GetWorldPositionOfEntityBone(tbl, bone), d.ballRot
    SetEntityCoordsNoOffset(ball, pos.x, pos.y, pos.z, false, false, false)
    if rot then SetEntityRotation(ball, rot.x, rot.y, rot.z, 2, true) end
end

local function rlSpin(d, v)
    local tbl = rlTableEntity(d.cfg)
    if not tbl or not loadDict(DICT_RLT) then dbg('roulette: table prop or the table clips are missing') return end
    d.rlToken = (d.rlToken or 0) + 1
    local token = d.rlToken
    local n = RL_EXIT[v.result or 0] or 20
    local remaining = tonumber(v.remaining) or 10
    CreateThread(function()
        local ok, err = pcall(function()
            local ball = rlBall(d, tbl)
            local function wheel(clip, loop, stay)
                if GetAnimDuration(DICT_RLT, clip) > 0.0 then
                    PlayEntityAnim(tbl, clip, DICT_RLT, 1000.0, loop, stay, false, 0.0, 131072)
                    ForceEntityAiAndAnimationUpdate(tbl)
                else dbg('roulette clip missing:', clip) end
            end
            local function ballClip(clip, loop, stay)
                if ball and DoesEntityExist(ball) and GetAnimDuration(DICT_RLT, clip) > 0.0 then
                    rlSnap(d, tbl)
                    PlayEntityAnim(ball, clip, DICT_RLT, 1000.0, loop, stay, false, 0.0, 136704)
                    ForceEntityAiAndAnimationUpdate(ball)
                else dbg('roulette clip missing:', clip) end
            end
            -- as in the game, the wheel and the ball start when the dealer starts the spin clip (after no more bets)
            local started = false
            local waited0 = GetGameTimer()
            runSeq(d, { 'no_more_bets', { clip = 'spin_wheel', before = function() started = true end } })
            while not started and d.rlToken == token and GetGameTimer() - waited0 < 8000 do Wait(0) end
            if d.rlToken ~= token then return end
            remaining = remaining - (GetGameTimer() - waited0) / 1000.0
            local introWheel, introBall = GetAnimDuration(DICT_RLT, 'intro_wheel'), GetAnimDuration(DICT_RLT, 'intro_ball')
            local exitLen = math.max(GetAnimDuration(DICT_RLT, 'exit_' .. n .. '_ball'), GetAnimDuration(DICT_RLT, 'exit_' .. n .. '_wheel'))
            wheel('intro_wheel', false, true)
            ballClip('intro_ball', false, true)
            local t0, shown, wheelLoop, ballLoop = GetGameTimer(), false, false, false
            local wheelAt, ballAt
            while d.rlToken == token do
                local el = (GetGameTimer() - t0) / 1000.0
                if not shown and ball and DoesEntityExist(ball) and (HasAnimEventFired(ball, GetHashKey('SHOW_BALL')) or el > 0.8) then
                    SetEntityVisible(ball, true, false)
                    ResetEntityAlpha(ball)
                    shown = true
                end
                if not wheelLoop and (HasAnimEventFired(tbl, GetHashKey('default_loop_position')) or el >= introWheel) then
                    wheel('loop_wheel', true, false)
                    wheelLoop, wheelAt = true, el
                end
                if not ballLoop and ball and ((el > 0.5 and not IsEntityPlayingAnim(ball, DICT_RLT, 'intro_ball', 3)) or el >= introBall) then
                    ballClip('loop_ball', true, false)
                    ballLoop, ballAt = true, el
                end
                if el >= remaining - exitLen - 0.3 then break end
                Wait(0)
            end
            if d.rlToken ~= token then return end
            dbg(('roulette: %s, intro wheel %.1f s (loop at %s), intro ball %.1f s (loop at %s), exit %.1f s, spin phase %.1f s'):format(tostring(v.result), introWheel, tostring(wheelAt), introBall, tostring(ballAt), exitLen, remaining))
            if not ballLoop then ballClip('loop_ball', true, false) end
            wheel('exit_' .. n .. '_wheel', false, true)
            ballClip('exit_' .. n .. '_ball', false, true)
            if ball and DoesEntityExist(ball) then SetEntityVisible(ball, true, false) end
        end)
        if not ok then print(('[rsg-casino] roulette spin: %s'):format(tostring(err))) end
    end)
end

local function spawnDealer(t)
    local female = math.random(10) > 3
    local model = GetHashKey(female and Config.Dealers.Model or Config.Dealers.ModelMale)
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local n = 0
    while not HasModelLoaded(model) and n < 60 do Wait(50) n = n + 1 end
    if not HasModelLoaded(model) then return end
    local c, h = (t.scene or t.dealer).coords, (t.scene or t.dealer).heading
    if t.game == 'roulette' then c = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h + 0.0, -0.68, 0.97, 0.0) end -- the game's dealer spot
    local ped = CreatePed(26, model, c.x, c.y, c.z, h + 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return end
    SetEntityCoordsNoOffset(ped, c.x, c.y, c.z, false, false, false)
    SetEntityHeading(ped, h + 0.0)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, not t.scene) -- a scene moves the ped itself
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedDefaultComponentVariation(ped)
    -- the game gives every dealer a voice group, without one the ped says nothing
    local voices = female and { 'S_F_Y_Casino_01_ASIAN_01', 'S_F_Y_Casino_01_ASIAN_02', 'S_F_Y_Casino_01_LATINA_01', 'S_F_Y_Casino_01_LATINA_02' }
        or { 'S_M_Y_Casino_01_WHITE_01', 'S_M_Y_Casino_01_ASIAN_01', 'S_M_Y_Casino_01_ASIAN_02' }
    local voice = voices[math.random(#voices)]
    SetPedVoiceGroup(ped, GetHashKey(voice))
    SetAmbientVoiceName(ped, voice)
    local d = { ped = ped, voice = voice, prefix = female and 'female_' or '', cfg = t }
    dealers[t.id] = d
    if t.scene then playScene(d, 'idle', true) else playDealer(d, DICT_SHARED, 'idle', 1) end
end

local function removeDealer(id)
    local d = dealers[id]
    if d then
        d.token = (d.token or 0) + 1
        clearCards(d)
        bjClear(d)
        if d.ball and DoesEntityExist(d.ball) then DeleteEntity(d.ball) end
        if d.marker and DoesEntityExist(d.marker) then DeleteEntity(d.marker) end
        if d.scene then DisposeSynchronizedScene(d.scene) end
        if DoesEntityExist(d.ped) then DeleteEntity(d.ped) end
    end
    dealers[id] = nil
end

CreateThread(function()
    if not Config.Dealers.Enabled then return end
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, t in ipairs(Config.Tables) do
            local spot = t.scene or t.dealer
            if spot then
                local near = #(pos - spot.coords) <= Config.Dealers.SpawnDistance
                local d = dealers[t.id]
                if near and not d then spawnDealer(t)
                elseif not near and d then removeDealer(t.id)
                elseif d and not t.scene and DoesEntityExist(d.ped) and not IsEntityPlayingAnim(d.ped, DICT_SHARED, d.prefix .. 'idle', 3) then
                    playDealer(d, DICT_SHARED, 'idle', 1) -- back to the idle after a one-off animation
                end
            end
        end
        Wait(1500)
    end
end)

-- Dealer reactions follow the table phase the server sends.
local lastPhase = {}
-- Nobody tells this player about the table any more, so its cards would lie there until they walk away.
function clearTable(id)
    if not id then return end
    lastPhase[id] = nil
    local d = dealers[id]
    if not d or (d.cfg.game ~= 'threecard' and d.cfg.game ~= 'blackjack') then return end
    clearCards(d)
    bjClear(d)
    runSeq(d, {}) -- idle
end
local function myRow(v)
    for _, s in ipairs(v.seats or {}) do if s.src == v.you then return s end end
end
local function sound(name) if Config.Dealers.Sounds then PlaySoundFrontend(-1, name, 'dlc_vw_table_games_frontend_sounds', true) end end

function dealerReact(v)
    if lastPhase[v.id] == v.phase then return end
    lastPhase[v.id] = v.phase
    local d = dealers[v.id]
    if not d then return end
    if v.game == 'blackjack' then
        if v.phase == 'bet' then
            bjClear(d)
            runSeq(d, {}) -- idle
            say(d, 'MINIGAME_DEALER_PLACE_BET')
        elseif v.phase == 'deal' then
            say(d, 'MINIGAME_DEALER_CLOSED_BETS')
        elseif v.phase == 'result' then
            local won, lost = false, false
            for _, s in ipairs(v.seats or {}) do
                if s.result == 'win' or s.result == 'blackjack' then won = true elseif s.result == 'lose' or s.result == 'bust' then lost = true end
            end
            local kind = won and 'bad' or (lost and 'good' or 'impartial')
            local n = math.random(3)
            local b = bjState(d)
            b.q[#b.q + 1] = { clip = { ('reaction_%s_var_0%d'):format(kind, n), ('dealer_reaction_%s_var0%d'):format(kind, n) } }
            bjPump(d)
            if not won and lost then say(d, 'MINIGAME_DEALER_WINS') end
            local me = myRow(v)
            if me and (me.result == 'win' or me.result == 'blackjack') then sound('DLC_VW_WIN_CHIPS') end
        end
    elseif v.game == 'roulette' then
        if v.phase == 'bet' then
            d.rlToken = (d.rlToken or 0) + 1 -- a spin that is still running stops
            if d.ball and DoesEntityExist(d.ball) then DeleteEntity(d.ball) d.ball = nil end
            if d.marker and DoesEntityExist(d.marker) then DeleteEntity(d.marker) end
            d.marker = nil
            runSeq(d, {}) -- idle
            say(d, 'MINIGAME_DEALER_PLACE_BET')
        elseif v.phase == 'spin' then
            rlSpin(d, v)
            say(d, 'MINIGAME_DEALER_CLOSED_BETS')
        elseif v.phase == 'result' then
            -- the marker of the game's own script (vw_prop_vw_marker_01a) lies on the winning number until the next round
            if v.result ~= nil and not (d.marker and DoesEntityExist(d.marker)) then
                local cfg = d.cfg
                local m = GetHashKey('vw_prop_vw_marker_01a')
                if not IsModelInCdimage(m) then m = GetHashKey('vw_prop_vw_marker_02a') end
                if IsModelInCdimage(m) then
                    RequestModel(m)
                    local n = 0
                    while not HasModelLoaded(m) and n < 50 do Wait(10) n = n + 1 end
                    if HasModelLoaded(m) then
                        local lx, ly = rlSpot('n:' .. v.result)
                        local c, h = cfg.scene.coords, cfg.scene.heading + 0.0
                        local o = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, lx, ly, 0.947 + 0.002)
                        d.marker = CreateObjectNoOffset(m, o.x, o.y, o.z, false, false, false)
                        SetEntityHeading(d.marker, h)
                        SetEntityCollision(d.marker, false, false)
                        FreezeEntityPosition(d.marker, true)
                        dbg('winning marker placed on', v.result)
                    end
                end
            end
            -- the dealer clears the lost chips
            runSeq(d, { 'clear_chips_intro', 'clear_chips_zone1', 'clear_chips_zone2', 'clear_chips_zone3', 'clear_chips_outro' })
            local me = myRow(v)
            if me and me.result == 'win' then sound('DLC_VW_WIN_CHIPS') end
        end
    elseif v.game == 'threecard' then
        local female = d.prefix ~= ''
        if v.phase == 'bet' then
            clearCards(d)
            runSeq(d, { { clip = 'deck_shuffle', key = 'deck' } })
            say(d, 'MINIGAME_DEALER_PLACE_BET')
        elseif v.phase == 'deal' then
            local steps = { { clip = 'deck_pick_up', key = 'deck' } }
            for _, row in ipairs(v.seats or {}) do
                if row.slot and row.slot <= 4 and row.bet > 0 then
                    steps[#steps + 1] = { clip = ('deck_deal_p%02d'):format(row.slot), key = 'p' .. row.slot, texts = row.cards }
                end
            end
            steps[#steps + 1] = { clip = 'deck_deal_self', key = 'self' }
            steps[#steps + 1] = { clip = 'deck_put_down', key = 'deck' }
            steps.label, steps.allowed = 'deal', v.remaining
            runSeq(d, steps)
            say(d, 'MINIGAME_DEALER_CLOSED_BETS')
        elseif v.phase == 'show' then
            -- the server sends every hand now: rebuild the cards with their real faces, then flip them
            local steps = { { clip = 'reveal_self', key = 'self', texts = v.dealer and v.dealer.cards, before = function() reskinCards(d, 'self', v.dealer and v.dealer.cards) end } }
            for _, row in ipairs(v.seats or {}) do
                local i = row.slot
                if i and i <= 4 and row.decided then
                    steps[#steps + 1] = { clip = ('%s_p%02d'):format(row.play and 'reveal_played' or 'reveal_folded', i), key = 'p' .. i, texts = row.cards,
                        before = function() reskinCards(d, 'p' .. i, row.cards) end }
                end
            end
            steps.label, steps.allowed = 'reveal', v.remaining
            runSeq(d, steps)
        elseif v.phase == 'result' then
            local won, lost = false, false
            for _, s in ipairs(v.seats or {}) do
                if s.result == 'win' then won = true elseif s.result == 'lose' then lost = true end
            end
            -- reaction of the dealer: a bad one when players won, a good one when the house did
            local kind = won and 'bad' or (lost and 'good' or 'impartial')
            local n = math.random(3)
            runSeq(d, { female and ('dealer_reaction_%s_var0%d'):format(kind, n) or ('reaction_%s_var_0%d'):format(kind, n) })
            if not won and lost then say(d, 'MINIGAME_DEALER_WINS') end
            local me = myRow(v)
            if me and me.result == 'win' then sound('DLC_VW_WIN_CHIPS') end
        end
    end
end

---------------------------------------------------------------- chip props (three card poker)
-- The game puts the real chip props on the table in front of each chair: ante, pair plus and play bet each have a spot (offsets from the
-- table origin and heading, and a turn, read from the decompiled script). The chip model follows the amount: a single chip when it is
-- exactly a denomination, a stack of the next lower denomination otherwise. Chips are local props, made for the players seated at the table.
local CHIP_AT = { -- [chair][bet 1 ante, 2 pair plus, 3 play] = { x, y }
    { { 0.59535, 0.200875 }, { 0.51655, 0.2268 }, { 0.689125, 0.171575 } },
    { { 0.247825, -0.123625 }, { 0.2163, -0.04745 }, { 0.2869, -0.211925 } },
    { { -0.2804, -0.109775 }, { -0.2552, -0.031225 }, { -0.30935, -0.205675 } },
    { { -0.606975, 0.249675 }, { -0.529875, 0.281425 }, { -0.69795, 0.211525 } },
}
local CHIP_YAW = { { 66.96, 66.96, 64.08 }, { 21.24, 15.48, 20.16 }, { -21.6, -25.56, -21.96 }, { -71.64, -70.2, -68.4 } }
local CHIP_DENOM = { { 10000, '10kdollar' }, { 5000, '5kdollar' }, { 1000, '1kdollar' }, { 500, '500dollar' }, { 100, '100dollar' }, { 50, '50dollar' }, { 10, '10dollar' } }
local chips = {} -- [table id] = { ['chair:bet'] = { amount, obj } }

local function chipModel(amount)
    for _, d in ipairs(CHIP_DENOM) do
        if amount >= d[1] then
            local exact = amount == d[1]
            return ('vw_prop_chip_%s_%s'):format(d[2], exact and 'x1' or 'st'), exact
        end
    end
    return 'vw_prop_chip_10dollar_x1', true
end

local function setChip(id, cfg, chair, kind, amount, spot)
    local set = chips[id]
    if not set then set = {} chips[id] = set end
    local key = chair .. ':' .. kind
    local cur = set[key]
    amount = amount or 0
    if cur and cur.amount == amount then return end
    if cur and cur.obj and DoesEntityExist(cur.obj) then DeleteEntity(cur.obj) end
    set[key] = nil
    if amount <= 0 or (not spot and not CHIP_AT[chair]) then return end
    local entry = { amount = amount }
    set[key] = entry
    CreateThread(function()
        local name, exact = chipModel(amount)
        local o, heading = cfg.scene.coords, cfg.scene.heading + 0.0
        local at = spot or CHIP_AT[chair][kind]
        local z = exact and 0.95 or 0.91 -- the game uses a height per amount (0.896 to 0.95)
        if kind == 3 and exact then z = z + 0.004 end
        if spot and spot.z then z = spot.z end
        local pos = GetOffsetFromCoordAndHeadingInWorldCoords(o.x, o.y, o.z, heading, at[1], at[2], z)
        local obj = spawnCard({ name }, pos.x, pos.y, pos.z, { x = 0.0, y = 0.0, z = spot and spot.yaw or (heading + CHIP_YAW[chair][kind]) })
        if not obj then dbg('chip model not found:', name) return end
        if set[key] ~= entry then DeleteEntity(obj) return end -- replaced while the model loaded
        FreezeEntityPosition(obj, true)
        entry.obj = obj
    end)
end

function clearChips(id)
    local set = id and chips[id]
    if not set then return end
    for _, e in pairs(set) do if e.obj and DoesEntityExist(e.obj) then DeleteEntity(e.obj) end end
    chips[id] = nil
end

function updateChips(v)
    local cfg = tableCfg[v.id]
    if not cfg or not cfg.scene then return end
    if v.game == 'roulette' then
        local want = {}
        local h = cfg.scene.heading + 0.0
        for _, row in ipairs(v.seats or {}) do
            if row.slot and row.bets then
                for key, amt in pairs(row.bets) do
                    -- the dealer takes the chips of the bets that lost once the number is known
                    local gone = v.phase == 'result' and v.result ~= nil and not rlWins(key, v.result)
                    if amt > 0 and not gone then
                        want[row.slot .. ':' .. key] = true
                        local lx, ly = rlSpot(key)
                        ly = ly + (row.slot - 2.5) * 0.003 -- a chip lies exactly on its spot; seats are told apart by the height (and a few millimetres)
                        setChip(v.id, cfg, row.slot, key, amt, { lx, ly, z = 0.947 + 0.003 * row.slot, yaw = h })
                    end
                end
            end
        end
        for k in pairs(chips[v.id] or {}) do
            if not want[k] then
                local chair = tonumber(k:match('^(%d+):'))
                if chair then setChip(v.id, cfg, chair, k:sub(#tostring(chair) + 2), 0) end
            end
        end
        return
    end
    if v.game ~= 'threecard' and v.game ~= 'blackjack' then return end
    local here = {}
    for _, row in ipairs(v.seats or {}) do
        local chair = row.slot
        if chair and chair <= 4 then
            here[chair] = true
            if v.game == 'blackjack' then
                local gone = v.phase == 'result' and (row.result == 'lose' or row.result == 'bust') -- the dealer takes those chips
                setChip(v.id, cfg, chair, 1, (not gone) and row.bet or 0, BJ_CHIP[chair][1])
            else
                local gone = v.phase == 'result' and (row.result == 'lose' or row.result == 'fold') -- the dealer takes those chips
                setChip(v.id, cfg, chair, 1, (not gone) and row.bet or 0)
                setChip(v.id, cfg, chair, 3, (not gone and row.play) and row.bet or 0)
            end
        end
    end
    for key in pairs(chips[v.id] or {}) do
        local chair = tonumber(key:match('^(%d+):'))
        if not here[chair] then setChip(v.id, cfg, chair, tonumber(key:match(':(%d+)$')), 0) end
    end
end

---------------------------------------------------------------- seated play (three card poker)
-- The player sits on the chair of the table prop, like in the game: the chair pose is read from the prop's Chair_Base_0N bone and the
-- shared player clips (sit_enter_left, idle_cardgames, sit_exit_left) and the poker player clips (bet_ante, cards_play, cards_fold) play
-- in a synchronised scene there. There is no window: a small bar shows the table, and the keys below play. The server decides everything.
local DICT_SEAT = 'anim_casino_b@amb@casino@games@shared@player@'
local DICT_TCP = 'anim_casino_b@amb@casino@games@threecardpoker@player'
local DICT_BJP = 'anim_casino_b@amb@casino@games@blackjack@player'
local DICT_RLP = 'anim_casino_b@amb@casino@games@roulette@player'
local TABLE_PROPS = {
    threecard = { 'vw_prop_casino_3cardpoker_01', 'vw_prop_casino_3cardpoker_01b' },
    roulette = { 'vw_prop_casino_roulette_01', 'vw_prop_casino_roulette_01b' },
    blackjack = { 'vw_prop_casino_blckjack_01', 'vw_prop_casino_blckjack_01b', 'h4_prop_casino_blckjack_01a', 'h4_prop_casino_blckjack_01b',
        'h4_prop_casino_blckjack_01c', 'h4_prop_casino_blckjack_01d', 'h4_prop_casino_blckjack_01e' },
}
local CHAIR = { 'Chair_Base_04', 'Chair_Base_03', 'Chair_Base_02', 'Chair_Base_01' } -- chair number 1 to 4
local KEY = { up = 172, down = 173, left = 174, right = 175, bet = 191, clear = 44, play = 38, fold = 73, double = 20, leave = 194 } -- arrows, Enter, Q, E, X, Z, Backspace
local KEEP = { 0, 1, 2, 249 } -- camera change, looking around, push to talk

local function chairPose(cfg, slot)
    local o = cfg and cfg.scene and cfg.scene.coords
    local chair = cfg and cfg.game == 'roulette' and 'Chair_Base_0' .. tostring(slot) or CHAIR[slot] -- roulette numbers its chairs the other way round
    if not o or not chair or (cfg.game == 'roulette' and slot > 4) then return nil end
    for _, name in ipairs(TABLE_PROPS[cfg.game] or {}) do
        local obj = GetClosestObjectOfType(o.x, o.y, o.z, 1.0, GetHashKey(name), false, false, false)
        if obj and obj ~= 0 and DoesEntityExist(obj) then
            local bone = GetEntityBoneIndexByName(obj, chair)
            if bone and bone ~= -1 then return GetWorldPositionOfEntityBone(obj, bone), GetEntityBoneRotation(obj, bone) end
        end
    end
    return nil
end

local function seatScene(s, dict, clip, loop, cards)
    if not s.pos or not loadDict(dict) or GetAnimDuration(dict, clip) <= 0.0 then return 0.0 end
    local old = s.scene
    if old then settleCards(s) end
    s.scene = CreateSynchronizedScene(s.pos.x, s.pos.y, s.pos.z, s.rot.x, s.rot.y, s.rot.z, 2)
    SetSynchronizedSceneLooped(s.scene, loop == true)
    TaskSynchronizedScene(PlayerPedId(), s.scene, dict, clip, 2.0, -2.0, 13, 16, 2.0, 0)
    if old then DisposeSynchronizedScene(old) restoreCards(s) end
    -- the player's own cards (the props the dealer dealt to this chair) move with the clip: lifted to look at, pushed in to play, thrown to fold
    if cards and dict == DICT_TCP then
        s.active = {}
        for i, key in ipairs(CARD_KEYS) do
            local p = cards[i]
            if p and p.obj and DoesEntityExist(p.obj) and GetAnimDuration(dict, clip .. '_card_' .. key) > 0.0 then
                FreezeEntityPosition(p.obj, false)
                PlaySynchronizedEntityAnim(p.obj, s.scene, clip .. '_card_' .. key, dict, 1000.0, -1000.0, 0, 1148846080)
                s.active[#s.active + 1] = p
            end
        end
        dbg(('%s: %d of 3 own card props animated'):format(clip, #s.active))
    end
    return GetAnimDuration(dict, clip)
end

local function ownCards(s)
    local d = dealers[s.v.id]
    return d and d.cards and d.cards['p' .. s.slot] or nil
end

-- Plays { dict, clip } steps one after another, then sits idle again. A newer sequence stops the older one.
local function seatSeq(s, steps)
    s.token = (s.token or 0) + 1
    local token = s.token
    CreateThread(function()
        local ok, err = pcall(function()
            for _, st in ipairs(steps) do
                if s.token ~= token or slim ~= s then return end
                local len = seatScene(s, st[1], st[2], false, st[3] and ownCards(s))
                if len > 0.0 then Wait(math.floor(math.min(len, 10.0) * 1000)) end
            end
            if s.token == token and slim == s then seatScene(s, DICT_SEAT, 'idle_cardgames', true) end
        end)
        if not ok then print(('[rsg-casino] seat animation: %s'):format(tostring(err))) end
    end)
end

-- A camera above the layout and the mouse as the cursor, as in the game: the screen position of the mouse is turned into a ray from the
-- camera, cut with the table top, and the closest spot of the layout becomes the target.
-- The layout camera looks straight down at the layout and is moved until the layout (with a margin) just fills the screen width. This
-- does not depend on how the game counts the field of view: the fit measures where the layout really lands on the screen.
local RL_VIEW = { x0 = -0.2, x1 = 1.45, cx = 0.625, cy = 0.31 } -- layout coordinates (from its corner at -0.097/-0.42 on the table)

-- The mouse comes from a transparent NUI page that has the focus (and keeps the game's keys going, so push to talk and the seat keys work):
-- the page reports the mouse position, clicks and the wheel. The game's own cursor controls did not follow the mouse here.
local function rlFocus(on)
    SetNuiFocus(on, on)
    SetNuiFocusKeepInput(on)
    SendNUIMessage({ action = 'aim', on = on })
end

local function rlCamOn(s)
    if s.cam or s.camOff then return end
    local cfg = tableCfg[s.v.id]
    local c, h = cfg.scene.coords, cfg.scene.heading + 0.0
    local ox, oy = RL_VIEW.cx - 0.097, RL_VIEW.cy - 0.42
    local d = 0.9
    local pos = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, ox, oy, 0.947 + d)
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, -90.0, 0.0, h, 2) -- screen right is the layout's x, screen up its y
    SetCamFov(cam, 50.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 700, true, false)
    s.cam = cam
    s.cx, s.cy = 0.5, 0.5
    s.aimUntil = GetGameTimer() + 3000 -- the camera is still moving: the spot under the mouse changes by itself
    rlFocus(true)
    CreateThread(function()
        Wait(800)
        for _ = 1, 12 do
            if s.cam ~= cam then return end
            local function pr(lx)
                local o = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, lx - 0.097, oy, 0.947)
                local on, sx = GetScreenCoordFromWorldCoord(o.x, o.y, o.z)
                return on, sx
            end
            local on1, ax = pr(RL_VIEW.x0)
            local on2, bx = pr(RL_VIEW.x1)
            local fw = math.abs((bx or 0) - (ax or 0))
            if on1 and on2 and fw > 0.01 then
                if math.abs(fw - 1.0) < 0.02 then break end
                d = d * fw
                local np = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, ox, oy, 0.947 + d)
                SetCamCoord(cam, np.x, np.y, np.z)
                dbg(('layout camera fit: the view fills %.2f of the screen width, height now %.2f m'):format(fw, d))
            end
            Wait(100)
        end
    end)
end

local function rlCamOff(s)
    if not s.cam then return end
    RenderScriptCams(false, true, 700, true, false)
    SetCamActive(s.cam, false)
    DestroyCam(s.cam, false)
    s.cam = nil
    rlFocus(false)
end

local rlCursor -- below
local RL_CELLS = {}
for r, row in ipairs(RL_ROWS) do
    for c2, key in ipairs(row) do
        if not (key == 'n:0' and r ~= 2) then RL_CELLS[#RL_CELLS + 1] = { key = key, r = r, c = c2, w = key:sub(1, 2) == 'n:' and 0.55 or 1.0 } end
    end
end
-- the inside bets between the numbers (the mouse picks the nearest point: the middle of a number, an edge, a corner)
do
    local function add(...) RL_CELLS[#RL_CELLS + 1] = { key = 'm:' .. table.concat(table.pack(...), ','), m = true, w = 1.0 } end
    for n = 1, 36 do
        if n % 3 ~= 0 then add(n, n + 1) end
        if n <= 33 then add(n, n + 3) end
        if n % 3 == 1 then add(n, n + 1, n + 2) end
        if n % 3 ~= 0 and n <= 32 then add(n, n + 1, n + 3, n + 4) end
        if n % 3 == 1 and n <= 31 then add(n, n + 1, n + 2, n + 3, n + 4, n + 5) end
    end
    for _, k in ipairs({ 'm:0,1', 'm:0,2', 'm:0,3', 'm:0,1,2', 'm:0,2,3', 'm:0,1,2,3' }) do RL_CELLS[#RL_CELLS + 1] = { key = k, m = true, w = 1.0 } end
end

for _, cell in ipairs(RL_CELLS) do cell.x, cell.y = rlSpot(cell.key) end

-- Moves the target to the bet closest to the mouse on the screen (the engine projects every bet; the mouse is controls 239/240, as in the game).
-- Only when the mouse has moved, so the arrow keys keep the bet they chose; force: a click always means the mouse.
local function rlAim(s, force)
    local nx, ny = s.cx or 0.5, s.cy or 0.5
    if not force and not Config.Debug and nx == s.ax and ny == s.ay and GetGameTimer() > (s.aimUntil or 0) then return false end
    s.ax, s.ay = nx, ny
    local cfg = tableCfg[s.v.id]
    local c, h = cfg.scene.coords, cfg.scene.heading + 0.0
    local w, hh = GetActiveScreenResolution()
    local best, bd, bx, by = nil, 1e9
    for _, cell in ipairs(RL_CELLS) do
        local o = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, cell.x, cell.y, 0.947)
        local on, sx, sy = GetScreenCoordFromWorldCoord(o.x, o.y, o.z)
        if on then
            if Config.Debug and not cell.m then DrawRect(sx, sy, 0.004, 0.007, 255, 255, 0, 255) end -- debug: where every bet is on the screen
            local dd = (((sx - nx) * w / hh) ^ 2 + (sy - ny) ^ 2) * (cell.w or 1.0)
            if dd < bd then best, bd, bx, by = cell, dd, sx, sy end
        end
    end
    if Config.Debug and GetGameTimer() > (s.dbgAt or 0) then
        s.dbgAt = GetGameTimer() + 1000
        print(('[rsg-casino] aim: mouse %.2f/%.2f -> %s at %.2f/%.2f'):format(nx, ny, best and best.key or '?', bx or -1, by or -1))
    end
    if not best then return false end
    if best.m then
        if s.mkey == best.key then return false end
        s.mkey = best.key
        return true
    end
    if s.mkey or best.r ~= s.cr or best.c ~= s.cc then s.mkey = nil s.cr, s.cc = best.r, best.c return true end
    return false
end

local function rlLabel(key)
    local n = key:match('^n:(%d+)$')
    if n then
        n = tonumber(n)
        return n == 0 and '0' or (tostring(n) .. ' ' .. (RL_REDS[n] and L('red') or L('black')))
    end
    if key:sub(1, 2) == 'm:' then
        local l = rlNumbers(key)
        local kind = ({ 'rl_split', 'rl_street', 'rl_corner', false, 'rl_sixline' })[#l]
        if l[1] == 0 then kind = #l == 2 and 'rl_split' or #l == 3 and 'rl_trio' or 'rl_basket' end
        local nums = {}
        for i, v in ipairs(l) do nums[i] = tostring(v) end
        return L(kind or 'rl_split', table.concat(nums, '-'))
    end
    local c, d = key:match('^c(%d)$'), key:match('^d(%d)$')
    if c then return L('rl_column', c) end
    if d then return ({ '1-12', '13-24', '25-36' })[tonumber(d)] end
    if key == 'low' then return '1-18' elseif key == 'high' then return '19-36' end
    return L(key)
end

function rlCursor(s)
    if s.v.phase ~= 'bet' then -- no ghost chip once the bets are closed
        if s.ghost and DoesEntityExist(s.ghost) then DeleteEntity(s.ghost) end
        s.ghost = nil
        return
    end
    local row = RL_ROWS[s.cr]
    local col = math.max(1, math.min(s.cc, #row))
    s.key = s.mkey or row[col]
    s.target = rlLabel(s.key)
    -- the ghost chip (the one you would place) lies under the mouse, or on the spot of the target when the keys are used
    local cfg = tableCfg[s.v.id]
    local lx, ly = rlSpot(s.key)
    local c, h = cfg.scene.coords, cfg.scene.heading + 0.0
    local o = GetOffsetFromCoordAndHeadingInWorldCoords(c.x, c.y, c.z, h, lx, ly, 0.947 + 0.004)
    local name = chipModel(s.amounts[s.idx] or 1)
    if s.ghost and (s.ghostName ~= name or not DoesEntityExist(s.ghost)) then
        if DoesEntityExist(s.ghost) then DeleteEntity(s.ghost) end
        s.ghost = nil
    end
    if not s.ghost and not s.ghostBusy then
        s.ghostBusy = true -- the model wait below yields: a second call must not create a second chip
        local m = GetHashKey(name)
        if not IsModelInCdimage(m) then s.ghostBusy = false dbg('ghost chip model not found:', name) return end
        RequestModel(m)
        local n = 0
        while not HasModelLoaded(m) and n < 50 do Wait(10) n = n + 1 end
        if HasModelLoaded(m) then
            if s.ghost and DoesEntityExist(s.ghost) then DeleteEntity(s.ghost) end
            s.ghost = CreateObjectNoOffset(m, o.x, o.y, o.z, false, false, false)
            s.ghostName = name
            SetEntityCollision(s.ghost, false, false)
            SetEntityAlpha(s.ghost, 150, false)
        end
        s.ghostBusy = false
    end
    if s.ghost and DoesEntityExist(s.ghost) then SetEntityCoordsNoOffset(s.ghost, o.x, o.y, o.z, false, false, false) SetEntityHeading(s.ghost, h) end
end

local function sendBar(s)
    if s.rl then rlCursor(s) end
    SendNUIMessage({ action = 'bar', labels = labels, table = s.v, amount = s.amounts[s.idx], target = s.rl and s.target or nil, cam = s.cam ~= nil })
end

local function rlPlace(s)
    if not s or not s.rl or s.v.phase ~= 'bet' or s.placing then return end
    s.placing = true
    CreateThread(function()
        local amt = s.amounts[s.idx]
        local r = Callback.await('bet', s.key, amt)
        if r and r.ok then
            seatSeq(s, { { DICT_RLP, 'READY_UP_' .. (amt >= s.v.min * 10 and 'HIGH' or amt >= s.v.min * 3 and 'MID' or 'NO') .. '_BET_INTRO_SEAT' .. s.slot } })
        else notify(L(r and r.err or 'err_generic'), 'error') end
        s.placing = false
    end)
end


local function slimKeys(s)
    CreateThread(function()
        local busy = false
        local function run(fn) if busy then return end busy = true CreateThread(function() fn() busy = false end) end
        while slim == s do
            DisableAllControlActions(0)
            for _, c in ipairs(KEEP) do EnableControlAction(0, c, true) end
            for _, c in pairs(KEY) do EnableControlAction(0, c, true) end
            if IsEntityDead(PlayerPedId()) then TriggerEvent('rsg-casino:client:close') break end
            local ok, err = pcall(function()
            local v, me = s.v, myRow(s.v)
            -- blackjack: hit (E), stand (X) or double (Z) on your turn, once the dealer has dealt what was asked before
            local bjAction
            if s.bj and v.phase == 'play' and v.turn == v.you and not (dealers[v.id] and dealers[v.id].playing) then
                if IsControlJustPressed(0, KEY.play) then bjAction = 'hit'
                elseif IsControlJustPressed(0, KEY.fold) then bjAction = 'stand'
                elseif IsControlJustPressed(0, KEY.double) and me and me.cards and #me.cards == 2 then bjAction = 'double' end
            end
            if IsControlJustPressed(0, KEY.leave) then
                run(close)
                s.quit = true
            elseif s.rl and IsControlJustPressed(0, KEY.double) then
                s.camOff = s.cam ~= nil
                if s.camOff then rlCamOff(s) elseif v.phase == 'bet' then rlCamOn(s) end
                sendBar(s)
            elseif s.rl and v.phase == 'bet' and s.cam and rlAim(s) then
                sendBar(s)
            elseif s.rl and v.phase == 'bet' and (IsControlJustPressed(0, KEY.up) or IsControlJustPressed(0, KEY.down) or IsControlJustPressed(0, KEY.left) or IsControlJustPressed(0, KEY.right)) then
                if IsControlJustPressed(0, KEY.up) then s.cr = math.max(1, s.cr - 1)
                elseif IsControlJustPressed(0, KEY.down) then s.cr = math.min(#RL_ROWS, s.cr + 1) end
                s.mkey = nil -- the arrows move over the single bets
                local row = RL_ROWS[s.cr]
                s.cc = math.max(1, math.min(s.cc, #row))
                if IsControlJustPressed(0, KEY.left) then s.cc = s.cc > 1 and s.cc - 1 or #row
                elseif IsControlJustPressed(0, KEY.right) then s.cc = s.cc < #row and s.cc + 1 or 1 end
                sendBar(s)
            elseif s.rl and v.phase == 'bet' and (IsControlJustPressed(0, KEY.play) or IsControlJustPressed(0, KEY.fold)) then
                s.idx = IsControlJustPressed(0, KEY.play) and s.idx % #s.amounts + 1 or (s.idx - 2) % #s.amounts + 1
                sendBar(s)
            elseif s.rl and v.phase == 'bet' and IsControlJustPressed(0, KEY.bet) then
                rlPlace(s)
            elseif v.phase == 'bet' and IsControlJustPressed(0, KEY.right) then
                s.idx = s.idx % #s.amounts + 1
                sendBar(s)
            elseif v.phase == 'bet' and IsControlJustPressed(0, KEY.left) then
                s.idx = (s.idx - 2) % #s.amounts + 1
                sendBar(s)
            elseif v.phase == 'bet' and IsControlJustPressed(0, KEY.bet) then
                run(function()
                    local r = Callback.await('bet', 'main', s.amounts[s.idx])
                    if r and r.ok then
                        if s.bj then seatSeq(s, { { DICT_BJP, s.amounts[s.idx] > v.min * 5 and 'place_bet_large' or 'place_bet_small' } })
                        else seatSeq(s, { { DICT_TCP, 'bet_ante' } }) end
                    else notify(L(r and r.err or 'err_generic'), 'error') end
                end)
            elseif v.phase == 'bet' and me and me.bet > 0 and IsControlJustPressed(0, KEY.clear) then
                run(function() Callback.await('clear') end)
            elseif bjAction then
                run(function()
                    local r = Callback.await('act', bjAction)
                    if r and r.ok then
                        seatSeq(s, { { DICT_BJP, ({ hit = 'request_card', stand = 'decline_card_001', double = 'place_bet_double_down' })[bjAction] } })
                    else notify(L(r and r.err or 'err_generic'), 'error') end
                end)
            elseif v.phase == 'decide' and me and me.bet > 0 and not me.decided and (IsControlJustPressed(0, KEY.play) or IsControlJustPressed(0, KEY.fold)) then
                local action = IsControlJustPressed(0, KEY.play) and 'play' or 'fold'
                run(function()
                    local r = Callback.await('act', action)
                    if r and r.ok then seatSeq(s, { { DICT_TCP, action == 'play' and 'cards_play' or 'cards_fold', true } }) else notify(L(r and r.err or 'err_generic'), 'error') end
                end)
            end
            end)
            -- an error here must never end the game: it is printed and the keys keep working
            if not ok then print(('[rsg-casino] seated keys: %s'):format(tostring(err))) end
            if s.quit then break end
            Wait(0)
        end
    end)
end

function slimOpen(v)
    local me = myRow(v)
    local s = { v = v, idx = 1, amounts = {}, slot = me and me.slot or 1, bj = v.game == 'blackjack', rl = v.game == 'roulette', cr = 3, cc = 6 }
    for _, m in ipairs({ 1, 2, 5, 10, 20 }) do
        local n = v.min * m
        if n <= v.max and s.amounts[#s.amounts] ~= n then s.amounts[#s.amounts + 1] = n end
    end
    s.pos, s.rot = chairPose(tableCfg[v.id], s.slot) -- nil when the prop is not found: the player then plays standing
    slim, isOpen = s, true
    if s.pos then seatSeq(s, { { DICT_SEAT, 'sit_enter_left' } }) end
    if s.rl and v.phase == 'bet' then rlCamOn(s) end
    sendBar(s)
    slimKeys(s)
end

function slimUpdate(v)
    local s = slim
    if not s then return end
    local was = s.v.phase
    s.v = v
    if v.phase ~= was then
        if s.rl then
            if v.phase == 'bet' then rlCamOn(s) else rlCamOff(s) end
            if v.phase == 'result' then
                local me = myRow(v)
                local lvl = me and me.result == 'win' and ((me.won or 0) >= (me.bet or 1) * 5 and 'GREAT' or 'GOOD') or me and me.result == 'lose' and 'BAD' or nil
                if lvl then seatSeq(s, { { DICT_RLP, 'REACTION_' .. lvl .. '_VAR01_SEAT' .. s.slot } }) end
            end
        end
        if v.phase == 'bet' then
            seatSeq(s, {}) -- the old cards are gone: lean back to the idle sit
        end
        -- once the dealer has dealt, pick the cards up to look at them (they are real props on the table, there is no card display)
        if v.phase == 'decide' then
            local me = myRow(v)
            if me and me.bet > 0 then
                CreateThread(function()
                    local d = dealers[v.id]
                    local n = 0
                    while slim == s and s.v.phase == 'decide' and d and d.playing and n < 400 do Wait(100) n = n + 1 end
                    if slim ~= s or s.v.phase ~= 'decide' then return end
                    s.token = (s.token or 0) + 1
                    local own = ownCards(s)
                    if not own then dbg('no card props for chair', s.slot, '(dealer ped missing or clips missing)') end
                    local len = seatScene(s, DICT_TCP, 'cards_idle', true, own)
                    if len > 0.0 then sendBar(s) end
                end)
            end
        end
    end
    sendBar(s)
end

function slimClose()
    local s = slim
    if not s then return end
    slim = nil
    if s.ghost and DoesEntityExist(s.ghost) then DeleteEntity(s.ghost) end
    rlCamOff(s)
    local ped = PlayerPedId()
    local old = s.scene
    s.scene = nil
    if s.pos and loadDict(DICT_SEAT) and GetAnimDuration(DICT_SEAT, 'sit_exit_left') > 0.0 then
        local sc = CreateSynchronizedScene(s.pos.x, s.pos.y, s.pos.z, s.rot.x, s.rot.y, s.rot.z, 2)
        TaskSynchronizedScene(ped, sc, DICT_SEAT, 'sit_exit_left', 2.0, -2.0, 13, 16, 2.0, 0)
        SetTimeout(math.floor(math.min(GetAnimDuration(DICT_SEAT, 'sit_exit_left'), 4.0) * 1000), function()
            DisposeSynchronizedScene(sc)
            ClearPedTasks(ped)
        end)
    else
        ClearPedTasks(ped)
    end
    if old then DisposeSynchronizedScene(old) end
end

---------------------------------------------------------------- table props
-- The game's script creates the roulette tables itself (only when there is none near the spot), with a tint and forced into the
-- gaming floor room of the interior. The same here, locally, while the player is near.
local setTint = SetObjectTintIndex or SetObjectTextureVariation -- the same native under its two names
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for _, t in ipairs(Config.Tables) do
            if t.prop and t.scene then
                local c = t.scene.coords
                local near = #(pos - c) <= Config.Dealers.SpawnDistance
                local obj = tableProps[t.id]
                if near and not obj then
                    local model = GetHashKey(t.prop.model)
                    if IsModelInCdimage(model) then
                        RequestModel(model)
                        local n = 0
                        while not HasModelLoaded(model) and n < 60 do Wait(50) n = n + 1 end
                        if HasModelLoaded(model) then
                            local there = GetClosestObjectOfType(c.x, c.y, c.z, 1.0, model, false, false, false)
                            if there and there ~= 0 and DoesEntityExist(there) then
                                tableProps[t.id] = -1 -- the interior already has one
                            else
                                local o = CreateObjectNoOffset(model, c.x, c.y, c.z, false, false, false)
                                if o and o ~= 0 then
                                    SetEntityHeading(o, t.scene.heading + 0.0)
                                    setTint(o, t.prop.tint or 0)
                                    FreezeEntityPosition(o, true)
                                    local interior = GetInteriorAtCoords(c.x, c.y, c.z)
                                    if interior and interior ~= 0 and t.prop.room then ForceRoomForEntity(o, interior, GetHashKey(t.prop.room)) end
                                    tableProps[t.id] = o
                                    dbg('table prop created:', t.id, t.prop.model)
                                end
                            end
                            SetModelAsNoLongerNeeded(model)
                        else dbg('table model did not load:', t.prop.model) end
                    else dbg('table model not found:', t.prop.model) end
                elseif not near and obj then
                    if obj ~= -1 and DoesEntityExist(obj) then DeleteEntity(obj) end
                    tableProps[t.id] = nil
                end
            end
        end
        Wait(1500)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, o in pairs(tableProps) do if o ~= -1 and DoesEntityExist(o) then DeleteEntity(o) end end
end)

---------------------------------------------------------------- Video wall
-- The game plays its playlists on the render target CasinoScreen_01, linked to the prop vw_vwint01_video_overlay (am_mp_casino)
local drawOnTarget = DrawSpriteNamedRendertarget or DrawInteractiveSprite -- the same native under its two names
local wallId, wallTarget, wallWinUntil, wallList = nil, 'CasinoScreen_01', 0, nil

local function wallPlaylist()
    local W = Config.Walls
    if wallWinUntil > GetGameTimer() then return 'CASINO_WIN_PL' end
    if W.playlist ~= 'auto' then return W.playlist end
    local _, m = GetLocalTime() -- os is not available on the client
    if m == 10 then return 'CASINO_HLW_PL' end
    if m == 12 or m == 1 then return 'CASINO_SNWFLK_PL' end
    return 'CASINO_DIA_PL'
end

local function wallRelease()
    if wallId then
        if IsNamedRendertargetRegistered(wallTarget) then ReleaseNamedRendertarget(wallTarget) end
        SetTvChannel(-1)
        wallId, wallList = nil, nil
    end
end

local function wallWin()
    if Config.Walls and Config.Walls.enabled and wallId then wallWinUntil = GetGameTimer() + (Config.Walls.winSeconds or 12) * 1000 end
end

CreateThread(function()
    local W = Config.Walls
    local P = Config.Podium
    if not (W and W.enabled and P) then return end
    while true do
        local wait = 1500
        local dist = #(GetEntityCoords(PlayerPedId()) - P.coords)
        if dist < (W.range or 90.0) then
            if not wallId then
                RequestStreamedTextureDict('Prop_Screen_Vinewood', false)
                if not IsNamedRendertargetRegistered(wallTarget) then RegisterNamedRendertarget(wallTarget, false) end
                if not IsNamedRendertargetLinked(GetHashKey('vw_vwint01_video_overlay')) then LinkNamedRendertarget(GetHashKey('vw_vwint01_video_overlay')) end
                local id = GetNamedRendertargetRenderId(wallTarget)
                if id and id ~= -1 and HasStreamedTextureDictLoaded('Prop_Screen_Vinewood') then wallId = id dbg('video wall on', id) end
            end
            if wallId then
                local want = wallPlaylist()
                if want ~= wallList then
                    wallList = want
                    SetTvChannelPlaylist(0, want, true)
                    SetTvAudioFrontend(false)
                    SetTvVolume(W.volume or -100.0)
                    SetTvChannel(0)
                end
                wait = 0
                SetTextRenderId(wallId)
                SetScriptGfxDrawOrder(4)
                SetScriptGfxDrawBehindPausemenu(true)
                drawOnTarget('Prop_Screen_Vinewood', 'BG_Wall_Colour_4x4', 0.25, 0.5, 0.5, 1.0, 0.0, 255, 255, 255, 255, 0)
                DrawTvChannel(0.5, 0.5, 1.0, 1.0, 0.0, 255, 255, 255, 255)
                SetTextRenderId(GetDefaultScriptRendertargetRenderId())
            end
        elseif wallId then
            wallRelease()
        end
        Wait(wait)
    end
end)

---------------------------------------------------------------- Podium car
-- The game's podium (vw_prop_vw_casino_podium_01a) lies in the map; its script attaches the prize car to it and turns the podium by 4 degrees
-- a second. Here the car is a local, locked display model, made while the player is near and removed when they leave.
local podiumCar, podiumProp, podiumOwned, podiumHeading = nil, nil, false, 0.0

local function podiumClear()
    if podiumCar and DoesEntityExist(podiumCar) then DeleteEntity(podiumCar) end
    podiumCar = nil
    if podiumProp and podiumOwned and DoesEntityExist(podiumProp) then DeleteEntity(podiumProp) end
    podiumProp, podiumOwned = nil, false
end

local function podiumBuild()
    local P = Config.Podium
    local pm = GetHashKey('vw_prop_vw_casino_podium_01a')
    if not (podiumProp and DoesEntityExist(podiumProp)) then
        local e = GetClosestObjectOfType(P.coords.x, P.coords.y, P.coords.z, 1.0, pm, false, false, false)
        if e and e ~= 0 and DoesEntityExist(e) then
            podiumProp, podiumOwned = e, false
        elseif IsModelInCdimage(pm) then
            RequestModel(pm)
            local n = 0
            while not HasModelLoaded(pm) and n < 100 do Wait(10) n = n + 1 end
            if not HasModelLoaded(pm) then return end
            podiumProp, podiumOwned = CreateObjectNoOffset(pm, P.coords.x, P.coords.y, P.coords.z, false, false, false), true
            FreezeEntityPosition(podiumProp, true)
        else
            return dbg('podium prop not found')
        end
    end
    local vm = GetHashKey(P.model)
    if not IsModelInCdimage(vm) then return dbg('podium car model not found:', P.model) end
    RequestModel(vm)
    local n = 0
    while not HasModelLoaded(vm) and n < 200 do Wait(10) n = n + 1 end
    if not HasModelLoaded(vm) then return end
    local veh = CreateVehicle(vm, P.carCoords.x, P.carCoords.y, P.carCoords.z, P.heading, false, false)
    if not veh or veh == 0 then return end
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleEngineOn(veh, false, true, true)
    SetVehicleRadioEnabled(veh, false)
    SetVehicleColours(veh, P.colour[1] or 12, P.colour[2] or 12)
    SetEntityCollision(veh, false, false)
    FreezeEntityPosition(veh, true)
    local off = P.zOffset
    if not off then
        local mn = GetModelDimensions(vm)
        local _, pmax = GetModelDimensions(GetEntityModel(podiumProp))
        -- podium top (its origin is at the base, not the top) plus the car's wheel clearance
        off = (pmax and pmax.z or 0.0) - mn.z + (P.zExtra or 0.0)
    end
    AttachEntityToEntity(veh, podiumProp, -1, 0.0, 0.0, off, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
    SetModelAsNoLongerNeeded(vm)
    podiumCar = veh
    dbg('podium car', P.model, 'height', off, 'podium top', podiumProp and select(2, GetModelDimensions(GetEntityModel(podiumProp))).z)
end

CreateThread(function()
    local P = Config.Podium
    if not (P and P.enabled) then return end
    while true do
        local dist = #(GetEntityCoords(PlayerPedId()) - P.coords)
        if dist < 70.0 and not (podiumCar and DoesEntityExist(podiumCar)) then podiumBuild() end
        if dist >= 90.0 and (podiumCar or podiumProp) then podiumClear() end
        if podiumCar and podiumProp and DoesEntityExist(podiumProp) and dist < 40.0 then
            -- turn the podium (and with it the car) every frame while the player is in the hall
            while #(GetEntityCoords(PlayerPedId()) - P.coords) < 40.0 and podiumProp and DoesEntityExist(podiumProp) do
                podiumHeading = (podiumHeading + P.spin * GetFrameTime()) % 360.0
                SetEntityHeading(podiumProp, podiumHeading)
                Wait(0)
            end
        end
        Wait(dist < 90.0 and 1500 or 4000)
    end
end)

---------------------------------------------------------------- Lucky Wheel
-- The game's wheel (vw_prop_vw_luckywheel_02a) is created by its own script, so it is spawned here, near the player only. Its turn is the
-- game's: rotation about its y axis, an ease-out cubic from the start angle to the prize segment (18 degrees per segment, the picture
-- turning the other way). The player uses the game's own clips of the wheel animation dictionary.
local WHEEL_MODEL = 'vw_prop_vw_luckywheel_02a'
local wheelObj, wheelAngle, wheelBusy, wheelOwned = nil, 0.0, false, false

-- The printed amounts: the game's decal sheet is replaced by images/wheel_decal.png (the same sheet with the amounts divided by 10).
-- The runtime texture is made once; the swap is set again whenever the wheel is created (and a few times after, as the game's texture
-- dictionary can still be loading). /wheeltex [dict] [texture] re-applies it and prints what happened, to try other names without a restart.
local wheelTexReady, wheelTexSwapped
local function wheelTexture(dict, name, verbose)
    local T = Config.Wheel.texture
    if not T or not T.enabled then return end
    local function out(...) if verbose or Config.Debug then print('[rsg-casino] wheel texture:', ...) end end
    if wheelTexReady == nil then
        wheelTexReady = false
        if not LoadResourceFile(GetCurrentResourceName(), T.file) then print('[rsg-casino] wheel texture: ' .. T.file .. ' is missing (see the README)') return end
        local ok, err = pcall(function()
            local txd = CreateRuntimeTxd('rsg_casino_wheel')
            CreateRuntimeTextureFromImage(txd, 'decal', T.file)
        end)
        if not ok then print('[rsg-casino] wheel texture: the runtime texture could not be made:', err) return end
        wheelTexReady = true
    end
    if not wheelTexReady then return out('not ready (file missing or runtime texture failed, see the first message)') end
    dict, name = dict or T.dict, name or T.name
    -- the game only knows the texture while its dictionary is loaded: ask for it by name and wait (it is the one the wheel itself uses)
    RequestStreamedTextureDict(dict, false)
    local n = 0
    while not HasStreamedTextureDictLoaded(dict) and n < 60 do Wait(50) n = n + 1 end
    local loaded = HasStreamedTextureDictLoaded(dict)
    out('dictionary', dict, loaded and 'loaded' or 'NOT loaded (no streamed dictionary of that name)')
    if not loaded then return end
    if wheelTexSwapped then RemoveReplaceTexture(wheelTexSwapped[1], wheelTexSwapped[2]) wheelTexSwapped = nil end
    local ok, err = pcall(AddReplaceTexture, dict, name, 'rsg_casino_wheel', 'decal')
    if not ok then return out('AddReplaceTexture failed:', err) end
    wheelTexSwapped = { dict, name }
    out('swap set for', dict, name, '(if the game printed "Could not find original texture" above, the texture name is wrong)')
end

RegisterCommand('wheeltex', function(_, args) wheelTexture(args[1], args[2], true) end, false)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and wheelTexSwapped then RemoveReplaceTexture(wheelTexSwapped[1], wheelTexSwapped[2]) end
end)

local function wheelEntity()
    if wheelObj and DoesEntityExist(wheelObj) then return wheelObj end
    local c = Config.Wheel.coords
    local e = GetClosestObjectOfType(c.x, c.y, c.z, 1.0, GetHashKey(WHEEL_MODEL), false, false, false)
    if e and e ~= 0 and DoesEntityExist(e) then wheelObj = e return e end
    return nil
end

CreateThread(function()
    if not Config.Wheel.enabled then return end
    local c = Config.Wheel.coords
    while true do
        local near = #(GetEntityCoords(PlayerPedId()) - c) < 60.0
        if near and not wheelEntity() then
            local m = GetHashKey(WHEEL_MODEL)
            if IsModelInCdimage(m) then
                RequestModel(m)
                local n = 0
                while not HasModelLoaded(m) and n < 100 do Wait(10) n = n + 1 end
                if HasModelLoaded(m) then
                    wheelObj = CreateObjectNoOffset(m, c.x, c.y, c.z, false, false, false)
                    wheelOwned = true
                    FreezeEntityPosition(wheelObj, true)
                    SetEntityCollision(wheelObj, true, true)
                    wheelAngle = 0.0
                    SetEntityRotation(wheelObj, 0.0, 0.0, 0.0, 2, true)
                    wheelTexture()
                    SetTimeout(1500, function() wheelTexture() end)
                    SetTimeout(5000, function() wheelTexture() end)
                end
            end
        elseif not near and wheelObj and DoesEntityExist(wheelObj) then
            if wheelOwned then DeleteEntity(wheelObj) end
            wheelObj, wheelOwned = nil, false
        end
        Wait(near and 2000 or 4000)
    end
end)

local function wheelDict()
    local female = GetEntityModel(PlayerPedId()) == GetHashKey('mp_f_freemode_01')
    return 'anim_casino_a@amb@casino@games@lucky7wheel@' .. (female and 'female' or 'male')
end

-- Plays one clip of the wheel dictionary on the player in a local scene at the wheel; waits for it to end unless it loops.
local function wheelClip(dict, clip, loop, maxSecs)
    local sp = Config.Wheel.stand
    local ped = PlayerPedId()
    local scene = CreateSynchronizedScene(sp.x, sp.y, sp.z, 0.0, 0.0, 0.0, 2)
    SetSynchronizedSceneLooped(scene, loop and true or false)
    SetSynchronizedSceneHoldLastFrame(scene, false)
    TaskSynchronizedScene(ped, scene, dict, clip, 4.0, -4.0, 5, 0, 1000.0, 0)
    dbg('wheel clip', clip)
    if loop then return scene end
    local t0 = GetGameTimer()
    while IsSynchronizedSceneRunning(scene) and GetSynchronizedScenePhase(scene) < 0.97 and GetGameTimer() - t0 < (maxSecs or 8) * 1000 do Wait(30) end
    return scene
end

-- The wheel's own turn: an ease-out cubic to the segment, as the game's script does.
local function wheelTurn(obj, seg, secs)
    local target = wheelAngle + 360.0 * 4 + ((18.0 * seg - wheelAngle) % 360.0)
    local from = wheelAngle
    local t0 = GetGameTimer()
    while true do
        local t = math.min(1.0, (GetGameTimer() - t0) / (secs * 1000.0))
        local p = 1.0 - (1.0 - t) ^ 3
        local ang = from + (target - from) * p
        if DoesEntityExist(obj) then SetEntityRotation(obj, 0.0, -ang, 0.0, 2, true) end
        if t >= 1.0 then break end
        Wait(0)
    end
    wheelAngle = (18.0 * seg) % 360.0
    if DoesEntityExist(obj) then SetEntityRotation(obj, 0.0, -wheelAngle, 0.0, 2, true) end
end

local function wheelClock(secs)
    secs = math.ceil(secs)
    local h, m = secs // 3600, (secs % 3600) // 60
    if h >= 24 then return ('%dd %dh'):format(h // 24, h % 24) end
    return h > 0 and ('%dh %dm'):format(h, m) or ('%dm'):format(math.max(1, m))
end

local function useWheel()
    if wheelBusy or not Config.Wheel.enabled then return end
    if slim or isOpen then return notify(L('err_busy'), 'warn') end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return end
    local obj = wheelEntity()
    if not obj then return notify(L('err_generic'), 'error') end
    wheelBusy = true
    dbg('wheel: asking the server (a missing answer after 15 s means server/wheel.lua is not loaded: run refresh, then restart rsg-casino)')
    local r = Callback.await('wheelSpin')
    dbg('wheel: answer', r and r.ok, r and r.err, r and r.seg)
    if not (r and r.ok) then
        wheelBusy = false
        if r and r.wait then return notify(L('wheel_wait', wheelClock(r.wait)), 'warn') end
        return notify(L(r and r.err or 'err_generic'), 'error')
    end
    CreateThread(function()
        local dict = wheelDict()
        RequestAnimDict(dict)
        local n = 0
        while not HasAnimDictLoaded(dict) and n < 100 do Wait(20) n = n + 1 end
        local ok = HasAnimDictLoaded(dict)
        if ok then
            local secs = 9.0
            wheelClip(dict, 'Enter_to_ArmRaisedIDLE')
            local turning = true
            CreateThread(function() wheelTurn(obj, r.seg, secs) turning = false end)
            wheelClip(dict, 'ArmRaisedIDLE_to_SpinningIDLE_Med', false, 6)
            wheelClip(dict, 'SpinningIDLE_Medium', true)
            local t0 = GetGameTimer()
            while turning and GetGameTimer() - t0 < 20000 do Wait(50) end
            wheelClip(dict, r.big and 'Win_Big' or 'Win', false, 6)
            if r.big then wallWin() end
            sound('DLC_VW_WIN_CHIPS')
            SendNUIMessage({ action = 'wheel', labels = labels, kind = r.kind, amount = r.amount, item = r.item })
            wheelClip(dict, 'Exit_to_Standing', false, 5)
        else
            -- no clips: the wheel still turns and the prize is shown
            wheelTurn(obj, r.seg, 7.0)
            sound('DLC_VW_WIN_CHIPS')
            SendNUIMessage({ action = 'wheel', labels = labels, kind = r.kind, amount = r.amount, item = r.item })
        end
        ClearPedTasks(PlayerPedId())
        RemoveAnimDict(dict)
        Wait(5000)
        wheelBusy = false
    end)
end

---------------------------------------------------------------- Inside Track
-- The game's own horse racing screens (am_mp_casino): the console is a full screen scaleform movie (HORSE_RACING_CONSOLE) driven by input
-- events, the wall is HORSE_RACING_WALL on the render target casinoscreen_02 of the prop vw_vwint01_betting_screen. The server draws the race.
local hrOpen, hrBusy = false, false
local hr = {}            -- the open session: console, wall, horses, odds, bet, horse, screen, state
local hrWallMovie, hrWallId, hrWallTarget = nil, nil, 'casinoscreen_02'

local function sfLoad(name)
    local m = RequestScaleformMovieWithIgnoreSuperWidescreen and RequestScaleformMovieWithIgnoreSuperWidescreen(name) or RequestScaleformMovie(name)
    local n = 0
    while not HasScaleformMovieLoaded(m) and n < 300 do Wait(10) n = n + 1 end
    return HasScaleformMovieLoaded(m) and m or nil
end

local function sfCall(m, method, ...)
    if not m then return end
    BeginScaleformMovieMethod(m, method)
    for _, a in ipairs({ ... }) do
        if math.type(a) == 'integer' then ScaleformMovieMethodAddParamInt(a)
        elseif type(a) == 'number' then ScaleformMovieMethodAddParamFloat(a)
        elseif type(a) == 'boolean' then ScaleformMovieMethodAddParamBool(a) end
    end
    EndScaleformMovieMethod()
end

local function hrLabel(label)
    BeginTextCommandScaleformString(label)
    EndTextCommandScaleformString()
end

local function hrPayout() local odds = hr.odds and hr.odds[hr.horse or 0] or 0 return hr.bet + hr.bet * odds end

local function hrStep(bet) return bet >= 1000 and 500 or 100 end

local function hrValues(m, single)
    if not m then return end
    BeginScaleformMovieMethod(m, 'SET_BETTING_VALUES')
    ScaleformMovieMethodAddParamInt((hr.horse or 0) > 0 and hr.horse or 0)
    ScaleformMovieMethodAddParamInt(hr.bet)
    ScaleformMovieMethodAddParamInt(hr.chips)
    ScaleformMovieMethodAddParamInt((hr.horse or 0) > 0 and hrPayout() or 0)
    ScaleformMovieMethodAddParamBool(single)
    EndScaleformMovieMethod()
end

local function hrHorses(m)
    if not m then return end
    sfCall(m, 'CLEAR_ALL_PLAYERS')
    for i, id in ipairs(hr.horses) do
        local h = HorseData[id]
        BeginScaleformMovieMethod(m, 'SET_HORSE')
        ScaleformMovieMethodAddParamInt(i)
        hrLabel(h[6])
        if h[1] == 1 then hrLabel('IT_EVENS') else ScaleformMovieMethodAddParamPlayerNameString(h[1] .. '/1') end
        ScaleformMovieMethodAddParamInt(h[2])
        ScaleformMovieMethodAddParamInt(h[3])
        ScaleformMovieMethodAddParamInt(h[4])
        ScaleformMovieMethodAddParamInt(h[5])
        EndScaleformMovieMethod()
    end
    sfCall(m, 'SET_RACE_TYPE', true)
    hrValues(m, true)
end

local function hrScreen(m, n) sfCall(m, 'SHOW_SCREEN', n) end

local function hrWallStart()
    local H = Config.Horse
    if hrWallMovie or #(GetEntityCoords(PlayerPedId()) - H.wall) > H.wallRange then return end
    if not IsNamedRendertargetRegistered(hrWallTarget) then RegisterNamedRendertarget(hrWallTarget, false) end
    if not IsNamedRendertargetLinked(GetHashKey('vw_vwint01_betting_screen')) then LinkNamedRendertarget(GetHashKey('vw_vwint01_betting_screen')) end
    hrWallId = GetNamedRendertargetRenderId(hrWallTarget)
    if not hrWallId or hrWallId == -1 then return dbg('inside track: wall screen not found') end
    hrWallMovie = sfLoad('HORSE_RACING_WALL')
    if hrWallMovie then SetScaleformMovieToUseSuperLargeRt(hrWallMovie, true) end
end

local function hrWallStop()
    if hrWallMovie then
        SetScaleformMovieAsNoLongerNeeded(hrWallMovie)
        hrWallMovie = nil
    end
    if IsNamedRendertargetRegistered(hrWallTarget) then ReleaseNamedRendertarget(hrWallTarget) end
    hrWallId = nil
end

-- the wall draws on its own screen for as long as it is loaded
CreateThread(function()
    while true do
        if hrWallMovie and hrWallId then
            SetTextRenderId(hrWallId)
            SetScriptGfxDrawOrder(4)
            SetScriptGfxDrawBehindPausemenu(true)
            DrawScaleformMovie(hrWallMovie, 0.5, 0.5, 0.999, 0.999, 255, 255, 255, 255, 0)
            SetTextRenderId(GetDefaultScriptRendertargetRenderId())
            Wait(0)
        else
            Wait(500)
        end
    end
end)

local function hrSelection()
    local ret = (function()
        BeginScaleformMovieMethod(hr.console, 'GET_CURRENT_SELECTION')
        return EndScaleformMovieMethodReturnValue()
    end)()
    local n = 0
    while not IsScaleformMovieMethodReturnValueReady(ret) and n < 50 do Wait(0) n = n + 1 end
    if not IsScaleformMovieMethodReturnValueReady(ret) then return nil end
    return GetScaleformMovieMethodReturnValueInt(ret)
end

local function hrClose()
    if hrOpen then rlFocus(false) end
    hrOpen = false
    hrBusy = false
    if hr.console then SetScaleformMovieAsNoLongerNeeded(hr.console) end
    hrWallStop()
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    hr = {}
end

local function hrNewRace()
    local r = Callback.await('horseOpen')
    if not (r and r.ok) then return false, r and r.err or 'err_generic' end
    hr.horses, hr.odds, hr.chips, hr.min, hr.max, hr.name = r.horses, r.odds, r.chips, r.min, r.max, r.name
    hr.bet, hr.horse, hr.screen, hr.state = r.min, 0, 1, 'pick'
    hrHorses(hr.console)
    hrHorses(hrWallMovie)
    hrScreen(hr.console, 1)
    hrScreen(hrWallMovie, 0)
    return true
end

local function hrPlace()
    if hr.state ~= 'pick' then return end
    if (hr.horse or 0) < 1 then return notify(L('horse_pick'), 'warn') end
    if hr.bet > hr.chips then return notify(L('err_chips'), 'error') end
    dbg('inside track: placing', hr.horse, hr.bet)
    hr.state = 'wait'
    local r = Callback.await('horseBet', hr.horse, hr.bet)
    dbg('inside track: bet answer', r and r.ok, r and r.err)
    if not hrOpen then return end -- closed while the server answered
    if not (r and r.ok) then
        hr.state = 'pick'
        return notify(L(r and r.err or 'err_generic'), 'error')
    end
    hr.chips = r.chips
    hr.state = 'run'
    for _, m in ipairs({ hr.console, hrWallMovie }) do
        if m then
            BeginScaleformMovieMethod(m, 'START_RACE')
            ScaleformMovieMethodAddParamFloat(r.duration + 0.0)
            ScaleformMovieMethodAddParamInt(r.seed)
            for i = 1, 6 do ScaleformMovieMethodAddParamInt(r.order[i]) end
            ScaleformMovieMethodAddParamFloat(0.0)
            ScaleformMovieMethodAddParamBool(false)
            EndScaleformMovieMethod()
        end
    end
    hrScreen(hr.console, 5)
    hrScreen(hrWallMovie, 2)
    PlaySoundFrontend(-1, 'Inside_Track_Start', 'DLC_AW_Casino_Track_Inside_Game_Sounds', true)
end

RegisterNetEvent('rsg-casino:client:horseDone', function(d)
    if not hrOpen then return end
    hr.chips = d.chips or hr.chips
    hr.state = 'done'
    local won = d.win and d.payout or 0
    for _, m in ipairs({ hr.console, hrWallMovie }) do
        if m then
            BeginScaleformMovieMethod(m, 'SET_PLAYER_RESULT')
            ScaleformMovieMethodAddParamPlayerNameString(hr.name or 'You')
            ScaleformMovieMethodAddParamInt(won)
            EndScaleformMovieMethod()
        end
    end
    hrScreen(hr.console, 6)
    hrScreen(hrWallMovie, 3)
    SetTimeout(3500, function()
        if hrOpen then
            hrScreen(hr.console, 7)
            hrScreen(hrWallMovie, 4)
        end
    end)
    notify(d.win and L('horse_won', d.payout) or L('horse_lost'), d.win and 'success' or 'info', d.win and 'money' or nil)
    SetTimeout(9000, function()
        if hrOpen and hr.state == 'done' then
            local ok, err = hrNewRace()
            if not ok then hrClose() notify(L(err), 'error') end
        end
    end)
end)


-- Actions shared by the keys and the mouse.
local hrSelecting = false

local function hrPick(i)
    if hr.state ~= 'pick' then return end
    hr.horse = i
    hrValues(hr.console, true)
end

local function hrBump(dir)
    if hr.state ~= 'pick' then return end
    local nb = hr.bet + dir * (dir > 0 and hrStep(hr.bet) or hrStep(hr.bet - 1))
    local top = math.min(hr.max, hr.chips)
    hr.bet = math.max(hr.min, math.min(nb, top >= hr.min and top or hr.min))
    hrValues(hr.console, true)
end

local function hrBiggest()
    if hr.state ~= 'pick' then return end
    local top = math.min(hr.max, hr.chips)
    hr.bet = math.max(hr.min, top - (top >= 1000 and top % 500 or top % 100))
    hrValues(hr.console, true)
end

local function hrTryPlace()
    if hr.state ~= 'pick' then return end
    if (hr.horse or 0) < 1 then return notify(L('horse_pick'), 'warn') end
    CreateThread(hrPlace)
end

local function hrBack()
    if hr.state == 'pick' and (hr.horse or 0) > 0 then
        hr.horse = 0
        hrValues(hr.console, true)
    else
        hrClose()
    end
end

-- Enter or a click: the screen's own highlight decides, and answers with a code.
local function hrAcceptScreen()
    if hrSelecting or hr.state ~= 'pick' then return end
    hrSelecting = true
    CreateThread(function()
        BeginScaleformMovieMethod(hr.console, 'SET_INPUT_EVENT')
        ScaleformMovieMethodAddParamFloat(201.0)
        for _ = 1, 4 do ScaleformMovieMethodAddParamFloat(-1.0) end
        EndScaleformMovieMethod()
        local sel = hrSelection()
        dbg('inside track: selection', sel)
        if sel and sel >= 2 and sel <= 7 then hrPick(sel - 1)
        elseif sel == 8 then hrBump(1)
        elseif sel == 9 then hrBump(-1)
        elseif sel == 10 then hrTryPlace()
        elseif sel == 11 then hr.horse = 0 hrValues(hr.console, true) end
        if Config.Debug then notify('inside track: selection ' .. tostring(sel)) end
        hrSelecting = false
    end)
end

-- Where the game's console puts things on a 16:9 screen (measured from the screen): the six horse rows, the bet arrows and the two buttons.
local HR_ROWS_Y = { 0.31, 0.424, 0.537, 0.648, 0.761, 0.875 }
local function hrHit(x, y)
    if x >= 0.026 and x <= 0.323 then
        for i, ry in ipairs(HR_ROWS_Y) do
            if math.abs(y - ry) <= 0.054 then return 'horse', i end
        end
    end
    if y >= 0.43 and y <= 0.53 then
        if x >= 0.52 and x <= 0.60 then return 'bet', -1 end
        if x >= 0.73 and x <= 0.82 then return 'bet', 1 end
    end
    if x >= 0.50 and x <= 0.83 then
        if y >= 0.683 and y <= 0.78 then return 'place' end
        if y >= 0.794 and y <= 0.89 then return 'cancel' end
    end
end

-- the mouse layer (the same transparent NUI page the roulette uses)
RegisterNUICallback('aim', function(d, cb)
    if hrOpen and type(d) == 'table' then
        local x, y = math.max(0.0, math.min(1.0, tonumber(d.x) or 0.5)), math.max(0.0, math.min(1.0, tonumber(d.y) or 0.5))
        BeginScaleformMovieMethod(hr.console, 'SET_MOUSE_INPUT')
        ScaleformMovieMethodAddParamFloat(x + 0.0)
        ScaleformMovieMethodAddParamFloat(y + 0.0)
        EndScaleformMovieMethod()
        hr.mx, hr.my = x, y
        return cb({})
    end
    local s = slim
    if s and s.cam and type(d) == 'table' then
        s.cx, s.cy = math.max(0.0, math.min(1.0, tonumber(d.x) or 0.5)), math.max(0.0, math.min(1.0, tonumber(d.y) or 0.5))
    end
    cb({})
end)
RegisterNUICallback('aimClick', function(_, cb)
    if hrOpen then
        if hr.state == 'pick' then
            local kind, v = hrHit(hr.mx or 0.5, hr.my or 0.5)
            if kind == 'horse' then hrPick(v)
            elseif kind == 'bet' then hrBump(v)
            elseif kind == 'place' then hrTryPlace()
            elseif kind == 'cancel' then hrBack()
            else hrAcceptScreen() end
        end
        return cb({})
    end
    local s = slim
    if s and s.cam then rlAim(s, true) sendBar(s) rlPlace(s) end
    cb({})
end)
RegisterNUICallback('aimRemove', function(_, cb)
    if hrOpen then hrBack() return cb({}) end
    local s = slim
    if s and s.cam and s.v.phase == 'bet' then
        rlAim(s, true) sendBar(s)
        local r = Callback.await('unbet', s.key)
        if not (r and r.ok) then notify(L(r and r.err or 'err_generic'), 'error') end
    end
    cb({})
end)
RegisterNUICallback('aimWheel', function(d, cb)
    if hrOpen then
        if type(d) == 'table' then hrBump((tonumber(d.dir) or 0) < 0 and 1 or -1) end
        return cb({})
    end
    local s = slim
    if s and s.rl and s.v.phase == 'bet' and type(d) == 'table' then
        s.idx = (tonumber(d.dir) or 0) < 0 and s.idx % #s.amounts + 1 or (s.idx - 2) % #s.amounts + 1
        sendBar(s)
    end
    cb({})
end)


local function hrText(str, x, y, scale)
    SetTextFont(4)
    SetTextScale(0.0, scale)
    SetTextColour(255, 255, 255, 255)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(str)
    EndTextCommandDisplayText(x, y)
end

-- our own status line at the bottom: it shows what the keys and the mouse have set, whatever the game's screen shows
local function hrStatus()
    if hr.state == 'pick' then
        if (hr.horse or 0) > 0 then
            local h = HorseData[hr.horses[hr.horse]]
            hrText(L('horse_status', hr.horse .. ' ' .. GetLabelText(h[6]), h[1] .. '/1', hr.bet, hr.bet + hr.bet * h[1]), 0.5, 0.925, 0.55)
        else
            hrText(L('horse_status_none', hr.bet), 0.5, 0.925, 0.55)
        end
    elseif hr.state == 'run' or hr.state == 'wait' then
        hrText(L('horse_status_run'), 0.5, 0.925, 0.55)
    end
end

local HR_BLOCK = { 21, 22, 23, 24, 25, 30, 31, 32, 33, 34, 35, 36, 37, 44, 45, 47, 51, 52, 53, 54, 55, 58, 59, 63, 64, 75, 140, 141, 142, 143, 257, 263, 264 }

local function useHorses()
    if hrOpen or hrBusy or not (Config.Horse and Config.Horse.enabled) then return end
    if slim or isOpen or wheelBusy then return notify(L('err_busy'), 'warn') end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, false) then return end
    hrBusy = true
    hr.console = sfLoad('HORSE_RACING_CONSOLE')
    if not hr.console then hrBusy = false return notify(L('err_generic'), 'error') end
    hrWallStart()
    local ok, err = hrNewRace()
    if not ok then
        SetScaleformMovieAsNoLongerNeeded(hr.console)
        hrWallStop()
        hr = {}
        hrBusy = false
        return notify(L(err), 'error')
    end
    hrOpen = true
    FreezeEntityPosition(ped, true)
    rlFocus(true)
    notify(L('horse_help'), 'info')
    CreateThread(function()
        while hrOpen do
            Wait(0)
            for _, c in ipairs(HR_BLOCK) do DisableControlAction(0, c, true) end
            HideHudAndRadarThisFrame()
            SetScriptGfxDrawOrder(1)
            DrawRect(0.5, 0.5, 1.0, 1.0, 0, 0, 0, 255)
            SetScriptGfxDrawOrder(1)
            DrawScaleformMovieFullscreen(hr.console, 255, 255, 255, 255, 0)
            SetScriptGfxDrawOrder(2)
            hrStatus()
            if IsEntityDead(PlayerPedId()) then hrClose() break end
            if hr.state == 'pick' then
                for _, c in ipairs({ 188, 187, 189, 190 }) do
                    if IsDisabledControlJustPressed(2, c) or IsControlJustPressed(2, c) then
                        BeginScaleformMovieMethod(hr.console, 'SET_INPUT_EVENT')
                        ScaleformMovieMethodAddParamFloat(c + 0.0)
                        for _ = 1, 4 do ScaleformMovieMethodAddParamFloat(-1.0) end
                        EndScaleformMovieMethod()
                    end
                end
                local gx, gy = GetControlValue(2, 195), GetControlValue(2, 196)
                if gx ~= 127 or gy ~= 127 then
                    BeginScaleformMovieMethod(hr.console, 'SET_ANALOG_STICK_INPUT')
                    ScaleformMovieMethodAddParamBool(true)
                    ScaleformMovieMethodAddParamInt(gx)
                    ScaleformMovieMethodAddParamInt(gy)
                    ScaleformMovieMethodAddParamBool(false)
                    EndScaleformMovieMethod()
                end
                if IsDisabledControlJustPressed(2, 201) or IsControlJustPressed(2, 201) then hrAcceptScreen() end
                -- direct keys, independent of the screen's own highlight: 1-6 pick a horse, Q / E (LB / RB) or the wheel change the bet,
                -- Y the biggest bet, Space (X) places it, Backspace goes back
                for i = 1, 6 do
                    if IsDisabledControlJustPressed(0, 156 + i) or IsControlJustPressed(0, 156 + i) then hrPick(i) end
                end
                if IsDisabledControlJustPressed(2, 205) or IsControlJustPressed(2, 205) then hrBump(-1) end
                if IsDisabledControlJustPressed(2, 206) or IsControlJustPressed(2, 206) then hrBump(1) end
                if IsControlJustPressed(2, 204) then hrBiggest() end
                if IsDisabledControlJustPressed(2, 203) or IsControlJustPressed(2, 203) then hrTryPlace() end
                if IsDisabledControlJustPressed(2, 202) or IsControlJustPressed(2, 202) then
                    hrBack()
                    if not hrOpen then break end
                end
            elseif hr.state == 'done' and (IsDisabledControlJustPressed(2, 202) or IsControlJustPressed(2, 202)) then
                hrClose()
                break
            end
        end
    end)
end

---------------------------------------------------------------- spots
-- Every place the player can use: the cage, the slot machines and the tables.
local spots = {}
spots[#spots + 1] = { coords = Config.Cage.coords, label = 'target_cage', icon = 'fa-solid fa-coins', run = openCage, name = 'cage' }
if Config.Teleport and Config.Teleport.enabled then
    local busyTp = false
    local function useDoor(dir)
        if busyTp or isOpen then return end
        busyTp = true
        local res = Callback.await('teleport', dir)
        if not res or not res.ok then
            if res and res.err then notify(L(res.err), 'error') end
            busyTp = false
            return
        end
        local ped = PlayerPedId()
        local fade = Config.Teleport.fade or 500
        DoScreenFadeOut(fade)
        while not IsScreenFadedOut() do Wait(0) end
        FreezeEntityPosition(ped, true)
        RequestCollisionAtCoord(res.x, res.y, res.z)
        SetEntityCoordsNoOffset(ped, res.x, res.y, res.z, false, false, false)
        SetEntityHeading(ped, res.h)
        local t = GetGameTimer()
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() - t < 5000 do
            RequestCollisionAtCoord(res.x, res.y, res.z)
            Wait(0)
        end
        FreezeEntityPosition(ped, false)
        DoScreenFadeIn(fade)
        busyTp = false
    end
    local o, i = Config.Teleport.outside, Config.Teleport.inside
    spots[#spots + 1] = { coords = vector3(o.x, o.y, o.z), label = 'target_teleport_in', icon = 'fa-solid fa-door-open', run = function() useDoor('in') end, name = 'tp_in' }
    spots[#spots + 1] = { coords = vector3(i.x, i.y, i.z), label = 'target_teleport_out', icon = 'fa-solid fa-door-closed', run = function() useDoor('out') end, name = 'tp_out' }
end
if Config.Wheel and Config.Wheel.enabled then
    spots[#spots + 1] = { coords = Config.Wheel.stand + vector3(0.0, 0.0, 0.8), label = 'target_wheel', icon = 'fa-solid fa-circle-notch', run = useWheel, name = 'wheel' }
end
if Config.Horse and Config.Horse.enabled then
    for i, c in ipairs(Config.Horse.consoles) do
        spots[#spots + 1] = { coords = c + vector3(0.0, 0.0, 0.8), label = 'target_horse', icon = 'fa-solid fa-horse', run = useHorses, name = 'horse' .. i }
    end
end
for i, c in ipairs(Config.Slots) do
    spots[#spots + 1] = { coords = c, label = 'target_slots', icon = 'fa-solid fa-dice', run = function() if NativeSlots and NativeSlots.open(i) then return end openSlots(i) end, name = 'slot' .. i }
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
    for id in pairs(chips) do clearChips(id) end
    if slim then slim = nil ClearPedTasks(PlayerPedId()) end
    if wheelObj and wheelOwned and DoesEntityExist(wheelObj) then DeleteEntity(wheelObj) end
    podiumClear()
    wallRelease()
    if hrOpen then hrClose() else hrWallStop() end
    if wheelBusy then ClearPedTasks(PlayerPedId()) end
end)
