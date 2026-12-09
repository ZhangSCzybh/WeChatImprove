#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-session-presentation.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
hooks = (root/'Hooks/SessionGroupHooks.xm').read_text()
def layout_hook(cls, selector, function):
    chunk = hooks.split('%hook '+cls+'\n', 1)[1].split('%end', 1)[0]
    brace = chunk.index('{', chunk.index('- (void)'+selector+' {'))
    depth = 1
    end = brace+1
    while depth:
        depth += (chunk[end]=='{') - (chunk[end]=='}')
        end += 1
    body = chunk[brace+1:end-1]
    assert body.count('%orig;')==1
    receiver = 'UITableViewCell' if cls=='UITableViewCell' else 'UIView'
    return f'static void {function}({receiver} *self,void (^original)(void)) {{'+body.replace('%orig;', 'original();')+'}'
(out/'FoldedItemLayoutHook.h').write_text('\n'.join([
    layout_hook('MainFrameItemView','layoutSubviews','HookMainFrameItemLayout'),
    layout_hook('UITableViewCell','layoutSubviews','HookSessionCellLayout'),
    layout_hook('UITableViewCell','prepareForReuse','HookSessionCellReuse'),
])+'\n')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
  -framework Foundation -framework CoreText -framework CoreGraphics -framework QuartzCore \
  -I"$test_dir" -I"$project_dir/Controllers" -I"$project_dir/Tests/ListCornerUIKit" \
  "$project_dir/Tests/ListCornerUIKit/ListCornerUIKit.m" "$project_dir/Controllers/CSSessionTableSurface.m" \
  "$project_dir/Controllers/CSGroupProjection.m" "$project_dir/Controllers/WESessionTabItem.m" \
  "$project_dir/Controllers/CSCloseFriendPolicy.m" "$project_dir/Tests/CloseFriendSessionPresentationTests.m" \
  -o "$test_dir/presentation-tests"
"$test_dir/presentation-tests"

if [[ "${1:-}" == "--ios" ]]; then
    sdk=$(xcrun --sdk iphoneos --show-sdk-path)
    for arch in arm64 arm64e; do
        for unit in CSSessionTableSurface CSCloseFriendSessionPresentation CSGroupListAdapter CSListCornerPageContext; do
            xcrun --sdk iphoneos clang -target "$arch-apple-ios15.0" -isysroot "$sdk" -fobjc-arc -fblocks \
                -Wall -Wextra -Werror -Wno-unused-parameter -Wno-deprecated-declarations \
                -I"$project_dir/Controllers" -I"$project_dir/Headers" -I"$project_dir/Hooks" \
                -c "$project_dir/Controllers/$unit.m" -o "$test_dir/$unit.$arch.o"
        done
    done
    echo 'Session surface iOS: 4 production units compiled for arm64 and arm64e'
fi
