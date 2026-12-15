#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/time-original.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
# Exercise real ABI validation, lookup, routing and highlighting against offline fixtures.
sed -n '/^static const char \*CSNativeType(/,/^BOOL CSMessageNativeSet(/{ /^BOOL CSMessageNativeSet(/!p; }' Controllers/CSMessageNativeActionAdapter.m > "$work/Native.inc"
sed -n '/^static NSString \*const CSOriginalMissing/,$p' Controllers/CSTimeMachineOriginal.m > "$work/Original.inc"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Werror -framework Foundation -framework CoreGraphics \
    -I"$work" -ITests/MessageUIKit -IControllers Tests/MessageUIKit/MessageUIKit.m Controllers/CSChatNativeBridge.m \
    Tests/TimeOriginalTests.m -o "$work/check"
"$work/check"
