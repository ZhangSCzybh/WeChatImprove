#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-conversation-report.XXXXXX")"
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -IControllers Tests/TimeConversationReportTests.m \
    Controllers/CSTimeConversationReport.m Controllers/CSMessageStatisticsPolicy.m -o "$work/report"
"$work/report"
