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
# Exercise production startup and the native page Logos hooks.
for unit in hooks startup; do
    input="$project_dir/Hooks/CSListCornerNativePages.xm"
    if [[ "$unit" == startup ]]; then input="$project_dir/Hooks/ListCornerRadiusHooks.xm"; fi
    perl "$logos_path" "$input" > "$test_dir/$unit.mm"
    python3 - "$test_dir/$unit.mm" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]);lines=p.read_text().splitlines(True)
removed=[line for line in lines if line.startswith('__asm__(".linker_option') and 'CydiaSubstrate' in line]
assert len(removed)==(1 if p.stem == "hooks" else 0)
p.write_text(''.join(line for line in lines if line not in removed))
PY
done
# Preserve observable binding and reset counts while calling the production cell core.
xcrun --sdk macosx clang -fobjc-arc -fblocks -I"$project_dir/Tests/ListCornerUIKit" -I"$project_dir/Controllers" \
    -DCSListCornerNativeSupportsHost=CSNativeListTestCoreGate -DCSListCornerNativeBindCell=CSNativeListTestCoreBind \
    -DCSListCornerNativeFinishCell=CSNativeListTestCoreFinish -DCSListCornerNativeRepairCell=CSNativeListTestCoreRepair \
    -DCSListCornerNativeResetCell=CSNativeListTestCoreReset -c "$project_dir/Controllers/CSListCornerNativeCells.m" -o "$test_dir/cell-core.o"
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter -Wno-incomplete-implementation \
    -framework Foundation -framework QuartzCore -framework CoreGraphics -framework CoreText -lc++ -Wl,-dead_strip \
    -I"$project_dir/Tests/ListCornerHookInstallFixture" -I"$project_dir/Tests/ListCornerUIKit" -I"$project_dir/Controllers" \
    "$test_dir/startup.mm" "$test_dir/hooks.mm" "$test_dir/cell-core.o" "$project_dir/Tests/ListCornerNativePageTests.mm" \
    "$project_dir/Tests/ListCornerUIKit/ListCornerUIKit.m" "$project_dir/Controllers/CSListCornerNativePages.m" \
    "$project_dir/Controllers/CSListCornerPageContext.m" "$project_dir/Controllers/CSListCornerContactsAdapter.m" \
    "$project_dir/Controllers/CSListCornerRenderer.m" "$project_dir/Controllers/CSSessionTableSurface.m" \
    "$project_dir/Controllers/CSListCornerConfiguration.m" "$project_dir/Controllers/CSListCornerSectionPolicy.m" \
    "$project_dir/Controllers/CSGroupIndexScope.m" -o "$test_dir/pages"
"$test_dir/pages"
"$test_dir/pages" unsupported
