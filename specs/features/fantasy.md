# Fantasy season

Status: draft, awaiting approval. Nothing here is built.

After an auction finishes, the auctioneer can start a fantasy season with the squads. Real matches earn players fantasy points, and teams are ranked by what their players earn. Fantasy points are not Crex Points and buy nothing.

## Words
- **Season:** the competition that follows one finished auction.
- **Side:** the real-life cricket team a player turns out for.
- **Match:** one fixture between two sides.
- **Line-up:** the players a team counts for one match, with a captain and vice-captain.

## Season
- [ ] SEASON-1 Only the auctioneer can start a season, only from a finished auction, and only once.
- [ ] SEASON-2 Starting copies every squad into the season. Practice data is never copied.
- [ ] SEASON-3 Once a season starts, the auction cannot be reopened and sales cannot be reversed.
- [ ] SEASON-4 A season moves from setup to running to completed. Only the auctioneer moves it.
- [ ] SEASON-5 Team owners and watchers of the auction see the season. Nobody else can.
- [ ] SEASON-6 The auctioneer can delete a season without deleting the auction, after a warning that offers the Excel export.

## Sides and schedule
- [ ] SCHED-1 The auctioneer can add, edit and remove sides, and give each squad player a side.
- [ ] SCHED-2 A match has a number, two different sides, a start date and time, and optionally a venue and stage.
- [ ] SCHED-3 Matches can be added by hand or imported, then edited, postponed or marked abandoned.
- [ ] SCHED-4 Each person sees match times in their own time zone.
- [ ] SCHED-5 A match moves through scheduled, locked, draft and published. An abandoned match scores nothing.
- [ ] SCHED-6 A match with published points cannot be removed, only corrected or abandoned.

## Line-ups
- [ ] LINE-1 A team owner picks the counting players, a captain and a different vice-captain from their own squad.
- [ ] LINE-2 The server refuses changes from the match start time, using its own clock.
- [ ] LINE-3 The auctioneer sets the size (default 11), the foreign limit and the minimum per role. A line-up must meet them.
- [ ] LINE-4 A team that does not change keeps its last line-up. With none yet, the most expensive valid players are picked and the team is told.
- [ ] LINE-5 A squad no bigger than the line-up size counts in full.
- [ ] LINE-6 The captain's points count twice and the vice-captain's one and a half times. The auctioneer can change both figures before the first match.
- [ ] LINE-7 Other teams' line-ups are hidden until the match locks.
- [ ] LINE-8 The auctioneer can choose "whole squad counts" instead, where only captain and vice-captain are picked.

## Scoring
- [ ] SCORE-1 For each match the auctioneer either enters player statistics, and the app calculates points, or types points directly.
- [ ] SCORE-2 The scoring values are editable and can be saved as a template. They are fixed once the first match is published, unless the auctioneer chooses to recalculate every match.
- [ ] SCORE-3 A calculated figure can be overridden for one player, with a reason, and is marked as adjusted.
- [ ] SCORE-4 Teams see how each player's points were made up.
- [ ] SCORE-5 Draft points are visible to the auctioneer only.
- [ ] SCORE-6 Publishing updates the standings and tells every team.
- [ ] SCORE-7 Correcting a published match recalculates the standings and records who changed what, when and why. Teams can read that record.
- [ ] SCORE-8 The same statistics and values always give the same points, calculated by the server.

## Manual entry
- [ ] ENTRY-1 The match sheet lists only squad players from the two sides, with a search to add anyone else.
- [ ] ENTRY-2 Entry saves as a draft as it goes, and survives closing the app.
- [ ] ENTRY-3 Impossible figures are refused, such as more sixes than runs allow.
- [ ] ENTRY-4 Publishing shows a summary first: players scored, players left blank and the change in standings.
- [ ] ENTRY-5 On Windows the sheet is a grid that can be filled with the keyboard.

## Import
- [ ] IMPORT-1 The app imports CSV and Excel files for schedule, player sides, match statistics, match points and scoring values.
- [ ] IMPORT-2 A season workbook holds all of them on separate sheets and imports in one go.
- [ ] IMPORT-3 Every template downloads already filled with this season's players, sides and matches, including an ID for each.
- [ ] IMPORT-4 Rows match by ID, then by exact name and side. Anything unclear is shown for the auctioneer to resolve and is never guessed.
- [ ] IMPORT-5 A preview shows what will be added, changed and rejected, with the row and reason, before anything is saved.
- [ ] IMPORT-6 Importing the same file twice changes nothing the second time.
- [ ] IMPORT-7 An import of match figures always lands as a draft. It never publishes.
- [ ] IMPORT-8 The last import of a match can be undone until it is published.

## Standings
- [ ] TABLE-1 Standings show rank, total, last match and change of rank.
- [ ] TABLE-2 Equal totals are split by the best single match, then by the second best. Teams still level share the rank.
- [ ] TABLE-3 A team can open any published match and see every counted player's points.
- [ ] TABLE-4 Player rankings show total points and points per Crex Point spent.
- [ ] TABLE-5 The Excel report adds sheets for standings, matches, player points, line-ups and corrections.

## Replacements
- [ ] SWAP-1 The auctioneer can replace a squad player who is out with a player no team owns, from a chosen future match.
- [ ] SWAP-2 Points already earned stay with the team.
- [ ] SWAP-3 Every replacement is shown in the season log.

## Checks on real devices
- [?] FAN-1 A full season of at least three matches runs with two team phones and one auctioneer.
- [?] FAN-2 Each template opens, is edited and imports from a phone and from Windows.

## Default scoring values (short format, all editable)

| Event | Points |
|---|---|
| In the playing side | 4 |
| Run | 1 |
| Four / six, on top of runs | 1 / 2 |
| Reaching 50 / 100 (only the higher counts) | 8 / 16 |
| Out for 0 (not bowlers) | -2 |
| Wicket, run outs excluded | 25 |
| Bowled or LBW, on top of the wicket | 8 |
| 3 / 4 / 5 wickets (only the highest counts) | 4 / 8 / 16 |
| Maiden over | 12 |
| Catch / stumping | 8 / 12 |
| Run out, direct / shared | 12 / 6 |
| Economy, at least 2 overs: under 5 / 5 to under 7 / over 10 to 12 / over 12 | 6 / 4 / -2 / -4 |
| Strike rate, at least 10 balls, not bowlers: over 170 / over 150 to 170 / under 70 | 6 / 4 / -4 |

## Import columns

| File | Columns |
|---|---|
| Schedule | match_id, match_no, date (YYYY-MM-DD), time (24-hour), side_a, side_b, venue, stage, status |
| Player sides | player_id, player, team, side |
| Match statistics | match_no, player_id, player, side, played, runs, balls, fours, sixes, out, overs, maidens, runs_conceded, wickets, bowled_lbw, catches, stumpings, runouts_direct, runouts_shared |
| Match points | match_no, player_id, player, side, points, note |
| Scoring values | event, points |

Times in an import are read in the time zone of the device that imports them. Overs use cricket notation, so 3.4 is three overs and four balls.

## Data

| Table | Holds |
|---|---|
| seasons | the room, status, line-up and scoring rules |
| season_sides, season_squad | sides, and who holds each player from which match |
| matches | the fixtures and their state |
| lineups | each team's players, captain and vice-captain per match |
| performances | statistics or typed points per player per match, draft or published |
| season_log | publications, corrections and replacements |

All have row level security. Changes go through server functions that check the caller's role. Deleting a room deletes its season.

## Out of scope
Automatic live scores from a data provider, transfers or trades between teams, a second auction during the season, prizes or money, and knockout brackets between teams.
