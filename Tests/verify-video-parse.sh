#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-video-parse.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$project_dir/Controllers" \
    "$project_dir/Controllers/CSVideoParseDouyinAdapter.m" \
    "$project_dir/Controllers/CSVideoParseSocialAdapters.m" \
    "$project_dir/Controllers/CSVideoParseBilibiliAdapter.m" \
    "$project_dir/Controllers/CSVideoParseWeiboAdapter.m" \
    "$project_dir/Tests/VideoParseCoreTests.m" -o "$test_dir/wechat-video-parse-tests"
"$test_dir/wechat-video-parse-tests" "$@"
