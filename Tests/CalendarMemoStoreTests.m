#import "CSCalendarMemoStore.h"
#import "CSCalendarMemoSchema.h"
#import "CSCalendarMemoRecognition.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"

static NSString *account=@"owner_A";
static NSUInteger epoch=1, checks;
static BOOL suspended;
static NSUserDefaults *defaults;

BOOL CSBackupIsReady(void) { return YES; }
BOOL CSBackupAccountIsSuspended(void) { return suspended; }
NSUInteger CSBackupAccountEpoch(void) { return epoch; }
NSString *CSGroupCurrentAccountID(void) { return account; }
BOOL CSBackupPerformAtAccountEpoch(NSUInteger expected, void (^handoff)(void)) {
    if (expected!=epoch || suspended) return NO;
    handoff(); return YES;
}
@interface TestMemoStore : CSCalendarMemoStore @end
@implementation TestMemoStore
+ (NSUserDefaults *)storageDefaults { return defaults; }
@end

static void Check(BOOL ok, NSString *why) {
    if (!ok) { fprintf(stderr,"FAIL %s\n",why.UTF8String); exit(1); }
    ++checks;
}
int main(void) { @autoreleasepool {
    NSDate *sent=CSCalendarMemoDateFromKey(@"2026-12-21");
    NSArray *matches=CSCalendarMemoSuggestions(@"明天下午三点，在 2 号会议室过一下设计稿。",sent);
    Check([matches isEqual:@[@{@"date":@"2026-12-22",@"time":@"15:00"}]],@"relative to message");
    Check([CSCalendarMemoSuggestions(@"后天上午九点半或周五晚上8:30",sent) isEqual:
            @[@{@"date":@"2026-12-23",@"time":@"09:30"},@{@"date":@"2026-12-25",@"time":@"20:30"}]],@"two choices");
    Check([CSCalendarMemoSuggestions(@"下周一上午九点三十分",sent) isEqual:@[@{@"date":@"2026-12-28",@"time":@"09:30"}]],@"Chinese clock");
    Check([CSCalendarMemoSuggestions(@"明晚8点",sent) isEqual:@[@{@"date":@"2026-12-22",@"time":@"20:00"}]],@"compact evening");
    Check([CSCalendarMemoSuggestions(@"周日中午一点一刻",sent) isEqual:@[@{@"date":@"2026-12-27",@"time":@"13:15"}]],@"quarter hour");
    Check([CSCalendarMemoSuggestions(@"2028-02-29 16：35",sent) isEqual:@[@{@"date":@"2028-02-29",@"time":@"16:35"}]],@"leap date");
    Check([CSCalendarMemoSuggestions(@"12月20号之前",sent) isEqual:@[@{@"date":@"2026-12-20"}]],@"do not advance past dates");
    Check([CSCalendarMemoSuggestions(@"今天或后天",sent) isEqual:@[@{@"date":@"2026-12-21"},@{@"date":@"2026-12-23"}]],@"day choice");
    Check([CSCalendarMemoSuggestions(@"下午三点或四点",sent) isEqual:@[@{@"date":@"2026-12-21",@"time":@"15:00"},
          @{@"date":@"2026-12-21",@"time":@"16:00"}]],@"clock choices share period");
    Check([CSCalendarMemoSuggestions(@"半个小时后",sent) isEqual:@[@{@"date":@"2026-12-21",@"time":@"12:30"}]],@"relative minutes");
    Check([CSCalendarMemoSuggestions(@"13小时后",sent) isEqual:@[@{@"date":@"2026-12-22",@"time":@"01:00"}]],@"midnight rollover");
    Check([CSCalendarMemoSuggestions(@"三天后",sent) isEqual:@[@{@"date":@"2026-12-24"}]],@"relative days");
    Check([CSCalendarMemoSuggestions(@"明晚八点前",sent) isEqual:@[@{@"date":@"2026-12-22",@"time":@"20:00"}]],@"deadline");
    Check(!CSCalendarMemoSuggestions(@"2027-02-29",sent).count && !CSCalendarMemoSuggestions(@"25:72",sent).count,@"invalid values");
    Check(!CSCalendarMemoSuggestions(@"等我 3 小时再去 2 号会议室",sent).count,@"no artificial date");
    NSString *suite=[@"CalendarMemoStoreTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    __block NSUInteger notifications=0;
    id observer=[NSNotificationCenter.defaultCenter addObserverForName:CSCalendarMemosDidChangeNotification
        object:nil queue:nil usingBlock:^(__unused NSNotification *note){ ++notifications; }];
    NSString *day=@"2028-02-29", *moved=@"2029-03-01";
    Check([CSCalendarMemoDateKey(CSCalendarMemoDateFromKey(day)) isEqual:day],@"Gregorian leap day");
    Check(!CSCalendarMemoDateFromKey(@"2027-02-29")&&!CSCalendarMemoDateFromKey(@"2020-2-29"),@"invalid dates rejected");
    CSCalendarMemoStore *store=[TestMemoStore currentStore];
    Check(store.isCurrent && !store.count,@"new account");
    Check(![store saveMemoID:nil date:day content:@" " error:NULL],@"empty content");
    Check([store saveMemoID:nil date:day content:@" 提醒 " error:NULL],@"add first");
    NSString *first=[store memosForDate:day].firstObject[@"id"];
    Check([store saveMemoID:nil date:day content:@"会议" error:NULL] && store.count==2,@"add second");
    Check([store setCompleted:YES memoID:first error:NULL] && [store markerForDate:day]==1,@"partial");
    NSString *second=[store memosForDate:day].firstObject[@"id"];
    Check(![first isEqual:second] && [store setCompleted:YES memoID:second error:NULL] && [store markerForDate:day]==2,@"all done");
    Check([store saveMemoID:first date:moved content:@"调整日期" error:NULL] && [store markerForDate:moved]==2,@"move without clearing completion");
    Check([store setCompleted:NO memoID:first error:NULL] && [store markerForDate:moved]==1,@"reopen");
    Check([store deleteMemoID:second error:NULL] && [store markerForDate:day]==0 && notifications==7,@"delete clears marker and emits one event");
    suspended=YES;
    Check(!store.isCurrent && ![store memosForDate:nil].count && ![store deleteMemoID:first error:NULL],@"suspended owner");
    suspended=NO; ++epoch; account=@"owner_B";
    CSCalendarMemoStore *next=[TestMemoStore currentStore];
    Check(next.isCurrent && !next.count && ![next markerForDate:moved],@"separate owner");
    Check([next saveMemoID:nil date:day content:@"B" error:NULL] && ![store setCompleted:YES memoID:first error:NULL],@"stale handle");
    ++epoch; account=@"owner_A";
    CSCalendarMemoStore *again=[TestMemoStore currentStore];
    Check(!store.isCurrent && again.count==1 && [[again memosForDate:moved].firstObject[@"content"] isEqual:@"调整日期"],@"reopen owner data");
    Check([again deleteMemoID:first error:NULL] && ![defaults objectForKey:CSCalendarMemoOwnerKey(account)],@"delete final record");
    NSDictionary *source=@{@"sourceName":@"项目群",@"sourceSession":@"team@chatroom",@"sourceID":@"s:25",
                           @"sourceTimestamp":@(sent.timeIntervalSince1970), @"arbitrary":@1};
    Check([again saveMemoID:nil date:day content:@"讨论" time:@"13:45" source:source error:NULL],@"save imported text");
    NSDictionary *imported=[again memoForSource:source];
    Check([imported[@"time"] isEqual:@"13:45"] && [imported[@"sourceName"] isEqual:@"项目群"] && !imported[@"arbitrary"],@"allowed fields");
    Check([again setCompleted:YES memoID:imported[@"id"] error:NULL] &&
          [again saveMemoID:imported[@"id"] date:moved content:@"编辑" error:NULL] &&
          [[[again memoForSource:source] objectForKey:@"time"] isEqual:@"13:45"],@"edit preserves source and time");
    Check(![again memoForSource:@{@"sourceID":@"s:25",@"sourceSession":@"other"}],@"source is scoped to chat");
    Check(![again saveMemoID:nil date:day content:@"bad" time:@"24:00" source:nil error:NULL] &&
          ![again saveMemoID:nil date:day content:@"bad" time:@"01:60" source:nil error:NULL] &&
          ![again saveMemoID:nil date:day content:@"bad" time:nil source:@{@"sourceID":@"s:34"} error:NULL],@"malformed clock or partial origin");
    ++epoch;
    CSCalendarMemoStore *loaded=[TestMemoStore currentStore];
    Check(![again memoForSource:source] && [loaded memoForSource:source] && [loaded saveMemoID:imported[@"id"]
          date:day content:@"全天" time:nil source:nil error:NULL] && ![loaded memoForSource:source][@"time"],@"reopen and remove time");
    ++epoch; account=@"damaged";
    [defaults setObject:@"bad" forKey:CSCalendarMemoOwnerKey(account)];
    Check(![TestMemoStore currentStore] && [[defaults objectForKey:CSCalendarMemoOwnerKey(account)] isEqual:@"bad"],@"do not replace unreadable data");
    [NSNotificationCenter.defaultCenter removeObserver:observer];
    [defaults removePersistentDomainForName:suite];
    printf("Calendar memo store: %lu checks passed\n",(unsigned long)checks);
} return 0; }
