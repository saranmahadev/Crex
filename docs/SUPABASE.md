# Supabase setup

1. Create a project at supabase.com.
2. Apply the files in `supabase/migrations/` in name order (SQL editor, or `supabase db push`).
3. Authentication, Providers, Email: keep it on. Turn **Confirm email** off while developing and on before release.
4. Authentication password settings: minimum 8 characters, letters and digits.
5. Authentication, Email templates, **Reset password**: include `{{ .Token }}`, for example `Your Crex code is {{ .Token }}`.
6. Copy `env.example.json` to `env.json` and fill in the project URL and the **publishable** key. Never use the secret key.
7. Run `flutter run --dart-define-from-file=env.json`.

Supabase's built-in email sender is heavily rate limited; set up your own SMTP before release.
