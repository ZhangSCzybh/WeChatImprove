#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/calendar-profile.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers \
  -framework Foundation -framework CoreFoundation Controllers/CSCalendarProfile.m \
  Tests/CalendarProfileTests.m -o "$work/tests"
"$work/tests"
