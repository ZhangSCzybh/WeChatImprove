#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-hide-home-plus.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

python3 - "$project_dir/Hooks/HideHomePlusHooks.xm" "$test_dir" <<'PY'
import re
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
start = source.index('static BOOL CSHomePlusHidden;')
end = source.index('static void CSHomePlusSettingsChanged(')
needed_hooks = {
    'setRightBarButtonItems:animated:': r'CSHomePlusObserveItems\(items,\s*self\);[\s\S]*?%orig\(CSHomePlusFilteredItems\(',
    'setSearchBtnAlpha:animated:completion:': r'- \(void\)setSearchBtnAlpha:[^{]+\{\s*%orig;\s*CSHomePlusObserveSearchAlpha\(self,\s*alpha\);',
    'setDelegate:': r'%orig\(delegate\);[\s\S]*?CSHomePlusUpdateWrapper\(self\);',
    'hitTest:withEvent:': r'return CSHomePlusFilterHit\(self,\s*%orig\(point,\s*event\)\);',
}
for selector, pattern in needed_hooks.items():
    if not re.search(pattern, source[end:]):
        sys.exit(f'Missing production routing for {selector}')
(Path(sys.argv[2]) / 'HideHomePlusProduction.inc').write_text(source[start:end])
PY

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I"$test_dir" -I"$project_dir/Controllers" \
    "$project_dir/Tests/HideHomePlusTests.m" -o "$test_dir/tests"
"$test_dir/tests"
