# 0003 Reset passwords on a web page

**Decision:** the app emails a reset link. The link opens a static page on our site, where the new password is set. Replaces 0002.

**Why:** the site will exist anyway, Supabase's default email already sends a link, and the app needs no deep link setup.

**Consequences:** the Supabase Site URL must point at the page. The page holds only the public URL and publishable key, and uses no third-party scripts. Real users still need custom SMTP, because the built-in sender only serves the project team.
