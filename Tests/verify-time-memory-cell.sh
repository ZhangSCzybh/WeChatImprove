#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/wechat-memories-ui.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
sed -n '/^@interface CSTimeMemoryCell /,/^@interface CSTimeMemories /{ /^@interface CSTimeMemories /!p; }' Controllers/CSTimeMachineView.m > "$tmp/MemoryCell.inc"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
support="$sdk/System/iOSSupport"
xcrun --sdk macosx clang -target "$(uname -m)-apple-ios16.0-macabi" -isysroot "$sdk" \
    -isystem "$support/usr/include" -iframework "$support/System/Library/Frameworks" \
    -F"$support/System/Library/Frameworks" -L"$support/usr/lib" \
    -fobjc-arc -Wall -Werror -framework Foundation -framework CoreGraphics -framework UIKit \
    -framework QuartzCore -IControllers -I"$tmp" -include CSTimeDesign.h Controllers/CSTimeDesign.m Tests/TimeAvatarStub.m Tests/TimeMemoryCellTests.m -o "$tmp/replay"
"$tmp/replay"
