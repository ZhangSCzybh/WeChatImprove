#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-message-statistics-policy.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$project_dir/Controllers" \
    "$project_dir/Tests/MessageStatisticsPolicyTests.m" \
    "$project_dir/Controllers/CSMessageStatisticsPolicy.m" -o "$test_dir/tests"
"$test_dir/tests"
