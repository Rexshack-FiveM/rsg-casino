-- Native slot machines: the game's own machine props, reels and top display (SLOT_MACHINE), the sit-down animations.
-- Layout, reel strips and animation names come from the game's casino_slots script. The server still decides every spin (slotSpin).
NativeSlots = {}

local N = Config.Native
local MODELS = {}
for i = 1, 8 do MODELS[i] = joaat(('vw_prop_casino_slot_0%da'):format(i)) end
local FACE = { 5, 2, 1, 3, 7, 6, 1, 4, 5, 2, 3, 7, 2, 4, 1, 7 } -- symbol on each of the 16 reel faces (22.5 degrees apart), same on all three reels
local STRIPS = { FACE, FACE, FACE }
local OFFS = { vector3(-0.115, 0.047, 0.906), vector3(0.005, 0.047, 0.906), vector3(0.125, 0.047, 0.906) }

local SEATS = { -- the game's own seat origins (x, y, z, heading) for its sit/spin animations
    { 1100.4828, 230.4082, -50.8409, 45 },
    { 1100.939, 231.0017, -50.8409, 60 },
    { 1101.221, 231.6943, -50.8409, 75 },
    { 1101.3228, 232.4321, -50.8409, 90 },
    { 1101.2295, 233.1719, -50.8409, 105 },
    { 1108.9385, 239.4797, -50.8409, -45 },
    { 1109.5358, 239.0278, -50.8409, -30 },
    { 1110.2292, 238.7428, -50.8409, -15 },
    { 1110.9741, 238.642, -50.8409, 0 },
    { 1111.7162, 238.7384, -50.8409, 15 },
    { 1112.4067, 239.0216, -50.8409, 30 },
    { 1112.9991, 239.4742, -50.8409, 45 },
    { 1120.853, 233.1621, -50.8409, -105 },
    { 1120.7528, 232.4272, -50.8409, -90 },
    { 1120.8533, 231.6886, -50.8409, -75 },
    { 1121.135, 230.9999, -50.8409, -60 },
    { 1121.5918, 230.4106, -50.8409, -45 },
    { 1104.5724, 229.4451, -50.8409, -36 },
    { 1104.3022, 230.3183, -50.8409, -108 },
    { 1105.0492, 230.845, -50.8409, 180 },
    { 1105.7809, 230.2973, -50.8409, 108 },
    { 1105.4862, 229.4322, -50.8409, 36 },
    { 1108.0054, 233.9177, -50.8409, -36 },
    { 1107.7354, 234.7909, -50.8409, -108 },
    { 1108.4823, 235.3176, -50.8409, 180 },
    { 1109.214, 234.7699, -50.8409, 108 },
    { 1108.9193, 233.9048, -50.8409, 36 },
    { 1113.6398, 233.6755, -50.8409, -36 },
    { 1113.3696, 234.5486, -50.8409, -108 },
    { 1114.1166, 235.0753, -50.8409, 180 },
    { 1114.8484, 234.5277, -50.8409, 108 },
    { 1114.5536, 233.6625, -50.8409, 36 },
    { 1116.6624, 228.8896, -50.8409, -36 },
    { 1116.3922, 229.7628, -50.8409, -108 },
    { 1117.1392, 230.2895, -50.8409, 180 },
    { 1117.871, 229.7419, -50.8409, 108 },
    { 1117.5762, 228.8767, -50.8409, 36 },
    { 1129.64, 250.451, -52.0409, 180 },
    { 1130.3765, 250.3577, -52.0409, 165 },
    { 1131.0624, 250.0776, -52.0409, 150 },
    { 1131.6548, 249.6264, -52.0409, 135 },
    { 1132.1093, 249.0355, -52.0409, 120 },
    { 1132.3961, 248.3382, -52.0409, 105 },
    { 1132.4922, 247.5984, -52.0409, 90 },
    { 1133.9524, 256.1037, -52.0409, -45 },
    { 1133.8274, 256.9098, -52.0409, -117 },
    { 1134.556, 257.2778, -52.0409, 171 },
    { 1135.1316, 256.699, -52.0409, 99 },
    { 1134.759, 255.9734, -52.0409, 27 },
    { 1138.1951, 251.8611, -52.0409, -45 },
    { 1138.0703, 252.6677, -52.0409, -117 },
    { 1138.7986, 253.0363, -52.0409, 171 },
    { 1139.3722, 252.4563, -52.0409, 99 },
    { 1138.9995, 251.7306, -52.0409, 27 },
}
local active
local function loadModel(h)
    RequestModel(h)
    local n = 0
    while not HasModelLoaded(h) and n < 200 do Wait(10) n = n + 1 end
    return HasModelLoaded(h)
end
local function loadDict(d)
    RequestAnimDict(d)
    local n = 0
    while not HasAnimDictLoaded(d) and n < 200 do Wait(10) n = n + 1 end
    return HasAnimDictLoaded(d)
end

local function posFor(reel, sym)
    local list = {}
    for p, s in ipairs(STRIPS[reel]) do if s == sym then list[#list + 1] = p - 1 end end
    return list[math.random(#list)] or 0
end

local function findMachine(coords)
    for theme, h in ipairs(MODELS) do
        local e = GetClosestObjectOfType(coords.x, coords.y, coords.z, N.radius, h, false, false, false)
        if e ~= 0 then return e, theme end
    end
end

local function anim(s, clip, loop)
    if not s.dict or not s.seat then return end
    local ped = PlayerPedId()
    if s.scene then DisposeSynchronizedScene(s.scene) end
    local sc = CreateSynchronizedScene(s.seat[1], s.seat[2], s.seat[3], 0.0, 0.0, s.seat[4], 2)
    SetSynchronizedSceneLooped(sc, loop and true or false)
    TaskSynchronizedScene(ped, sc, s.dict, clip, 2.0, -1.5, 13, 16, 1000.0, 0)
    s.scene = sc
end

local function text(str, x, y, scale)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(255, 255, 255, 255) SetTextOutline() SetTextCentre(true)
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(str) EndTextCommandDisplayText(x, y)
end

local function txt(str, x, y, scale, r, g, b, centre)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(r, g, b, 255) SetTextCentre(centre ~= false)
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(str) EndTextCommandDisplayText(x, y)
end

local function key(label, x, y)
    local w = 0.012 + #label * 0.0055
    DrawRect(x, y + 0.014, w, 0.028, 255, 255, 255, 235)
    txt(label, x, y, 0.32, 20, 20, 20)
    return w
end

local function panel(s)
    local cx, cy, w, h = 0.5, 0.80, 0.44, 0.15
    DrawRect(cx, cy, w, h, 12, 12, 16, 215)
    DrawRect(cx, cy - h / 2 + 0.0015, w, 0.003, 212, 175, 55, 255) -- gold top line
    DrawRect(cx, cy + h / 2 - 0.0015, w, 0.003, 212, 175, 55, 255)
    local cols = { { L('slot_native_bet'), tostring(s.bet) }, { L('slot_native_chips'), tostring(s.chips) }, { L('slot_native_last'), tostring(s.last) } }
    for i, c in ipairs(cols) do
        local x = cx - w / 3 + (i - 1) * (w / 3)
        txt(c[1]:upper(), x, cy - 0.066, 0.3, 212, 175, 55)
        txt(c[2], x, cy - 0.052, 0.62, 255, 255, 255)
    end
    DrawRect(cx, cy - 0.003, w - 0.04, 0.001, 255, 255, 255, 60)
    txt(s.msg, cx, cy + 0.003, 0.42, 235, 235, 235)
    local y, x = cy + 0.043, cx - 0.17
    for _, k in ipairs({ { 'UP/DOWN', 'slot_native_k_bet' }, { 'ENTER', 'slot_native_k_spin' }, { 'BACKSPACE', 'slot_native_k_leave' } }) do
        local kw = key(k[1], x + (0.0125 + #k[1] * 0.0055) / 2, y)
        local t = L(k[2])
        txt(t, x + kw + 0.004 + #t * 0.0032, y + 0.002, 0.34, 220, 220, 220)
        x = x + kw + 0.012 + #t * 0.0064 + 0.02
    end
end

local function sfCall(m, method, ...)
    BeginScaleformMovieMethod(m, method)
    for _, a in ipairs({ ... }) do
        if math.type(a) == 'integer' then ScaleformMovieMethodAddParamInt(a)
        elseif type(a) == 'number' then ScaleformMovieMethodAddParamFloat(a) end
    end
    EndScaleformMovieMethod()
end

local function strip(s)
    if not s.movie then return end
    sfCall(s.movie, 'SET_THEME', s.theme)
    sfCall(s.movie, 'SET_BET', s.bet)
    sfCall(s.movie, 'SET_LAST_WIN', s.last)
end

local function cleanup(s)
    s.alive = false
    for _, id in ipairs({ 'a', 'b' }) do
        for _, o in ipairs(s[id] or {}) do if DoesEntityExist(o) then DeleteObject(o) end end
    end
    if s.movie then SetScaleformMovieAsNoLongerNeeded(s.movie) end
    if s.rt and IsNamedRendertargetRegistered(s.rtName) then ReleaseNamedRendertarget(s.rtName) end
    local ped = PlayerPedId()
    if s.view then SetCamViewModeForContext(s.ctx, s.view) end
    if s.scene then DisposeSynchronizedScene(s.scene) end
    ClearPedTasks(ped)
    active = nil
end

local function setAngles(s, i, ang) -- ang in degrees about the machine's x axis
    local h = GetEntityHeading(s.machine)
    for _, set in ipairs({ 'a', 'b' }) do
        local o = s[set][i]
        if DoesEntityExist(o) then SetEntityRotation(o, ang, 0.0, h, 2, true) end
    end
end

local function showSpinning(s, i, on)
    SetEntityVisible(s.a[i], not on, false)
    SetEntityVisible(s.b[i], on, false)
end

local function spin(s, result) -- result: three symbol ids; reels stop one after another
    local target = {}
    for r = 1, 3 do target[r] = posFor(r, N.symbols[result[r]] or 0) * 22.5 end
    local stops = { 1400, 2000, 2600 }
    local t0, done, ang = GetGameTimer(), { false, false, false }, { s.ang[1], s.ang[2], s.ang[3] }
    for r = 1, 3 do showSpinning(s, r, true) end
    anim(s, 'spinning', true)
    while not (done[1] and done[2] and done[3]) and s.alive do
        local dt, el = GetFrameTime(), GetGameTimer() - t0
        for r = 1, 3 do
            if not done[r] then
                ang[r] = (ang[r] + 600.0 * dt) % 360.0
                if el >= stops[r] then
                    local d = (target[r] - ang[r]) % 360.0
                    if d <= 600.0 * dt + 1.0 then ang[r] = target[r] done[r] = true showSpinning(s, r, false) end
                end
                setAngles(s, r, ang[r])
            end
        end
        Wait(0)
    end
    s.ang = ang
end

function NativeSlots.open(index)
    if not N.enabled or active then return active ~= nil end
    local spot = Config.Slots[index]
    local machine, theme = findMachine(spot)
    if not machine then return false end
    local res = Callback.await('slotOpen', index)
    if not res or not res.ok then exports['rsg-core']:Notify(L(res and res.err or 'err_generic')) return true end

    local ped = PlayerPedId()
    local s = { machine = machine, theme = theme, chips = res.chips, bi = 1, bet = Config.SlotBets[1], last = 0, a = {}, b = {}, ang = { 0.0, 0.0, 0.0 }, alive = true, busy = false, t0 = GetGameTimer(), msg = L('slot_native_ready') }
    active = s
    local sex = IsPedMale(ped) and 'male' or 'female'
    local dict = ('anim_casino_a@amb@casino@games@slots@%s'):format(sex)
    if loadDict(dict) then s.dict = dict end

    for r = 1, 3 do
        for id, mdl in pairs({ a = ('vw_prop_casino_slot_0%da_reels'):format(theme), b = ('vw_prop_casino_slot_0%db_reels'):format(theme) }) do
            local h = joaat(mdl)
            if loadModel(h) then
                local p = GetOffsetFromEntityInWorldCoords(machine, OFFS[r].x, OFFS[r].y, OFFS[r].z)
                local o = CreateObject(h, p.x, p.y, p.z, false, false, false)
                SetEntityHeading(o, GetEntityHeading(machine)) FreezeEntityPosition(o, true)
                SetEntityCollision(o, false, false)
                SetEntityVisible(o, id == 'a', false)
                s[id][r] = o
            else s[id][r] = 0 end
        end
        setAngles(s, r, 0.0)
    end

    -- the machine's top display on its own render target
    s.rtName = ('machine_0%da'):format(theme)
    if not IsNamedRendertargetRegistered(s.rtName) then RegisterNamedRendertarget(s.rtName, false) end
    if not IsNamedRendertargetLinked(MODELS[theme]) then LinkNamedRendertarget(MODELS[theme]) end
    s.rt = GetNamedRendertargetRenderId(s.rtName)
    s.movie = RequestScaleformMovie('SLOT_MACHINE')
    local n = 0
    while not HasScaleformMovieLoaded(s.movie) and n < 300 do Wait(10) n = n + 1 end
    strip(s)

    -- sit down: the game's seat origin nearest to this machine, then its enter animation
    local mc, best = GetEntityCoords(machine), 1e9
    for _, v in ipairs(SEATS) do
        local d = #(vector3(v[1], v[2], v[3]) - mc)
        if d < best then best, s.seat = d, v end
    end
    anim(s, 'enter_left', false)
    Wait(2500)
    anim(s, 'base_idle', true)
    -- the game's own view: it only switches camera view mode 4 (first person) while seated, no script camera
    s.ctx = GetCamActiveViewModeContext()
    s.view = GetCamViewModeForContext(s.ctx)
    SetCamViewModeForContext(s.ctx, 4)
    CreateThread(function() -- keep first person while seated, whatever the player presses
        while s.alive do
            if GetCamViewModeForContext(s.ctx) ~= 4 then SetCamViewModeForContext(s.ctx, 4) end
            DisableControlAction(0, 0, true)
            Wait(100)
        end
    end)

    CreateThread(function() -- display strip
        while s.alive do
            if s.movie and s.rt and s.rt ~= -1 then
                SetTextRenderId(s.rt) SetScriptGfxDrawOrder(4)
                SetScaleformMovieToUseLargeRt(s.movie, true)
                DrawScaleformMovie(s.movie, 0.401, 0.09, 0.805, 0.195, 255, 255, 255, 255, 0)
                SetTextRenderId(1)
            end
            Wait(0)
        end
    end)

    CreateThread(function() -- keys and status line
        while s.alive do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsEntityDead(ped) then break end
            if GetGameTimer() - s.t0 < 7000 then -- short key hint after sitting down, then the screen stays clear
                txt(('%s: %s   %s: %s   %s: %s'):format('UP/DOWN', L('slot_native_k_bet'), 'ENTER', L('slot_native_k_spin'), 'BACKSPACE', L('slot_native_k_leave')), 0.5, 0.86, 0.4, 255, 255, 255)
            end
            if not s.busy then
                local up = IsDisabledControlJustPressed(0, 172) or IsDisabledControlJustPressed(0, 241)
                local dn = IsDisabledControlJustPressed(0, 173) or IsDisabledControlJustPressed(0, 242)
                if up or dn then -- the player presses the machine's bet button
                    s.busy = true
                    s.bi = up and (s.bi % #Config.SlotBets + 1) or ((s.bi - 2) % #Config.SlotBets + 1)
                    s.bet = Config.SlotBets[s.bi]
                    anim(s, 'press_betone_a', false)
                    Wait(500) strip(s) Wait(500)
                    anim(s, 'base_idle', true)
                    s.busy = false
                end
                if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                    s.busy = true
                    anim(s, 'press_spin', false)
                    local t = GetGameTimer()
                    local r = Callback.await('slotSpin', index, s.bet)
                    while GetGameTimer() - t < 1100 do Wait(0) end -- let the button press finish before the reels start
                    if not r or not r.ok then
                        exports['rsg-core']:Notify(L(r and r.err or 'err_generic')) s.busy = false anim(s, 'base_idle', true)
                    else
                        spin(s, r.reels)
                        s.chips, s.last = r.chips, r.win
                        strip(s)
                        exports['rsg-core']:Notify(r.win > 0 and L('slot_native_win', r.win) or L('slot_native_lose'))
                        anim(s, r.win > 0 and 'win' or 'lose', false)
                        Wait(1500)
                        anim(s, 'base_idle', true)
                        s.busy = false
                    end
                end
                if IsDisabledControlJustPressed(0, 202) or IsDisabledControlJustPressed(0, 177) then break end
            end
            Wait(0)
        end
        anim(s, 'exit_left', false)
        Wait(2000)
        cleanup(s)
    end)
    return true
end

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and active then cleanup(active) end end)
