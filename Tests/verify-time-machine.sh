#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
testDir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-time-machine.XXXXXX")"
trap 'rm -rf "$testDir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -IControllers Tests/TimeMachineTests.m Controllers/CSTimeMachineTimeline.m \
    Controllers/CSMessageStatisticsPolicy.m -o "$testDir/tests"
"$testDir/tests"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -IControllers -ITests/MessageUIKit Tests/TimeMachineSessionTests.m \
    Controllers/CSTimeMachineSession.m Controllers/CSTimeMachineTimeline.m Controllers/CSCloseFriendPolicy.m \
    Controllers/CSMessageStatisticsPolicy.m -o "$testDir/session"
"$testDir/session"
