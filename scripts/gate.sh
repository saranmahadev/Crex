#!/usr/bin/env bash
# The checks every change must pass. CI runs this same file.
set -euo pipefail
cd "$(dirname "$0")/.."
dart format --set-exit-if-changed lib test tool
flutter analyze
flutter test
scripts/spec_check.sh
dart run tool/check_permissions.dart
if [ -x scripts/test_db.sh ]; then scripts/test_db.sh; fi
