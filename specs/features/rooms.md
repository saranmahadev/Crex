# Rooms, teams and points

Design: `specs/design/auction/`. Money is Crex Points: 1 CP is one rupee, whole numbers only.

## Room and joining
- [ ] ROOM-1 Create a room with name, date and time, starting from Custom template. It gets a joining code.
- [ ] ROOM-2 Share the code as text or a link; regenerate it; lock the room to new joiners.
- [ ] ROOM-3 A joiner waits until enabled and sees no auction data before that.
- [ ] ROOM-4 Enable or decline each joiner; enable all at once.
- [ ] ROOM-5 Lobby shows who is enabled, waiting and online.
- [ ] ROOM-6 Suspend, remove or replace a team owner. A replacement takes over the team, purse and squad.
- [ ] ROOM-7 Cancel a room that has not started; end a live auction with a confirmation.
- [ ] ROOM-8 Allow watch-only joiners per team, and remove any of them.

## Teams and points
- [ ] TEAM-1 Set each team's name, short code and colour. One phone per team.
- [ ] TEAM-2 Allocate points: one amount for all, or a different amount per team.
- [ ] TEAM-3 Add or deduct points at any time with a reason. Balance = granted minus spent.
- [ ] TEAM-4 Deductions cannot take a team below its current leading bid.
- [ ] TEAM-5 Teams see other purses, squads and slots as the visibility settings allow.
- [ ] TEAM-6 The points history of each team is visible to its owner and the auctioneer.

## Team owner and watcher
- [ ] BID-17 Join, set team name and colour, wait to be enabled.
- [ ] BID-18 Before the start: countdown, teams joined, retained players and the pool.
- [ ] BID-22 Watch only: teammates follow on their own phones and cannot bid. The auctioneer can switch this off.
