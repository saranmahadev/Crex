# Live auction

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

Tests cover the database rules and the screens against a stand-in server. `[?]` needs a phone or a live Supabase project. Nothing here has run against a live project yet.

## Bidding
- [x] SALE-1 Start the auction, open a set, put up the next player or pick any waiting player.
- [x] SALE-2 Show current price, leading team, clock and bid history on every phone.
- [x] SALE-3 One tap to bid. The button shows the exact amount.
- [x] SALE-4 The server accepts the first bid at a price; a second one at the same price is refused and sees the new price.
- [x] SALE-5 The leading team cannot bid against itself.
- [x] SALE-6 Refuse a bid over the purse, squad limit, foreign limit or points reserve, and say which.
- [x] SALE-7 Timed mode: the server holds the deadline. Hammer mode: no clock; the auctioneer calls going once, going twice.
- [x] SALE-8 Confirm Sold or Unsold. Nothing is final before that.
- [x] SALE-9 Announce the result to everyone with team and price.
- [x] SALE-10 Breaks between sets with a visible countdown.
- [x] SALE-11 Optional jump bids and tap-twice confirmation.
- [x] SALE-12 Optional blind bidding: the leading team is hidden until the sale.

## Team owner
- [x] BID-1 The player: name, photo or initials, role, style, flags, set, base price, previous team and stats.
- [x] BID-2 The bidding: price, leading team, clock or hammer call, next amount and bid history.
- [ ] BID-3 Your standing: leading, outbid or not bidding, with sound and vibration when outbid. Open: vibration only, no sound yet.
- [x] BID-4 Why you cannot bid: purse, squad full, foreign limit, reserve, frozen or paused.
- [x] BID-5 Your limits: purse, maximum bid, slots left, foreign and role counts.
- [x] BID-7 My squad: players, prices, how each was got, role balance and what is still needed.
- [x] BID-8 Teams: every purse, squad, slot count and Right to Match cards.
- [x] BID-11 Feed: sales, unsold, reversals, point changes and announcements.
- [?] BID-21 Reconnect to the exact current state after losing signal.
