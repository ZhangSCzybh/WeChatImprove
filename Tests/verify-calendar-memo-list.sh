#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/calendar-memo-list.XXXXXX")"
trap 'rm -rf "$work"' EXIT
# Test the actual Foundation grouping function on synthetic dates, independently
# of the UI, the account reader and the app's defaults.
sed -n '/^static NSArray.*CSMemoSections(/,/^}/p' Controllers/CSCalendarMemoListViewController.m > "$work/sections.h"
cat > "$work/main.m" <<'TEST'
#import <Foundation/Foundation.h>
#import "sections.h"
int main(void) { @autoreleasepool {
    NSString *today = @"2026-12-31";
    NSDictionary *earlier = @{@"date":@"2026-10-31", @"completed":@YES, @"content":@"旧事项"};
    NSDictionary *yesterday = @{@"date":@"2026-12-30", @"completed":@NO, @"content":@"快递"};
    NSDictionary *one = @{@"date":today, @"completed":@NO, @"content":@"一号快递"};
    NSDictionary *two = @{@"date":today, @"completed":@NO, @"content":@"二号快递"};
    NSDictionary *done = @{@"date":today, @"completed":@YES, @"content":@"Coffee"};
    NSDictionary *tomorrow = @{@"date":@"2027-01-01", @"completed":@NO, @"content":@"计划"};
    NSDictionary *later = @{@"date":@"2028-02-29", @"completed":@NO, @"content":@"准备"};
    NSArray *records = @[earlier,yesterday,one,two,done,tomorrow,later];
    NSCAssert([CSMemoSections(records,today,0,nil) isEqual:(@[@[one,two,done],@[tomorrow],@[later],@[yesterday],@[earlier]])],@"date order");
    NSCAssert([CSMemoSections(records,today,1,@" 快递 ") isEqual:(@[@[one,two],@[yesterday]])],@"pending + text");
    NSCAssert([CSMemoSections(records,today,2,@"COFFEE") isEqual:@[@[done]]],@"completed + text");
    NSCAssert([CSMemoSections(records,today,2,@" ") isEqual:(@[@[done],@[earlier]])],@"all completed");
    NSCAssert(!CSMemoSections(records,today,1,@"Coffee").count,@"empty filter");
    NSCAssert(!CSMemoSections(@[],today,0,nil).count,@"empty data");
    puts("Calendar memo list: 6 checks passed");
} }
TEST
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation "$work/main.m" -o "$work/test"
"$work/test"
