# Supabase setup

1. Create a project at supabase.com.
2. Apply the files in `supabase/migrations/` in name order (SQL editor, or `supabase db push`). The auction migrations also add `room_pulse` to Realtime and create the public `player-photos` storage bucket.
3. Authentication, Providers, Email: keep it on. Turn **Confirm email** off while developing and on before release.
4. Authentication password settings: minimum 8 characters, letters and digits.
5. Deploy the reset page and set the **Site URL**: see [SITE.md](SITE.md). Leave the **Reset password** email template as it is.
6. Before real users: set up custom SMTP. The built-in sender only delivers to your project team, a few an hour.
7. Copy `env.example.json` to `env.json` and fill in the project URL and the **publishable** key. Never use the secret key.
8. Run `flutter run --dart-define-from-file=env.json`.
