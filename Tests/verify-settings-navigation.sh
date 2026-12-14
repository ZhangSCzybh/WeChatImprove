#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-settings-navigation.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -framework CoreGraphics \
    -I"$project_dir/Tests/SettingsNavigationUIKit" -I"$project_dir/Controllers" \
    "$project_dir/Controllers/CSSettingsNavigation.m" \
    "$project_dir/Controllers/CSSettingsTableViewController.m" \
    "$project_dir/Tests/SettingsNavigationTests.m" -o "$test_dir/tests"
"$test_dir/tests"
