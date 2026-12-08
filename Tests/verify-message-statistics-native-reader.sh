#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-message-statistics-native-reader.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$project_dir/Tests/MessageUIKit" -I"$project_dir/Controllers" \
    "$project_dir/Tests/MessageStatisticsNativeReaderTests.m" \
    "$project_dir/Controllers/CSMessageStatisticsNativeReader.m" \
    "$project_dir/Controllers/CSMessageStatisticsPolicy.m" -o "$test_dir/tests"
"$test_dir/tests"
