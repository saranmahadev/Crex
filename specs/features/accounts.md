# Accounts

Start page, sign up, log in, password reset and session. Design: `specs/design/phase-1/`.

## Screens
- [x] AUTH-1 A signed-out user sees the start page, which leads to sign up and to log in.
- [x] AUTH-2 Sign up rejects an empty name, a malformed email and a weak password before calling the server. Passwords need 8 or more characters with a letter and a number.
- [x] AUTH-3 A valid sign up creates the account and opens home with the user's name and email.
- [x] AUTH-4 If the server requires email confirmation, "Check your email" is shown.
- [x] AUTH-5 A taken email or a password the server finds weak gets a clear message.
- [x] AUTH-6 A correct email and password open home.
- [x] AUTH-7 A wrong email or password shows one message that does not say which was wrong.
- [x] AUTH-8 Without a connection, a retry message is shown. A request in progress cannot be sent twice.
- [x] AUTH-9 Too many attempts show a "wait and try again" message.

## Session
- [x] AUTH-10 A signed-in user goes straight to home when the app starts.
- [x] AUTH-11 The session is kept in the phone's secure storage.
- [x] AUTH-12 Logging out returns to the start page, even without a connection.
- [x] AUTH-13 Whenever the user becomes signed out, protected screens close.

## Password reset
The new password is set on the web page: see [reset-page.md](reset-page.md).

- [ ] AUTH-14 Asking for a reset link leads to the same "Check your email" screen whether or not the account exists.
- [ ] AUTH-17 From that screen the user can return to log in or send the link again.

AUTH-15 and AUTH-16 belonged to the in-app code reset and are retired.

## Needs a live server or device
- [?] LIVE-1 Sign up, log in, restart and log out work against the real Supabase project. Passed on Android, 2026-12-25.
- [?] LIVE-2 The emailed link opens the reset page, and the new password then works in the app.
- [?] LIVE-3 The session survives a restart on a real Android phone and iPhone. Android passed, iPhone open.
