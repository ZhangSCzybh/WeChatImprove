#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/time-blind-samples.XXXXXX")
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter -IControllers \
    -framework Foundation Controllers/CSMessageStatisticsPolicy.m Controllers/CSTimeBlindSamples.m \
    Tests/TimeBlindSamplesTests.m -o "$work/test"
"$work/test"
