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
