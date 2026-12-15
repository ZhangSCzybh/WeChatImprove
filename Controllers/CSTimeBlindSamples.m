#import "CSTimeBlindSamples.h"

// At most 1024 native pages reach one index. The first k candidates are
// retained, then each subsequent candidate replaces a random slot with
// probability k/n. Night candidates are conversations, not individual rows.
static NSUInteger SampleSlot(uint32_t n, uint32_t limit) {
    if (n<=limit) return n-1;
    uint32_t slot=arc4random_uniform(n);
    return slot<limit ? slot : NSNotFound;
}

static NSUInteger OriginalType(CSMessageStatisticsCategory category) {
    switch (category) {
        case CSMessageStatisticsCategoryText:    return 1;
        case CSMessageStatisticsCategoryImage:   return 3;
        case CSMessageStatisticsCategoryVoice:   return 34;
        case CSMessageStatisticsCategoryVideo:   return 43;
        case CSMessageStatisticsCategorySticker: return 47;
        default:                                 return 0;
    }
}

@implementation CSTimeBlindSamples {
    NSCalendar *_calendar;
    NSTimeInterval _firstRecent;
    uint32_t _oldCount, _nightCount;
    int64_t _last;
    BOOL _hasReply;
    NSMutableArray *_old, *_nights, *_window;
}
- (instancetype)initWithCalendar:(NSCalendar *)calendar referenceDate:(NSDate *)referenceDate {
    if ((self=[super init])) {
        _calendar=[calendar copy];
        // Include the entire 180th day back, even across DST changes.
        NSDate *today=[_calendar startOfDayForDate:referenceDate];
        _firstRecent=[_calendar dateByAddingUnit:NSCalendarUnitDay value:-179 toDate:today options:0].timeIntervalSince1970;
        _old=[NSMutableArray array];
        _nights=[NSMutableArray array];
        _window=[NSMutableArray arrayWithCapacity:6];
    }
    return self;
}
- (void)closeNight {
    if (_hasReply) {
        NSUInteger slot=SampleSlot(++_nightCount,20);
        if (slot!=NSNotFound) _nights[slot]=_window.copy;
    }
    [_window removeAllObjects];
    _hasReply=NO;
    _last=0;
}
- (void)addRecord:(CSMessageStatisticsRecord *)record body:(NSString *)body {
    if (!_window || !record.senderID.length || record.timestamp<=0 || record.timestamp>UINT_MAX ||
        record.localID>UINT_MAX || (!record.localID && !record.serverID)) return;
    NSUInteger type=OriginalType(record.category);
    if (!type) return;
    NSDate *date=[NSDate dateWithTimeIntervalSince1970:record.timestamp];
    NSInteger hour=[_calendar component:NSCalendarUnitHour fromDate:date];
    BOOL night=hour>=23 || hour<5;
    BOOL old=record.timestamp<_firstRecent;
    if (!old && !night) return;
    if (type==1) {
        body=[body stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!body.length) return;
    }

    if (_last && (record.timestamp<_last || record.timestamp-_last>1800)) [self closeNight];
    if (night) _last=record.timestamp;
    // Preserve the first exchange with context. A long opening monologue
    // slides out of the window until someone else replies.
    BOOL collect=night && (!_hasReply || _window.count<6);
    NSUInteger slot=old ? SampleSlot(++_oldCount,60) : NSNotFound;
    if (!collect && slot==NSNotFound) return;
    if (type!=1) {
        body=[NSString stringWithFormat:@"[%@]",CSMessageStatisticsCategoryName(record.category)];
    } else if (body.length>300) {
        NSRange tail=[body rangeOfComposedCharacterSequenceAtIndex:300];
        body=[[body substringToIndex:tail.location] stringByAppendingString:@"…"];
    }
    NSDictionary *item=@{@"date":date,@"senderID":record.senderID,@"body":[body copy],@"text":@(type==1),
                         @"localID":@(record.localID),@"serverID":@(record.serverID),@"messageType":@(type)};
    if (slot!=NSNotFound) _old[slot]=item;
    if (collect) {
        if (_window.count==6) [_window removeObjectAtIndex:0];
        if (_window.count && ![_window.firstObject[@"senderID"] isEqual:record.senderID]) _hasReply=YES;
        [_window addObject:item];
    }
}
- (void)finish {
    if (!_window) return;
    [self closeNight];
    _oldMessages=_old.copy;
    _nightChats=_nights.copy;
    _window=nil;
    _old=nil;
    _nights=nil;
}
@end
