#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-tabbar-settings.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
import re
import sys
from pathlib import Path

source = (Path(sys.argv[1]) / 'Controllers/CSTabBarStyleSettingsViewController.m').read_text()
methods = dict(re.findall(r'^(- \([^\n]+\n)(.*?^\})', source, flags=re.MULTILINE | re.DOTALL))
if any('viewWillAppear:' in signature for signature in methods):
    sys.exit('The settings controller changes table structure during viewWillAppear:')

selectors = [
    'viewDidLoad', 'viewDidAppear:', 'sectionAtIndex:', 'itemAtIndexPath:',
    'numberOfSectionsInTableView:', 'numberOfRowsInSection:',
    'cellForRowAtIndexPath:', 'didSelectRowAtIndexPath:',
    'titleForHeaderInSection:', 'titleForFooterInSection:', 'heightForRowAtIndexPath:',
]
selected = []
for selector in selectors:
    matches = [signature + body for signature, body in methods.items()
               if re.search(r'\b' + re.escape(selector) + ('' if selector.endswith(':') else r'\b'), signature)]
    if len(matches) != 1:
        sys.exit(f'Expected one production method starting with selector fragment {selector}')
    selected.extend(matches)
(Path(sys.argv[2]) / 'TabBarSettingsMethods.inc').write_text('\n\n'.join(selected) + '\n')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -I"$test_dir" "$project_dir/Tests/TabBarSettingsCrashTests.m" -o "$test_dir/tests"
"$test_dir/tests"
