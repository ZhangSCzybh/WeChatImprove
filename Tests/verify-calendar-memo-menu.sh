#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Run the actual menu target with UIKit doubles and an isolated preferences suite.
sed -n '/^static NSCalendar \*MemoCalendar(/,/^static BOOL MemoFailure(/{ /^static BOOL MemoFailure(/!p; }' Controllers/CSCalendarMemoStore.m > "$work/MemoDates.h"
sed -e '/^#import/d' -e 's/NSUserDefaults\.standardUserDefaults/defaults/g' -e 's/NSUserDefaults \*defaults=defaults;/\/\/ Test suite injected above./g' Controllers/CSCalendarMemoMenu.m > "$work/MemoMenu.h"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers -I"$work" \
  -framework Foundation -framework CoreFoundation Controllers/CSMessageActionContext.m \
  Controllers/CSMessageNativeActionAdapter.m Controllers/CSCalendarMemoRecognition.m Tests/CalendarMemoMenuTests.m -o "$work/tests"
"$work/tests"
