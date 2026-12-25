# Password reset web page

`site/`, hosted on Cloudflare Pages. Design: `specs/design/phase-1/Web*.dc.html`.

- [x] WEB-1 Only a password reset link opens the form. Without one, or with an expired one, the page says how to get a new link.
- [x] WEB-2 The token is removed from the address bar as soon as the page reads it.
- [x] WEB-3 A weak password, or two that differ, is rejected before calling the server.
- [x] WEB-4 A valid password is saved, every session is signed out, and the page says to log in from the app.
- [x] WEB-5 A refused password, no connection or too many attempts show a clear message and allow a retry.
- [x] WEB-6 A request in progress cannot be sent twice.
- [ ] WEB-7 The site builds from settings pasted with stray spaces, line breaks, a trailing slash or an API path, and names the setting that is still wrong.
