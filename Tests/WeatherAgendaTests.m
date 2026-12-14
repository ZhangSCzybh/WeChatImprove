#import "CSWeatherAgenda.h"
#include <assert.h>

static NSDate *At(NSString *local) {
    NSString *timestamp = [local stringByAppendingString:@":00+08:00"];
    NSDate *date = [[NSISO8601DateFormatter new] dateFromString:timestamp];
    assert(date);
    return date;
}

static void TestMemos(NSDate *now) {
    // Same order as memosForDate:nil (date, completion, creation time).
    NSArray *memos = @[
        @{@"date":@"2026-12-30", @"content":@"已过期", @"completed":@NO},
        @{@"date":@"2026-12-31", @"content":@"  整理发票\n内容  ", @"completed":@NO},
        @{@"date":@"2026-12-31", @"content":@"已完成", @"completed":@YES},
        @{@"date":@"2027-01-01", @"content":@"元旦", @"completed":@NO},
        @{@"date":@"2027-01-03", @"content":@"回家", @"completed":@NO},
        @{@"date":@"2027-01-04", @"content":@"下一条", @"completed":@NO}
    ];
    NSArray *items = CSWeatherMemoItems(memos, now, 3);
    assert(items.count == 3);
    assert([items[0][@"title"] isEqual:@"整理发票"] && [items[0][@"time"] isEqual:@"今天 · 12月31日"]);
    assert([items[1][@"title"] isEqual:@"元旦"] && [items[1][@"short"] isEqual:@"明天"]);
    assert([items[2][@"title"] isEqual:@"回家"] && [items[2][@"time"] isEqual:@"1月3日 · 还有 3 天"]);
    assert(CSWeatherMemoItems(memos, now, 1).count == 1 && CSWeatherMemoItems(memos, now, 0).count == 0);
    // A memo comes before the holiday on that day. A same-name memo above occupies the holiday's single slot.
    NSArray *mixed = CSWeatherMemoItems(@[@{@"date":@"2027-01-01", @"content":@"探亲", @"completed":@NO}], now, 2);
    assert(mixed.count == 2 && [mixed[0][@"title"] isEqual:@"探亲"] && [mixed[1][@"title"] isEqual:@"元旦"]);
}

static void TestHolidays(void) {
    NSArray *items = CSWeatherMemoItems(@[], At(@"2026-12-13T16:00"), 3);
    assert(items.count == 3);
    assert([items[0][@"title"] isEqual:@"冬至"] && [items[0][@"time"] isEqual:@"12月22日 · 还有 9 天"]);
    assert([items[1][@"title"] isEqual:@"元旦"] && [items[1][@"time"] isEqual:@"1月1日 · 还有 19 天"]);
    assert([items[2][@"title"] isEqual:@"腊八节"] && [items[2][@"time"] hasPrefix:@"1月15日"]);
    items = CSWeatherMemoItems(@[], At(@"2026-12-23T00:01"), 1);
    assert(items.count == 1 && [items[0][@"title"] isEqual:@"元旦"]);
    NSDictionary *dates = @{@"02-16":@"除夕", @"02-17":@"春节", @"04-05":@"清明节", @"05-01":@"劳动节",
                            @"06-19":@"端午节", @"09-25":@"中秋节", @"10-01":@"国庆节"};
    for (NSString *day in dates) {
        NSDate *late = At([NSString stringWithFormat:@"2026-%@T23:59", day]);
        NSDictionary *first = CSWeatherMemoItems(@[], late, 1).firstObject;
        assert([first[@"title"] isEqual:dates[day]] && [first[@"short"] isEqual:@"今天"]);
    }
    // 2025 has a leap sixth month. The seventh month starts on August 23.
    items = CSWeatherMemoItems(@[], At(@"2025-07-25T08:00"), 3);
    NSArray *names = [items valueForKey:@"title"];
    assert([NSSet setWithArray:names].count == names.count);
    NSUInteger qixi = 0;
    for (NSDictionary *item in items) {
        if (![item[@"title"] hasPrefix:@"七夕"]) continue;
        assert([item[@"time"] hasPrefix:@"8月29日"]);
        qixi++;
    }
    assert(qixi == 1);
}

static void TestEvents(NSDate *now) {
    NSArray *events = @[
        @{@"title":@"新年", @"start":At(@"2027-01-01T00:00"), @"end":At(@"2027-01-02T00:00"), @"allDay":@YES},
        @{@"title":@"结束", @"start":At(@"2026-12-30T13:00"), @"end":now},
        @{@"title":@"取消", @"start":At(@"2026-12-31T09:30"), @"end":At(@"2026-12-31T12:30"), @"canceled":@YES},
        @{@"title":@"见面", @"start":At(@"2027-01-01T09:10"), @"end":At(@"2027-01-01T10:10")},
        @{@"title":@"午餐", @"start":At(@"2026-12-31T12:05"), @"end":At(@"2026-12-31T13:00")},
        @{@"title":@"跨日", @"start":At(@"2026-12-30T23:40"), @"end":At(@"2026-12-31T11:00")}
    ];
    NSArray *items = CSWeatherEventItems(events, now, 3);
    assert(items.count == 3);
    assert([items[0][@"title"] isEqual:@"跨日"] && [items[0][@"time"] isEqual:@"进行中 · 11:00 结束"]);
    assert([items[1][@"title"] isEqual:@"午餐"] && [items[1][@"time"] isEqual:@"今天 12:05 – 13:00"]);
    assert([items[2][@"title"] isEqual:@"新年"] && [items[2][@"time"] isEqual:@"明天 · 全天"]);
    assert([CSWeatherEventItems(events, now, 4)[3][@"short"] isEqual:@"明天 09:10"]);
    assert(CSWeatherEventItems(events, now, 0).count == 0 && CSWeatherEventItems(@[], now, 3).count == 0);
}

int main(void) {
    @autoreleasepool {
        [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"Asia/Shanghai"]];
        NSDate *now = At(@"2026-12-31T10:04");
        assert([CSWeatherClock(now) isEqual:@"10:04"]);
        TestMemos(now);
        TestHolidays();
        TestEvents(now);
        puts("Weather agenda fixtures passed");
    }
    return 0;
}
