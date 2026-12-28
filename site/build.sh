#!/usr/bin/env bash
# Writes the deployable site to site/dist. Needs SUPABASE_URL and
# SUPABASE_PUBLISHABLE_KEY. Both are public; never use the secret key.
set -euo pipefail
cd "$(dirname "$0")"
: "${SUPABASE_URL:?set SUPABASE_URL}" "${SUPABASE_PUBLISHABLE_KEY:?set SUPABASE_PUBLISHABLE_KEY}"
# Values pasted into a settings page often carry spaces, slashes or a path.
SUPABASE_URL="$(printf '%s' "$SUPABASE_URL" | tr -d '[:space:]')"
SUPABASE_URL="${SUPABASE_URL%/}"
SUPABASE_URL="${SUPABASE_URL%/rest/v1}"
SUPABASE_PUBLISHABLE_KEY="$(printf '%s' "$SUPABASE_PUBLISHABLE_KEY" | tr -d '[:space:]')"
[[ "$SUPABASE_PUBLISHABLE_KEY" =~ ^sb_publishable_[A-Za-z0-9_-]+$ ]] || { echo "SUPABASE_PUBLISHABLE_KEY must be a publishable key"; exit 1; }
[[ "$SUPABASE_URL" =~ ^https://[a-z0-9]+\.supabase\.co$ ]] || { echo "SUPABASE_URL must look like https://PROJECT.supabase.co"; exit 1; }
rm -rf dist
cp -r public dist
mkdir dist/fonts
cp ../assets/fonts/*.ttf ../assets/fonts/OFL.txt dist/fonts/
mkdir -p dist/img/r
cp ../assets/emoji/*.png dist/img/r/
printf 'window.CREX_CONFIG = { url: "%s", key: "%s" };\n' \
  "$SUPABASE_URL" "$SUPABASE_PUBLISHABLE_KEY" > dist/config.js
echo "built site/dist"
