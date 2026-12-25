# Auctioneer control and Right to Match

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

## Live control
- [ ] CTRL-1 Pause and resume the clock or the whole auction.
- [ ] CTRL-2 Add, remove or reset time; reopen bidding after time ends.
- [ ] CTRL-3 Close bidding now.
- [ ] CTRL-4 Undo the last bid.
- [ ] CTRL-5 Hold the player and return to them later.
- [ ] CTRL-6 Recall a held, unsold, sold or withdrawn player, continuing from the last bid or restarting at base price.
- [ ] CTRL-7 Recalling a sold player first returns the points to the buyer.
- [ ] CTRL-8 Correct a sale's team or price, within that team's limits.
- [ ] CTRL-9 Withdraw a player; change a base price before bidding starts.
- [ ] CTRL-10 Enter a bid for a team whose phone has failed, marked as such.
- [ ] CTRL-11 Run an accelerated round: teams shortlist unsold players, the auctioneer approves the list, clocks are shorter.
- [ ] CTRL-12 Every override is logged and visible to the whole room.
- [ ] CTRL-13 Freeze one team from bidding, then release it.
- [ ] CTRL-14 Announce a message to every phone.
- [ ] CTRL-15 Reorder or skip upcoming players.
- [ ] CTRL-16 Assign a player to a team at a set price without bidding.
- [ ] CTRL-17 Practice mode with no effect on purses or history.

## Retention and Right to Match
- [ ] RTM-1 Before the auction, record retained players and their cost. The cost is deducted from the purse.
- [ ] RTM-2 Give each team a number of Right to Match cards, and set any shared limit with retentions.
- [ ] RTM-3 After bidding locks, the previous team is asked whether to use a card.
- [ ] RTM-4 If it does, the highest bidder may raise once.
- [ ] RTM-5 The previous team then matches and gets the player, or declines and the highest bidder does.
- [ ] RTM-6 The auctioneer confirms the outcome and can cancel a card used by mistake.
- [ ] RTM-7 Right to Match and retention can each be switched off, which hides their screens.

## Team owner
- [ ] BID-6 Right to Match: cards left, your prompt and countdown.
- [ ] BID-19 Suggest players for the accelerated round.
