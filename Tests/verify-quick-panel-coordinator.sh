#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-quick-panel-coordinator.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "${1:-$project_dir/Controllers/CSQuickPanelCoordinator.m}" "$test_dir" <<'PY'
from pathlib import Path
import sys
path,output=map(Path,sys.argv[1:])
source=path.read_text()
# Adapt the pre-layering selector for a control run while retaining its mount
# and dismissal implementations.
if 'fromHomeBar:' not in source:
    source=source.replace('showFromController:source preview:NO];','showFromController:source preview:NO fromHomeBar:!self.chat];')
    source=source.replace('showFromController:(UIViewController *)source preview:(BOOL)preview',
        'showFromController:(UIViewController *)source preview:(BOOL)preview fromHomeBar:(BOOL)fromHomeBar')

def span(start,end):
    position=source.index(start)
    return source[position:source.index(end,position)]

coordinator=span('static char CSQuickPanelHomeBindingKey','@class CSQuickPanelGestureBinding;')
coordinator+=span('@interface CSQuickPanelGestureBinding : NSObject','@implementation CSQuickPanelOverlayViewController')
(output/'QuickPanelCoordinatorProduction.h').write_text(coordinator)
(output/'QuickPanelOverlayProduction.h').write_text(
    span('@interface CSQuickPanelOverlayViewController :','@interface CSQuickPanelCoordinator ()')
    +span('@implementation CSQuickPanelOverlayViewController','@implementation CSQuickPanelCoordinator'))
presentation=span('+ (CSQuickPanelCoordinator *)shared {','+ (void)install {')
show=source[source.index('- (void)showFromController:(UIViewController *)source preview:(BOOL)preview fromHomeBar:(BOOL)fromHomeBar {'):]
show=show[:show.index('\n@end')].replace('- (void)showFromController:', '- (void)exerciseShowFromController:',1)
(output/'QuickPanelPresentationProduction.h').write_text(presentation+'\n'+show+'\n')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter -Wno-unused-variable \
  -framework Foundation -framework CoreGraphics -I"$project_dir/Controllers" -I"$test_dir" \
  "$project_dir/Tests/QuickPanelCoordinatorTests.m" -o "$test_dir/tests"
"$test_dir/tests"
