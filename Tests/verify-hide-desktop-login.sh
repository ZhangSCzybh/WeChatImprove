#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-hide-desktop-login.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

python3 - "$project_dir/Hooks/HideDesktopLoginHooks.xm" "$test_dir" <<'PY'
import re
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
out = Path(sys.argv[2])
start = source.index('static NSHashTable<NewMainFrameViewController *>')
end = source.index('static void CSDesktopLoginSettingsChanged(')
(out/'HideDesktopLoginProduction.inc').write_text(source[start:end])

hooks = source.split('%hook NewMainFrameViewController\n', 1)[1].split('%end', 1)[0]
originals = ('[self nativeAppear:animated]', '[self nativeHeightForRow:path]',
             '[self nativeDisplayCell:cell path:path]', '[self nativeSelectRow:path]')
remaining = iter(originals)
hooks, count = re.subn(r'%orig', lambda match: next(remaining), hooks)
assert count == len(originals)
(out/'HideDesktopLoginEntryPoints.inc').write_text(hooks)
PY

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I"$test_dir" -I"$project_dir/Controllers" \
    "$project_dir/Tests/HideDesktopLoginTests.m" -o "$test_dir/tests"
"$test_dir/tests"
