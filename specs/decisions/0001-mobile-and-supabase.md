# 0001 Mobile app on Supabase

**Decision:** Crex is a Flutter app for Android and iOS. Supabase provides accounts, the database and, later, real-time events.

**Why:** the product is used on phones during a gathering. An earlier plan described a web app; mobile replaces it for V1.

**Consequences:** rules that protect data live in the database (row level security and functions), so they hold for any client.
