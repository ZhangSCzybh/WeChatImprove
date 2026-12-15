#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-weather-conditions.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Run the production state machine on macOS with private, offline location and weather doubles.
sed '/^#import /d' Controllers/CSWeatherConditions.m > "$work/Conditions.inc"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -IControllers -I"$work" Tests/WeatherConditionsTests.m -o "$work/check"
"$work/check"
