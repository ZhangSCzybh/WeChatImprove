#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-moments-navigation.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
source_file="${CS_MOMENTS_NAVIGATION_SOURCE:-$project_dir/Controllers/CSMomentsLayoutRuntime.m}"
sed -n '/^id CSCloseFriendRead(/,/^}/p' "$project_dir/Controllers/CSCloseFriendBridge.m" > "$test_dir/Read.h"
sed -n -e '/^static BOOL TimelineNavigationReady;/p' \
       -e '/^static BOOL Matches(/,/^}/p' -e '/^static id Read(/,/^}/p' \
       -e '/^static BOOL Call1(/,/^}/p' -e '/^static BOOL RedirectTimelineNavigation(/,/^}/p' \
       "$source_file" >> "$test_dir/Read.h"
sed -n '/^- (void)setGlassNavigationActive:.*{/,/^}/p' "$source_file" > "$test_dir/Binding.h"
sed -n -e '/^static BOOL Install(/,/^}/p' -e '/^static void HookTimelineNavigation(/,/^}/p' \
       "$source_file" > "$test_dir/Hooks.h"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
  -framework Foundation -framework CoreGraphics -I"$test_dir" -I"$project_dir/Controllers" \
  "$project_dir/Controllers/CSCloseFriendSignatures.m" \
  "$project_dir/Tests/MomentsNavigationTests.m" -o "$test_dir/tests"
"$test_dir/tests"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
xcrun --sdk macosx clang -target "$(uname -m)-apple-ios15.0-macabi" -isysroot "$sdk" \
  -iframework "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -F "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -fobjc-arc -Wall -Wextra -Werror -framework UIKit -framework Foundation -framework QuartzCore \
  -I"$project_dir/Controllers" "$project_dir/Controllers/CSMomentsGlassPresentation.m" \
  "$project_dir/Tests/MomentsGlassPresentationTests.m" -o "$test_dir/glass"
"$test_dir/glass"
