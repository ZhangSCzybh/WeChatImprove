#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/wechat-statistics-incoming.XXXXXX")
trap 'rm -rf "$test_dir"' EXIT
mkdir "$test_dir/UIKit"
cat > "$test_dir/UIKit/UIKit.h" <<'EOF'
#import <Foundation/Foundation.h>
typedef NS_ENUM(NSInteger, UIApplicationState) { UIApplicationStateActive, UIApplicationStateInactive, UIApplicationStateBackground };
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property(nonatomic) UIApplicationState applicationState;
@property(nonatomic) BOOL protectedDataAvailable;
@end
@class UIViewController;
EOF
python3 - "$test_dir" <<'PY'
from pathlib import Path
import sys

source = Path('Controllers/CSMessageNativeActionAdapter.m').read_text()
Path(sys.argv[1], 'NativeGetters.m').write_text(source.split('@interface NSObject (CSNativeAppPath)', 1)[0])
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers -I"$test_dir" \
    -framework Foundation Controllers/CSMessageStatisticsIncoming.m Controllers/CSMessageStatisticsCommand.m \
    "$test_dir/NativeGetters.m" Tests/MessageStatisticsIncomingTests.m -o "$test_dir/tests"
"$test_dir/tests"
