#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-header-hooks.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
logos_path="${THEOS:-$HOME/theos}/bin/logos.pl"
if [[ ! -f "$logos_path" ]]; then
    printf 'Missing the project Logos tool: %s\n' "$logos_path" >&2
    exit 2
fi
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'Hooks/ListCornerRadiusHooks.xm').read_text()
def declaration(text,start):
    begin=text.index('{',start);end=begin+1;depth=1
    while depth:
        if text[end]=='{': depth+=1
        elif text[end]=='}': depth-=1
        end+=1
    return text[start:end]
section=declaration(source,source.index('static UIView *CSListCornerSectionView('))
chunk=source.split('%hook NewMainFrameViewController\n',1)[1].split('%end',1)[0]
methods=[declaration(chunk,chunk.index(signature)) for signature in [
    '- (CGFloat)tableView:(id)arg1 heightForHeaderInSection:',
    '- (UIView *)tableView:(id)arg1 viewForHeaderInSection:']]
assert all(method.count('%orig')==1 for method in methods)
context=(root/'Controllers/CSListCornerPageContext.m').read_text()
ownership='\n'.join(declaration(context,context.index(signature)) for signature in [
    'static NSString *CSListCornerOwnerName(', 'static id CSListCornerObjectIvar(',
    'UITableView *CSListCornerOwnedTable(', 'BOOL CSListCornerOwnsTable('])
ctor=declaration(source,source.index('%ctor'))
prepare='CSListCornerPrepareSessionHeaderHooks();'
assert prepare in ctor and '%init;' in ctor, 'Production ctor must prepare the session header hooks'
assert ctor.index(prepare)<ctor.index('%init;'), 'Production startup hook order changed'
prefix='#import "Fixture.h"\n'+ownership+'\n'+section+'\n%hook NewMainFrameViewController\n'+'\n'.join(methods)+'\n%end\n'
(out/'fixed.xm').write_text(prefix+ctor+'\n')
# Negative control retains the exact same hooks and gate but reproduces the old
# installer without the compatibility preparation.
legacy=ctor.replace(prepare,'')
(out/'legacy.xm').write_text(prefix+legacy+'\n')
PY
for variant in legacy fixed; do
    perl "$logos_path" "$test_dir/$variant.xm" > "$test_dir/$variant.mm"
    python3 - "$test_dir/$variant.mm" <<'PY'
from pathlib import Path
import sys
path=Path(sys.argv[1]);source=path.read_text()
# This executable supplies the shim itself; omit only Logos' framework autolink.
line='__asm__(".linker_option \\"-framework\\", \\"CydiaSubstrate\\"");'
assert source.count(line)==1
path.write_text(source.replace(line,''))
PY
    xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
        -framework Foundation -framework CoreText -framework QuartzCore -framework CoreGraphics -lc++ \
        -I"$project_dir/Tests/ListCornerHookInstallFixture" -I"$project_dir/Tests/ListCornerUIKit" -I"$project_dir/Controllers" \
        "$test_dir/$variant.mm" "$project_dir/Tests/ListCornerHookInstallFixture/Fixture.mm" \
        "$project_dir/Tests/ListCornerUIKit/ListCornerUIKit.m" \
        "$project_dir/Controllers/CSListCornerConfiguration.m" "$project_dir/Controllers/CSListCornerSectionPolicy.m" \
        "$project_dir/Controllers/CSListCornerHookInstallation.m" -o "$test_dir/$variant"
done
set +e
"$test_dir/legacy" weak > "$test_dir/legacy.log" 2>&1
legacy_status=$?
set -e
if [[ "$legacy_status" -ne 1 ]] || ! rg -q 'FAIL: runtime-dispatched header returns the configured pinned/normal spacing' "$test_dir/legacy.log"; then
    cat "$test_dir/legacy.log"
    printf 'The legacy negative control did not reproduce inherited-hook rejection.\n' >&2
    exit 1
fi
printf 'Expected failure reproduced: legacy inherited hooks are rejected by the own-method-only shim.\n'
tail -n 1 "$test_dir/legacy.log"
for scenario in weak normal own idempotent; do
    "$test_dir/fixed" "$scenario"
done
