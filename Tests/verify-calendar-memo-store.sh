#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers \
  -framework Foundation -framework CoreFoundation Controllers/CSCalendarMemoStore.m \
  Controllers/CSCalendarMemoRecognition.m Controllers/CSBackupMutation.m Tests/CalendarMemoStoreTests.m -o "$work/tests"
"$work/tests"
