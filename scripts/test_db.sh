#!/usr/bin/env bash
# Applies every migration to a throwaway PostgreSQL and runs supabase/tests.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
bin="$(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | sort -V | tail -1 || true)"
if [ -z "$bin" ]; then
  if [ -n "${CI:-}" ]; then echo "PostgreSQL is required in CI"; exit 1; fi
  echo "WARNING: PostgreSQL not installed, database rules NOT tested"; exit 0
fi
work="$(mktemp -d)"
cp -r "$root/supabase" "$work/"
as=()
if [ "$(id -u)" = 0 ]; then chown -R postgres "$work"; as=(runuser -u postgres --); fi
cd "$work"
trap '"${as[@]}" "$bin/pg_ctl" -D "$work/data" -m immediate stop >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
"${as[@]}" "$bin/initdb" -D "$work/data" -U postgres >/dev/null
"${as[@]}" "$bin/pg_ctl" -D "$work/data" -o "-k $work -c listen_addresses=''" -l "$work/log" -w start >/dev/null
run() { "${as[@]}" "$bin/psql" -h "$work" -U postgres -d postgres -v ON_ERROR_STOP=1 -q -o /dev/null -f "$1"; }
run supabase/tests/shim.sql
for f in supabase/migrations/*.sql; do run "$f"; done
for f in supabase/tests/*_test.sql; do run "$f"; done
echo "database rules ok"
