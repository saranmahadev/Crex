#!/usr/bin/env bash
# Fails if a criterion marked [x] has no test that names its ID.
set -u
cd "$(dirname "$0")/.."
missing=0
dirs=""
for d in test supabase/tests site/tests; do [ -d "$d" ] && dirs="$dirs $d"; done
for id in $(grep -rhoE '^- \[x\] [A-Z]+-[0-9]+' specs/features 2>/dev/null | awk '{print $NF}'); do
  grep -rqwE "$id" $dirs || { echo "no test for $id"; missing=1; }
done
[ $missing -eq 0 ] && echo "spec check ok"
exit $missing
