#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-quick-panel-coordinator.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
project,output=map(Path,sys.argv[1:])
source=(project/'Controllers/CSQuickPanelCoordinator.m').read_text()
spans=[('static char CSQuickPanelHomeBindingKey','@class CSQuickPanelGestureBinding;'),('@interface CSQuickPanelGestureBinding : NSObject','@implementation CSQuickPanelOverlayViewController')]
(output/'QuickPanelCoordinatorProduction.h').write_text('\n'.join(source[source.index(start):source.index(end)] for start,end in spans))
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter -Wno-unused-variable \
  -framework Foundation -framework CoreGraphics -I"$project_dir/Controllers" -I"$test_dir" \
  "$project_dir/Tests/QuickPanelCoordinatorTests.m" -o "$test_dir/tests"
"$test_dir/tests"
