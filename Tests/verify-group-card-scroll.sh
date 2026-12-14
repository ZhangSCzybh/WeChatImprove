#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/wechat-group-card-scroll.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
python3 "$root/Tests/extract-group-search.py" "$tmp/SearchBodies.h"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
support="$sdk/System/iOSSupport"
xcrun --sdk macosx clang -target "$(uname -m)-apple-ios16.0-macabi" -isysroot "$sdk" \
  -isystem "$support/usr/include" -iframework "$support/System/Library/Frameworks" \
  -F"$support/System/Library/Frameworks" -L"$support/usr/lib" \
  -fobjc-arc -Wall -Werror -framework Foundation -framework CoreGraphics -framework UIKit \
  -I"$root/Controllers" -I"$tmp" "$root/Tests/GroupCardScrollTests.m" \
  "$root/Controllers/CSCloseFriendSignatures.m" -o "$tmp/replay"
"$tmp/replay"
