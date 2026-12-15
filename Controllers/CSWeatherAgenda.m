#import "CSWeatherAgenda.h"
#import "CSCalendarMemoStore.h"

static NSCalendar *LocalCalendar(void) {
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=NSTimeZone.localTimeZone;
    return calendar;
}
NSString *CSWeatherClock(NSDate *date) {
    NSDateComponents *c=[LocalCalendar() components:NSCalendarUnitHour|NSCalendarUnitMinute fromDate:date];
    return [NSString stringWithFormat:@"%02ld:%02ld",(long)c.hour,(long)c.minute];
}
static NSDictionary *AgendaItem(NSString *title, NSDate *start, NSDate *end, BOOL allDay, NSDate *now) {
    NSCalendar *cal=LocalCalendar();
    NSDate *today=[cal startOfDayForDate:now];
    NSInteger delta=[cal components:NSCalendarUnitDay fromDate:today toDate:[cal startOfDayForDate:start] options:0].day;
    NSDateComponents *date=[cal components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:start];
    NSString *day=[NSString stringWithFormat:@"%ld月%ld日",(long)date.month,(long)date.day];
    NSString *label=delta<0 ? @"进行中" : delta==0 ? @"今天" : delta==1 ? @"明天" : day;
    NSString *brief=label, *detail;
    if (end && !allDay) {
        if (delta<0) {
            detail=[cal isDate:end inSameDayAsDate:now] ? [NSString stringWithFormat:@"进行中 · %@ 结束",CSWeatherClock(end)] : @"跨日进行中";
        } else {
            NSString *until=[cal isDate:start inSameDayAsDate:end] ? CSWeatherClock(end) : @"跨日";
            brief=[NSString stringWithFormat:@"%@ %@",label,CSWeatherClock(start)];
            detail=[NSString stringWithFormat:@"%@ – %@",brief,until];
        }
    } else if (delta>1) {
        brief=[NSString stringWithFormat:@"%@ · %ld 天后",day,(long)delta];
        detail=[NSString stringWithFormat:@"%@ · 还有 %ld 天",day,(long)delta];
    } else {
        detail=allDay ? [label stringByAppendingString:@" · 全天"] : [NSString stringWithFormat:@"%@ · %@",label,day];
    }
    NSString *line=[[title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]
        componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet].firstObject;
    return @{@"title":line.length ? line : @"未命名日程", @"time":detail, @"short":brief};
}
// Keep holidays as civil dates, just like memo keys. Never store them as account records.
static NSArray<NSDictionary *> *UpcomingFestivals(NSString *today) {
    NSMutableArray *days=[NSMutableArray array];
    void (^add)(NSString *,NSString *)=^(NSString *key,NSString *name) {
        if ([key compare:today]!=NSOrderedAscending)
            [days addObject:@{@"date":key,@"content":name}];
    };
    NSInteger year=today.integerValue;
    for (NSInteger y=year;y<=year+1;y++) {
        add([NSString stringWithFormat:@"%04ld-01-01",(long)y],@"元旦");
        add([NSString stringWithFormat:@"%04ld-05-01",(long)y],@"劳动节");
        add([NSString stringWithFormat:@"%04ld-10-01",(long)y],@"国庆节");
        // 21st-century solar term day formula in China standard time, including the 2021 solstice correction.
        if (y>=2000 && y<2100) {
            NSInteger n=y-2000;
            NSInteger qingming=(n*2422+48100)/10000-n/4;
            NSInteger winter=(n*2422+219400)/10000-n/4-(y==2021);
            add([NSString stringWithFormat:@"%04ld-04-%02ld",(long)y,(long)qingming],@"清明节");
            add([NSString stringWithFormat:@"%04ld-12-%02ld",(long)y,(long)winter],@"冬至");
        }
    }
    NSCalendar *solar=LocalCalendar();
    NSCalendar *lunar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierChinese];
    solar.timeZone=lunar.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:8*3600];
    NSDateComponents *civil=[LocalCalendar() components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay
                                             fromDate:CSCalendarMemoDateFromKey(today)];
    civil.hour=12;
    NSDate *cursor=[solar dateFromComponents:civil];
    // Walk lunar months instead of converting hundreds of individual days on the UI thread.
    for (NSUInteger i=0;cursor && i<14;i++) {
        NSDateComponents *month=[lunar components:NSCalendarUnitMonth|NSCalendarUnitDay fromDate:cursor];
        NSRange range=[lunar rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:cursor];
        if (range.length<29 || range.length>30) break;
        if (!month.isLeapMonth) {
            void (^festival)(NSInteger,NSString *)=^(NSInteger d,NSString *name) {
                NSDate *date=[solar dateByAddingUnit:NSCalendarUnitDay value:d-month.day toDate:cursor options:0];
                NSDateComponents *c=[solar components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:date];
                add([NSString stringWithFormat:@"%04ld-%02ld-%02ld",(long)c.year,(long)c.month,(long)c.day],name);
            };
            switch (month.month) {
                case 1: festival(0,@"除夕"); festival(1,@"春节"); festival(15,@"元宵节"); break;
                case 5: festival(5,@"端午节"); break;
                case 7: festival(7,@"七夕节"); break;
                case 8: festival(15,@"中秋节"); break;
                case 9: festival(9,@"重阳节"); break;
                case 12: festival(8,@"腊八节"); break;
            }
        }
        cursor=[solar dateByAddingUnit:NSCalendarUnitDay value:(NSInteger)range.length+1-month.day toDate:cursor options:0];
    }
    return days;
}
// Preserve distinct events with the same title and recurring occurrences with the same identifier.
static NSArray *CalendarEvents(NSArray *events, NSDate *since, NSDate *until) {
    NSMutableArray *rows=[NSMutableArray array];
    NSMutableSet *seen=[NSMutableSet set];
    for (NSDictionary *event in events) {
        NSDate *start=event[@"start"], *end=event[@"end"];
        if (!start || !end || [event[@"canceled"] boolValue] || [event[@"title"] hasPrefix:@"Canceled:"] ||
            [end compare:since]!=NSOrderedDescending || (until && [start compare:until]!=NSOrderedAscending)) continue;
        if ([event[@"id"] length]) {
            NSArray *key=@[event[@"id"],start];
            if ([seen containsObject:key]) continue;
            [seen addObject:key];
        }
        [rows addObject:event];
    }
    return [rows sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]];
}

static NSArray *Agenda(NSArray *memos, NSArray *events, NSDate *now, NSUInteger limit) {
    if (!limit) return @[];
    NSString *today=CSCalendarMemoDateKey(now);
    NSMutableArray *upcoming=[NSMutableArray array];
    for (NSDictionary *memo in memos) {
        NSString *day=memo[@"date"];
        if (!day || [memo[@"completed"] boolValue] || [day compare:today]==NSOrderedAscending) continue;
        [upcoming addObject:memo];
    }
    for (NSDictionary *event in CalendarEvents(events,now,nil)) {
        NSString *day=CSCalendarMemoDateKey(event[@"start"]);
        BOOL allDay=[event[@"allDay"] boolValue];
        NSString *time=allDay ? @"" : CSWeatherClock(event[@"start"]);
        [upcoming addObject:@{@"date":day,@"time":time,@"event":event}];
    }
    // Apply one shared limit after merging, including any events from subscribed calendars.
    [upcoming sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
        NSComparisonResult day=[a[@"date"] compare:b[@"date"]];
        return day ?: [(a[@"time"] ?: @"24:00") compare:(b[@"time"] ?: @"24:00")];
    }];
    NSMutableArray *items=[NSMutableArray array];
    for (NSDictionary *row in upcoming) {
        if (items.count>=limit) break;
        NSDictionary *event=row[@"event"];
        NSDate *start=event[@"start"] ?: CSCalendarMemoDateFromKey(row[@"date"]);
        if (!start) continue;
        NSMutableDictionary *item=[AgendaItem(event[@"title"] ?: row[@"content"],start,event[@"end"],
                                               [event[@"allDay"] boolValue],now) mutableCopy];
        if (event) item[@"system"]=@YES;
        else if ([row[@"time"] length]) {
            NSString *day=[item[@"short"] componentsSeparatedByString:@" · "].firstObject;
            item[@"time"]=item[@"short"]=[NSString stringWithFormat:@"%@ %@",day,row[@"time"]];
        }
        [items addObject:item];
    }
    return items;
}
NSArray<NSDictionary *> *CSWeatherMemoItems(NSArray<NSDictionary *> *memos, NSDate *now, NSUInteger limit) {
    return Agenda(memos ?: @[],nil,now,limit);
}
NSArray<NSDictionary *> *CSWeatherEventItems(NSArray<NSDictionary *> *events, NSDate *now, NSUInteger limit) {
    return Agenda(nil,events,now,limit);
}
NSArray<NSDictionary *> *CSWeatherCombinedItems(NSArray<NSDictionary *> *memos, NSArray<NSDictionary *> *events,
                                                NSDate *now, NSUInteger limit) {
    return Agenda(memos ?: @[],events,now,limit);
}

NSDictionary<NSString *,NSArray<NSDictionary *> *> *CSCalendarDayEntries(NSDate *firstDay, NSUInteger count, NSArray *events) {
    NSCalendar *calendar=LocalCalendar();
    NSDate *first=[calendar startOfDayForDate:firstDay];
    NSDate *until=[calendar dateByAddingUnit:NSCalendarUnitDay value:count toDate:first options:0];
    NSString *lastKey=CSCalendarMemoDateKey(until);
    NSMutableDictionary<NSString *,NSMutableArray *> *days=[NSMutableDictionary dictionary];
    for (NSDictionary *festival in UpcomingFestivals(CSCalendarMemoDateKey(first))) {
        NSString *day=festival[@"date"];
        if ([day compare:lastKey]!=NSOrderedAscending) continue;
        if (!days[day]) days[day]=[NSMutableArray array];
        [days[day] addObject:@{@"holiday":@YES,@"title":festival[@"content"]}];
    }
    // The end is exclusive, including at midnight. Advance by local days across DST.
    for (NSDictionary *event in CalendarEvents(events,first,until)) {
        NSDate *cursor=[calendar startOfDayForDate:[first laterDate:event[@"start"]]];
        NSDate *end=[until earlierDate:event[@"end"]];
        while ([cursor compare:end]==NSOrderedAscending) {
            NSString *day=CSCalendarMemoDateKey(cursor);
            if (!days[day]) days[day]=[NSMutableArray array];
            if ([event[@"allDay"] boolValue]) {
                for (NSDictionary *holiday in days[day].copy) {
                    if ([holiday[@"holiday"] boolValue] && [event[@"title"] isEqual:holiday[@"title"]])
                        [days[day] removeObject:holiday];
                }
            }
            [days[day] addObject:event];
            cursor=[calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:cursor options:0];
        }
    }
    return days;
}
