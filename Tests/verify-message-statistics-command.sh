#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-message-statistics-command.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir/Hooks/MessageStatisticsHooks.xm" "$test_dir/MessageStatisticsComposerHook.h" <<'PY'
from pathlib import Path
import sys

source, output = map(Path, sys.argv[1:])
code = source.read_text().split('%ctor {', 1)[0]
output.write_text('\n'.join(line for line in code.splitlines() if not line.startswith('#import')) + '\n')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I"$project_dir/Controllers" -I"$test_dir" \
    "$project_dir/Tests/MessageStatisticsCommandTests.m" \
    "$project_dir/Controllers/CSMessageStatisticsCommand.m" -o "$test_dir/tests"
"$test_dir/tests"
