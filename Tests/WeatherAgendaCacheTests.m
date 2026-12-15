#import "CSWeatherAgendaCache.h"
#import "CSWeatherAgenda.h"
#import "CSCalendarImagePreferences.h"
#include <assert.h>
#include <stdatomic.h>

static NSString *const CSCalendarMemosDidChangeNotification=@"Memos";
static NSString *const EKEventStoreChangedNotification=@"EventKit";
static NSString *const UIApplicationSignificantTimeChangeNotification=@"Clock";
static NSString *account=@"A";
static NSString *memoTitle=@"first";
static NSUInteger epoch=1, memoQueries;
static atomic_int calendarQueries;
static BOOL mayRead=YES, suspended;
static BOOL CSBackupIsReady(void) { return YES; }
static BOOL CSBackupAccountIsSuspended(void) { return suspended; }
static NSUInteger CSBackupAccountEpoch(void) { return epoch; }
static NSString *CSGroupCurrentAccountID(void) { return account; }
extern NSString *CSCalendarMemoDateKey(NSDate *date);
@interface CSCalendarMemoStore : NSObject
@end
@implementation CSCalendarMemoStore
+ (instancetype)currentStore { return [self new]; }
- (NSArray *)memosForDate:(NSString *)dateKey {
    assert(NSThread.isMainThread);
    ++memoQueries;
    NSString *day=CSCalendarMemoDateKey(NSDate.date);
    NSMutableArray *values=[NSMutableArray array];
    for (NSUInteger i=0;i<35;i++) [values addObject:@{@"date":day,@"content":memoTitle}];
    return values;
}
@end
@interface CSWeatherAccess : NSObject
@end
@implementation CSWeatherAccess
+ (BOOL)canReadEvents { return mayRead; }
+ (NSArray *)eventsFrom:(NSDate *)now days:(NSUInteger)days details:(BOOL)details {
    assert(!NSThread.isMainThread && days==360 && !details);
    ++calendarQueries;
    return @[@{@"title":@"会议",@"start":now,@"end":[now dateByAddingTimeInterval:120]}];
}
@end
#import "AgendaCache.inc"

static CSWeatherAgendaCache *openSource(NSInteger source) {
    return [CSWeatherAgendaCache agendaForAccount:account source:source];
}
static void waitForAgenda(CSWeatherAgendaCache *entry) {
    NSDate *stop=[NSDate dateWithTimeIntervalSinceNow:3];
    while (entry.loading && stop.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(!entry.loading);
}
static void post(NSString *name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
}
int main(void) { @autoreleasepool {
    CSWeatherAgendaCache *combined=openSource(2);
    for (int i=0;i<50;i++) assert(openSource(2)==combined);
    waitForAgenda(combined);
    assert(memoQueries==1 && calendarQueries==1 && combined.nextCheck.timeIntervalSinceNow<=120);
    for (int i=0;i<50;i++) {
        NSUInteger limit=CSWeatherDetailCountOptions()[i%6].unsignedIntegerValue;
        NSArray *list=[openSource(2) itemsWithLimit:limit];
        assert(list.count==limit && [list[0][@"system"] boolValue]);
        assert([CSWeatherAgendaSnapshot(list,2)[@"items"] count]==2);
    }
    assert(memoQueries==1 && calendarQueries==1);
    // Foreground time notifications alone do not invalidate a valid scope.
    for (int i=0;i<100;i++) {
        post(UIApplicationSignificantTimeChangeNotification);
        post(@"CSBackupAccountChanged");
        assert(openSource(2)==combined && combined.items.count==30);
    }
    assert(memoQueries==1 && calendarQueries==1);
    combined.nextCheck=NSDate.distantPast;
    assert(openSource(2).loading && [combined itemsWithLimit:10].count==10);
    waitForAgenda(combined);
    assert(memoQueries==2 && calendarQueries==2);
    CSWeatherAgendaCache *memos=openSource(0),*events=openSource(1);
    waitForAgenda(memos); waitForAgenda(events);
    assert([memos itemsWithLimit:30].count==30 && [events itemsWithLimit:30].count==1);
    memoTitle=@"edited";
    NSUInteger reads=memoQueries;
    for (int i=0;i<20;i++) post(CSCalendarMemosDidChangeNotification);
    assert(combined.items.count && [memos.items[0][@"title"] isEqual:@"first"] && openSource(1)==events);
    assert(memoQueries==reads);
    memos=openSource(0);
    assert(memos.loading && [memos.items[0][@"title"] isEqual:@"first"]);
    waitForAgenda(memos);
    assert([memos.items[0][@"title"] isEqual:@"edited"] && memoQueries==reads+1);
    post(EKEventStoreChangedNotification);
    assert(events.items.count && events.dirty && openSource(0)==memos);
    combined=openSource(2);
    mayRead=NO;
    CSWeatherAgendaCache *restricted=openSource(2);
    waitForAgenda(restricted);
    assert(combined!=restricted && !restricted.items[0][@"system"]);
    assert([openSource(1).empty length]);
    mayRead=YES;
    combined=openSource(2);
    waitForAgenda(combined);
    assert([combined.items[0][@"system"] boolValue]);
    combined.scope=@[account,@(epoch),@"2020-01-01",NSTimeZone.localTimeZone.name,@YES];
    post(NSCalendarDayChangedNotification);
    assert(!combined.items && openSource(2)!=combined);
    memos.scope=@[account,@(epoch),CSCalendarMemoDateKey(NSDate.date),@"old-zone",@NO];
    post(NSSystemTimeZoneDidChangeNotification);
    assert(!memos.items);
    account=@"B"; memoTitle=@"B"; ++epoch;
    post(@"CSBackupAccountChanged");
    assert(![CSWeatherAgendaCache agendaForAccount:@"A" source:0]);
    CSWeatherAgendaCache *other=openSource(0);
    waitForAgenda(other);
    assert([other.items[0][@"title"] isEqual:@"B"]);
    ++epoch;
    assert(openSource(0)!=other);
    suspended=YES;
    assert(!openSource(0));
    puts("PASS agenda cache: 100 group openings, 100 foreground notifications, coalesced edits, expiry, authorization, day, zone and account changes");
    return 0;
} }
