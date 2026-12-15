#import "CSWeatherAgenda.h"
#import "CSCalendarImagePreferences.h"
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
    // No built-in holidays in weather, even on a holiday or with room for more items.
    NSArray *single = CSWeatherMemoItems(@[@{@"date":@"2027-01-01", @"content":@"探亲", @"completed":@NO}], now, 2);
    assert(single.count == 1 && [single[0][@"title"] isEqual:@"探亲"]);
    assert(!CSWeatherMemoItems(@[], now, 3).count);
    assert(!CSWeatherCombinedItems(@[], @[], now, 3).count);
}

static void TestHolidays(void) {
    // Built-in holidays still belong to the independent two-week calendar and its day details.
    NSDictionary *days = CSCalendarDayEntries(At(@"2026-12-13T16:00"), 35, @[]);
    assert([days[@"2026-12-22"][0][@"title"] isEqual:@"冬至"]);
    assert([days[@"2027-01-01"][0][@"title"] isEqual:@"元旦"]);
    assert([days[@"2027-01-15"][0][@"title"] isEqual:@"腊八节"]);
    NSDictionary *dates = @{@"02-16":@"除夕", @"02-17":@"春节", @"04-05":@"清明节", @"05-01":@"劳动节",
                            @"06-19":@"端午节", @"09-25":@"中秋节", @"10-01":@"国庆节"};
    for (NSString *day in dates) {
        NSString *key = [@"2026-" stringByAppendingString:day];
        NSDate *late = At([key stringByAppendingString:@"T23:59"]);
        NSDictionary *first = CSCalendarDayEntries(late, 1, @[])[key][0];
        assert([first[@"title"] isEqual:dates[day]] && [first[@"holiday"] boolValue]);
        assert(!CSWeatherMemoItems(@[], late, 3).count && !CSWeatherCombinedItems(@[], @[], late, 3).count);
    }
    // 2025 has a leap sixth month. The seventh month starts on August 23.
    days = CSCalendarDayEntries(At(@"2025-07-25T08:00"), 45, @[]);
    assert([days[@"2025-08-29"] count] == 1 && [days[@"2025-08-29"][0][@"title"] isEqual:@"七夕节"]);
    NSUInteger qixi = 0;
    for (NSArray *entries in days.allValues)
        for (NSDictionary *item in entries) if ([item[@"title"] hasPrefix:@"七夕"]) qixi++;
    assert(qixi == 1);
}

static void TestSubscribedCalendarLimits(NSDate *now) {
    assert(([CSWeatherSourceNames() isEqual:@[@"备忘录", @"系统日历", @"备忘录与系统日历"]]));
    NSArray *events = @[
        @{@"title":@"元旦", @"allDay":@YES, @"start":At(@"2027-01-01T00:00"), @"end":At(@"2027-01-02T00:00")},
        @{@"title":@"小寒", @"allDay":@YES, @"start":At(@"2027-01-05T00:00"), @"end":At(@"2027-01-06T00:00")},
        @{@"title":@"腊八节", @"allDay":@YES, @"start":At(@"2027-01-15T00:00"), @"end":At(@"2027-01-16T00:00")},
        @{@"title":@"大寒", @"allDay":@YES, @"start":At(@"2027-01-20T00:00"), @"end":At(@"2027-01-21T00:00")}
    ];
    NSArray *memos = @[@{@"date":@"2027-01-04", @"content":@"探亲"}];
    NSArray *expected = @[@"元旦", @"探亲", @"小寒"];
    for (NSUInteger limit=1; limit<=3; limit++) {
        NSArray *items=CSWeatherCombinedItems(memos, events, now, limit);
        assert(items.count == limit && [[items valueForKey:@"title"] isEqual:[expected subarrayWithRange:NSMakeRange(0,limit)]]);
        assert([items[0][@"system"] boolValue]);
        assert(CSWeatherEventItems(events, now, limit).count == limit);
        assert(CSWeatherMemoItems(memos, now, limit).count == 1);
    }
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

static void TestCombinedAndDay(NSDate *now) {
    NSArray *memos = @[
        @{@"date":@"2027-01-05", @"content":@"后面的事项"},
        @{@"date":@"2026-12-31", @"content":@"已完成", @"completed":@YES},
        @{@"date":@"2026-12-31", @"content":@"晚餐", @"time":@"18:00"},
        @{@"date":@"2026-12-31", @"content":@"取件", @"time":@"11:30"}
    ];
    NSDictionary *birthday = @{@"title":@"元旦", @"start":At(@"2027-01-01T00:00"), @"end":At(@"2027-01-02T00:00"),
                               @"allDay":@YES, @"id":@"holiday", @"notes":@"放假一天"};
    NSDictionary *lunch = @{@"title":@"午餐", @"start":At(@"2026-12-31T12:05"), @"end":At(@"2026-12-31T13:00"),
                            @"id":@"weekly", @"location":@"一楼", @"notes":@"带上资料"};
    NSArray *events = @[
        birthday, lunch, lunch,
        @{@"title":@"午餐", @"start":At(@"2027-01-01T12:05"), @"end":At(@"2027-01-01T13:00"), @"id":@"weekly"},
        @{@"title":@"晨会", @"start":At(@"2026-12-31T07:00"), @"end":At(@"2026-12-31T08:00")},
        @{@"title":@"取消", @"start":At(@"2026-12-31T10:20"), @"end":At(@"2026-12-31T10:30"), @"canceled":@YES}
    ];
    NSArray *combined = CSWeatherCombinedItems(memos, events, now, 5);
    assert(([[combined valueForKey:@"title"] isEqual:@[@"取件", @"午餐", @"晚餐", @"元旦", @"午餐"]]));
    assert([combined[0][@"time"] isEqual:@"今天 11:30"] && !combined[0][@"system"]);
    assert([combined[1][@"system"] boolValue] && !combined[1][@"notes"] && !combined[1][@"location"]);
    assert([combined[3][@"system"] boolValue] && !combined[3][@"holiday"]);
    assert([CSWeatherCombinedItems(memos, events, now, 1)[0][@"title"] isEqual:@"取件"]);
    assert([CSWeatherCombinedItems(memos, @[], now, 4) isEqual:CSWeatherMemoItems(memos, now, 4)]);
    assert(!CSWeatherCombinedItems(memos, events, now, 0).count);
    NSDictionary *overnight = @{@"title":@"跨年", @"start":At(@"2026-12-31T22:00"), @"end":At(@"2027-01-01T02:00")};
    NSDictionary *days = CSCalendarDayEntries(now, 14, [events arrayByAddingObject:overnight]);
    assert(([days[@"2026-12-31"] count] == 3 && [days[@"2026-12-31"][0][@"title"] isEqual:@"晨会"]));
    assert([days[@"2026-12-31"][1][@"notes"] isEqual:@"带上资料"]);
    assert([days[@"2026-12-31"][1][@"location"] isEqual:@"一楼"]);
    assert(([days[@"2027-01-01"] isEqual:@[overnight, birthday, events[3]]]));
    assert(!days[@"2027-01-02"] && !days[@"2027-01-15"]);
    NSDictionary *local = CSCalendarDayEntries(At(@"2027-01-01T23:59"), 1, @[]);
    assert([local[@"2027-01-01"][0][@"holiday"] boolValue] && [local[@"2027-01-01"][0][@"title"] isEqual:@"元旦"]);
    assert(!CSCalendarDayEntries(now, 0, events).count);
}

static void TestIndependentLimits(NSDate *now) {
    NSMutableArray *memos=[NSMutableArray array], *events=[NSMutableArray array];
    for (NSUInteger i=0; i<34; i++) {
        NSString *title=[NSString stringWithFormat:@"事项 %lu", (unsigned long)i];
        [memos addObject:@{@"date":@"2027-01-01",@"content":title}];
        [events addObject:@{@"title":title,@"start":[now dateByAddingTimeInterval:i*3600],
                            @"end":[now dateByAddingTimeInterval:(i+1)*3600]}];
    }
    assert(([CSWeatherDetailCountOptions() isEqual:@[@3,@5,@10,@15,@20,@30]]));
    for (NSNumber *choice in CSWeatherDetailCountOptions()) {
        NSUInteger limit=choice.unsignedIntegerValue;
        for (NSArray *list in @[CSWeatherMemoItems(memos,now,limit), CSWeatherEventItems(events,now,limit),
                                CSWeatherCombinedItems(memos,events,now,limit)]) {
            for (NSUInteger home=1;home<=3;home++) {
                NSDictionary *snapshot=CSWeatherAgendaSnapshot(list,home);
                assert([snapshot[@"detailItems"] count]==limit);
                assert([snapshot[@"items"] isEqual:[list subarrayWithRange:NSMakeRange(0,home)]]);
            }
        }
    }
    assert([CSWeatherAgendaSnapshot(nil,3)[@"detailItems"] count]==0);
    assert([CSWeatherAgendaSnapshot(@[@1],3)[@"items"] count]==1);
}

int main(void) {
    @autoreleasepool {
        [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneWithName:@"Asia/Shanghai"]];
        NSDate *now = At(@"2026-12-31T10:04");
        assert([CSWeatherClock(now) isEqual:@"10:04"]);
        TestIndependentLimits(now);
        TestMemos(now);
        TestHolidays();
        TestEvents(now);
        TestSubscribedCalendarLimits(now);
        TestCombinedAndDay(now);
        puts("Weather agenda fixtures passed");
    }
    return 0;
}
