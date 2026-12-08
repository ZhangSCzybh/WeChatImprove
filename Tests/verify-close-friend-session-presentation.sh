#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-session-presentation.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
presentation = (root/'Controllers/CSCloseFriendSessionPresentation.m').read_text()
(out/'SessionPresentationBody.h').write_text('\n'.join(line for line in presentation.splitlines() if not line.startswith('#import')))
source = (root/'Hooks/SessionGroupHooks.xm').read_text().split('%hook MainFrameItemView\n', 1)[1].split('%end', 1)[0]
start = source.index('- (void)layoutSubviews {')
brace = source.index('{', start)
depth = 0
for end in range(brace, len(source)):
    if source[end] == '{': depth += 1
    elif source[end] == '}':
        depth -= 1
        if not depth: break
body = source[brace+1:end].replace('%orig;', 'original();')
(out/'FoldedItemLayoutHook.h').write_text('static void HookMainFrameItemLayout(id self,void (^original)(void)) { (void)self; '+body+' }')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
  -framework Foundation -framework CoreText -framework CoreGraphics \
  -I"$test_dir" -I"$project_dir/Controllers" \
  "$project_dir/Controllers/CSGroupProjection.m" "$project_dir/Controllers/WESessionTabItem.m" \
  "$project_dir/Controllers/CSCloseFriendPolicy.m" "$project_dir/Tests/CloseFriendSessionPresentationTests.m" \
  -o "$test_dir/presentation-tests"
"$test_dir/presentation-tests"
