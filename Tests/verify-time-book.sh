#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/wechat-time-book.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers \
    -framework Foundation -framework CoreFoundation \
    Controllers/CSTimeBook.m Controllers/CSCalendarProfile.m Controllers/CSBackupMutation.m \
    Tests/TimeBookTests.m -o "$work/time-book"
"$work/time-book"
