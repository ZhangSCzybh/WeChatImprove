#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/wechat-journal.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
sdk="$(xcrun --sdk macosx --show-sdk-path)"
support="$sdk/System/iOSSupport"
sed -n '/^static NSCalendar \*MemoCalendar(/,/^static BOOL MemoFailure(/{ /^static BOOL MemoFailure(/!p; }' Controllers/CSCalendarMemoStore.m > "$tmp/MemoDates.h"
xcrun --sdk macosx clang -target "$(uname -m)-apple-ios16.0-macabi" -isysroot "$sdk" \
    -isystem "$support/usr/include" -iframework "$support/System/Library/Frameworks" \
    -F"$support/usr/lib" -L"$support/usr/lib" \
    -fobjc-arc -fblocks -Wall -Werror -Wno-deprecated-declarations -framework Foundation -framework CoreGraphics -framework UIKit \
    -framework QuartzCore -framework PhotosUI -framework UniformTypeIdentifiers -IControllers -I"$tmp" \
    Controllers/CSTimeJournalStore.m Controllers/CSTimeJournalMenu.m Controllers/CSCalendarMemoRecognition.m Controllers/CSBackupMutation.m \
    Controllers/CSMessageActionContext.m Controllers/CSMessageNativeActionAdapter.m \
    Controllers/CSCalendarProfile.m Controllers/CSTimeDesign.m Tests/TimeAvatarStub.m Tests/TimeJournalTests.m -o "$tmp/test"
"$tmp/test"
