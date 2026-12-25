# Rooms, teams and points

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

Tests cover the database rules and the screens against a stand-in server. `[?]` needs a phone or a live Supabase project. Nothing here has run against a live project yet.

## Room and joining
- [x] ROOM-1 Create a room with name, date and time, starting from Custom template. It gets a joining code.
- [ ] ROOM-2 Share the code as text or a link; regenerate it; lock the room to new joiners. Open: codes are shared as text; there is no link yet.
- [x] ROOM-3 A joiner waits until enabled and sees no auction data before that.
- [x] ROOM-4 Enable or decline each joiner; enable all at once.
- [x] ROOM-5 Lobby shows who is enabled, waiting and online.
- [x] ROOM-6 Suspend, remove or replace a team owner. A replacement takes over the team, purse and squad.
- [x] ROOM-7 Cancel a room that has not started; end a live auction with a confirmation.
- [x] ROOM-8 Allow watch-only joiners per team, and remove any of them.

## Teams and points
- [x] TEAM-1 Set each team's name, short code and colour. One phone per team.
- [x] TEAM-2 Allocate points: one amount for all, or a different amount per team.
- [x] TEAM-3 Add or deduct points at any time with a reason. Balance = granted minus spent.
- [x] TEAM-4 Deductions cannot take a team below its current leading bid.
- [x] TEAM-5 Teams see other purses, squads and slots as the visibility settings allow.
- [x] TEAM-6 The points history of each team is visible to its owner and the auctioneer.

## Team owner and watcher
- [x] BID-17 Join, set team name and colour, wait to be enabled.
- [x] BID-18 Before the start: countdown, teams joined, retained players and the pool.
- [x] BID-22 Watch only: teammates follow on their own phones and cannot bid. The auctioneer can switch this off.
