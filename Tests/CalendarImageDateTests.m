#import "CSCalendarImageDates.h"
#import "CSCalendarImagePreferences.h"
#include <assert.h>

static void CheckLunar(NSString *isoDate, NSString *zoneName, NSString *expected) {
    NSDate *date = [[NSISO8601DateFormatter new] dateFromString:isoDate];
    NSTimeZone *zone = [NSTimeZone timeZoneWithName:zoneName];
    assert(date && zone);
    NSString *title = CSCalendarImageLunarTitle(date, zone);
    if (![title isEqual:expected]) NSLog(@"%@ %@ expected %@, got %@", isoDate, zoneName, expected, title);
    assert([title isEqual:expected]);
}

static NSArray<NSDateComponents *> *CheckDates(NSString *isoDate, NSString *zoneName, NSString *title) {
    NSDate *today = [[NSISO8601DateFormatter new] dateFromString:isoDate];
    NSTimeZone *zone = [NSTimeZone timeZoneWithName:zoneName];
    assert(today && zone);
    NSArray<NSDateComponents *> *days = CSCalendarImageDates(today, zone);
    assert(days.count == 14);
    assert([CSCalendarImagePeriodTitle(days) isEqualToString:title]);
    for (NSUInteger index = 1; index < days.count; index++) {
        NSDateComponents *prior = days[index - 1], *current = days[index];
        assert(current.weekday == prior.weekday % 7 + 1);
        assert(current.day == (current.month == prior.month ? prior.day + 1 : 1));
    }
    return days;
}

int main(void) {
    @autoreleasepool {
        NSString *suite=NSUUID.UUID.UUIDString;
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        assert(!CSCalendarIsVisible(defaults) && ![defaults boolForKey:CSWeatherEnabledKey]);
        assert(CSWeatherShowAir(defaults) && CSWeatherRemind(defaults) && CSWeatherCount(defaults)==3);
        assert(!CSWeatherUsesEvents(defaults) && !CSWeatherCity(defaults).length && CSWeatherStyle(defaults)==0);
        CSCalendarSetSwitch(defaults,CSCalendarImageEnabledKey,YES);
        CSCalendarSetSwitch(defaults,CSCalendarEnabledKey,YES);
        CSCalendarSetSwitch(defaults,CSWeatherEnabledKey,YES);
        assert(![defaults boolForKey:CSCalendarEnabledKey] && [defaults boolForKey:CSWeatherEnabledKey]);
        CSCalendarSetSwitch(defaults,CSCalendarEnabledKey,YES);
        assert(CSCalendarIsVisible(defaults) && ![defaults boolForKey:CSWeatherEnabledKey]);
        [defaults setBool:YES forKey:CSWeatherEnabledKey];
        assert(!CSCalendarIsVisible(defaults));
        CSCalendarSetSwitch(defaults,CSWeatherEnabledKey,NO);
        assert(![defaults boolForKey:CSWeatherEnabledKey] && !CSCalendarIsVisible(defaults) && [defaults boolForKey:CSCalendarImageEnabledKey]);
        [defaults removePersistentDomainForName:suite];
        assert(CSCalendarTopGap(defaults,NO)==0 && CSCalendarTopGap(defaults,YES)==10);
        assert(CSCalendarBottomGap(defaults)==10 && CSCalendarTodayRGB(defaults)==0x08B366);
        [defaults setVolatileDomain:@{CSCalendarTopGapKey:@60,CSCalendarBottomGapKey:@0,CSCalendarTodayRGBKey:@0}
                            forName:NSArgumentDomain];
        assert(CSCalendarTopGap(defaults,NO)==60 && CSCalendarBottomGap(defaults)==0 && CSCalendarTodayRGB(defaults)==0);
        [defaults setVolatileDomain:@{CSCalendarTopGapKey:@-1,CSCalendarBottomGapKey:@61,CSCalendarTodayRGBKey:@0xffffff}
                            forName:NSArgumentDomain];
        assert(CSCalendarTopGap(defaults,NO)==0 && CSCalendarBottomGap(defaults)==10 && CSCalendarTodayRGB(defaults)==0xffffff);
        [defaults setVolatileDomain:@{CSCalendarTopGapKey:@YES,CSCalendarBottomGapKey:@2.5,CSCalendarTodayRGBKey:@0x1000000}
                            forName:NSArgumentDomain];
        assert(CSCalendarTopGap(defaults,YES)==10 && CSCalendarBottomGap(defaults)==10 && CSCalendarTodayRGB(defaults)==0x08B366);
        NSArray<NSDateComponents *> *days = CheckDates(@"2026-12-12T16:01:00Z", @"Asia/Shanghai", @"2026年12月");
        assert(days[0].day == 13 && days[0].weekday == 1 && days[13].day == 26);
        days = CheckDates(@"2026-12-29T23:59:00+08:00", @"Asia/Shanghai", @"12月29日 – 1月11日");
        assert(days[2].year == 2026 && days[3].year == 2027 && days[3].day == 1);
        days = CheckDates(@"2028-02-25T12:00:00+08:00", @"Asia/Shanghai", @"2月25日 – 3月9日");
        assert(days[4].day == 29 && days[5].day == 1);
        CheckDates(@"2026-03-05T12:00:00-05:00", @"America/New_York", @"2026年3月");
        CheckDates(@"2026-10-30T12:00:00-04:00", @"America/New_York", @"10月30日 – 11月12日");
        CheckLunar(@"2026-12-12T16:01:00Z", @"Asia/Shanghai", @"农历 冬月初五");
        CheckLunar(@"2025-07-24T15:59:59Z", @"Asia/Shanghai", @"农历 六月三十");
        CheckLunar(@"2025-07-24T16:00:00Z", @"Asia/Shanghai", @"农历 闰六月初一");
        CheckLunar(@"2026-02-16T15:59:59Z", @"Asia/Shanghai", @"农历 腊月廿九");
        CheckLunar(@"2026-02-16T16:00:00Z", @"Asia/Shanghai", @"农历 正月初一");
        CheckLunar(@"2026-02-16T16:00:00Z", @"America/New_York", @"农历 腊月廿九");
        CheckLunar(@"2026-02-17T05:00:00Z", @"America/New_York", @"农历 正月初一");
        puts("Calendar image dates passed");
    }
    return 0;
}
