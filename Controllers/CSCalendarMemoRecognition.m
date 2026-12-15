#import "CSCalendarMemoRecognition.h"
#import "CSCalendarMemoStore.h"
#import "CSCalendarMemoSchema.h"

static NSString *Capture(NSTextCheckingResult *match, NSUInteger group, NSString *text) {
    NSRange range=[match rangeAtIndex:group];
    return range.location==NSNotFound ? @"" : [text substringWithRange:range];
}

static NSInteger ClockNumber(NSString *text) {
    NSString *digits=@"零一二三四五六七八九";
    text=[text stringByReplacingOccurrencesOfString:@"两" withString:@"二"];
    NSInteger value=0;
    for (NSUInteger i=0; i<text.length; ++i) {
        NSString *digit=[text substringWithRange:NSMakeRange(i,1)];
        if ([digit isEqual:@"十"]) {
            if (i>1 || text.length-i>2 || (i && !value)) return -1;
            value=(value ?: 1)*10;
        } else {
            NSUInteger n=[digits rangeOfString:digit].location;
            if (n==NSNotFound) return text.integerValue;
            value=([text containsString:@"十"] ? value : value*10)+n;
        }
    }
    return value;
}

static NSString *ClockValue(NSTextCheckingResult *match, NSString *text, NSString *period) {
    NSInteger hour=ClockNumber(Capture(match,2,text));
    NSString *minutes=Capture(match,3,text);
    if (!minutes.length) minutes=Capture(match,4,text);
    NSInteger minute=[minutes isEqual:@"半"] ? 30 : [minutes isEqual:@"一刻"] ? 15 :
        [minutes isEqual:@"三刻"] ? 45 : ClockNumber(minutes);
    if (hour<0 || hour>23 || minute<0 || minute>59) return nil;
    if (hour<12 && ([@[@"下午",@"傍晚",@"晚上",@"晚"] containsObject:period] ||
                    ([period isEqual:@"中午"] && hour<=5))) hour+=12;
    else if (hour==12 && [@[@"凌晨",@"晚上",@"晚"] containsObject:period]) hour=0;
    return [NSString stringWithFormat:@"%02ld:%02ld",(long)hour,(long)minute];
}

static NSString *DayValue(NSTextCheckingResult *match, NSString *text, NSCalendar *calendar, NSDate *sent) {
    NSString *word=Capture(match,0,text);
    NSInteger offset=0;
    if (Capture(match,1,text).length) {
        NSInteger weekday=([calendar component:NSCalendarUnitWeekday fromDate:sent]+5)%7;
        NSString *day=[word substringFromIndex:word.length-1];
        offset=MIN((NSInteger)[@"一二三四五六日天" rangeOfString:day].location,6)-weekday;
        if ([word hasPrefix:@"下下"]) offset+=14;
        else if ([word hasPrefix:@"下"]) offset+=7;
        else if ([word hasPrefix:@"上"]) offset-=7;
        else if (![word hasPrefix:@"这"] && ![word hasPrefix:@"本"] && offset<0) offset+=7;
    } else if (Capture(match,3,text).length) {
        NSInteger year=Capture(match,2,text).integerValue ?: [calendar component:NSCalendarUnitYear fromDate:sent];
        NSInteger month=Capture(match,3,text).integerValue, day=Capture(match,4,text).integerValue;
        NSString *key=[NSString stringWithFormat:@"%04ld-%02ld-%02ld",(long)year,(long)month,(long)day];
        return CSCalendarMemoValidDay(key) ? key : nil;
    } else if ([word hasPrefix:@"大后"]) offset=3;
    else if ([word hasPrefix:@"后"]) offset=2;
    else if ([word hasPrefix:@"明"]) offset=1;
    else if ([word hasPrefix:@"昨"]) offset=-1;
    return CSCalendarMemoDateKey([calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:sent options:0]);
}

NSArray<NSDictionary *> *CSCalendarMemoSuggestions(NSString *text, NSDate *sent) {
    if (!text.length || text.length>4096 || !sent) return @[];
    static NSRegularExpression *dates,*times,*after;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dates=[NSRegularExpression regularExpressionWithPattern:
            @"大后天|[今昨明后]天|[今昨明](?=[早晚])|((?:下下|下|上|本|这)?(?:周|星期|礼拜)[一二三四五六日天])|"
            @"(?<![0-9./-])(?:([0-9]{4})[年./-])?([0-9]{1,2})[月/-]([0-9]{1,2})(?:日|号|(?![0-9./-]))"
            options:0 error:NULL];
        times=[NSRegularExpression regularExpressionWithPattern:
            @"(?<![0-9:：])(凌晨|早上|上午|中午|下午|傍晚|晚上|早|晚)?\\s{0,4}"
            @"([0-9]{1,2}|[零一二两三四五六七八九十]{1,3})"
            @"(?:[:：]([0-9]{2})(?![0-9])|[点时](?:(半|一刻|三刻|[0-9]{1,2}|[零一二三四五六七八九十]{1,3})分?)?(?![0-9分元]|小时))"
            options:0 error:NULL];
        after=[NSRegularExpression regularExpressionWithPattern:
            @"(?<![0-9.])([0-9]{1,3}|[一二两三四五六七八九十]{1,3}|半)\\s*个?\\s*(小时|分钟|天)(?:以|之)?后"
            options:0 error:NULL];
    });
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=NSTimeZone.localTimeZone;
    NSArray<NSTextCheckingResult *> *days=[dates matchesInString:text options:0 range:NSMakeRange(0,text.length)];
    NSMutableOrderedSet *suggestions=[NSMutableOrderedSet orderedSet];
    for (NSUInteger i=0; i<MAX(days.count,1u) && suggestions.count<8; ++i) {
        NSString *day=days.count ? DayValue(days[i],text,calendar,sent) : CSCalendarMemoDateKey(sent);
        if (!day) continue;
        NSUInteger start=days.count ? NSMaxRange(days[i].range) : 0;
        NSUInteger end=i+1<days.count ? days[i+1].range.location : text.length;
        NSArray *clocks=[times matchesInString:text options:0 range:NSMakeRange(start,end-start)];
        BOOL matched=NO;
        NSString *period=@"";
        NSUInteger last=start;
        for (NSTextCheckingResult *clock in clocks) {
            NSString *prefix=Capture(clock,1,text);
            NSString *link=[[text substringWithRange:NSMakeRange(last,clock.range.location-last)]
                stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (prefix.length || ![@[@"或",@"或者",@"到",@"至",@"-",@"、",@"和",@"还是"] containsObject:link]) period=prefix;
            last=NSMaxRange(clock.range);
            NSString *time=ClockValue(clock,text,period);
            if (time) { [suggestions addObject:@{@"date":day,@"time":time}]; matched=YES; }
            if (suggestions.count==8) break;
        }
        if (!matched && days.count) [suggestions addObject:@{@"date":day}];
    }
    if (!suggestions.count && !days.count) {
        for (NSTextCheckingResult *interval in [after matchesInString:text options:0 range:NSMakeRange(0,text.length)]) {
            NSString *unit=Capture(interval,2,text), *amount=Capture(interval,1,text);
            if ([amount isEqual:@"半"] && ![unit isEqual:@"小时"]) continue;
            NSInteger delta=[amount isEqual:@"半"] ? 30 : ClockNumber(amount)*([unit isEqual:@"小时"] ? 60 : 1);
            if (delta<=0) continue;
            BOOL dateOnly=[unit isEqual:@"天"];
            NSDate *date=[calendar dateByAddingUnit:dateOnly ? NSCalendarUnitDay : NSCalendarUnitMinute value:delta toDate:sent options:0];
            NSMutableDictionary *option=[@{@"date":CSCalendarMemoDateKey(date)} mutableCopy];
            if (!dateOnly) {
                NSDateComponents *parts=[calendar components:NSCalendarUnitHour|NSCalendarUnitMinute fromDate:date];
                option[@"time"]=[NSString stringWithFormat:@"%02ld:%02ld",(long)parts.hour,(long)parts.minute];
            }
            [suggestions addObject:option];
            if (suggestions.count==8) break;
        }
    }
    return suggestions.array;
}
