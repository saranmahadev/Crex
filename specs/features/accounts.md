# Accounts

Start page, sign up, log in, password reset and session. Design: `specs/design/phase-1/`.

## Screens
- [ ] AUTH-1 A signed-out user sees the start page, which leads to sign up and to log in.
- [ ] AUTH-2 Sign up rejects an empty name, a malformed email and a weak password before calling the server. Passwords need 8 or more characters with a letter and a number.
- [ ] AUTH-3 A valid sign up creates the account and opens home with the user's name and email.
- [ ] AUTH-4 If the server requires email confirmation, "Check your email" is shown.
- [ ] AUTH-5 A taken email or a password the server finds weak gets a clear message.
- [ ] AUTH-6 A correct email and password open home.
- [ ] AUTH-7 A wrong email or password shows one message that does not say which was wrong.
- [ ] AUTH-8 Without a connection, a retry message is shown. A request in progress cannot be sent twice.
- [ ] AUTH-9 Too many attempts show a "wait and try again" message.

## Session
- [ ] AUTH-10 A signed-in user goes straight to home when the app starts.
- [ ] AUTH-11 The session is kept in the phone's secure storage.
- [ ] AUTH-12 Logging out returns to the start page, even without a connection.
- [ ] AUTH-13 Whenever the user becomes signed out, protected screens close.

## Password reset
- [ ] AUTH-14 Asking for a reset code leads to the same screen whether or not the account exists.
- [ ] AUTH-15 A valid code and new password sign the user in. A wrong or expired code shows a message.
- [ ] AUTH-16 A code alone never opens home or saves a session; the new password must be set first.

## Needs a live server or device
- [?] LIVE-1 Sign up, log in, restart and log out work against the real Supabase project.
- [?] LIVE-2 The reset email contains the code (the email template must include `{{ .Token }}`).
- [?] LIVE-3 The session survives a restart on a real Android phone and iPhone.
