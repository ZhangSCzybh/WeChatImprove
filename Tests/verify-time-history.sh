#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-history.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
sdk="$(xcrun --sdk macosx --show-sdk-path)"
support="$sdk/System/iOSSupport"
xcrun --sdk macosx clang -target "$(uname -m)-apple-ios16.0-macabi" -isysroot "$sdk" \
    -isystem "$support/usr/include" -iframework "$support/System/Library/Frameworks" \
    -F"$support/System/Library/Frameworks" -L"$support/usr/lib" \
    -fobjc-arc -fblocks -Wall -Werror -Wno-deprecated-declarations -framework Foundation -framework CoreGraphics -framework UIKit \
    -framework QuartzCore -IControllers Controllers/CSTimeDesign.m Tests/TimeAvatarStub.m Tests/TimeHistoryTests.m Controllers/CSTimeHistoryIndex.m \
    Controllers/CSTimeConversationReport.m Controllers/CSTimeBlindSamples.m \
    Controllers/CSTimeHistoryRead.m Controllers/CSTimeHistoryArt.m Controllers/CSTimeMachineSession.m \
    Controllers/CSTimeBook.m Controllers/CSCalendarProfile.m Controllers/CSBackupMutation.m \
    Controllers/CSTimeMachineTimeline.m Controllers/CSMessageStatisticsPolicy.m Controllers/CSCloseFriendPolicy.m -o "$work/check"
"$work/check" "$work"
