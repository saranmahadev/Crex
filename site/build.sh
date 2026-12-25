#!/usr/bin/env bash
# Writes the deployable site to site/dist. Needs SUPABASE_URL and
# SUPABASE_PUBLISHABLE_KEY. Both are public; never use the secret key.
set -euo pipefail
cd "$(dirname "$0")"
: "${SUPABASE_URL:?set SUPABASE_URL}" "${SUPABASE_PUBLISHABLE_KEY:?set SUPABASE_PUBLISHABLE_KEY}"
case "$SUPABASE_PUBLISHABLE_KEY" in
  sb_publishable_*) ;;
  *) echo "SUPABASE_PUBLISHABLE_KEY must be a publishable key"; exit 1 ;;
esac
[[ "$SUPABASE_URL" =~ ^https://[a-z0-9]+\.supabase\.co$ ]] || { echo "unexpected SUPABASE_URL"; exit 1; }
rm -rf dist
cp -r public dist
mkdir dist/fonts
cp ../assets/fonts/*.ttf ../assets/fonts/OFL.txt dist/fonts/
printf 'window.CREX_CONFIG = { url: "%s", key: "%s" };\n' \
  "$SUPABASE_URL" "$SUPABASE_PUBLISHABLE_KEY" > dist/config.js
echo "built site/dist"
