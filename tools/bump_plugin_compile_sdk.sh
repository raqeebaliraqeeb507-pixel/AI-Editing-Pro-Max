#!/usr/bin/env bash
# Run AFTER `flutter pub get`. Belt and braces for the Gradle init script:
# rewrites hardcoded compileSdk 20-35 in the downloaded plugins' android/build.gradle(.kts)
# to 36 (file_picker ships `compileSdk 34`). Idempotent.
set -euo pipefail
CACHE="${PUB_CACHE:-$HOME/.pub-cache}"
changed=0
for root in "$CACHE/hosted" "$CACHE/git"; do
  [ -d "$root" ] || continue
  while IFS= read -r f; do
    if grep -Eq 'compileSdk(Version)?[[:space:]]*=?[[:space:]]*(2[0-9]|3[0-5])([^0-9]|$)' "$f"; then
      sed -i -E 's/(compileSdk(Version)?[[:space:]]*=?[[:space:]]*)(2[0-9]|3[0-5])([^0-9]|$)/\136\4/' "$f"
      echo "bumped compileSdk -> 36 in $f"
      changed=$((changed + 1))
    fi
  done < <(find "$root" \( -path '*/android/build.gradle' -o -path '*/android/build.gradle.kts' \) 2>/dev/null)
done
echo "plugins updated: $changed"
