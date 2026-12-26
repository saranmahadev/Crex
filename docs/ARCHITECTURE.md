# Architecture

```
lib/
  main.dart          connects Supabase and starts the app
  app/               root widgets; AuthGate picks the start page or home
  auth/              AuthRepository (interface), its Supabase version, screens
  auction/
    data/            AuctionRepository (interface), its Supabase version, models, RoomController
    screens/         lobby, rules, players, import, live views, results
    sheet/           reading and writing player spreadsheets
  config/            build-time settings
  design/            colours, theme, brand, shared widgets
  home/              signed-in home
site/                password reset web page (static, Cloudflare Pages)
supabase/
  migrations/        schema and access rules
  tests/             checks for those rules on a plain PostgreSQL
```

- Screens depend on `AuthRepository` and `AuctionRepository`; tests pass fakes.
- Calls live in `lib/call/`: media goes phone to phone, and Supabase only carries signalling and who is on the call. See `specs/decisions/0005-peer-to-peer-calls.md`.
- The server runs the auction. The app calls functions and redraws from `room_snapshot`; see `specs/decisions/0004-server-run-auctions.md`.
- `AuthGate` follows the signed-in user and closes open screens when it changes.
- The session lives in secure storage. Passwords are reset on the web page, not in the app.
- Access rules are in the database. See `specs/features/access.md`.
