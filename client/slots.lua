-- Native slot machines: the game's own machine props, reels and top display (SLOT_MACHINE), the sit-down animations.
-- Layout, reel strips and animation names come from the game's casino_slots script. The server still decides every spin (slotSpin).
NativeSlots = {}

local N = Config.Native
local MODELS = {}
for i = 1, 8 do MODELS[i] = joaat(('vw_prop_casino_slot_0%da'):format(i)) end
local STRIPS = { -- symbol on each of the 16 reel positions (22.5 degrees apart)
    { 0, 6, 1, 2, 3, 4, 7, 2, 1, 3, 4, 1, 0, 5, 1, 0 },
    { 3, 0, 1, 6, 3, 1, 0, 3, 2, 7, 5, 0, 1, 7, 4, 0 },
    { 0, 1, 7, 6, 0, 2, 2, 4, 0, 1, 0, 5, 0, 2, 5, 0 },
}
local OFFS = { vector3(-0.115, 0.047, 0.906), vector3(0.005, 0.047, 0.906), vector3(0.125, 0.047, 0.906) }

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
    if not s.dict then return end
    TaskPlayAnim(PlayerPedId(), s.dict, clip, 4.0, -4.0, -1, loop and 1 or 0, 0.0, false, false, false)
end

local function text(str, x, y, scale)
    SetTextFont(4) SetTextScale(0.0, scale) SetTextColour(255, 255, 255, 255) SetTextOutline() SetTextCentre(true)
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(str) EndTextCommandDisplayText(x, y)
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
    ClearPedTasks(ped) FreezeEntityPosition(ped, false)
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
    local s = { machine = machine, theme = theme, chips = res.chips, bi = 1, bet = Config.SlotBets[1], last = 0, a = {}, b = {}, ang = { 0.0, 0.0, 0.0 }, alive = true, busy = false, msg = L('slot_native_ready') }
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

    -- sit down in front of the machine
    local p = GetOffsetFromEntityInWorldCoords(machine, 0.0, N.side, 0.0)
    local _, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 1.0, false)
    SetEntityCoords(ped, p.x, p.y, gz or p.z - 1.0, false, false, false, false)
    SetEntityHeading(ped, GetEntityHeading(machine) + (N.side > 0 and 180.0 or 0.0))
    FreezeEntityPosition(ped, true)
    anim(s, 'base_idle', true)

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
            text(('%s   |   %s: %d   %s: %d'):format(s.msg, L('slot_native_bet'), s.bet, L('slot_native_chips'), s.chips), 0.5, 0.90, 0.5)
            text(L('slot_native_keys'), 0.5, 0.94, 0.4)
            if not s.busy then
                if IsDisabledControlJustPressed(0, 172) or IsDisabledControlJustPressed(0, 241) then s.bi = math.min(s.bi + 1, #Config.SlotBets) s.bet = Config.SlotBets[s.bi] strip(s)
                elseif IsDisabledControlJustPressed(0, 173) or IsDisabledControlJustPressed(0, 242) then s.bi = math.max(s.bi - 1, 1) s.bet = Config.SlotBets[s.bi] strip(s) end
                if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                    s.busy = true
                    anim(s, 'pull_spin', false)
                    local r = Callback.await('slotSpin', index, s.bet)
                    if not r or not r.ok then
                        s.msg = L(r and r.err or 'err_generic') s.busy = false anim(s, 'base_idle', true)
                    else
                        spin(s, r.reels)
                        s.chips, s.last = r.chips, r.win
                        strip(s)
                        s.msg = r.win > 0 and L('slot_native_win', r.win) or L('slot_native_lose')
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
        cleanup(s)
    end)
    return true
end

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and active then cleanup(active) end end)
