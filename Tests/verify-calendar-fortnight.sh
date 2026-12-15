#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-fortnight.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Exercise the production coalescer and day loader with synthetic calendar access.
sed -n '/^static NSDictionary \*FortnightMarkers(/,/^static NSDictionary \*WeatherKeychainQuery(/{ /^static NSDictionary \*WeatherKeychainQuery(/!p; }' Controllers/CSWeatherAccess.m > "$work/cache.inc"
sed -n '/^+ (void)loadCalendarFrom:/,/^}/p' Controllers/CSWeatherAccess.m > "$work/loader.inc"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Werror -framework Foundation -IControllers -I"$work" \
    Tests/CalendarFortnightTests.m -o "$work/test"
"$work/test"
