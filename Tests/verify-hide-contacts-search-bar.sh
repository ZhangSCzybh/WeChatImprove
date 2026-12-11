#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-hide-contacts-search.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

python3 - "${1:-$project_dir/Hooks/HideContactsSearchBarHooks.xm}" "$test_dir" <<'PY'
import re
import sys
from pathlib import Path

source = Path(sys.argv[1]).read_text()
test_dir = Path(sys.argv[2])
navigation_mutation = re.search(
    r'\b(?:CSContactsKeepSearchButton|setSearchBtnAlpha|setSearchBarButtonShown|'
    r'setRightBarButtonItems?|checkAndUpdateMenuBarItemSearchState)\b|'
    r'\b(?:rightBarButtonItems?|searchBarButtonShown)\s*=(?!=)',
    source,
)
if navigation_mutation:
    sys.exit(f'Contacts search preference must leave native navigation alone: {navigation_mutation[0]}')
start = source.index('@interface ContactsViewController')
end = source.index('%group', start)
(test_dir / 'HideContactsSearchBarProduction.inc').write_text(source[start:end])

callbacks = {
    'initSearchBar': '[self nativeInitSearchBar];',
    'viewWillAppear': '[self nativeViewWillAppear:animated];',
    'onSearchBarTapAction': '[self nativeSearchTap:searchBar];',
    'SearchBarBecomeUnActive': '[self nativeSearchEnded];',
}
bodies = []
for selector, native in callbacks.items():
    match = re.search(r'^- \(void\)' + selector + r'\b[^\n]*\{\n.*?^}', source[end:], re.M | re.S)
    if not match or match[0].count('%orig;') != 1:
        sys.exit(f'Missing production callback: {selector}')
    bodies.append(match[0].replace('%orig;', native))
(test_dir / 'HideContactsSearchBarCallbacks.inc').write_text('\n\n'.join(bodies))
PY

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I"$test_dir" -I"$project_dir/Controllers" \
    "$project_dir/Tests/HideContactsSearchBarTests.m" -o "$test_dir/tests"
"$test_dir/tests"
