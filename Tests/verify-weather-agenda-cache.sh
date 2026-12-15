#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/weather-agenda-cache.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Run the production cache with in-memory accounts and calendars, without UIKit or EventKit.
sed '/^#import /d' Controllers/CSWeatherAgendaCache.m > "$work/AgendaCache.inc"
{
  echo '#import "CSCalendarMemoStore.h"'
  echo '#import "CSCalendarMemoSchema.h"'
  sed -n '/^static NSCalendar \*MemoCalendar(/,/^static BOOL MemoFailure(/{ /^static BOOL MemoFailure(/!p; }' Controllers/CSCalendarMemoStore.m
} > "$work/date.m"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -IControllers -I"$work" \
  Controllers/CSWeatherAgenda.m "$work/date.m" Tests/WeatherAgendaCacheTests.m -o "$work/check"
"$work/check"
