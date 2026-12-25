#!/usr/bin/env bash
# The checks every change must pass. Run it before every push.
set -euo pipefail
cd "$(dirname "$0")/.."
dart format --set-exit-if-changed lib test tool
flutter analyze
flutter test
if command -v node >/dev/null; then node --test site/tests/*.test.mjs
elif [ -n "${CI:-}" ]; then echo "Node is required in CI"; exit 1
else echo "WARNING: Node not installed, web page NOT tested"; fi
scripts/spec_check.sh
dart run tool/check_permissions.dart
if [ -x scripts/test_db.sh ]; then scripts/test_db.sh; fi
