# Architecture

```
lib/
  main.dart          connects Supabase and starts the app
  app/               root widgets; AuthGate picks the start page or home
  auth/              AuthRepository (interface), its Supabase version, screens
  config/            build-time settings
  design/            colours, theme, brand, shared widgets
  home/              signed-in home
site/                password reset web page (static, Cloudflare Pages)
supabase/
  migrations/        schema and access rules
  tests/             checks for those rules on a plain PostgreSQL
```

- Screens depend on `AuthRepository`; tests pass a fake.
- `AuthGate` follows the signed-in user and closes open screens when it changes.
- The session lives in secure storage. Passwords are reset on the web page, not in the app.
- Access rules are in the database. See `specs/features/access.md`.
