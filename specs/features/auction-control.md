# Auctioneer control and Right to Match

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

Tests cover the database rules and the screens against a stand-in server. `[?]` needs a phone or a live Supabase project. Nothing here has run against a live project yet.

## Live control
- [x] CTRL-1 Pause and resume the clock or the whole auction.
- [x] CTRL-2 Add, remove or reset time; reopen bidding after time ends.
- [x] CTRL-3 Close bidding now.
- [x] CTRL-4 Undo the last bid.
- [x] CTRL-5 Hold the player and return to them later.
- [x] CTRL-6 Recall a held, unsold, sold or withdrawn player, continuing from the last bid or restarting at base price.
- [x] CTRL-7 Recalling a sold player first returns the points to the buyer.
- [x] CTRL-8 Correct a sale's team or price, within that team's limits.
- [x] CTRL-9 Withdraw a player; change a base price before bidding starts.
- [x] CTRL-10 Enter a bid for a team whose phone has failed, marked as such.
- [x] CTRL-11 Run an accelerated round: teams shortlist unsold players, the auctioneer approves the list, clocks are shorter.
- [x] CTRL-12 Every override is logged and visible to the whole room.
- [x] CTRL-13 Freeze one team from bidding, then release it.
- [x] CTRL-14 Announce a message to every phone.
- [x] CTRL-15 Reorder or skip upcoming players.
- [x] CTRL-16 Assign a player to a team at a set price without bidding.
- [x] CTRL-17 Practice mode with no effect on purses or history.

## Retention and Right to Match
- [x] RTM-1 Before the auction, record retained players and their cost. The cost is deducted from the purse.
- [x] RTM-2 Give each team a number of Right to Match cards, and set any shared limit with retentions.
- [x] RTM-3 After bidding locks, the previous team is asked whether to use a card.
- [x] RTM-4 If it does, the highest bidder may raise once.
- [x] RTM-5 The previous team then matches and gets the player, or declines and the highest bidder does.
- [x] RTM-6 The auctioneer confirms the outcome and can cancel a card used by mistake.
- [x] RTM-7 Right to Match and retention can each be switched off, which hides their screens.

## Team owner
- [x] BID-6 Right to Match: cards left, your prompt and countdown.
- [x] BID-19 Suggest players for the accelerated round.
