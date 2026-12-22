Config = {}

-- Chips are an item in rsg-inventory (created automatically). One chip is worth Config.ChipValue dollars at the cage.
Config.Debug = false -- prints what the card props and seat scenes do to the F8 console (turn off once poker works)
Config.ChipItem = 'casino_chip'
Config.ChipValue = 1
Config.PayFrom = { 'cash', 'bank' } -- accounts tried, in order, when buying chips
Config.MinBuy = 10
Config.MaxBuy = 500000

-- The house bankroll. Winnings are paid from it and losses go into it. A bet is refused when the house could not pay the
-- best possible win, so the casino can run dry (staff can top it up with /casinofunds). It is stored in rsg_casino_state.
Config.StartFunds = 250000 -- only used the first time the resource starts

Config.Cooldown = 400 -- ms between bets and table actions per player
Config.InteractDistance = 2.0 -- metres from a spot at which the target or prompt shows
Config.TableDistance = 7.0 -- a seated player who walks further than this from the table is stood up
Config.UseTarget = true -- rsg-target (hold the target key and click); falls back to marker + E when rsg-target is not running
Config.TargetRadius = 1.4
Config.OpenKey = 38
Config.MarkerDistance = 6.0
Config.Marker = { type = 29, size = 0.5, r = 45, g = 212, b = 191, a = 160 }
Config.Blip = { sprite = 679, colour = 5, scale = 0.9, label = 'Diamond Casino' }

-- The cage is where chips are bought and cashed out. The coordinates are inside the Diamond Casino main floor.
Config.Cage = { coords = vector3(1116.09, 219.90, -49.44) }

-- Teleport between the street and the casino floor. Players use the target (or marker + E) at either door; the server checks
-- that they are within MaxDistance of the door they use, then sends them to the other one. Vectors are x, y, z, heading.
Config.Teleport = {
    enabled = true,
    outside = vector4(935.88, 46.96, 81.10, 129.96), -- the street in front of the casino
    inside = vector4(1089.94, 206.29, -49.00, 338.17), -- the casino entrance hall
    maxDistance = 4.0, -- metres from the door the server accepts
    cooldown = 3000,   -- ms between two uses per player
    fade = 500,        -- screen fade time in ms
}

-- Slot machines: stand at one and use it. These coordinates are best guesses around the cage; check them in game.
Config.Slots = {
    vector3(1100.5, 230.6, -49.8), vector3(1102.6, 232.9, -49.8), vector3(1105.0, 235.0, -49.8),
    vector3(1107.5, 236.2, -49.8), vector3(1110.4, 236.6, -49.8), vector3(1113.2, 236.0, -49.8),
}
Config.SlotBets = { 5, 10, 25, 50, 100 }
Config.SlotCooldown = 2200 -- ms between spins (the reels animate for this long)
-- Reel symbols and how often each appears on a reel (weight). Three of a kind pays Pay x the bet; two cherries pay TwoCherries x.
Config.Reels = {
    { id = 'cherry',  weight = 30, pay = 5 },
    { id = 'lemon',   weight = 25, pay = 8 },
    { id = 'bell',    weight = 18, pay = 15 },
    { id = 'bar',     weight = 12, pay = 30 },
    { id = 'seven',   weight = 7,  pay = 80 },
    { id = 'diamond', weight = 3,  pay = 250 },
}
-- Win jingle in the slot window (made in the browser, no sound files). Volume 0 to 1; players can also mute it in the window.
Config.SlotSound = { Enabled = true, Volume = 0.35 }
-- Native machines (the game's own slot props, reels and top display). If no machine prop is found near a Config.Slots entry, the NUI window is used.
-- side: metres in front of the machine where the player stands (flip the sign if the player faces away). symbols: our reel ids -> the game's symbol numbers (check the look in game).
Config.Native = { enabled = true, radius = 2.5,
    symbols = { cherry = 1, lemon = 2, bell = 3, bar = 4, seven = 7, diamond = 6 } }
Config.TwoCherries = 2 -- with these values the slots return about 91.5% over time

-- Shared tables. game is 'blackjack', 'roulette' or 'threecard'; seats is how many players fit; min and max are chips per bet
-- (for roulette: per chip placed and in total per round). Coordinates are best guesses; check them in game.
-- scene = { coords, heading } puts a casino dealer at the table (blackjack and three card poker; see Config.Dealers): the game's own table origin and heading.
Config.Tables = {
    { id = 'bj1', game = 'blackjack', label = 'Blackjack 1', coords = vector3(1148.837, 269.747, -52.841), seats = 4, min = 10,  max = 2000,
      scene = { coords = vector3(1148.8368, 269.747, -52.8409), heading = -134.69 } },
    { id = 'bj2', game = 'blackjack', label = 'Blackjack 2', coords = vector3(1151.84, 266.747, -52.841), seats = 4, min = 50,  max = 10000,
      scene = { coords = vector3(1151.84, 266.747, -52.8409), heading = 45.31 } },
    { id = 'bj3', game = 'blackjack', label = 'Blackjack 3', coords = vector3(1129.406, 262.358, -52.041), seats = 4, min = 25, max = 5000,
      scene = { coords = vector3(1129.4065, 262.3578, -52.041), heading = 135.31 } },
    { id = 'bj4', game = 'blackjack', label = 'Blackjack 4', coords = vector3(1144.429, 247.335, -52.041), seats = 4, min = 100, max = 20000,
      scene = { coords = vector3(1144.4291, 247.3352, -52.041), heading = 135.31 } },
    -- Roulette: the game's own six roulette tables. The game's script creates the table props itself (they are not part of the interior),
    -- so the client does too: prop = { model, tint, room } is what it uses (tables 1 and 2 are the 01 model, 3 to 6 the 01b model).
    { id = 'rl1', game = 'roulette', label = 'Roulette 1', coords = vector3(1144.8137, 268.2634, -52.8409), seats = 4, min = 5, max = 5000,
      scene = { coords = vector3(1144.8137, 268.2634, -52.8409), heading = -135 }, prop = { model = 'vw_prop_casino_roulette_01', tint = 0, room = 'rm_GamingFloor_03' } },
    { id = 'rl2', game = 'roulette', label = 'Roulette 2', coords = vector3(1150.3547, 262.7224, -52.8409), seats = 4, min = 25, max = 20000,
      scene = { coords = vector3(1150.3547, 262.7224, -52.8409), heading = 45 }, prop = { model = 'vw_prop_casino_roulette_01', tint = 0, room = 'rm_GamingFloor_03' } },
    { id = 'rl3', game = 'roulette', label = 'Roulette 3', coords = vector3(1133.9583, 262.1071, -52.0409), seats = 4, min = 10, max = 2500,
      scene = { coords = vector3(1133.9583, 262.1071, -52.0409), heading = 135 }, prop = { model = 'vw_prop_casino_roulette_01b', tint = 3, room = 'rm_GamingFloor_02' } },
    { id = 'rl4', game = 'roulette', label = 'Roulette 4', coords = vector3(1129.5952, 267.2637, -52.0409), seats = 4, min = 50, max = 10000,
      scene = { coords = vector3(1129.5952, 267.2637, -52.0409), heading = -45 }, prop = { model = 'vw_prop_casino_roulette_01b', tint = 3, room = 'rm_GamingFloor_02' } },
    { id = 'rl5', game = 'roulette', label = 'Roulette 5', coords = vector3(1144.6178, 252.2411, -52.0409), seats = 4, min = 100, max = 20000,
      scene = { coords = vector3(1144.6178, 252.2411, -52.0409), heading = -45 }, prop = { model = 'vw_prop_casino_roulette_01b', tint = 3, room = 'rm_GamingFloor_02' } },
    { id = 'rl6', game = 'roulette', label = 'Roulette 6', coords = vector3(1148.9808, 247.0846, -52.0409), seats = 4, min = 250, max = 50000,
      scene = { coords = vector3(1148.9808, 247.0846, -52.0409), heading = 135 }, prop = { model = 'vw_prop_casino_roulette_01b', tint = 3, room = 'rm_GamingFloor_02' } },
    -- Three card poker: the four tables of the game's own casino. coords/heading are the origin and rotation the game uses for its dealer
    -- scenes (read from the decompiled three_card_poker script), so the dealer's animations line up with the table. 4 seats each.
    { id = 'tc1', game = 'threecard', label = 'Three Card Poker 1', coords = vector3(1133.74, 266.6947, -52.0409), seats = 4, min = 10, max = 2000, scene = { coords = vector3(1133.74, 266.6947, -52.0409), heading = -45.0 } },
    { id = 'tc2', game = 'threecard', label = 'Three Card Poker 2', coords = vector3(1143.3379, 264.2453, -52.8409), seats = 4, min = 25, max = 5000, scene = { coords = vector3(1143.3379, 264.2453, -52.8409), heading = -135.0 } },
    { id = 'tc3', game = 'threecard', label = 'Three Card Poker 3', coords = vector3(1146.329, 261.2543, -52.8409), seats = 4, min = 50, max = 10000, scene = { coords = vector3(1146.329, 261.2543, -52.8409), heading = 45.0 } },
    { id = 'tc4', game = 'threecard', label = 'Three Card Poker 4', coords = vector3(1148.74, 251.6947, -52.0409), seats = 4, min = 100, max = 20000, scene = { coords = vector3(1148.74, 251.6947, -52.0409), heading = -45.0 } },
}

-- Dealer peds are created on the client of each player who comes near (they are not networked), so they cost the server nothing.
-- They stand behind the table and play the casino dealer idle and card check animations. Set Enabled = false to turn them off.
Config.Dealers = { Enabled = true, SpawnDistance = 50.0, Model = 'S_F_Y_Casino_01', ModelMale = 'S_M_Y_Casino_01',
    Speech = true, -- the dealer talks (the game's own MINIGAME_DEALER_* lines)
    Sounds = true } -- the game's own chip and table sounds for the player's own result

-- Seconds.
Config.Timing = { Bet = 15, RouletteBet = 25, Turn = 15, Decision = 15, Spin = 22, Pause = 8, Dealer = 2,
    -- Three card poker waits for the native dealer: dealing takes Base + Seat for every player, the show likewise. Set them from the
    -- "needs ... s" lines Config.Debug prints (the dealer's clips are longer than the old 2 second show).
    PokerDealBase = 8, PokerDealSeat = 4, PokerRevealBase = 4, PokerRevealSeat = 4,
    -- Blackjack likewise: the deal takes Base + Seat for every player, the hole card turn BjReveal, every dealer card BjHit.
    BjDealBase = 5, BjDealSeat = 5, BjReveal = 4, BjHit = 4 }

-- Most the house could lose per chip bet; used to refuse bets the bankroll could not cover.
Config.Exposure = { blackjack = 2, threecard = 7 } -- roulette is worked out per bet (35 on a number, 2 on dozens and columns, 1 otherwise)

-- Discord log (rsg-core webhook channel "casino").
Config.LogWin = 5000      -- log any result where a player wins or loses at least this many chips
Config.LogAlert = 50000   -- results this big get the alert level
Config.LogCage = 10000    -- log chip purchases and cash outs of at least this many chips

-- The Lucky Wheel (the game's own wheel at the casino entrance: prop, position and spin clips come from its script). One spin per player
-- every Cooldown seconds, stored in rsg_casino_wheel. The server picks the prize; the wheel then turns and stops on it.
-- The 20 segments follow the wheel's picture, from the segment at the pointer when it is at rest and onwards (the list is below). The printed
-- pictures cannot be changed, so keep the order and set the rewards:
--   kind 'cash' (a cash payment), 'chips' (casino chips, taken from the house funds), 'item' (item = name, amount = count).
-- weight: the chance of a segment is its weight divided by the sum of all weights.
Config.Wheel = {
    enabled = true,
    coords = vector3(1111.0519, 229.8579, -49.133), -- the wheel
    stand = vector3(1111.0519, 229.8492, -50.6409), -- where the player stands to spin it (also the start of the clips)
    radius = 1.6,
    cooldown = 604800, -- seconds between two spins of the same character (604800 = one week, 86400 = one day)
    carFallback = { kind = 'chips', amount = 2500 }, -- what the car segment pays to someone who has won the car already, or when rsg-dealership is not running
    -- The amounts printed on the wheel come from a decal sheet that is swapped at run time (FiveM runtime texture, no streamed model). The sheet
    -- is made from your own game files with tools/make_wheel_decal.py (see the README); without images/wheel_decal.png the wheel keeps its
    -- original printed amounts, which are then ten times the prizes. Set enabled = false to turn the swap off.
    texture = { enabled = true, file = 'images/wheel_decal.png', dict = 'vw_prop_vw_luckywheel', name = 'prop_luckywheel_decal_dprop_luckywheel_decal_a' },
    big = 3000, -- a prize of at least this many (cash or chips) gets the bigger win clip
    segments = {
        -- The wheel's printed pictures, from the game's own script (casino_lucky_wheel), segment 0 is at the pointer at rest. The original amounts
        -- are ten times these; the texture below redraws the sheet with the amounts divided by 10, so what is printed is what is paid:
        --   0 clothes, 1 RP 250, 2 $2,000, 3 1,000 chips, 4 vehicle discount, 5 RP 500, 6 $3,000, 7 1,500 chips, 8 clothes, 9 RP 750,
        --   10 2,000 chips, 11 mystery, 12 clothes, 13 RP 1,000, 14 $4,000, 15 2,500 chips, 16 clothes, 17 RP 1,500, 18 the car, 19 $5,000.
        -- Cash, chips and the car pay exactly what is printed. Clothes give a free clothing store coupon (item clothing_coupon, rsg-character) and
        -- the vehicle discount gives a 10% coupon (item vehicle_discount, rsg-dealership). RP and the mystery have no equivalent here, so they
        -- pay the small reward set below (change it freely; the picture on the wheel stays).
        { kind = 'item', item = 'clothing_coupon', label = 'Clothing coupon', amount = 1, weight = 8 }, -- 0  clothes
        { kind = 'cash', amount = 250, weight = 8 },    -- 1  RP 2,500
        { kind = 'cash', amount = 2000, weight = 3 },   -- 2  $2,000 (printed $2,000)
        { kind = 'chips', amount = 1000, weight = 3 },  -- 3  1,000 chips
        { kind = 'item', item = 'vehicle_discount', label = 'Vehicle discount coupon (10%)', amount = 1, metadata = { percent = 10 }, weight = 5 }, -- 4  vehicle discount
        { kind = 'cash', amount = 500, weight = 7 },    -- 5  RP 5,000
        { kind = 'cash', amount = 3000, weight = 2 },   -- 6  $3,000
        { kind = 'chips', amount = 1500, weight = 2 },  -- 7  1,500 chips
        { kind = 'item', item = 'clothing_coupon', label = 'Clothing coupon', amount = 1, weight = 8 }, -- 8 clothes
        { kind = 'cash', amount = 750, weight = 6 },    -- 9  RP 7,500
        { kind = 'chips', amount = 2000, weight = 1 },  -- 10 2,000 chips
        { kind = 'chips', amount = 2500, weight = 3 },  -- 11 mystery
        { kind = 'item', item = 'clothing_coupon', label = 'Clothing coupon', amount = 1, weight = 8 }, -- 12 clothes
        { kind = 'cash', amount = 1000, weight = 5 },   -- 13 RP 10,000
        { kind = 'cash', amount = 4000, weight = 1 },   -- 14 $4,000
        { kind = 'chips', amount = 2500, weight = 1 },  -- 15 2,500 chips
        { kind = 'item', item = 'clothing_coupon', label = 'Clothing coupon', amount = 1, weight = 8 }, -- 16 clothes
        { kind = 'cash', amount = 1500, weight = 4 },   -- 17 RP 15,000
        { kind = 'car', weight = 1 },                   -- 18 the car (once per character, then carFallback)
        { kind = 'cash', amount = 5000, weight = 1 },   -- 19 $5,000
    },
}
Config.LogWheel = true -- log every spin to Discord (level alert for prizes of LogAlert or more)

-- The prize car on the rotating podium (the game's own podium prop at 1100 / 220 / -50 in the main hall; the game attaches the car to it and
-- turns the podium). The car is a local, locked display model for players near it. Change the model and colours to change the prize.
Config.Podium = {
    enabled = true,
    coords = vector3(1100.0, 220.0, -50.0), -- the podium prop (created here when the map does not have it)
    carCoords = vector3(1100.0, 220.0, -49.7486),
    heading = 243.5725,
    model = 'comet2', -- the car on show and the prize: it must be in the rsg-dealership catalogue (Config.Vehicles there) to be handed over
    label = 'Pfister Comet', -- its name in the winner's banner
    zOffset = nil,        -- fixed height of the car above the podium origin; nil = worked out from the models
    zExtra = 0.0,         -- nudge up (+) or down (-) in metres if the car sits too low or high
    colour = { 12, 12 }, -- primary and secondary colour index (12 = black, 111 = white, 27 = red)
    spin = 4.0, -- degrees per second, as in the game
}

-- The big video screen in the main hall (the game's CasinoScreen_01 render target): it plays the casino loop and the win video
Config.Walls = {
    enabled = true,
    range = 90.0,           -- metres from the podium within which the screen is drawn (nothing runs outside it)
    playlist = 'auto',      -- 'auto' = Halloween in October, snowflakes in December/January, else the diamond loop; or CASINO_DIA_PL, CASINO_HLW_PL, CASINO_SNWFLK_PL
    winSeconds = 12,        -- how long the win video plays after a big Lucky Wheel prize
    volume = -100.0,        -- the game keeps the screen silent
}

-- Inside Track, the game's horse racing (single event, played alone): the game's own console and wall screens, driven from am_mp_casino.
-- The 99 horses, their odds and silks are in shared/horses.lua. The server draws the horses and the finishing order and pays the bets.
Config.Horse = {
    enabled = true,
    -- the 16 betting terminals of the game (am_mp_casino): stand at one and use the target. Check them in game.
    consoles = {
        vector3(1091.418, 257.544, -52.2409), vector3(1092.0721, 258.1984, -52.2409), vector3(1094.4731, 260.5995, -52.2409), vector3(1095.127, 261.254, -52.2409),
        vector3(1095.852, 261.978, -52.2409), vector3(1096.5057, 262.6327, -52.2409), vector3(1098.9023, 265.0287, -52.2409), vector3(1099.556, 265.683, -52.2409),
        vector3(1092.974, 255.211, -52.2409), vector3(1093.6277, 255.865, -52.2409), vector3(1096.4174, 258.6552, -52.2409), vector3(1097.072, 259.309, -52.2409),
        vector3(1097.797, 260.034, -52.2409), vector3(1098.4507, 260.6878, -52.2409), vector3(1101.2358, 263.473, -52.2409), vector3(1101.89, 264.127, -52.2409),
    },
    radius = 1.4,           -- how close to a terminal the player must be
    wall = vector3(1096.273, 260.18, -52.24), -- where the game plays the race start sound; the wall screen is drawn within wallRange of it
    wallRange = 45.0,
    min = 100,              -- chips, as in the game (steps of 100 up to 1000, then 500)
    max = 10000,
    edge = 0.10,            -- the house edge: a bet wins with probability (1 - edge) / (odds + 1), so the payout shown is what is paid
    race = 30000,           -- the longest horse takes this long, in ms (the game: 30 seconds for the single event)
    longshotOdds = 16,      -- horses with odds up to favouriteOdds are favourites, from longshotOdds up long shots; the rest are mid-field
    favouriteOdds = 5,
}
