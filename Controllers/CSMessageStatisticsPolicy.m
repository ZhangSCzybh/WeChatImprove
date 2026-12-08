#import "CSMessageStatisticsPolicy.h"

NSString *CSMessageStatisticsCategoryName(CSMessageStatisticsCategory category) {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names=@[@"文本", @"图片", @"语音", @"名片", @"视频", @"表情", @"位置", @"通话",
                @"文件", @"拍一拍", @"音乐分享", @"红包", @"转账", @"链接", @"其他"];
    });
    return names[category<CSMessageStatisticsCategoryCount ? category : CSMessageStatisticsCategoryOther];
}

BOOL CSMessageStatisticsIsOrdinaryMessageType(NSUInteger messageType) {
    return messageType>0 && messageType<10000;
}

CSMessageStatisticsCategory CSMessageStatisticsCategoryForTypes(NSUInteger messageType,
                                                                NSUInteger appMessageType,
                                                                NSUInteger paymentSubtype) {
    switch (messageType) {
        case 1: return CSMessageStatisticsCategoryText;
        case 3: return CSMessageStatisticsCategoryImage;
        case 34: return CSMessageStatisticsCategoryVoice;
        case 42: return CSMessageStatisticsCategoryContact;
        case 43: return CSMessageStatisticsCategoryVideo;
        case 47: return CSMessageStatisticsCategorySticker;
        case 48: return CSMessageStatisticsCategoryLocation;
        case 50: return CSMessageStatisticsCategoryCall;
        case 49: break;
        default: return CSMessageStatisticsCategoryOther;
    }
    switch (appMessageType) {
        case 5: return CSMessageStatisticsCategoryLink;
        case 6: return CSMessageStatisticsCategoryFile;
        case 57: return CSMessageStatisticsCategoryText;
        case 62: return CSMessageStatisticsCategoryTap;
        case 76: return CSMessageStatisticsCategoryMusic;
        case 2000:
            if (paymentSubtype==1 || paymentSubtype==8) return CSMessageStatisticsCategoryTransfer;
            return CSMessageStatisticsCategoryOther;
        case 2001: return CSMessageStatisticsCategoryRedPacket;
        default: return CSMessageStatisticsCategoryOther;
    }
}

CSMessageStatisticsTextSignals CSMessageStatisticsTextSignalsForText(NSString *text) {
    if (!text.length) return 0;
    static NSRegularExpression *url, *shareRequest;
    static NSCharacterSet *questionMarks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        questionMarks = [NSCharacterSet characterSetWithCharactersInString:@"?？"];
        url = [NSRegularExpression regularExpressionWithPattern:@"https?://[^\\s\\p{Han}，。！？；、“”]+"
            options:NSRegularExpressionCaseInsensitive error:NULL];
        shareRequest = [NSRegularExpression regularExpressionWithPattern:
            @"(?<![不别])(?:求|想要|能否|能不能|可以|麻烦|请|发我|发个|发一下|发下|给我|给个|给一下|给下)[^\\r\\n。！？!?]{0,12}(?:链接|来源|出处|地址|文件|资源|原文|分享|转发)|(?:链接|来源|出处|文件|资源|原文)[^\\r\\n。！？!?]{0,8}(?:发我|发一下|发下|给我|给一下|分享一下|分享下)"
            options:0 error:NULL];
    });
    if ([text rangeOfString:@"://"].location!=NSNotFound) {
        text=[url stringByReplacingMatchesInString:text options:0 range:NSMakeRange(0,text.length) withTemplate:@" "] ?: text;
    }
    CSMessageStatisticsTextSignals signals = 0;
    if ([text rangeOfCharacterFromSet:questionMarks].location != NSNotFound) {
        signals |= CSMessageStatisticsTextSignalQuestion;
    }
    if ([shareRequest numberOfMatchesInString:text options:0 range:NSMakeRange(0,text.length)]) {
        signals |= CSMessageStatisticsTextSignalShareRequest;
    }
    return signals;
}

static BOOL CSMessageStatisticsParseAmountDigits(NSString *text, uint64_t *result) {
    if (!text.length || text.length>19) return NO;
    uint64_t value=0;
    for (NSUInteger index=0; index<text.length; index++) {
        unichar digit=[text characterAtIndex:index];
        if (digit<'0' || digit>'9' || value>(UINT64_MAX-(digit-'0'))/10) return NO;
        value=value*10+(digit-'0');
    }
    if (result) *result=value;
    return YES;
}

uint64_t CSMessageStatisticsTransferFen(NSString *feeDescription, NSString *totalFee, NSString *currency) {
    NSCharacterSet *space=NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSString *code=[[currency stringByTrimmingCharactersInSet:space] uppercaseString];
    BOOL explicitCNY=[code isEqualToString:@"CNY"];
    if (code.length && !explicitCNY) return 0;

    uint64_t rawFen=0;
    if (totalFee.length && !CSMessageStatisticsParseAmountDigits([totalFee stringByTrimmingCharactersInSet:space],&rawFen)) return 0;
    NSString *description=[feeDescription stringByTrimmingCharactersInSet:space];
    if (!description.length) return explicitCNY ? rawFen : 0;

    BOOL yuan=[description hasPrefix:@"人民币"] || [description hasSuffix:@"元"];
    if (!explicitCNY && !yuan) return 0;
    if ([description hasPrefix:@"人民币"]) description=[description substringFromIndex:3];
    if ([description hasSuffix:@"元"]) description=[description substringToIndex:description.length-1];
    description=[description stringByTrimmingCharactersInSet:space];
    if ([description hasPrefix:@"¥"] || [description hasPrefix:@"￥"]) description=[description substringFromIndex:1];
    NSArray<NSString *> *parts=[[description stringByTrimmingCharactersInSet:space] componentsSeparatedByString:@"."];
    if (parts.count<1 || parts.count>2) return 0;

    uint64_t whole=0, fraction=0;
    if (!CSMessageStatisticsParseAmountDigits(parts[0],&whole)) return 0;
    if (parts.count==2) {
        if (parts[1].length>2 || !CSMessageStatisticsParseAmountDigits(parts[1],&fraction)) return 0;
        if (parts[1].length==1) fraction*=10;
    }
    if (whole>(UINT64_MAX-fraction)/100) return 0;
    uint64_t describedFen=whole*100+fraction;
    return totalFee.length && rawFen!=describedFen ? 0 : describedFen;
}

static NSCalendar *CSMessageStatisticsCalendar(NSTimeZone *timeZone) {
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=timeZone;
    return calendar;
}

@interface CSMessageStatisticsRange ()
- (instancetype)initWithStart:(NSDate *)start end:(NSDate *)end now:(NSDate *)now timeZone:(NSTimeZone *)timeZone;
@end

@implementation CSMessageStatisticsRange
- (instancetype)initWithStart:(NSDate *)start end:(NSDate *)end now:(NSDate *)now timeZone:(NSTimeZone *)timeZone {
    if ((self=[super init])) {
        _startDate=[start copy];
        _endDate=[end copy];
        _now=[now copy];
        _timeZone=[timeZone copy];
    }
    return self;
}

+ (instancetype)rangeForPreset:(CSMessageStatisticsPreset)preset now:(NSDate *)now timeZone:(NSTimeZone *)timeZone {
    NSCalendar *calendar=CSMessageStatisticsCalendar(timeZone);
    NSDate *today=[calendar startOfDayForDate:now];
    NSInteger startOffset=0;
    NSInteger endOffset=1;
    switch (preset) {
        case CSMessageStatisticsPresetToday: break;
        case CSMessageStatisticsPresetYesterday: startOffset=-1; endOffset=0; break;
        case CSMessageStatisticsPresetLast7Days: startOffset=-6; break;
        case CSMessageStatisticsPresetLast30Days: startOffset=-29; break;
        case CSMessageStatisticsPresetCustomDays: break; // Custom commands use rangeForRecentDays:.
    }
    NSDate *startDay=[calendar dateByAddingUnit:NSCalendarUnitDay value:startOffset toDate:today options:0];
    NSDate *endDay=[calendar dateByAddingUnit:NSCalendarUnitDay value:endOffset toDate:today options:0];
    // Some time zones start daylight saving time at midnight.
    NSDate *start=[calendar startOfDayForDate:startDay];
    NSDate *end=[calendar startOfDayForDate:endDay];
    return [[self alloc] initWithStart:start end:end now:now timeZone:timeZone];
}

+ (instancetype)rangeForRecentDays:(NSUInteger)days now:(NSDate *)now timeZone:(NSTimeZone *)timeZone {
    if (!days) return nil;
    NSCalendar *calendar=CSMessageStatisticsCalendar(timeZone);
    NSDate *today=[calendar startOfDayForDate:now];
    NSDate *epochDay=[calendar startOfDayForDate:[NSDate dateWithTimeIntervalSince1970:0]];
    NSInteger precedingDays=[calendar components:NSCalendarUnitDay fromDate:epochDay toDate:today options:0].day;
    if (precedingDays<0 || days-1>(NSUInteger)precedingDays) return nil;
    NSDate *firstDay=[calendar dateByAddingUnit:NSCalendarUnitDay value:-(NSInteger)(days-1) toDate:today options:0];
    CSMessageStatisticsRange *range=[self rangeFromDay:firstDay throughDay:today now:now timeZone:timeZone];
    return range.startDate.timeIntervalSince1970>0 ? range : nil;
}

+ (instancetype)rangeFromDay:(NSDate *)firstDay throughDay:(NSDate *)lastDay
                        now:(NSDate *)now timeZone:(NSTimeZone *)timeZone {
    NSCalendar *calendar=CSMessageStatisticsCalendar(timeZone);
    NSDate *start=[calendar startOfDayForDate:firstDay];
    NSDate *last=[calendar startOfDayForDate:lastDay];
    if ([last compare:start]==NSOrderedAscending) return nil;
    NSDate *followingDay=[calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:last options:0];
    NSDate *end=[calendar startOfDayForDate:followingDay];
    return [[self alloc] initWithStart:start end:end now:now timeZone:timeZone];
}

- (BOOL)containsTimestamp:(int64_t)timestamp {
    return timestamp>=self.startDate.timeIntervalSince1970 && timestamp<self.endDate.timeIntervalSince1970;
}
@end

@implementation CSMessageStatisticsRecord
- (instancetype)initWithSenderID:(NSString *)senderID timestamp:(int64_t)timestamp localID:(uint64_t)localID
                        serverID:(uint64_t)serverID category:(CSMessageStatisticsCategory)category {
    return [self initWithSenderID:senderID timestamp:timestamp localID:localID serverID:serverID category:category
                       textSignals:0 transferAmountFen:0];
}
- (instancetype)initWithSenderID:(NSString *)senderID timestamp:(int64_t)timestamp localID:(uint64_t)localID
                        serverID:(uint64_t)serverID category:(CSMessageStatisticsCategory)category
                     textSignals:(CSMessageStatisticsTextSignals)textSignals transferAmountFen:(uint64_t)transferAmountFen {
    if ((self=[super init])) {
        _senderID=[senderID copy];
        _timestamp=timestamp;
        _localID=localID;
        _serverID=serverID;
        _category=category<CSMessageStatisticsCategoryCount ? category : CSMessageStatisticsCategoryOther;
        _textSignals=_category==CSMessageStatisticsCategoryText ? textSignals : 0;
        _transferAmountFen=_category==CSMessageStatisticsCategoryTransfer ? transferAmountFen : 0;
    }
    return self;
}
@end

@interface CSMessageStatisticsSpeaker ()
@property(nonatomic, readwrite, copy) NSString *senderID;
@property(nonatomic, readwrite) NSUInteger messageCount;
@property(nonatomic, readwrite) NSUInteger activeDayCount;
@property(nonatomic, readwrite) int64_t latestTimestamp;
@property(nonatomic, readwrite) double share;
@end

@implementation CSMessageStatisticsSpeaker
@end

@interface CSMessageStatisticsResult ()
@property(nonatomic, readwrite) NSUInteger totalCount;
@property(nonatomic, readwrite) NSUInteger selfCount;
@property(nonatomic, readwrite) NSUInteger otherCount;
@property(nonatomic, readwrite) NSUInteger speakerCount;
@property(nonatomic, readwrite, copy) NSDictionary<NSNumber *, NSNumber *> *categoryCounts;
@property(nonatomic, readwrite, copy) NSDictionary<NSNumber *, CSMessageStatisticsSpeaker *> *categoryLeaders;
@property(nonatomic, readwrite, strong, nullable) CSMessageStatisticsSpeaker *questionLeader;
@property(nonatomic, readwrite, strong, nullable) CSMessageStatisticsSpeaker *shareRequestLeader;
@property(nonatomic, readwrite) uint64_t transferAmountTotalFen;
@property(nonatomic, readwrite) NSUInteger transferAmountRecognizedCount;
@property(nonatomic, readwrite, copy) NSArray<CSMessageStatisticsSpeaker *> *ranking;
@property(nonatomic, readwrite, copy) NSArray<CSMessageStatisticsSpeaker *> *top10;
@property(nonatomic, readwrite, copy, nullable) NSArray<NSString *> *silentMemberIDs;
@end

@implementation CSMessageStatisticsResult
@end

// One node per observed identity. Parent links collapse transitively when a
// later copy supplies both aliases for previously separate messages.
@interface CSMessageStatisticsIdentity : NSObject
@property(nonatomic, strong, nullable) CSMessageStatisticsIdentity *parent;
@property(nonatomic) NSUInteger rank;
@property(nonatomic, strong, nullable) CSMessageStatisticsRecord *record;
@property(nonatomic) CSMessageStatisticsTextSignals textSignals;
@property(nonatomic) uint64_t transferAmountFen;
@property(nonatomic) BOOL conflictingTransferAmount;
- (void)mergeTransferAmount:(uint64_t)fen conflicting:(BOOL)conflicting;
@end

@implementation CSMessageStatisticsIdentity
- (void)mergeTransferAmount:(uint64_t)fen conflicting:(BOOL)conflicting {
    if (conflicting || (fen && self.transferAmountFen && fen!=self.transferAmountFen)) self.conflictingTransferAmount=YES;
    if (fen && !self.transferAmountFen) self.transferAmountFen=fen;
}
@end

static CSMessageStatisticsIdentity *CSMessageStatisticsRoot(CSMessageStatisticsIdentity *identity) {
    while (identity.parent) {
        if (identity.parent.parent) identity.parent=identity.parent.parent;
        identity=identity.parent;
    }
    return identity;
}

// Prefer metadata carrying the server ID and richer classification. Resolve
// malformed conflicts by time and sender to keep results independent of order.
static CSMessageStatisticsRecord *CSMessageStatisticsPreferredRecord(CSMessageStatisticsRecord *first,
                                                                   CSMessageStatisticsRecord *second) {
    if (!first) return second;
    if (!second) return first;
    if ((first.serverID!=0)!=(second.serverID!=0)) return first.serverID ? first : second;
    if ((first.category==CSMessageStatisticsCategoryOther)!=(second.category==CSMessageStatisticsCategoryOther))
        return first.category==CSMessageStatisticsCategoryOther ? second : first;
    if (first.timestamp!=second.timestamp) return first.timestamp<second.timestamp ? first : second;
    NSComparisonResult senderOrder=[first.senderID compare:second.senderID options:NSLiteralSearch];
    if (senderOrder!=NSOrderedSame) return senderOrder==NSOrderedAscending ? first : second;
    return first.category<=second.category ? first : second;
}

@interface CSMessageStatisticsAggregate : NSObject
@property(nonatomic) NSUInteger count;
@property(nonatomic) int64_t latestTimestamp;
@property(nonatomic, strong) NSMutableSet<NSDate *> *days;
- (void)addTimestamp:(int64_t)timestamp day:(NSDate *)day;
- (CSMessageStatisticsSpeaker *)speakerWithID:(NSString *)senderID denominator:(NSUInteger)denominator;
@end

@implementation CSMessageStatisticsAggregate
- (instancetype)init {
    if ((self=[super init])) _days=[NSMutableSet set];
    return self;
}
- (void)addTimestamp:(int64_t)timestamp day:(NSDate *)day {
    self.latestTimestamp=self.count ? MAX(self.latestTimestamp,timestamp) : timestamp;
    self.count++;
    [self.days addObject:day];
}
- (CSMessageStatisticsSpeaker *)speakerWithID:(NSString *)senderID denominator:(NSUInteger)denominator {
    CSMessageStatisticsSpeaker *speaker=[CSMessageStatisticsSpeaker new];
    speaker.senderID=senderID;
    speaker.messageCount=self.count;
    speaker.activeDayCount=self.days.count;
    speaker.latestTimestamp=self.latestTimestamp;
    speaker.share=denominator ? (double)self.count/denominator : 0;
    return speaker;
}
@end

@interface CSMessageStatisticsAggregator ()
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic) BOOL group;
@property(nonatomic, strong) CSMessageStatisticsRange *range;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, CSMessageStatisticsIdentity *> *serverAliases;
@property(nonatomic, strong) NSMutableDictionary<NSString *, CSMessageStatisticsIdentity *> *localAliases;
@property(nonatomic, strong) NSMutableSet<CSMessageStatisticsIdentity *> *identities;
@end

@implementation CSMessageStatisticsAggregator
- (instancetype)initWithAccountID:(NSString *)accountID conversationID:(NSString *)conversationID group:(BOOL)group
                            range:(CSMessageStatisticsRange *)range {
    if ((self=[super init])) {
        _accountID=[accountID copy];
        _conversationID=[conversationID copy];
        _group=group;
        _range=range;
        _serverAliases=[NSMutableDictionary dictionary];
        _localAliases=[NSMutableDictionary dictionary];
        _identities=[NSMutableSet set];
    }
    return self;
}

- (BOOL)addRecord:(CSMessageStatisticsRecord *)record {
    if (!record.senderID.length || ![self.range containsTimestamp:record.timestamp]) return NO;
    if (!self.group && ![record.senderID isEqualToString:self.accountID] && ![record.senderID isEqualToString:self.conversationID])
        return NO;
    // The account and conversation are fixed for this aggregator, so local IDs
    // require only the timestamp here to distinguish historical reuse.
    NSNumber *serverKey=record.serverID ? @(record.serverID) : nil;
    NSString *localKey=record.localID ? [NSString stringWithFormat:@"%llu|%lld",
        (unsigned long long)record.localID,(long long)record.timestamp] : nil;
    CSMessageStatisticsIdentity *serverRoot=serverKey ? CSMessageStatisticsRoot(self.serverAliases[serverKey]) : nil;
    CSMessageStatisticsIdentity *localRoot=localKey ? CSMessageStatisticsRoot(self.localAliases[localKey]) : nil;
    CSMessageStatisticsIdentity *root=serverRoot ?: localRoot;
    if (!root) {
        root=[CSMessageStatisticsIdentity new];
        [self.identities addObject:root];
    } else if (serverRoot && localRoot && serverRoot!=localRoot) {
        CSMessageStatisticsIdentity *child=localRoot;
        if (root.rank<child.rank) {
            root=localRoot;
            child=serverRoot;
        }
        if (root.rank==child.rank) root.rank++;
        root.record=CSMessageStatisticsPreferredRecord(root.record,child.record);
        root.textSignals|=child.textSignals;
        [root mergeTransferAmount:child.transferAmountFen conflicting:child.conflictingTransferAmount];
        child.record=nil;
        child.parent=root;
        [self.identities removeObject:child];
    }
    root.record=CSMessageStatisticsPreferredRecord(root.record,record);
    root.textSignals|=record.textSignals;
    [root mergeTransferAmount:record.transferAmountFen conflicting:NO];
    if (serverKey) self.serverAliases[serverKey]=root;
    if (localKey) self.localAliases[localKey]=root;
    return YES;
}

static NSComparisonResult CSMessageStatisticsCompareSpeakers(CSMessageStatisticsSpeaker *first, CSMessageStatisticsSpeaker *second) {
    if (first.messageCount!=second.messageCount)
        return first.messageCount>second.messageCount ? NSOrderedAscending : NSOrderedDescending;
    return [first.senderID compare:second.senderID options:NSLiteralSearch];
}

static void CSMessageStatisticsAddToBucket(NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *bucket,
    CSMessageStatisticsRecord *record, NSDate *day) {
    CSMessageStatisticsAggregate *speaker=bucket[record.senderID];
    if (!speaker) bucket[record.senderID]=speaker=[CSMessageStatisticsAggregate new];
    [speaker addTimestamp:record.timestamp day:day];
}

static CSMessageStatisticsSpeaker *CSMessageStatisticsLeader(NSDictionary<NSString *, CSMessageStatisticsAggregate *> *bucket,
    NSUInteger denominator) {
    __block CSMessageStatisticsSpeaker *leader=nil;
    [bucket enumerateKeysAndObjectsUsingBlock:^(NSString *senderID, CSMessageStatisticsAggregate *speaker, BOOL *stop) {
        (void)stop;
        CSMessageStatisticsSpeaker *candidate=[speaker speakerWithID:senderID denominator:denominator];
        if (!leader || CSMessageStatisticsCompareSpeakers(candidate,leader)==NSOrderedAscending) leader=candidate;
    }];
    return leader;
}

- (CSMessageStatisticsResult *)resultWithCurrentMemberIDs:(NSArray<NSString *> *)memberIDs {
    NSUInteger totalCount=self.identities.count;
    NSCalendar *calendar=CSMessageStatisticsCalendar(self.range.timeZone);
    NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *speakers=[NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *> *byCategory=[NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *questions=[NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *shareRequests=[NSMutableDictionary dictionary];
    NSUInteger questionCount=0, shareRequestCount=0, recognizedTransfers=0;
    uint64_t transferAmount=0;
    BOOL transferOverflow=NO;
    NSUInteger categoryTotals[CSMessageStatisticsCategoryCount]={0};
    for (CSMessageStatisticsIdentity *identity in self.identities) {
        CSMessageStatisticsRecord *record=identity.record;
        NSDate *day=[calendar startOfDayForDate:[NSDate dateWithTimeIntervalSince1970:record.timestamp]];
        CSMessageStatisticsAddToBucket(speakers,record,day);

        categoryTotals[record.category]++;
        NSNumber *category=@(record.category);
        NSMutableDictionary<NSString *, CSMessageStatisticsAggregate *> *categorySpeakers=byCategory[category];
        if (!categorySpeakers) byCategory[category]=categorySpeakers=[NSMutableDictionary dictionary];
        CSMessageStatisticsAddToBucket(categorySpeakers,record,day);

        if (record.category==CSMessageStatisticsCategoryText) {
            if (identity.textSignals & CSMessageStatisticsTextSignalQuestion) {
                CSMessageStatisticsAddToBucket(questions,record,day);
                questionCount++;
            }
            if (identity.textSignals & CSMessageStatisticsTextSignalShareRequest) {
                CSMessageStatisticsAddToBucket(shareRequests,record,day);
                shareRequestCount++;
            }
        }
        if (record.category==CSMessageStatisticsCategoryTransfer && identity.transferAmountFen && !identity.conflictingTransferAmount) {
            if (identity.transferAmountFen>UINT64_MAX-transferAmount) transferOverflow=YES;
            else transferAmount+=identity.transferAmountFen;
            recognizedTransfers++;
        }
    }

    NSMutableArray<CSMessageStatisticsSpeaker *> *ranking=[NSMutableArray arrayWithCapacity:speakers.count];
    [speakers enumerateKeysAndObjectsUsingBlock:^(NSString *senderID, CSMessageStatisticsAggregate *speaker, BOOL *stop) {
        [ranking addObject:[speaker speakerWithID:senderID denominator:totalCount]];
    }];
    [ranking sortUsingComparator:^NSComparisonResult(CSMessageStatisticsSpeaker *first, CSMessageStatisticsSpeaker *second) {
        return CSMessageStatisticsCompareSpeakers(first,second);
    }];

    NSMutableDictionary<NSNumber *, NSNumber *> *categoryCounts=[NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, CSMessageStatisticsSpeaker *> *categoryLeaders=[NSMutableDictionary dictionary];
    for (NSUInteger index=0;index<CSMessageStatisticsCategoryCount;index++) {
        NSNumber *category=@(index);
        NSUInteger categoryTotal=categoryTotals[index];
        categoryCounts[category]=@(categoryTotal);
        CSMessageStatisticsSpeaker *leader=CSMessageStatisticsLeader(byCategory[category],categoryTotal);
        if (leader) categoryLeaders[category]=leader;
    }

    CSMessageStatisticsResult *result=[CSMessageStatisticsResult new];
    result.totalCount=totalCount;
    result.selfCount=speakers[self.accountID].count;
    result.otherCount=totalCount-result.selfCount;
    result.speakerCount=ranking.count;
    result.ranking=ranking;
    result.top10=[ranking subarrayWithRange:NSMakeRange(0,MIN(10,ranking.count))];
    result.categoryCounts=categoryCounts;
    result.categoryLeaders=categoryLeaders;
    result.questionLeader=CSMessageStatisticsLeader(questions,questionCount);
    result.shareRequestLeader=CSMessageStatisticsLeader(shareRequests,shareRequestCount);
    result.transferAmountRecognizedCount=transferOverflow ? 0 : recognizedTransfers;
    result.transferAmountTotalFen=transferOverflow ? 0 : transferAmount;
    if (self.group && memberIDs) {
        NSMutableSet<NSString *> *silent=[NSMutableSet set];
        for (NSString *memberID in memberIDs) {
            if (memberID.length && !speakers[memberID]) [silent addObject:memberID];
        }
        result.silentMemberIDs=[silent.allObjects sortedArrayUsingComparator:^NSComparisonResult(NSString *first, NSString *second) {
            return [first compare:second options:NSLiteralSearch];
        }];
    }
    return result;
}
@end
