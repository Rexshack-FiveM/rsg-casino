# rsg-casino documentation

> **For FiveM for GTA V Enhanced only.**

## Overview
A casino built around chips. The server owns everything: it takes the chips when a bet is placed, deals the cards, spins the wheel and reels, and pays winners. The NUI only sends a bet or a choice.

## Requirements
rsg-core (callbacks, locale, money, logging), rsg-inventory (the chip item) and oxmysql (house funds). rsg-target is optional.

## Chips and the cage
- Chips are the item `casino_chip` (created automatically with weight 1). `Config.ChipValue` dollars per chip, `Config.MinBuy` and `Config.MaxBuy` limit a purchase, `Config.PayFrom` lists the accounts tried in order.
- Buying uses the money reason `casino:chips` and cashing out `casino:cashout`. rsg-economy counts them as money removed and created, so the difference is what the casino really takes from or gives to the players. A refund after a failed purchase uses `refund:casino`.
- Winnings that do not fit in the inventory are paid to the bank (`casino:payout`).

## House bankroll
`rsg_casino_state` (name `funds`). A bet reserves the most the house could lose on it; if funds minus open reservations is lower, the bet is refused (`err_house`). Results add or remove chips from the funds. `/casinofunds` shows and changes it. Server export `GetFunds()`.

## Slots (`server/slots.lua`)
`Config.Reels` lists symbols with a weight and a three-of-a-kind payout; `Config.TwoCherries` pays exactly two cherries. Bets come from `Config.SlotBets`. The server picks the reels; `Config.SlotCooldown` limits spins. With the default values the return is about 91.5%.

## Tables (`server/tables.lua`)
`Config.Tables` lists the tables: id, game (`blackjack`, `roulette`, `threecard`), coordinates, seats, minimum and maximum. A player joins at the table (server checks distance), watches until the next betting phase, and is stood up if they walk further than `Config.TableDistance`, die or leave. `Config.Timing` sets the phase lengths in seconds.
- **Blackjack:** 4 decks reshuffled every round, blackjack 3:2, dealer stands on all 17, double down on two cards, no splits or insurance. A dealer blackjack ends the round.
- **Roulette:** single zero. Outside bets lose on 0. Bets are limited per chip and in total per round by the table minimum and maximum.
- **Three Card Poker:** ante, then play (another ante) or fold. Dealer qualifies with Queen high or better. Ante bonus is paid to anyone who plays.
- Chips are taken when a bet is placed. Changing the bet or leaving during the betting phase returns them. Leaving or being stood up during a round plays the hand out (blackjack stands, three card poker folds) and pays any win. Disconnecting during a round forfeits the stake.
- A round that errors refunds every open bet.

## Security
- Table, slot and cage actions check the player's server-side position, that they are alive, a per-player cooldown and the amounts. The client never sends chips, prices, cards or results.
- Seats are cleared when a player drops or unloads (Enhanced reuses server ids).

## Colour blindness
Red roulette numbers carry a diamond mark and zero a dot, cards use suit shapes, and the good and bad buttons use teal/orange and bluish green/vermillion instead of green and red.

## Discord log
Channel `casino` (set `set rsg_webhook_casino "..."` or `set rsg_webhook`). Events: `result` (big wins and losses), `buy`, `cashout`, `funds`. Switch them off in rsg-core `Config.Webhooks.Disabled` (for example `casino:result`).

## Known limitations
- Slot and table coordinates are guesses and must be checked in game; there are no 3D cards or chips and no native roulette wheel spin; the tables are played in the screen.
- Dealer peds (blackjack tables only) use the game's own casino dealer models and animations (`anim_casino_b@amb@casino@games@...`, taken from public Diamond Casino blackjack scripts). The dealer idles and checks the hole card when the dealer plays. These names and the table and dealer coordinates were not tested in game; if a dictionary is missing the dealer just stands still. Turn them off with `Config.Dealers.Enabled = false`.
- No splits, insurance, pair-plus or side bets.
- Nothing has been tested in game.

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


## Dealers (v1.1.0)
`Config.Dealers` (`Enabled`, `SpawnDistance`, `Model`, `ModelMale`) and a `dealer = { coords, heading }` entry per blackjack table in `Config.Tables`. Dealers are local peds created near the player, so they cost the server nothing. Blackjack tables bj3 and bj4 were added.

## Slots window (v1.2.0)
Pure NUI change: no server or maths change. The client sends the pay table (symbol and pay, from `Config.Reels` and `Config.TwoCherries`) to the window. Symbols are SVG with shared gradients and differ by shape as well as colour. `prefers-reduced-motion` turns the scrolling, blinking and flashing off.

## Win sound (v1.3.0)
`Config.SlotSound = { Enabled, Volume }`. NUI only: the Web Audio API plays the jingle after a winning spin; the mute choice lasts until the window is reloaded. It is a sound only, the win is also shown in text, so players who cannot hear lose nothing.

## Three card poker native dealer (v1.4.0)
Source: the game's decompiled `three_card_poker` script (build 3407). Tables `tc1`-`tc4` use its table origins and headings (`scene` in `Config.Tables`; 4 seats each). The dealer is a local ped (`S_F_Y_Casino_01` or `S_M_Y_Casino_01`) put in a synchronised scene (`CreateSynchronizedScene` at the table origin, heading as the game) with the clips from `anim_casino_b@amb@casino@games@threecardpoker@dealer` and `...@shared@dealer@`: `idle` (loop), `deck_shuffle` (new round), `deck_pick_up`, `deck_deal_p01`-`p04`, `deck_deal_self`, `deck_put_down` (cards dealt), `reveal_self`, `reveal_played_pNN` / `reveal_folded_pNN` (show), `dealer_reaction_*` (result; `female_` prefix for the female model, `reaction_*_var_0N` for the male). Speech: `MINIGAME_DEALER_PLACE_BET`, `_CLOSED_BETS`, `_WINS`. The player's own win plays `DLC_VW_WIN_CHIPS` from `dlc_vw_table_games_frontend_sounds`. `Config.Dealers.Speech` and `.Sounds` switch the last two off. A missing clip or dictionary is skipped and the dealer stays in the idle.
Not done yet: the seated player, the chip props, the game's camera, and the three card poker table prop (the casino interior already has it). Nothing here was tested in game.
Fix in this version: the blackjack dealer reaction was called before it was defined in `client/main.lua`; that call is now declared first.

## Three card poker card props (v1.5.0)
The game's own way, read from the decompiled script: three card props per hand are created at the table origin (z + 0.914) with the real card model `vw_prop_cas_card_<club|dia|hrt|spd>_<02-10|jack|queen|king|ace>` and animated in the dealer's scene with the dealer's clip name + `_card_a`, `_card_b`, `_card_c` (`deck_shuffle`, `deck_pick_up`, `deck_deal_p01`-`p04`, `deck_deal_self`, `deck_put_down`, `reveal_self`, `reveal_played_pNN`, `reveal_folded_pNN`). The cards are local props (each player's own client builds them), so nothing is networked.
- Only your own cards get their real face when dealt. Everyone else's get a random face and lie face down; at the show the server sends every hand and the cards are rebuilt with the real faces before the flip. The server never sends a hidden hand early.
- Cards stay where a finished clip leaves them: the pose is read before the scene ends and put back after it.
- A card prop is only created when its clip exists, so a wrong clip name leaves no stray cards. They are deleted when a new round starts, when you walk away and when the resource stops.
- The dealer only reacts for players who sit at the table (the table state is sent to them). Players who only walk past see the idle dealer.
- Not tested in game: card positions, the exact moment cards appear, and the `reveal_played` card clips (their names were not confirmed in the script).

## Seated three card poker (v1.6.0)
Three card poker has no window any more. Using the table sits the player on a chair, like the game does:
- **Chair:** found from the table prop (`vw_prop_casino_3cardpoker_01` / `_01b` next to `scene.coords`), bone `Chair_Base_04` to `01` for chairs 1 to 4. The player plays `sit_enter_left`, `idle_cardgames` (looped) and `sit_exit_left` from the shared player clips, and `bet_ante`, `cards_play` and `cards_fold` from the poker player clips, in a local synchronised scene at that bone. If the prop is not found the player plays standing, with the same bar.
- **Chair numbers:** the server gives each player a fixed chair number (`slot`, lowest free 1 to 4) that stays until they leave, and the dealer deals to and reveals that chair. It is part of the table view.
- **Bar:** a small bar at the bottom of the screen (no mouse, no NUI focus, so push-to-talk works) shows the phase and countdown, chips, your ante, the amount you picked, your cards and hand, and the result. Keys are always shown on the bar with their text, not colour: Left/Right arrows pick the ante, Enter places it, Q takes it back, E plays, X folds, Backspace stands up.
- **Server:** unchanged rules. Every key calls the same `bet`, `clear`, `act` and `leave` callbacks, so amounts, phases, cooldowns and distance are still checked on the server.
- Blackjack and roulette still use their windows. The slots and the cage are unchanged.
- Not tested in game: the chair pose and the sit clips (which of `sit_enter_left` or the side variants fits each chair is a guess, all chairs use `sit_enter_left`), the exit, and the key bindings.

### Your cards are on the table (v1.6.1)
The bar no longer shows your cards. After the dealer has dealt, your own three card props (the real faces, made when they are dealt) are picked up with the player clip `cards_idle` and its `_card_a/b/c` prop clips, in the chair's scene. Play uses `cards_play` and fold `cards_fold` the same way, and the cards stay where the clip leaves them. The bar never shows cards. Not tested in game: whether the cards come up in view, and the timing after the deal.

### v1.6.2 fixes
- The female dealer's clips (card clips too) start with `female_`: the card props were looked up without it, so with a female dealer no cards were made. Fixed.
- The bar shows no cards at all now.
- Stand up is control 194 (Backspace) instead of 177, which also fires on the right mouse button and Esc.
- A new round puts the player back to the idle sit, since the old cards are gone.
- An error in the seated keys or animations is printed to the F8 console (`[rsg-casino] ...`) and no longer ends the game.

### v1.6.3
- (Replaced in 1.7.1: the bar never shows cards.)
- Each card tries the casino model `vw_prop_cas_card_<suit>_<rank>` first and then the older `vw_prop_vw_<suit>_char_<rank>` set.
- `Config.Debug` (default true while poker is tested) prints to the F8 console: card models not found, card props not created, and how many of your 3 props a clip animated. Turn it off once poker works.

### v1.6.4 round timing
The native dealer's clips take far longer than the old 2 second show, so the round moved on while the dealer was still working. Three card poker now has a `deal` phase (nobody can act, the bar says "Dealing the cards") of `PokerDealBase + PokerDealSeat x players` seconds before the `Decision` countdown starts, and the show lasts `PokerRevealBase + PokerRevealSeat x players` seconds. The values are in `Config.Timing` (defaults 8 + 4 per player, and 4 + 4 per player). With `Config.Debug` the console prints `deal: the dealer needs X s, the server gives Y s` (and the same for `reveal`): set the config so Y is a little above X. The real clip lengths were not known, so the defaults are guesses.

## Chips on the poker table (v1.7.0)
The real chip props now lie on the table, placed like the game does it. Each chair has a spot for the ante (and, in the game, pair plus and the play bet), given as an offset from the table origin and heading plus a turn, taken from the decompiled script. Our ante chips show from the moment the bet is placed, and a second stack for the play bet appears when a player plays (the play bet equals the ante). The chips of a player who lost or folded are taken at the result.
- Model: a single chip `vw_prop_chip_<10|50|100|500|1k|5k|10k>dollar_x1` when the amount is exactly a denomination, otherwise a stack `..._st` of the next lower denomination. Heights are 0.95 for single chips and about 0.91 for stacks (the game uses 0.896 to 0.95 by amount), so stacks can float or sink by about a centimetre.
- Chips are local props made on the clients of the players seated at the table, who receive the table state. Someone just walking past does not see them. They are removed when you leave, the round resets and the resource stops.
- Not done: the chip placing sound, the chair animation for the amount (`bet_ante_large`), and pair plus (the casino has no pair plus bet).
- Not tested in game.

### v1.7.1 cards
- Cause of the invisible cards: in 1.6.2 I looked the card prop clips up with the dealer's `female_` prefix. In the game's script the dealer's own clips have it but the card prop clips (`deck_deal_p01_card_a`, `cards_idle_card_a` ...) never do, so with the (default) female dealer no card props were made. Fixed: card clips are never prefixed.
- Cards are shown only as props: dealt on the table, lifted in your hand with `cards_idle`. The bar has no cards and there is no fallback. If the props cannot be made, `Config.Debug` prints why in F8 (`[rsg-casino] card model not found`, `no card props for chair`).

## Blackjack at the table (v1.8.0)
Same idea as the seated poker, with the game's blackjack data from the decompiled script.
- **Tables:** `bj1`..`bj4` now have a `scene` (the game's table origin and heading: bj1 -134.69, bj2 45.31, bj3 and bj4 135.31) in place of the guessed `dealer` coordinates, and 4 seats. The chair is the `Chair_Base_04..01` bone of `vw_prop_casino_blckjack_01` / `_01b` (the `h4_prop_casino_blckjack_01a..e` variants are tried too); you sit with `sit_enter_left` and leave with `sit_exit_left`.
- **Server:** a new phase `deal` after the cards are drawn: nobody can act for `BjDealBase + BjDealSeat * players` seconds. At the dealer phase the server waits `BjReveal` s for the hole card and `BjHit` s for each dealer card. The chip, payout and exposure logic is unchanged.
- **Dealer and cards:** the dealer plays `deal_card_player_0N` (first two cards), `hit_card_player_0N`, `deal_card_self`, `deal_card_self_second_card`, `turn_card` and the reaction clips (all with the `female_` prefix for the female dealer). The game has no per-card prop clips for blackjack, so each card prop appears half way through its clip on the game's card spot for that chair and card number (up to 7 for a player, 11 for the dealer). The hole card lies face down and is replaced by the real face when turned. Cards are local props, queued from what the server shows and cleared when a new round starts.
- **Chips:** one stack on the chair's bet spot (the doubled amount after a double); taken at the result when you lose or bust. Same models as the poker chips.
- **Player clips:** `place_bet_small` / `place_bet_large` (more than 5x the table minimum), `request_card` (hit), `decline_card_001` (stand), `place_bet_double_down` (double), in `anim_casino_b@amb@casino@games@blackjack@player`.
- **Keys:** arrows, Enter, Q (as poker), E hit, X stand, Z double, Backspace. The bar (`html/app.js` `drawBar`) shows the total once the cards are dealt, never cards.
- **Locales:** `key_bj_amount` and `key_bj_bet` added to all 10 languages (the hit, stand, double and total labels already existed).
- **Not done / unknown:** the dealer's `_player_02` clip variants, split, insurance, the chip placing sound, the chair animation for other chairs, and the game's table camera. The chip turn angles reuse the poker ones (the blackjack ones were not extracted). Nothing was tested in game: card heights, the hole card flip, the clip timings and whether `sit_enter_left` suits every chair need checking there.


### v1.8.0 fixes (cards and voice)
- The blackjack cards use the `vw_prop_cas_card_*` models like poker (the game uses the `vw_prop_vw_*_char_*` set only at its penthouse table, checked in the decompile), and each card's pivot is set exactly on its spot with `SetEntityCoordsNoOffset`, as the game does, instead of relying on `CreateObject`'s model offset (which left the cards floating).
- Dealers get a voice group like in the game (`S_F_Y_Casino_01_ASIAN_01/02`, `_LATINA_01/02`, `S_M_Y_Casino_01_WHITE_01`, `_ASIAN_01/02`); without one the dealer ped said nothing. Not tested in game.

## Roulette tables spawned (v1.8.1)
The game's script creates its roulette tables itself (they are not part of the casino interior), so none were there. Now six tables `rl1`..`rl6` use the game's own positions and headings (-135, 45, 135, -45, -45, 135): tables 1 and 2 are `vw_prop_casino_roulette_01` (tint 0, room `rm_GamingFloor_03`), tables 3 to 6 `vw_prop_casino_roulette_01b` (tint 3, room `rm_GamingFloor_02`). The client creates each one locally with `CreateObjectNoOffset` while you are within `Config.Dealers.SpawnDistance`, unless one already stands there, forces it into the interior room and removes it when you leave or the resource stops. `Config.Tables` entries have `scene` and `prop`; the old two guessed tables were replaced (min/max for rl3 to rl6 are new values). There is no roulette dealer, seating or wheel animation yet. Not tested in game.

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
- **Prizes** (`Config.Wheel.segments`, 20 entries in the order of the wheel's picture): `kind` `cash` (cash payment, ledger reason `casino:wheel`), `chips` (casino chips, taken from the house funds) or `item` (`item` name and `amount`), plus a `weight`. The printed pictures on the wheel (clothes, RP, cash, chips, mystery, car, discount) cannot be changed, so the defaults are plain rewards; change the amounts to suit your economy. `Config.Wheel.big` decides when the bigger win clip plays.
- **Discord log** (channel `casino`, event `wheel`): every spin with segment and prize; level alert from `Config.LogAlert`. Switch: `Config.LogWheel`.
- Locale keys added in all 10 languages: `target_wheel`, `wheel_wait`, `wheel_won_chips`, `wheel_won_cash`, `wheel_won_item`, `wheel_title`, `err_wheel_wait`.
- Untested in game: the wheel's position, the stand position of the clips and the spin timing come from the game script and need checking in game.


**Printed amounts (1.23.0):** all wheel prizes are ten times smaller (cash $2,000 to $5,000, chips 1,000 to 2,500, the car fallback 2,500 chips). The amounts printed on the wheel are changed with it: the game keeps every icon and amount on one decal sheet (`prop_luckywheel_decal_dprop_luckywheel_decal_a` (the game's own odd name, two names run together) in the texture dictionary `vw_prop_vw_luckywheel`), and rsg-casino swaps that sheet at run time with a FiveM runtime texture (`CreateRuntimeTxd`, `CreateRuntimeTextureFromImage`, `AddReplaceTexture`, set again each time the wheel is created). `images/wheel_decal.png` is the same sheet with the amounts redrawn from the game's own digits, divided by 10. Make it from your own game files: extract `vw_prop_vw_luckywheel.ytd` with CodeWalker, then run `python3 tools/make_wheel_decal.py vw_prop_vw_luckywheel.ytd images/wheel_decal.png --divide 10` (Python 3, Pillow, numpy, scipy). The sheet contains the game's artwork, so keep `images/wheel_decal.png` out of public repositories. If it is missing, the wheel keeps its original printed amounts and the log says so with `Config.Debug`. Icons are shared by all segments of a type and some amount strings by more than one segment, so the printed amounts only match when every amount is divided by the same number. Untested in game: the dictionary name, the runtime texture on Enhanced and the alignment of the redrawn amounts.

**Discount segment (1.22.0):** segment 4 is `kind = 'item'`, `item = 'vehicle_discount'`, `metadata = { percent = 10 }` (the dealership caps coupons at `Config.Coupon.MaxPercent`, 25). **Clothes segments (1.21.0):** segments 0, 8, 12 and 16 are `kind = 'item'` with `item = 'clothing_coupon'` and a `label` shown in the win banner; if the item cannot be added the fallback is $500 cash. rsg-character creates the item and redeems it. **Segment order (1.20.0, with the original amounts; since 1.23.0 they are divided by 10):** `Config.Wheel.segments` follows the printed wheel from the game's script (segment 0 at the pointer at rest): 0 clothes, 1 RP 2,500, 2 $20,000, 3 10,000 chips, 4 vehicle discount, 5 RP 5,000, 6 $30,000, 7 15,000 chips, 8 clothes, 9 RP 7,500, 10 20,000 chips, 11 mystery, 12 clothes, 13 RP 10,000, 14 $40,000, 15 25,000 chips, 16 clothes, 17 RP 15,000, 18 the car, 19 $50,000. Cash, chips and car pay what is printed; clothes, RP, discount and mystery pay the small reward in the config. Before 1.20.0 the list was in another order, so a segment could pay something else than its picture (the $30,000 segment paid 750 chips). Not tested in game.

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
`client/slots.lua`, `Config.Native = { enabled, radius, side, symbols }`. Finds `vw_prop_casino_slot_0Xa` near the target, creates the `_reels` (idle) and `b_reels` (spinning) props at the game's offsets, rotates them about x (600 degrees/s, 22.5 degrees per symbol, 16 positions per reel from the game's strips), draws `SLOT_MACHINE` on render target `machine_0Xa`. Server callbacks `slotOpen` and `slotSpin` are unchanged. Falls back to the NUI window when no prop is found. Untested in game.

## 1.17.1
`Casino.setFunds` batches its database write (5 s, plus a flush on resource stop); in-memory funds stay exact for `Casino.reserve`. A crash can lose up to 5 seconds of funds changes.

## Teleport (1.18.0)
`Config.Teleport` (`enabled`, `outside`, `inside`, `maxDistance`, `cooldown`, `fade`; vectors are x, y, z, heading). A target (or marker + E when rsg-target is not running) sits at both doors: the street in front of the casino and the entrance hall inside. The client only tells the server which door it used (`in` or `out`) through the callback `teleport`; the server checks the player is alive, not in a vehicle, off cooldown and within `maxDistance` of that door, then calls rsg-anticheat `Grace` and returns the destination from the config. The client fades out, loads collision, moves the player and fades in. Using a door from too far away is reported to rsg-anticheat (`casino_teleport`). No money moves, so nothing is logged to Discord. The coordinates are your own; check the look and the z in game. Untested in game.

## Phone exports (1.19.0)
Read-only server exports for rsg-phone: `GetChipInfo()` returns `{ item, value }` (the chip item and its dollar value) and `GetTables()` returns `{ id, game, label, seats, min, max }` for each shared table. Neither changes anything.

## Notifications (1.23.0)
Messages to the player now use rsg-core's notification system (needs rsg-core 2.11.0 or newer): each one has a type (info, success, warning or error) and, where it helps, an icon, and players can review them with `/notifications` or silence the quiet ones with `/dnd`. No settings or behaviour changed.

## 1.23.1: fixes

- Restarting the resource during an Inside Track race returns the stake.
- The chip item name sent to the screen follows `Config.ChipItem`.
- Removed unused code and text keys.

## 1.23.5: economy
Chips bought and cashed out are counted by rsg-economy (`casino:chips`, `casino:cashout`, `casino:payout`). Before, winnings and losses did not show in its statistics.

## 1.23.6: clean-up
Unused code is gone. Nothing works differently.

## 1.23.7: cuffed players
A cuffed or jailed player cannot go into the casino, which took them away from the police. Everybody can still leave. The server checks this with rsg-police.

## 1.23.8: fix
A cash prize of the Lucky Wheel still arrives when the player leaves the server in that moment. Needs rsg-core 2.24.0.
