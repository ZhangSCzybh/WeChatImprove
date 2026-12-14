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
            [days addObject:@{@"date":key,@"content":name,@"holiday":@YES}];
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
NSArray<NSDictionary *> *CSWeatherMemoItems(NSArray<NSDictionary *> *memos, NSDate *now, NSUInteger limit) {
    if (!limit) return @[];
    NSMutableArray *upcoming=[NSMutableArray array];
    NSString *today=CSCalendarMemoDateKey(now);
    for (NSDictionary *memo in memos) {
        if (upcoming.count>=limit) break;
        if ([memo[@"completed"] boolValue] || [memo[@"date"] compare:today]==NSOrderedAscending) continue;
        [upcoming addObject:memo];
    }
    [upcoming addObjectsFromArray:UpcomingFestivals(today)];
    // Stable sorting keeps user entries before holidays and preserves creation order on the same day.
    [upcoming sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
        return [a[@"date"] compare:b[@"date"]];
    }];
    NSMutableArray *items=[NSMutableArray array];
    NSMutableSet *titles=[NSMutableSet set];
    NSString *lastDate=nil;
    for (NSDictionary *row in upcoming) {
        if (items.count>=limit) break;
        NSString *day=row[@"date"];
        if (![day isEqual:lastDate]) { [titles removeAllObjects]; lastDate=day; }
        NSDate *start=CSCalendarMemoDateFromKey(day);
        if (!start) continue;
        NSMutableDictionary *item=[AgendaItem(row[@"content"],start,nil,NO,now) mutableCopy];
        if ([row[@"holiday"] boolValue]) {
            if ([titles containsObject:item[@"title"]]) continue;
            item[@"holiday"]=@YES;
        }
        [titles addObject:item[@"title"]];
        [items addObject:item];
    }
    return items;
}
NSArray<NSDictionary *> *CSWeatherEventItems(NSArray<NSDictionary *> *events, NSDate *now, NSUInteger limit) {
    NSMutableArray *items=[NSMutableArray array];
    for (NSDictionary *e in [events sortedArrayUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"start" ascending:YES]]]) {
        if (items.count>=limit) break;
        if ([e[@"end"] compare:now]!=NSOrderedDescending || [e[@"canceled"] boolValue]) continue;
        [items addObject:AgendaItem(e[@"title"],e[@"start"],e[@"end"],[e[@"allDay"] boolValue],now)];
    }
    return items;
}
