#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-message-statistics-summary.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$project_dir/Controllers" \
    "$project_dir/Tests/MessageStatisticsSummaryTests.m" \
    "$project_dir/Controllers/CSMessageStatisticsPolicy.m" \
    "$project_dir/Controllers/CSMessageStatisticsSummary.m" \
    "$project_dir/Controllers/CSMessageStatisticsTranscript.m" -o "$test_dir/tests"
"$test_dir/tests"
