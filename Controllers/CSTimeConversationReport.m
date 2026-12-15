#import "CSTimeConversationReport.h"

static void Count(NSMutableDictionary *counts, id key) {
    counts[key]=@([counts[key] unsignedIntegerValue]+1);
}

// Keep a bounded vocabulary per side. Discard the least frequent candidates
// when necessary so new expressions can still qualify late in a long history.
static void CountTerm(NSMutableDictionary *counts, NSString *term) {
    if (!counts[term] && counts.count>=2048) {
        NSArray *keys=[counts keysSortedByValueUsingSelector:@selector(compare:)];
        [counts removeObjectsForKeys:[keys subarrayWithRange:NSMakeRange(0,keys.count/2)]];
    }
    Count(counts,term);
}

static NSDictionary *TopTerms(NSDictionary *counts) {
    NSArray *keys=[counts.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSComparisonResult order=[counts[b] compare:counts[a]];
        return order==NSOrderedSame ? [a compare:b] : order;
    }];
    NSMutableDictionary *result=[NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        if (result.count==20 || [counts[key] unsignedIntegerValue]<2) break;
        result[key]=counts[key];
    }
    return result.copy;
}

static void CollectTerms(NSString *body, NSMutableDictionary *words, NSMutableDictionary *phrases) {
    if (body.length<2 || body.length>256) return;
    static NSRegularExpression *sensitive;
    static NSCharacterSet *trim, *letters;
    static NSSet *ignore;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        sensitive=[NSRegularExpression regularExpressionWithPattern:
            @"[0-9０-９@＠:_<>/]|[a-z]+[.][a-z]+|密码|验证码|口令|身份证|银行卡|手机号|电话号码|微信号|收货地址|账号|住址|password|token|wxid"
            options:NSRegularExpressionCaseInsensitive error:NULL];
        NSMutableCharacterSet *edges=[NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
        [edges formUnionWithCharacterSet:NSCharacterSet.punctuationCharacterSet];
        trim=edges.copy;
        letters=NSCharacterSet.letterCharacterSet;
        ignore=[NSSet setWithArray:@[@"我们",@"你们",@"他们",@"这个",@"那个",@"自己",@"就是",@"还是",@"没有",@"不是",@"但是",@"因为",@"所以",@"然后",@"可以",@"什么",@"怎么",@"一个",@"已经",@"这样",@"一直",@"现在",@"感觉",@"真的",@"如果",@"时候",@"the",@"for",@"and",@"or",@"this",@"that",@"you",@"to",@"of",@"in",@"is",@"it",@"an",@"are"]];
    });
    if ([sensitive firstMatchInString:body options:0 range:NSMakeRange(0,body.length)]) return;
    NSString *text=[[body stringByTrimmingCharactersInSet:trim] lowercaseString];
    if (text.length<2) return;
    if (text.length<=16 && [text rangeOfCharacterFromSet:letters].location!=NSNotFound &&
        [text rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location==NSNotFound)
        CountTerm(phrases,text);
    NSMutableSet *seen=[NSMutableSet set];
    [text enumerateSubstringsInRange:NSMakeRange(0,text.length) options:NSStringEnumerationByWords
        usingBlock:^(NSString *word, __unused NSRange range, __unused NSRange enclosing, __unused BOOL *stop) {
        if (word.length>=2 && word.length<=12 && ![ignore containsObject:word] &&
            [word rangeOfCharacterFromSet:letters].location!=NSNotFound) [seen addObject:word];
    }];
    for (NSString *word in seen) CountTerm(words,word);
}

@implementation CSTimeConversationReport {
    NSCalendar *_calendar;
    NSString *_account;
    NSDate *_start, *_end, *_day, *_tomorrow, *_firstDay;
    NSMutableDictionary *_dayCounts, *_goodNightCounts, *_imageCounts;
    NSMutableDictionary *_mine, *_others, *_mineShort, *_othersShort;
    NSUInteger _week[7], _weekday;
    NSDate *_conversationStart, *_last;
    NSString *_firstSender;
    NSUInteger _messageCount;
    BOOL _hasReply, _finished;
}

- (instancetype)initWithCalendar:(NSCalendar *)calendar account:(NSString *)account
                           start:(NSDate *)start end:(NSDate *)end {
    if ((self=[super init])) {
        _calendar=[calendar copy]; _account=account.copy;
        _start=start; _end=end;
        _dayCounts=[NSMutableDictionary dictionary];
        _goodNightCounts=[NSMutableDictionary dictionary]; _imageCounts=[NSMutableDictionary dictionary];
        _mine=[NSMutableDictionary dictionary]; _others=[NSMutableDictionary dictionary];
        _mineShort=[NSMutableDictionary dictionary]; _othersShort=[NSMutableDictionary dictionary];
    }
    return self;
}

- (void)recordConversationAt:(NSDate *)date sender:(NSString *)sender {
    if (!_last || [date timeIntervalSinceDate:_last]>30*60) {
        _conversationStart=date; _firstSender=sender;
        _hasReply=NO; _messageCount=0;
    }
    ++_messageCount;
    _last=date;
    if (!_hasReply && ![_firstSender isEqual:sender]) _hasReply=YES;
    if (!_hasReply) return;
    NSTimeInterval duration=[date timeIntervalSinceDate:_conversationStart];
    if (!_longestStart || duration>_longestDuration ||
        (duration==_longestDuration && _messageCount>_longestMessageCount)) {
        _longestDuration=duration;
        _longestStart=_conversationStart;
        _longestEnd=date;
        _longestMessageCount=_messageCount;
    }
}

- (void)addRecord:(CSMessageStatisticsRecord *)record body:(NSString *)body {
    if (_finished || !record.senderID.length || record.timestamp<_start.timeIntervalSince1970 ||
        record.timestamp>=_end.timeIntervalSince1970) return;
    NSDate *date=[NSDate dateWithTimeIntervalSince1970:record.timestamp];
    if (!_day || [date compare:_tomorrow]!=NSOrderedAscending) {
        _day=[_calendar startOfDayForDate:date];
        if (!_firstDay) _firstDay=_day;
        _tomorrow=[_calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:_day options:0];
        _weekday=([_calendar component:NSCalendarUnitWeekday fromDate:_day]+5)%7;
    }
    Count(_dayCounts,_day);
    ++_week[_weekday];
    [self recordConversationAt:date sender:record.senderID];
    if (record.category==CSMessageStatisticsCategoryImage) Count(_imageCounts,record.senderID);
    if (record.category!=CSMessageStatisticsCategoryText || !body.length) return;
    if ([body containsString:@"晚安"]) Count(_goodNightCounts,record.senderID);
    BOOL mine=[_account isEqual:record.senderID];
    CollectTerms(body,mine ? _mine : _others,mine ? _mineShort : _othersShort);
}

- (void)finishTrend {
    // The all-history range uses the Unix epoch as its sentinel. Limit this
    // graph to the observed span instead of drawing decades of empty buckets.
    BOOL allHistory=_start.timeIntervalSince1970<=1;
    NSDate *first=allHistory ? _firstDay : [_calendar startOfDayForDate:_start];
    NSDate *last=allHistory ? _day : [_calendar startOfDayForDate:[_end dateByAddingTimeInterval:-0.001]];
    if (!first || !last || [first compare:last]==NSOrderedDescending) {
        _trendCounts=@[]; _trendDates=@[]; return;
    }
    NSUInteger totalDays=[_calendar components:NSCalendarUnitDay fromDate:first toDate:last options:0].day+1;
    _halfDays=totalDays/2;
    // Prefer equal-width buckets for 30/90/180-day ranges.
    NSUInteger buckets=MIN(totalDays,12u);
    while (buckets>7 && totalDays%buckets) --buckets;
    NSMutableArray *starts=[NSMutableArray array], *counts=[NSMutableArray array];
    for (NSUInteger i=0;i<buckets;i++) {
        NSUInteger offset=(i*totalDays+buckets-1)/buckets;
        [starts addObject:[_calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:first options:0]];
        [counts addObject:@0];
    }
    for (NSDate *day in _dayCounts) {
        NSUInteger n=[_dayCounts[day] unsignedIntegerValue];
        NSUInteger offset=[_calendar components:NSCalendarUnitDay fromDate:first toDate:day options:0].day;
        if (offset>=totalDays) continue;
        if (offset<_halfDays) _earlierCount+=n;
        if (offset>=totalDays-_halfDays) _laterCount+=n;
        NSUInteger bucket=offset*buckets/totalDays;
        counts[bucket]=@([counts[bucket] unsignedIntegerValue]+n);
    }
    _trendDates=starts.copy;
    _trendCounts=counts.copy;
}

- (void)finish {
    if (_finished) return;
    _finished=YES;
    [self finishTrend];
    _weekdayCounts=@[@(_week[0]),@(_week[1]),@(_week[2]),@(_week[3]),@(_week[4]),@(_week[5]),@(_week[6])];
    _images=_imageCounts.copy; _goodNights=_goodNightCounts.copy;
    _myWords=TopTerms(_mine); _otherWords=TopTerms(_others);
    _myPhrases=TopTerms(_mineShort); _otherPhrases=TopTerms(_othersShort);
    _mine=nil; _others=nil; _mineShort=nil; _othersShort=nil;
    _imageCounts=nil; _goodNightCounts=nil; _dayCounts=nil;
    _firstSender=nil; _last=nil; _conversationStart=nil;
}
@end
