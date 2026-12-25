# Live auction

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

## Bidding
- [ ] SALE-1 Start the auction, open a set, put up the next player or pick any waiting player.
- [ ] SALE-2 Show current price, leading team, clock and bid history on every phone.
- [ ] SALE-3 One tap to bid. The button shows the exact amount.
- [ ] SALE-4 The server accepts the first bid at a price; a second one at the same price is refused and sees the new price.
- [ ] SALE-5 The leading team cannot bid against itself.
- [ ] SALE-6 Refuse a bid over the purse, squad limit, foreign limit or points reserve, and say which.
- [ ] SALE-7 Timed mode: the server holds the deadline. Hammer mode: no clock; the auctioneer calls going once, going twice.
- [ ] SALE-8 Confirm Sold or Unsold. Nothing is final before that.
- [ ] SALE-9 Announce the result to everyone with team and price.
- [ ] SALE-10 Breaks between sets with a visible countdown.
- [ ] SALE-11 Optional jump bids and tap-twice confirmation.
- [ ] SALE-12 Optional blind bidding: the leading team is hidden until the sale.

## Team owner
- [ ] BID-1 The player: name, photo or initials, role, style, flags, set, base price, previous team and stats.
- [ ] BID-2 The bidding: price, leading team, clock or hammer call, next amount and bid history.
- [ ] BID-3 Your standing: leading, outbid or not bidding, with sound and vibration when outbid.
- [ ] BID-4 Why you cannot bid: purse, squad full, foreign limit, reserve, frozen or paused.
- [ ] BID-5 Your limits: purse, maximum bid, slots left, foreign and role counts.
- [ ] BID-7 My squad: players, prices, how each was got, role balance and what is still needed.
- [ ] BID-8 Teams: every purse, squad, slot count and Right to Match cards.
- [ ] BID-11 Feed: sales, unsold, reversals, point changes and announcements.
- [ ] BID-21 Reconnect to the exact current state after losing signal.
