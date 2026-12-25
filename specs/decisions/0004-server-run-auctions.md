# 0004 The database runs the auction

**Decision:** every auction change is a PostgreSQL function. It locks the room, checks who is asking and the current state, then writes. The app cannot read or write auction tables directly: it reads one filtered snapshot and subscribes to a per-room change counter.

**Why:** bids must be ordered and limited by one authority, and what a person may see (blind bidding, hidden purses, private plans, the running order) depends on rules that row filters alone cannot express.

**Consequences:**
- The server's clock decides deadlines. A phone shows a countdown corrected by the server time in each snapshot.
- Balances are the sum of a ledger. Reversals add entries and erase nothing.
- Every snapshot sends the whole room. This is simple and recovers cleanly after a lost connection; if large pools make it slow, send players separately.
