# 0002 Reset passwords with an emailed code

_Replaced by 0003._

**Decision:** the user types a code from the email into the app, then chooses a new password.

**Why:** a link would have to reopen the app, which needs deep link setup on both platforms.

**Consequences:** the Supabase "Reset password" email template must include `{{ .Token }}`, which on a new free project needs custom SMTP first. The app uses the implicit auth flow because no redirect links are involved.
