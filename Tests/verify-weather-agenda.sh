#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-weather-agenda.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Use the production date helpers without initializing any account or storage.
{
  echo '#import "CSCalendarMemoStore.h"'
  echo '#import "CSCalendarMemoSchema.h"'
  sed -n '/^static NSCalendar \*MemoCalendar(/,/^static BOOL MemoFailure(/{ /^static BOOL MemoFailure(/!p; }' Controllers/CSCalendarMemoStore.m
} > "$work/date.m"
xcrun --sdk macosx clang -fobjc-arc -Wall -Wextra -Werror -framework Foundation -IControllers \
  Controllers/CSWeatherAgenda.m "$work/date.m" Tests/WeatherAgendaTests.m -o "$work/tests"
"$work/tests"
