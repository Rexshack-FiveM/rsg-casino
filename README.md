# rsg-casino

> **For FiveM for GTA V Enhanced only.** Not tested on a live server.

The Diamond Casino, with the chip cage at 1110.20, 216.60, -49.45.

- **Cage:** buy chips with cash or bank money and cash them out again. Chips are an item (`casino_chip`) in rsg-inventory, 1 chip = $1 (`Config.ChipValue`).
- **Slots:** six machines, bets of 5 to 100 chips, about 91.5% return. Three of a kind pays up to 250x, two cherries pay 2x.
- **Blackjack:** shared tables of up to 4 players (the game's four chairs) against the dealer. Hit, stand, double down; blackjack pays 3:2, the dealer stands on 17.
- **Roulette:** shared tables of up to 8 players, single zero. Numbers (35:1), red or black, odd or even, 1-18 or 19-36 (1:1), dozens and columns (2:1).
- **Three Card Poker:** shared tables of up to 5 players. Ante, then play (a second ante) or fold; the dealer needs Queen high; ante bonus for a straight (1:1), three of a kind (4:1) and a straight flush (5:1).
- Every table runs its own rounds with timers while somebody sits at it. The server deals, spins and pays; the screen only sends bets and choices.

## Install
1. Requires rsg-core, rsg-inventory and oxmysql. Add `ensure rsg-casino` to server.cfg after them.
2. The table `rsg_casino_state` and the chip item are created automatically on start. To import the table by hand, use `sql/rsg-casino.sql`.
3. **Check the coordinates in game.** The cage is at your coordinates; the slot machines and tables in `shared/config.lua` are best guesses.
4. Staff can top up the house with `/casinofunds [add|remove|set] [amount]` (ACE `rsg.admin`).

Language: `setr rsg_locale "en"` (en, de, el, es, fr, ja, nl, pl, pt-br, ro).

## The house bankroll
Winnings are paid from the house funds and losses go into them. A bet is refused when the house could not pay the best possible win, so the casino can run dry. It starts with `Config.StartFunds` (chips, created once on the first start).

## Discord log
Uses the shared webhook system of rsg-core, channel `casino`. Set `set rsg_webhook_casino "https://discord.com/api/webhooks/..."` (or the default `set rsg_webhook`) in server.cfg. Nothing is sent until a webhook is set.
Big wins and losses (`Config.LogWin`, alert level from `Config.LogAlert`), large chip purchases and cash outs (`Config.LogCage`) and staff changes to the house funds.

## Target
With rsg-target running, hold the target key (Left Alt), aim at the cage, a slot machine or a table and click. Without it, or with `Config.UseTarget = false`, the marker and E are used.

## 1.23.1: fixes

- Restarting the resource during an Inside Track race returns the stake.
- The chip item name sent to the screen follows `Config.ChipItem`.
- Removed unused code and text keys.

## 1.23.3: fixes

- Lucky Wheel: when an item does not fit in the inventory, the screen and the log now say the $500 cash that was paid instead of the item.
- The table tint and the video wall look up their game functions under both known names.
- Unused code removed.

## 1.23.4: fixes

- Roulette: the arrow keys work while the layout camera is on, and the search for the bet under the mouse only runs when the mouse moves.
- Blackjack and three card poker: the cards are cleared when you leave the table.
- Unused code removed.

## Support
- https://buymeacoffee.com/rexshack
- https://rexshack.tebex.store

## Dealers
Blackjack and three card poker tables have a casino dealer ped with the game's own animations (`Config.Dealers`). Not tested in game; check coordinates and animations there.

## Slots look
The slot window is a machine cabinet with three scrolling reels (three rows, the middle row is the pay line), LED displays for chips, bet and win, chip-style bet buttons, a pay table beside it, and Space or Enter to spin. The win is shown with text, stars, a flashing pay line and a counter, not colour alone. Animations stop when the system asks for reduced motion.

## Win sound
A short win jingle plays in the slot window (longer for wins of 30x the bet or more) and can be muted in the window. It is synthesised in the browser, so there are no sound files. `Config.SlotSound` sets `Enabled` and `Volume`.

## Three card poker with the game's own dealer
The four three card poker tables use the real table positions and headings of the game's casino. The dealer ped plays the game's own clips (shuffle, deal to each seat, reveal, reactions) in a synchronised scene at the table, talks with the game's own `MINIGAME_DEALER_*` lines and the win plays the game's chip sound. The rules, bets and payouts are still decided by the server. Not tested in game.

The poker dealer also deals, shuffles and flips real 3D cards with the game's own animations (cards are local props; only your own cards show their face until the show). Not tested in game.

Three card poker has no window now: you sit at the table and play with a small bar and keys (arrows, Enter, Q, E, X, Backspace). Not tested in game.

## Blackjack at the table (1.8.0)
Blackjack works like three card poker: no window. You sit on the table's chair (the chair bone of the table prop, like the game), the dealer plays the game's own clips (deal to each chair and to himself, hit, turn the hole card, reactions) at the game's real table positions, and the cards and chips are real props on the game's own spots. A small bar shows the table, your chips, bet and total, with the keys: arrows and Enter to bet, Q to take the bet back, E hit, X stand, Z double down (first two cards only), Backspace to stand up. Hit, stand and double are ignored while the dealer is still dealing. Not tested in game.
- The tables seat 4 (the game's chairs). `Config.Timing` `BjDealBase`/`BjDealSeat` (the deal), `BjReveal` (hole card) and `BjHit` (each dealer card) are guesses: with `Config.Debug` the dealer prints how long the clips took, set the timings from that.


## Roulette tables (1.8.1)
The six roulette tables of the game's casino are spawned by the script (the game does that itself). Roulette still uses the window; seating, the dealer and the wheel come next. Not tested in game.

## Roulette at the table (1.9.0)

Roulette now works like three card poker and blackjack: there is no window. You sit on one of the four chairs of the game's own roulette table (the chair bones `Chair_Base_01..04`), the dealer plays the game's clips, the wheel and ball spin on the table prop, and every bet is a real chip prop on the layout, for all players to see.

- **Keys:** arrows move a see-through chip over the layout (zero, the 36 numbers, the three column bets, the dozens and the outside bets), `E` / `X` change the chip value, `Enter` places it, `Q` clears your bets, `Backspace` stands up. The slim bar names the target in words (for example "17 Red"), so it never relies on colour.
- **Spin:** the dealer calls no more bets and spins; the wheel and ball play `intro`, `loop` and then `exit_<N>` for the winning number, so the ball lands in the right pocket. The server's spin phase (`Config.Timing.Spin`, now 22 s) holds the whole animation. After the result the dealer clears the lost chips.
- **Seats:** four per table (the game has four chairs). Bets are public: every seat's chips are sent to all players.
- **Notes:** the wheel is the game's American wheel (0 and 00) while this game is single zero, so the 00 pocket is never hit. The row order of the number layout, the position of the zero, the dealer scene alignment and the female dealer's clip names come from the decompiled script and must be checked in game. With `Config.Debug = true` the spin prints the clip lengths so `Config.Timing.Spin` can be tuned.
- **Testing:** syntax, locale parity, the server simulation (chips conserved) and a stubbed client run pass. Nothing has been tested in game.

## Roulette: aiming with the mouse and the ball fix (1.10.0)

- **Betting at the table:** while betting, a camera looks down at the layout from your side of the table and the mouse is the cursor. Move it over a number or bet, the see-through chip follows, left click places the chip, the wheel changes the chip value, `Z` switches the camera off or on. Arrow keys, `E`/`X` and `Enter` still work. The player plays the game's `READY_UP_<NO|MID|HIGH>_BET_INTRO_SEATn` clip (by the size of the chip), and after the spin the `REACTION_*` clips for a win or a loss. The camera goes away once betting closes.
- **Ghost chip:** a see-through chip of the selected value lies under the mouse; left click places it on the nearest spot.
- **Ball fix:** from the game's script: the ball is hidden until the clip event `SHOW_BALL`, it is put on the `Roulette_Wheel` bone before each clip, the ball clips use animation flags 136704 and the wheel 131072 with a forced update (both were 136704 before), and the wheel goes from intro to loop on the event `default_loop_position`, the ball when its intro clip ends. The exit clips drop the ball in the pocket of the winning number at the end of the spin phase. With `Config.Debug` the clip lengths and loop times are printed.
- **Check in game:** the camera framing and the mouse-to-layout aim (the layout positions come from the decompiled script), the seat clip numbering, and the ball.
- **Testing:** syntax, locale parity, the server simulation and a stubbed client run pass. Nothing has been tested in game.
- **Overhead camera (1.10.0):** the layout camera looks straight down and is moved until the layout fills the screen width (it measures where the layout really lands). The mouse comes from a transparent NUI page that takes the focus while the camera is on (`SetNuiFocusKeepInput`, so push to talk and the seat keys keep working): it reports the position, left click and the wheel. The target is the bet whose on-screen position (the engine projects it) is closest to the mouse; the ghost chip only shows while betting. The layout rows were measured from a screenshot of the real table (rows 0.166 m apart, centres at 0.231, 0.397 and 0.563). With `Config.Debug` a yellow dot marks every bet on the screen and the console prints the target once a second.

## Roulette inside bets (1.11.0)
With the layout camera the mouse now picks the nearest point on the table, so you can bet on more than single numbers: **split** (two neighbouring numbers, 17:1), **street** (three in a row, 11:1), **corner** (four, 8:1), **six line** (six, 5:1), and next to the zero: 0-1, 0-2, 0-3 splits, 0-1-2 and 0-2-3 trios and the 0-1-2-3 basket. Aim at the middle of a number for a straight-up bet, at an edge between two numbers for a split, at a crossing for a corner, and at the near edge of a column for a street (or the crossing of two columns there for a six line). The bar names the target ("Split 5-6"). The keys and arrows still move over the single bets only.
- Server: such a bet is the key `m:` plus the numbers (lowest first, for example `m:4,5,7,8`); only the real combinations are accepted (a table is built on start), a chip returns 36 divided by the count of numbers, and the house exposure check is the same as for other bets.
- Locale keys added in all 10 languages: `rl_split`, `rl_street`, `rl_corner`, `rl_sixline`, `rl_trio`, `rl_basket`.
- Untested in game; the street, six line and zero positions come from the measured layout and may need a small nudge.

## Roulette: right click and side bar (1.11.0)
- **Right click** on the layout takes back the chips on the bet under the mouse (server callback `unbet`: only that bet is refunded, the house exposure is released; the other bets stay). Only while betting is open.
- With the layout camera the bar moves into the free strip on the right (the camera leaves room for it), so it no longer covers the table.
- Locale key added in all 10 languages: `key_rl_remove`.

## Roulette: result banner (1.11.0)
When the ball has landed, a banner shows the winning number in a circle with its colour spelled out (Red with a diamond, Black, Zero with a dot), what it meant for you ("You won 350 chips" with a tick, "You lost 50 chips" with a cross, or "No bet placed") and the last 12 numbers. It appears in the result phase only, never while the wheel spins. Locale keys added in all 10 languages: `rl_zero`, `rl_won`, `rl_lost`, `rl_nobet`.

## Roulette: winning marker (1.11.0)
When the ball has landed, the marker prop of the game's own roulette script (`vw_prop_vw_marker_01a`, `_02a` as a fallback) lies on the winning number until the next round starts or the dealer is removed. The game has no dealer clip for placing it, so it appears without a hand animation. Its orientation and height are taken from the game's script and must be checked in game.

## Lucky Wheel (1.12.0)
The game's own wheel at the casino entrance (`vw_prop_vw_luckywheel_02a`, at 1111.05 / 229.86 / -49.13: the game creates it from its own script, so rsg-casino spawns it locally near the player). Use the target on the wheel (or the prompt when rsg-target is not running):
- The **server** picks the prize by the segment weights and enforces one spin per character every `Config.Wheel.cooldown` seconds (one week, 604800). The cooldown is kept in `rsg_casino_wheel` (created automatically, also in `sql/rsg-casino.sql`) and updated in one atomic statement, so it cannot be spun twice by sending the request twice. A spin that is too early tells the player how long to wait.
- The **client** only plays the animation: the game's own clips of `anim_casino_a@amb@casino@games@lucky7wheel@male/female` (arm up, spin, win or big win, exit) and the wheel's turn as the game does it (an ease-out cubic about the y axis, 18 degrees per segment, four full turns plus the way to the prize segment). A banner shows the prize.
- **Prizes** (`Config.Wheel.segments`, 20 entries in the order of the wheel's picture): `kind` `cash` (cash payment, ledger reason `casino:wheel`), `chips` (casino chips, taken from the house funds) or `item` (`item` name and `amount`), plus a `weight`. **Printed amounts (1.23.0):** all wheel prizes are ten times smaller (cash $2,000 to $5,000, chips 1,000 to 2,500, the car fallback 2,500 chips). The amounts printed on the wheel are changed with it: the game keeps every icon and amount on one decal sheet (`prop_luckywheel_decal_dprop_luckywheel_decal_a` (the game's own odd name, two names run together) in the texture dictionary `vw_prop_vw_luckywheel`), and rsg-casino swaps that sheet at run time with a FiveM runtime texture (`CreateRuntimeTxd`, `CreateRuntimeTextureFromImage`, `AddReplaceTexture`, set again each time the wheel is created). `images/wheel_decal.png` is the same sheet with the amounts redrawn from the game's own digits, divided by 10. Make it from your own game files: extract `vw_prop_vw_luckywheel.ytd` with CodeWalker, then run `python3 tools/make_wheel_decal.py vw_prop_vw_luckywheel.ytd images/wheel_decal.png --divide 10` (Python 3, Pillow, numpy, scipy). The sheet contains the game's artwork, so keep `images/wheel_decal.png` out of public repositories. If it is missing, the wheel keeps its original printed amounts and the log says so with `Config.Debug`. Icons are shared by all segments of a type and some amount strings by more than one segment, so the printed amounts only match when every amount is divided by the same number. Untested in game: the dictionary name, the runtime texture on Enhanced and the alignment of the redrawn amounts.

**1.22.0:** the vehicle discount segment (4) gives a **10% vehicle discount coupon** (item `vehicle_discount`, metadata `percent`), used up on the next car bought at rsg-dealership; `seg.metadata` is passed to the item. **1.21.0:** the four clothes segments now give a **clothing coupon** (item `clothing_coupon`, made by rsg-character), a free outfit at the clothing store. **1.20.0 sync fix (original amounts; since 1.23.0 they are divided by 10):** the defaults used to be in a different order from the printed wheel, so landing on the $30,000 segment paid 750 chips. The list now follows the game's own script (casino_lucky_wheel): the cash ($20,000, $30,000, $40,000, $50,000), chip (10,000, 15,000, 20,000, 25,000) and car segments pay exactly what is printed; the clothes, RP, discount and mystery segments have no equivalent, so they pay a small reward (set in the config). Weights keep the big prizes rare; lower them or the amounts to suit your economy. Existing servers that changed the list must keep the order shown in the config comment. `Config.Wheel.big` decides when the bigger win clip plays.
- **Discord log** (channel `casino`, event `wheel`): every spin with segment and prize; level alert from `Config.LogAlert`. Switch: `Config.LogWheel`.
- Locale keys added in all 10 languages: `target_wheel`, `wheel_wait`, `wheel_won_chips`, `wheel_won_cash`, `wheel_won_item`, `wheel_title`, `err_wheel_wait`.
- Untested in game: the wheel's position, the stand position of the clips and the spin timing come from the game script and need checking in game.

## Podium car (1.12.0)
The prize car stands on the rotating podium in the main hall, as in the game: the game's podium prop (`vw_prop_vw_casino_podium_01a`, at 1100 / 220 / -50; it is spawned when the map does not have it) turns at 4 degrees a second and the car (`Config.Podium.model`, colours `Config.Podium.colour`) is attached to it. The car is a local, locked display model made when a player is within 70 m and removed when they leave, so it costs nothing elsewhere. The height above the podium is worked out from the podium's top and the car's size (`Config.Podium.zOffset` overrides it; `Config.Podium.zExtra` nudges it up or down in metres). The car segment of the Lucky Wheel wins this car (see below). Untested in game.

## Inside Track (1.16.0)

The game's horse racing, single event, played alone. Use the target at one of the 16 betting terminals (`Config.Horse.consoles`, the game's own positions from `am_mp_casino`); the game's console screen (`HORSE_RACING_CONSOLE`) opens full screen and the wall screen (`HORSE_RACING_WALL`, render target `casinoscreen_02` on `vw_vwint01_betting_screen`) shows the same race to anyone within `Config.Horse.wallRange`.

- **The board:** the server draws six of the game's 99 horses (`shared/horses.lua`: odds, silks and the game's name labels): two favourites, two mid-field and two long shots (`favouriteOdds`, `longshotOdds`).
- **Playing:** Keys 1-6 pick a horse, Space places the bet, Q / E (LB / RB) or the mouse wheel change the bet on the bet screen (steps of 100 up to 1,000 chips, then 500; `min`/`max`), as do the screen's own plus and minus buttons, Y sets the biggest bet you can afford, Backspace goes back or leaves. Enter on the bet screen places it. The payout shown is bet plus bet times the odds.
- **The server decides:** it takes the chips, draws the result and sends the finishing order and race length; the client only plays it on the game's screens. A bet wins with probability `(1 - Config.Horse.edge) / (odds + 1)`, so the house keeps `edge` (10% by default) at the odds shown; the rest of the field is drawn by the game's weights (1 / odds). The house funds must be able to cover the win (`err_house` otherwise).
- **Payout:** after the race (plus a few seconds), in chips, with a notification and the results and winner screens; a new race starts after about nine seconds, or Backspace leaves.
- **Leaving mid race** forfeits the bet.
- **Mouse (1.16.0):** click a horse row, the bet arrows, Place Bet or Cancel; the wheel changes the bet and a right click goes back. It uses the same transparent mouse page as the roulette and sends the pointer to the game's screen, so the screen highlights what you point at. The click areas are measured for a 16:9 screen (`HR_ROWS_Y` and `hrHit` in `client/main.lua`); on other shapes the game's own highlight is used as the fallback.
- **Not done:** the Main Event (shared race), the Inside Track bet slips and the dealer-free betting animations. Untested in game; the scaleform screen numbers and selection codes come from the decompile, so if a screen shows the wrong page turn on `Config.Debug` (it prints each selection code) and tell me.
- **Discord log:** results go through `Casino.log` (channel `casino`, event `result`, game `inside track`) at `Config.LogWin` and `Config.LogAlert`.

## Video wall (1.14.0)

The big screen in the main hall plays the game's own casino videos on its render target `CasinoScreen_01` (prop `vw_vwint01_video_overlay`, texture dictionary `Prop_Screen_Vinewood`): the diamond loop `CASINO_DIA_PL`, Halloween `CASINO_HLW_PL` in October and snowflakes `CASINO_SNWFLK_PL` in December and January (`Config.Walls.playlist = 'auto'`, or name one). After a big Lucky Wheel prize the screen plays `CASINO_WIN_PL` for `Config.Walls.winSeconds`. It only runs within `Config.Walls.range` of the podium and is released when the player leaves. The game's other screens (`casinoscreen_03` to `_18`, Inside Track) are not used. Untested in game; it needs the casino interior and its screen prop in the map.

## Winning the podium car (1.13.0)
The car segment of the Lucky Wheel (`kind = 'car'`, weight 1) gives the winner the podium car (`Config.Podium.model`) as an owned car through `exports['rsg-dealership']:GiveVehicle` (rsg-dealership 1.6.0): a new plate, no payment, no stock used; the player collects it at the dealership as usual. Each character can win each car model once: the claim is a row in `rsg_casino_wheel_cars` (created automatically, also in `sql/rsg-casino.sql`) that can only be inserted once, so a double request cannot win it twice, and it is removed again if the hand-over fails. Someone who has won it already, or a server without rsg-dealership, gets `Config.Wheel.carFallback` instead (25,000 chips by default), as the game pays RP then. The model must be in rsg-dealership's `Config.Vehicles` (the default `comet2` is). The win is logged at alert level and the banner names the car (`wheel_won_car`, all 10 languages).

## Native slot machines (1.17.0)
The slots use the game's own machine props: the three reel props spin and stop on the server's result, the machine's top strip shows bet and last win (scaleform `SLOT_MACHINE`), and the player stands at the machine with the game's slot animations. Up/Down or mouse wheel change the bet, Enter spins, Backspace leaves. The server decides every spin as before. If no machine prop is found near a `Config.Slots` entry, the old window opens. Settings in `Config.Native` (`symbols`). Not tested in game: check that the player sits down on the stool, the symbol look (`symbols`) and the animation clips. Sounds are not added.

## 1.17.1
House funds are saved to the database in batches (at most every 5 seconds and when the resource stops) instead of on every bet. Unused code removed from the native slots.

## Teleport (1.18.0)
`Config.Teleport` (`enabled`, `outside`, `inside`, `maxDistance`, `cooldown`, `fade`; vectors are x, y, z, heading). A target (or marker + E when rsg-target is not running) sits at both doors: the street in front of the casino and the entrance hall inside. The client only tells the server which door it used (`in` or `out`) through the callback `teleport`; the server checks the player is alive, not in a vehicle, off cooldown and within `maxDistance` of that door, then calls rsg-anticheat `Grace` and returns the destination from the config. The client fades out, loads collision, moves the player and fades in. Using a door from too far away is reported to rsg-anticheat (`casino_teleport`). No money moves, so nothing is logged to Discord. The coordinates are your own; check the look and the z in game. Untested in game.

## Phone (1.19.0)
The rsg-phone Casino app shows your chips and the shared tables through the read-only `GetChipInfo` and `GetTables` exports.

## Notifications (1.23.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.23.6: clean-up
Unused code is gone. Nothing works differently.

## 1.23.7: cuffed players
A cuffed or jailed player cannot go into the casino, which took them away from the police. Everybody can still leave. The server checks this with rsg-police.

## 1.23.8: fix
A cash prize of the Lucky Wheel still arrives when the player leaves the server in that moment. Needs rsg-core 2.24.0.

## License
Copyright (C) 2026 RexShack. Released under the [GNU General Public License v3.0](LICENSE) (GPLv3).
