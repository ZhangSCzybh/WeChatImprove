#!/bin/bash
set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd -P)"
controllers="$project_dir/Controllers"
for input in CSListCornerNativeCells.h CSListCornerNativeCells.m; do
    if [[ ! -f "$controllers/$input" ]]; then
        printf 'Missing production input %s/%s. The 8.0.81 cell regressions require the real core.\n' "$controllers" "$input" >&2
        exit 2
    fi
done

build_dir="$(mktemp -d "${TMPDIR:-/tmp}/list-corner-native-cells.XXXXXX")"
trap 'rm -rf "$build_dir"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
    -framework Foundation -framework CoreText -framework CoreGraphics -framework QuartzCore \
    -I"$project_dir/Tests/ListCornerUIKit" -I"$controllers" \
    "$project_dir/Tests/ListCornerNativeCellTests.m" "$project_dir/Tests/ListCornerUIKit/ListCornerUIKit.m" \
    "$controllers/CSListCornerNativeCells.m" "$controllers/CSListCornerConfiguration.m" "$controllers/CSListCornerRenderer.m" \
    "$controllers/CSSessionTableSurface.m" -o "$build_dir/cell-tests"
"$build_dir/cell-tests"
