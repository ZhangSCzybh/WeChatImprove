#import "CSCalendarMemoStore.h"
#import "CSCalendarMemoSchema.h"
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
    ++epoch; account=@"damaged";
    [defaults setObject:@"bad" forKey:CSCalendarMemoOwnerKey(account)];
    Check(![TestMemoStore currentStore] && [[defaults objectForKey:CSCalendarMemoOwnerKey(account)] isEqual:@"bad"],@"do not replace unreadable data");
    [NSNotificationCenter.defaultCenter removeObserver:observer];
    [defaults removePersistentDomainForName:suite];
    printf("Calendar memo store: %lu checks passed\n",(unsigned long)checks);
} return 0; }
