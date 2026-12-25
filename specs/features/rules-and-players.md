# Rules, player pool and import

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

Tests cover the database rules and the screens against a stand-in server. `[?]` needs a phone or a live Supabase project. Nothing here has run against a live project yet.

## Auction rules
- [x] RULE-1 Squad minimum and maximum (default 18 and 25).
- [x] RULE-2 Foreign player maximum (default 8). Optional minimums per role.
- [x] RULE-3 Base price choices (default 30 L, 40 L, 50 L, 75 L, 1 Cr, 1.25 Cr, 1.5 Cr, 2 Cr).
- [x] RULE-4 Increment ladder, fully editable.
- [x] RULE-5 Clock length for the opening bid and for later bids (default 30 s and 15 s).
- [x] RULE-6 Keep enough points to fill the minimum squad (on by default).
- [x] RULE-7 Optional maximum price per player.
- [x] RULE-8 Change rules during the auction; changes apply from the next player and are announced.
- [x] RULE-9 Save the Custom template under your own name, reuse it or reset it.
- [x] RULE-10 Warn when a purse is too small to fill a minimum squad. With the defaults, 18 players at 30 L need 5.4 Cr.
- [x] RULE-11 Switch Right to Match, retention, accelerated round, jump bids, blind bidding and each squad limit on or off.

## Player pool and sets
- [x] POOL-1 Add, view, edit and delete players: name, photo (optional), role, batting and bowling style, base price.
- [x] POOL-2 Flags: Marquee, Capped or Uncapped, U19, Foreign, previous team.
- [x] POOL-3 Paste a short list as a quick alternative to file import.
- [x] POOL-4 Build sets automatically: Marquee, Batters, All-rounders, Wicketkeepers, Fast bowlers, Spinners, then uncapped by role, U19 and Foreign.
- [x] POOL-5 Each player is in exactly one set. Move players, rename, create, merge and reorder sets.
- [x] POOL-6 Shuffle within a set, shuffle the set order, or shuffle the whole table. The server does it.
- [x] POOL-7 Lock the order. Reshuffle only sets that have not started.
- [x] POOL-8 Choose what teams see: full order, current set, or current player only.
- [x] POOL-9 Search and filter by name, role, flag, set and status.
- [x] POOL-10 Add a late player during the auction.
- [x] POOL-11 Optional stats: matches, runs, strike rate, wickets, economy.
- [x] POOL-12 Edit any field at any time. Changes are logged and show on every phone. Base price is locked while that player has bids.
- [x] POOL-13 Delete removes a player who has not been sold. A sold player must have the sale reversed first, which refunds the team.
- [x] POOL-14 Select many players to change set, base price or flags, or to delete.
- [x] POOL-15 A player profile with details, stats, status, price and history.

## Import from a sheet
- [?] IMP-1 Download the blank template from the app.
- [?] IMP-2 Choose an .xlsx or .csv file from the phone.
- [x] IMP-3 Preview every row before anything is saved, with errors named by row and column.
- [x] IMP-4 Match by Player ID, then name. For each match choose update, skip or add as new.
- [x] IMP-5 Import the valid rows or cancel. The server checks again and saves all of them or none.
- [x] IMP-6 Export the current pool in the same layout, edit it, and import it back.
- [x] IMP-7 Undo the last import before the auction starts.
- [x] IMP-8 Up to 1,000 players in one file.

## Team owner
- [x] BID-9 Players: the whole pool with search, filters, stats and status.
- [x] BID-10 Coming up: the current set and upcoming players.
- [x] BID-12 Rules: the settings in force, with changes highlighted.
- [x] BID-13 Star players to watch and get an alert when one comes up.
- [x] BID-14 Set a private target price, with a warning when bidding passes it.
- [x] BID-15 Keep private notes on players.
- [x] BID-16 Budget plan: targets added up against your purse.
