# Web site

`site/` holds the password reset page. It is static and runs on Cloudflare Pages.

## Deploy from Git (updates on every push)
In Cloudflare: Workers & Pages, create a Pages project from this repository.

| Setting | Value |
|---|---|
| Build command | `bash site/build.sh` |
| Output directory | `site/dist` |
| Variables | `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` |

## Or upload by hand
`SUPABASE_URL=... SUPABASE_PUBLISHABLE_KEY=... site/build.sh`, then upload the `site/dist` folder as a Pages project.

## Point Supabase at it
Authentication, URL Configuration: set **Site URL** to `https://YOUR-SITE.pages.dev/reset/` and add the same address under **Redirect URLs**.
