#import "CSTimeHistoryIndex.h"
#import "CSTimeConversationReport.h"
#import "CSTimeBlindSamples.h"

static NSUInteger Increment(NSMutableDictionary *map,id key) {
    NSUInteger n=[map[key] unsignedIntegerValue]+1;
    map[key]=@(n);
    return n;
}

static NSString *Excerpt(NSString *text) {
    if (text.length <= 300) return text;
    NSRange range=[text rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,300)];
    return [[text substringWithRange:range] stringByAppendingString:@"…"];
}

@implementation CSTimeHistoryIndex {
    NSString *_account;
    NSMutableSet *_server;
    NSMutableIndexSet *_local;
    NSMutableDictionary *_activity,*_mine,*_night,*_types,*_names,*_opening,*_phrases,*_events;
    NSMutableArray *_samples;
    NSDate *_day,*_tomorrow;
    NSUInteger _hours[24], _run;
}
- (instancetype)initWithCalendar:(NSCalendar *)calendar account:(NSString *)account start:(NSDate *)start
                              end:(NSDate *)end kind:(CSTimeHistoryKind)kind keyword:(NSString *)keyword {
    if ((self=[super init])) {
        _calendar=[calendar copy]; _account=[account copy];
        _start=start; _end=end; _kind=kind; _keyword=[keyword copy];
        _server=[NSMutableSet set]; _local=[NSMutableIndexSet indexSet];
        _days=_activity=[NSMutableDictionary dictionary];
        _ownDays=_mine=[NSMutableDictionary dictionary];
        _lateDays=_night=[NSMutableDictionary dictionary];
        _categories=_types=[NSMutableDictionary dictionary];
        _speakers=_names=[NSMutableDictionary dictionary];
        _openers=_opening=[NSMutableDictionary dictionary];
        _words=_phrases=[NSMutableDictionary dictionary];
        _messages=_samples=[NSMutableArray array];
        _firsts=_events=[NSMutableDictionary dictionary];
        if (kind==CSTimeHistoryReport) _report=[[CSTimeConversationReport alloc] initWithCalendar:_calendar account:_account start:start end:end];
        if (kind==CSTimeHistoryBlind) _blind=[[CSTimeBlindSamples alloc] initWithCalendar:_calendar referenceDate:NSDate.date];
    }
    return self;
}
- (void)addRecord:(CSMessageStatisticsRecord *)r body:(NSString *)body {
    if (!r.senderID.length || r.timestamp<_start.timeIntervalSince1970 || r.timestamp>=_end.timeIntervalSince1970) return;
    if ((r.localID && [_local containsIndex:r.localID]) || (r.serverID && [_server containsObject:@(r.serverID)])) return;
    if (r.localID) [_local addIndex:r.localID];
    if (r.serverID) [_server addObject:@(r.serverID)];
    NSDate *date=[NSDate dateWithTimeIntervalSince1970:r.timestamp];
    if (!_firstDate) _firstDate=date;
    _lastDate=date;
    ++_total;
    BOOL mine=[r.senderID isEqual:_account];
    if (mine) ++_sent;
    // Validated native pages are sorted by create time, then local id.
    if (!_day || [date compare:_tomorrow]!=NSOrderedAscending) {
        _day=[_calendar startOfDayForDate:date];
        _run=[_day isEqual:_tomorrow] ? _run+1 : 1;
        _longest=MAX(_longest,_run);
        _tomorrow=[_calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:_day options:0];
        Increment(_opening,r.senderID);
    }
    NSUInteger hour=[_calendar component:NSCalendarUnitHour fromDate:date];
    ++_hours[hour];
    if (_hours[hour]>_hours[_peakHour]) _peakHour=hour;
    if (mine) Increment(_mine,_day);
    if (hour<5) Increment(_night,_day);
    Increment(_names,r.senderID);
    Increment(_types,@(r.category));
    NSUInteger count=Increment(_activity,_day);
    if (!_peakDay || count>[_activity[_peakDay] unsignedIntegerValue]) _peakDay=_day;
    if (_kind==CSTimeHistoryCounts) return;
    if (_report) { [_report addRecord:r body:body]; return; }
    if (_blind) { [_blind addRecord:r body:body]; return; }
    NSString *text=r.category==CSMessageStatisticsCategoryText ?
        [body stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
    if (_kind==CSTimeHistoryPhrases) {
        if (!text.length) return;
        // Count exact short utterances as well as common phrases, once per row.
        if (text.length<=16 && ![text containsString:@"\n"] && (_phrases.count<3000 || _phrases[text]))
            Increment(_phrases,text);
        for (NSString *word in @[@"早安",@"晚安",@"到家",@"哈哈",@"想你",@"吃饭",@"生日快乐",@"谢谢",@"见面",@"下次",@"旅行",@"加油"])
            if (![word isEqual:text] && [text containsString:word]) Increment(_phrases,word);
        return;
    }
    if (_kind==CSTimeHistoryMatch && (!_keyword.length || ![text localizedCaseInsensitiveContainsString:_keyword])) return;
    if (_kind!=CSTimeHistoryFirst && !text.length) return;
    NSString *label=text.length ? Excerpt(text) : [NSString stringWithFormat:@"[%@]",CSMessageStatisticsCategoryName(r.category)];
    NSDictionary *item=@{@"date":date,@"senderID":r.senderID,@"localID":@(r.localID),@"serverID":@(r.serverID),
                         @"body":label,@"text":@(text.length>0)};
    if (_kind==CSTimeHistoryFirst) {
        if (!_events[@"第一条消息"]) _events[@"第一条消息"]=item;
        if (hour<5 && !_events[@"第一次凌晨聊天"]) _events[@"第一次凌晨聊天"]=item;
        if (r.category==CSMessageStatisticsCategoryImage && !_events[@"第一张图片"]) _events[@"第一张图片"]=item;
        if (r.category==CSMessageStatisticsCategoryVoice && !_events[@"第一条语音"]) _events[@"第一条语音"]=item;
        if (text.length) for (NSArray *group in CSTimeFirstCategories()) {
            for (NSUInteger i=1;i<group.count;i++) {
                NSString *phrase=group[i];
                if (!_events[phrase] && [text containsString:phrase]) _events[phrase]=item;
            }
        }
        if (_keyword.length && [text localizedCaseInsensitiveContainsString:_keyword] && !_events[_keyword]) _events[_keyword]=item;
        return;
    }
    if (_kind==CSTimeHistoryQuotes && (text.length<3 || text.length>120 || [text containsString:@"://"])) return;
    ++_matches;
    // Uniform reservoir for quotes. For a search, retain the first and the last
    // result even in a busy room. Day detail keeps the first 120 in send order.
    if (_samples.count<120) [_samples addObject:item];
    else if (_kind==CSTimeHistoryQuotes) {
        NSUInteger n=arc4random_uniform((uint32_t)_matches);
        if (n<_samples.count) _samples[n]=item;
    } else if (_kind==CSTimeHistoryMatch) _samples[119]=item;
}
- (void)finish { [_report finish]; [_blind finish]; _server=nil; _local=nil; }
- (NSArray<NSNumber *> *)countsEnding:(NSDate *)day length:(NSUInteger)length {
    NSMutableArray *values=[NSMutableArray array];
    for (NSInteger offset=1-(NSInteger)length;offset<=0;offset++) {
        NSDate *d=[_calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:day options:0];
        [values addObject:_activity[d] ?: @0];
    }
    return values.copy;
}
- (NSArray<NSString *> *)ranked:(NSDictionary<NSString *, NSNumber *> *)counts limit:(NSUInteger)limit {
    NSArray *keys=[counts.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a,NSString *b){
        NSComparisonResult result=[counts[b] compare:counts[a]];
        return result==NSOrderedSame ? [a compare:b] : result;
    }];
    return [keys subarrayWithRange:NSMakeRange(0,MIN(keys.count,limit))];
}
@end
