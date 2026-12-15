#import "CSTimeRefreshPolicy.h"
#include <stdatomic.h>
static NSString *const EKEventStoreChangedNotification=@"EKChanged";
static BOOL shown=YES, authorized=YES, suspended;
static NSUInteger epoch=1;
static atomic_int reads;
static BOOL CSBackupIsReady(void){return YES;}
static BOOL CSBackupAccountIsSuspended(void){return suspended;}
static NSUInteger CSBackupAccountEpoch(void){return epoch;}
static NSDictionary *CSCalendarDayEntries(NSDate *date,NSUInteger days,NSArray *events) {
    return @{@"day":[events arrayByAddingObject:@{@"holiday":@YES,@"title":@"festival"}]};
}
#import "cache.inc"
@interface Access : NSObject @end
@implementation Access
+ (BOOL)showCalendarEvents{return shown;}
+ (BOOL)canReadEvents{return authorized;}
+ (NSArray *)eventsFrom:(NSDate *)date days:(NSUInteger)days details:(BOOL)details {
    assert(!NSThread.isMainThread && (days==1)==details);
    reads++;
    return @[@{@"title":@"private",@"notes":@"private"}];
}
#import "loader.inc"
@end
static void waitFor(BOOL (^done)(void)) {
    NSDate *stop=[NSDate dateWithTimeIntervalSinceNow:3];
    while (!done() && stop.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
    assert(done());
}
static NSDictionary *load(NSDate *date,NSUInteger days) {
    __block NSDictionary *answer;
    [Access loadCalendarFrom:date days:days completion:^(NSDictionary *entries){answer=entries;}];
    waitFor(^BOOL{return answer!=nil;});
    return answer;
}
int main(void) {@autoreleasepool{
    NSDate *today=NSDate.date;
    __block NSUInteger replies=0;
    for (int i=0;i<100;i++) [Access loadCalendarFrom:today days:14 completion:^(NSDictionary *entries) {
        assert(NSThread.isMainThread && [entries[@"day"] count]==2 && ![entries.description containsString:@"private"]);
        replies++;
    }];
    waitFor(^BOOL{return replies==100;});
    assert(reads==1);
    for(int i=0;i<100;i++) assert([load(today,14)[@"day"] count]==2);
    assert(reads==1);
    FortnightRequest.updated=[NSDate dateWithTimeIntervalSinceNow:-CSTimeSummaryTTL-1];
    load(today,14);assert(reads==2);
    [NSNotificationCenter.defaultCenter postNotificationName:EKEventStoreChangedNotification object:nil];
    load(today,14);assert(reads==3);
    authorized=NO;assert([load(today,14)[@"day"] count]==1 && reads==3);
    authorized=YES;load(today,14);assert(reads==4);
    shown=NO;assert([load(today,14)[@"day"] count]==1 && reads==4);
    shown=YES;load(today,14);assert(reads==5);
    epoch++;load(today,14);assert(reads==6);
    load([today dateByAddingTimeInterval:90000],14);assert(reads==7);
    __block NSDictionary *stale;
    [Access loadCalendarFrom:today days:14 completion:^(NSDictionary *entries){stale=entries;}];
    epoch++;
    waitFor(^BOOL{return stale!=nil;});assert(!stale.count && reads==8);
    suspended=YES;assert(!load(today,14).count && reads==8);suspended=NO;
    for(int i=0;i<2;i++) assert([load(today,1).description containsString:@"private"]);
    assert(reads==10);
    puts("PASS calendar: 100 requests coalesced, 100 warm hits, marker-only caching, expiry, EventKit, permission, setting, day, account and live details");
}return 0;}
