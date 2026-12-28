# CLAUDE.md

Crex: a real-time cricket player auction app in Flutter (Android, iOS and Windows), with Supabase behind it.
Read `WORKFLOW.md` and the relevant file in `specs/` before changing anything.

## Commands
```bash
flutter pub get
scripts/gate.sh
flutter build apk --debug
flutter run --dart-define-from-file=env.json   # see env.example.json
```

## Rules
- Import Material from `package:material_ui/material_ui.dart`.
- Colours and fonts come from `lib/design/` only.
- Screens talk to interfaces (`AuthRepository`), never to Supabase directly.
- Every table has row level security. The server decides who may do what; the app only reflects it.
- Never put the Supabase secret key in the app or the repository.
- Database changes are new files in `supabase/migrations/`; never edit an applied one.
