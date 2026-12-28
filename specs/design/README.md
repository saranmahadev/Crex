# Design

`phase-1/` holds the agreed start and sign-in screens at 390 x 844. `Main.dc.html` is the start page.

| Screen | File |
|---|---|
| Start page | Main |
| Sign up, with errors | SignUp, SignUpErrors |
| Log in, with errors | LogIn, LogInErrors |
| Forgot password, link sent | Forgot, ResetSent |
| Reset web page | WebReset, WebDone, WebExpired |
| Confirm email | CheckEmail |
| Loading | Splash |
| Signed in | Home |

The files are design canvas sources: read them for layout, colours and copy. Names and prices are sample data.

`auction/` holds the auction screens: rooms, rules, players, import, live bidding, controls and results. Its `canvas.json` groups them in rows.

`v1.0/` holds the 1.0 changes: the players tab, planning, Boost, reactions, the Excel export and the Windows layouts. Where a frame differs from `specs/features/v1.md`, the spec is right.
