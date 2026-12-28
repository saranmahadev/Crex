# Web site

`site/` is a static site on Cloudflare Pages. It holds the home page, with the downloads, and the password reset page. Add new pages under `site/public/`. The download buttons use the fixed file names in `docs/RELEASE.md`.

## Deploys
`.github/workflows/deploy-site.yml` tests, builds and deploys when a change to the site reaches `master`. It can also be run by hand from the Actions tab.

## One-time setup
1. Cloudflare: create an API token with the **Account, Cloudflare Pages, Edit** permission, and note your account ID.
2. GitHub, repository Settings, Secrets and variables, Actions:

| Kind | Name | Value |
|---|---|---|
| Secret | `CLOUDFLARE_API_TOKEN` | the token |
| Secret | `CLOUDFLARE_ACCOUNT_ID` | your account ID |
| Variable or secret | `SUPABASE_URL` | the project URL |
| Variable or secret | `SUPABASE_PUBLISHABLE_KEY` | the publishable key, never the secret key |
| Variable | `CLOUDFLARE_PAGES_PROJECT` | optional, default `crex-site` |

3. After the first deploy, in Supabase under Authentication, URL Configuration: set **Site URL** to `https://YOUR-SITE.pages.dev/reset/` and add the same address under **Redirect URLs**.

## Build locally
`SUPABASE_URL=... SUPABASE_PUBLISHABLE_KEY=... site/build.sh` writes `site/dist/`.
