#import "CSTimeMachineTimeline.h"

@implementation CSTimeMachineTimeline {
    NSMutableSet<NSNumber *> *_serverIDs, *_localIDs;
    NSMutableSet<NSDate *> *_active;
    NSTimeInterval _now;
}
- (instancetype)initWithDate:(NSDate *)now zone:(NSTimeZone *)zone {
    if ((self = [super init])) {
        _calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        _calendar.timeZone = zone;
        _now = now.timeIntervalSince1970;
        _today = [_calendar startOfDayForDate:now];
        _monthStart = [_calendar dateFromComponents:[_calendar components:NSCalendarUnitYear | NSCalendarUnitMonth fromDate:now]];
        _serverIDs = [NSMutableSet new];
        _localIDs = [NSMutableSet new];
        _active = [NSMutableSet new];
    }
    return self;
}
- (NSInteger)daysSince:(NSDate *)date {
    return [_calendar components:NSCalendarUnitDay fromDate:[_calendar startOfDayForDate:date] toDate:_today options:0].day;
}
- (void)addRecord:(CSMessageStatisticsRecord *)record {
    if (record.timestamp <= 0 || record.timestamp > _now) return;
    if ((record.serverID && [_serverIDs containsObject:@(record.serverID)]) ||
        (record.localID && [_localIDs containsObject:@(record.localID)])) return;
    if (record.serverID) [_serverIDs addObject:@(record.serverID)];
    if (record.localID) [_localIDs addObject:@(record.localID)];
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:record.timestamp];
    if ([date compare:_monthStart] != NSOrderedAscending) ++_monthCount;
    [_active addObject:[_calendar startOfDayForDate:date]];
}
// If today is still quiet, yesterday's streak remains active until midnight.
- (NSDate *)firstGap {
    NSDate *day = _today;
    do {
        day = [_calendar dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:day options:0];
    } while ([_active containsObject:day]);
    return day;
}
- (NSUInteger)streak {
    return [self daysSince:self.firstGap] - ([_active containsObject:_today] ? 0 : 1);
}
- (BOOL)streakThroughYesterday {
    return ![_active containsObject:_today] && [_active containsObject:
        [_calendar dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:_today options:0]];
}
- (BOOL)needsEarlierDaysThan:(NSDate *)start {
    return [self.firstGap compare:start] == NSOrderedAscending;
}
// The native reader visits years newest first and preserves send order within a day.
- (NSArray<NSArray<NSDictionary *> *> *)memorySections:(NSArray<NSDictionary *> *)items {
    NSMutableArray *sections = [NSMutableArray array];
    NSInteger previousYear = NSNotFound;
    for (NSDictionary *item in items) {
        NSInteger year = [_calendar component:NSCalendarUnitYear fromDate:item[@"date"]];
        if (year != previousYear) {
            [sections addObject:[NSMutableArray array]];
            previousYear = year;
        }
        [sections.lastObject addObject:item];
    }
    return sections.copy;
}

- (NSArray<NSDate *> *)anniversaries {
    NSDateComponents *components = [_calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:_today];
    NSMutableArray *days = [NSMutableArray array];
    for (--components.year; components.year >= 2011; --components.year) {
        if (![components isValidDateInCalendar:_calendar]) continue; // Never normalize Feb 29 to March 1.
        [days addObject:[_calendar dateFromComponents:components]];
    }
    return days;
}
@end
