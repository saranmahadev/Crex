# Password reset web page

`site/`, hosted on Cloudflare Pages. Design: `specs/design/phase-1/Web*.dc.html`.

- [ ] WEB-1 Only a password reset link opens the form. Without one, or with an expired one, the page says how to get a new link.
- [ ] WEB-2 The token is removed from the address bar as soon as the page reads it.
- [ ] WEB-3 A weak password, or two that differ, is rejected before calling the server.
- [ ] WEB-4 A valid password is saved, every session is signed out, and the page says to log in from the app.
- [ ] WEB-5 A refused password, no connection or too many attempts show a clear message and allow a retry.
- [ ] WEB-6 A request in progress cannot be sent twice.
