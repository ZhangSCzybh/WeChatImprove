#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-video-weibo.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation \
    -I"$project_dir/Controllers" "$project_dir/Controllers/CSVideoParseWeiboAdapter.m" \
    "$project_dir/Tests/VideoParseWeiboAdapterTests.m" -o "$test_dir/tests"
"$test_dir/tests"
