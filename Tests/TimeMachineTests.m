#import "CSTimeMachineConfig.h"
#import "CSTimeMachineTimeline.h"

static NSDate *Date(NSCalendar *calendar, NSInteger y, NSInteger m, NSInteger d) {
    return [calendar dateWithEra:1 year:y month:m day:d hour:12 minute:0 second:0 nanosecond:0];
}
static CSMessageStatisticsRecord *Message(NSDate *time, NSUInteger local, NSUInteger server) {
    return [[CSMessageStatisticsRecord alloc] initWithSenderID:@"peer" timestamp:(int64_t)time.timeIntervalSince1970
        localID:local serverID:server category:CSMessageStatisticsCategoryText];
}
int main(void) {
    @autoreleasepool {
        NSDictionary *config = @{@"account":@"local", @"conversation":@"friend", @"start":@"2024-02-29",
                                 @"caption":@"春天", @"memory":@YES, @"previewText":@NO};
        NSCAssert(CSTimeMachineConfigValid(config), @"valid settings");
        NSCAssert(!CSTimeMachineShows(nil,@"previewText") && CSTimeMachineShows(nil,@"first"), @"private preview default");
        for (NSDictionary *invalid in @[@{@"start":@"2025-02-29"}, @{@"previewText":@1}, @{@"body":@"private"},
                                      @{@"account":@""}, @{@"conversation":@"newline\n"}]) {
            NSMutableDictionary *candidate = config.mutableCopy;
            [candidate addEntriesFromDictionary:invalid];
            NSCAssert(!CSTimeMachineConfigValid(candidate), @"reject %@", invalid.allKeys);
        }
        NSCalendar *cal = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        cal.timeZone = [NSTimeZone timeZoneWithName:@"America/New_York"];
        NSDate *now = Date(cal,2024,3,2);
        CSTimeMachineTimeline *timeline = [[CSTimeMachineTimeline alloc] initWithDate:now zone:cal.timeZone];
        NSCAssert(!timeline.streak && !timeline.monthCount && !timeline.streakThroughYesterday, @"empty");
        NSDate *yesterday = Date(cal,2024,3,1);
        [timeline addRecord:Message(yesterday,1,11)];
        [timeline addRecord:Message(yesterday,2,11)];
        [timeline addRecord:Message(yesterday,1,0)];
        [timeline addRecord:Message(yesterday,3,0)];
        [timeline addRecord:Message(Date(cal,2024,3,3),4,12)];
        NSCAssert(timeline.streak==1 && timeline.monthCount==2 && [timeline needsEarlierDaysThan:timeline.monthStart], @"dedup, future, previous window");
        [timeline addRecord:Message(Date(cal,2024,2,29),5,12)];
        [timeline addRecord:Message(Date(cal,2024,2,27),6,13)];
        NSCAssert(timeline.streak==2 && timeline.monthCount==2 && timeline.streakThroughYesterday, @"streak through yesterday across months");
        [timeline addRecord:Message(now,7,14)];
        NSCAssert(timeline.streak==3 && timeline.monthCount==3 && [timeline daysSince:now]==0 && !timeline.streakThroughYesterday, @"include today");
        NSCAssert(![timeline needsEarlierDaysThan:Date(cal,2024,2,26)], @"stop at gap");
        timeline = [[CSTimeMachineTimeline alloc] initWithDate:Date(cal,2024,2,29) zone:cal.timeZone];
        NSCAssert(timeline.anniversaries.count==3 && [cal component:NSCalendarUnitYear fromDate:timeline.anniversaries.firstObject]==2020, @"leap years only");
        timeline = [[CSTimeMachineTimeline alloc] initWithDate:Date(cal,2024,3,11) zone:cal.timeZone];
        NSCAssert([timeline daysSince:Date(cal,2024,3,9)]==2, @"DST day boundaries");
        NSDictionary *first = @{@"date":Date(cal,2023,3,11),@"body":@"一条回忆"};
        NSDictionary *second = @{@"date":Date(cal,2023,3,11),@"body":@"下一条回忆"};
        NSDictionary *older = @{@"date":Date(cal,2021,3,11),@"body":@"早年消息"};
        NSArray *sections = [timeline memorySections:@[first,second,older]];
        NSCAssert(([sections isEqual:@[@[first,second],@[older]]]), @"group by year without reordering same-day messages");
        NSCAssert(![timeline memorySections:@[]].count && ![timeline memorySections:nil].count, @"no messages or unavailable");
        puts("PASS time machine config, deduplication, streak, previous years and DST");
    }
    return 0;
}
