#import <Foundation/Foundation.h>
#import <math.h>
#import "CSMessageStatisticsPolicy.h"

static NSUInteger checks, failures;
static void Check(BOOL condition, NSString *message) {
    checks++;
    if (!condition) {
        failures++;
        fprintf(stderr,"FAIL: %s\n",message.UTF8String);
    }
}

static NSDate *LocalDate(NSTimeZone *zone, NSInteger year, NSInteger month, NSInteger day, NSInteger hour) {
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=zone;
    NSDateComponents *parts=[NSDateComponents new];
    parts.year=year;
    parts.month=month;
    parts.day=day;
    parts.hour=hour;
    return [calendar dateFromComponents:parts];
}

static int64_t Timestamp(NSDate *date) {
    return date.timeIntervalSince1970;
}

static void TestDateRanges(void) {
    NSTimeZone *newYork=[NSTimeZone timeZoneWithName:@"America/New_York"];
    NSDate *now=LocalDate(newYork,2026,3,8,12);
    CSMessageStatisticsRange *today=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetToday now:now timeZone:newYork];
    int64_t start=Timestamp(today.startDate);
    int64_t end=Timestamp(today.endDate);
    Check(end-start==23*3600,@"today follows the DST-shortened local day");
    Check(![today containsTimestamp:start-1] && [today containsTimestamp:start],@"start boundary is inclusive");
    Check([today containsTimestamp:end-1] && ![today containsTimestamp:end],@"end boundary is exclusive");
    Check([today.timeZone isEqual:newYork] && [today.now isEqual:now],@"range pins the time zone and scan time");
    CSMessageStatisticsRange *yesterday=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetYesterday now:now timeZone:newYork];
    Check([yesterday.startDate isEqual:LocalDate(newYork,2026,3,7,0)] && [yesterday.endDate isEqual:today.startDate],@"yesterday is the previous full calendar day");
    CSMessageStatisticsRange *week=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetLast7Days now:now timeZone:newYork];
    Check([week.startDate isEqual:LocalDate(newYork,2026,3,2,0)] && [week.endDate isEqual:today.endDate],@"last seven days includes today and six prior dates");
    CSMessageStatisticsRange *month=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetLast30Days now:now timeZone:newYork];
    Check([month.startDate isEqual:LocalDate(newYork,2026,2,7,0)] && [month.endDate isEqual:today.endDate],@"last thirty days includes today and twenty-nine prior dates");
    NSDate *first=LocalDate(newYork,2026,3,6,18);
    CSMessageStatisticsRange *custom=[CSMessageStatisticsRange rangeFromDay:first throughDay:now now:now timeZone:newYork];
    Check([custom.startDate isEqual:LocalDate(newYork,2026,3,6,0)] && [custom.endDate isEqual:today.endDate],@"custom date range covers the full end day");
    Check(![CSMessageStatisticsRange rangeFromDay:now throughDay:first now:now timeZone:newYork],@"custom range rejects reversed days");
    NSTimeZone *shanghai=[NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    CSMessageStatisticsRange *shanghaiToday=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetToday now:now timeZone:shanghai];
    Check(![shanghaiToday.startDate isEqual:today.startDate],@"different pinned time zones produce different epoch boundaries");
}

static void TestCategories(void) {
    struct {
        NSUInteger type, innerType, paymentSubtype;
        CSMessageStatisticsCategory category;
    } cases[]={
        {1,0,0,CSMessageStatisticsCategoryText},
        {3,0,0,CSMessageStatisticsCategoryImage},
        {34,0,0,CSMessageStatisticsCategoryVoice},
        {42,0,0,CSMessageStatisticsCategoryContact},
        {43,0,0,CSMessageStatisticsCategoryVideo},
        {47,0,0,CSMessageStatisticsCategorySticker},
        {48,0,0,CSMessageStatisticsCategoryLocation},
        {50,0,0,CSMessageStatisticsCategoryCall},
        {49,5,0,CSMessageStatisticsCategoryLink},
        {49,6,0,CSMessageStatisticsCategoryFile},
        {49,57,0,CSMessageStatisticsCategoryText},
        {49,62,0,CSMessageStatisticsCategoryTap},
        {49,76,0,CSMessageStatisticsCategoryMusic},
        {49,2000,1,CSMessageStatisticsCategoryTransfer},
        {49,2000,8,CSMessageStatisticsCategoryTransfer},
        {49,2000,4,CSMessageStatisticsCategoryOther},
        {49,2001,0,CSMessageStatisticsCategoryRedPacket},
        {62,0,0,CSMessageStatisticsCategoryOther},
        {9999,0,0,CSMessageStatisticsCategoryOther},
    };
    for (NSUInteger index=0;index<sizeof(cases)/sizeof(cases[0]);index++) {
        Check(CSMessageStatisticsIsOrdinaryMessageType(cases[index].type),@"known and unknown ordinary type are accepted");
        Check(CSMessageStatisticsCategoryForTypes(cases[index].type,cases[index].innerType,cases[index].paymentSubtype)==cases[index].category,
              [NSString stringWithFormat:@"type %lu subtype %lu maps to expected category",
                (unsigned long)cases[index].type,(unsigned long)cases[index].innerType]);
    }
    Check(!CSMessageStatisticsIsOrdinaryMessageType(0) && !CSMessageStatisticsIsOrdinaryMessageType(10000) &&
          !CSMessageStatisticsIsOrdinaryMessageType(10002),@"invalid and system types are outside ordinary statistics");
    Check([CSMessageStatisticsCategoryName(CSMessageStatisticsCategoryCount) isEqualToString:@"其他"],@"unrecognized category has a fallback name");
}

static CSMessageStatisticsRecord *Record(NSString *sender, int64_t timestamp, uint64_t local, uint64_t server,
                                         CSMessageStatisticsCategory category) {
    return [[CSMessageStatisticsRecord alloc] initWithSenderID:sender timestamp:timestamp localID:local serverID:server category:category];
}

static CSMessageStatisticsAggregator *Aggregator(BOOL group, CSMessageStatisticsRange *range) {
    return [[CSMessageStatisticsAggregator alloc] initWithAccountID:@"self" conversationID:group ? @"room@chatroom" : @"other" group:group range:range];
}

static void TestPrivateAndAliases(CSMessageStatisticsRange *range) {
    int64_t start=Timestamp(range.startDate);
    int64_t end=Timestamp(range.endDate);
    NSArray<CSMessageStatisticsRecord *> *records=@[
        Record(@"self",start,4,0,CSMessageStatisticsCategoryText),
        Record(@"self",start,0,UINT64_MAX,CSMessageStatisticsCategoryOther),
        Record(@"self",start,4,UINT64_MAX,CSMessageStatisticsCategoryText),
        Record(@"self",start+1,4,0,CSMessageStatisticsCategoryImage),
        Record(@"other",start,5,6,CSMessageStatisticsCategoryText),
        Record(@"other",end-1,7,8,CSMessageStatisticsCategoryCount),
        Record(@"other",end-1,0,0,CSMessageStatisticsCategoryVoice),
        Record(@"other",end-1,0,0,CSMessageStatisticsCategoryVoice),
    ];
    for (NSNumber *reversed in @[@NO,@YES]) {
        CSMessageStatisticsAggregator *aggregator=Aggregator(NO,range);
        NSEnumerator *ordered=reversed.boolValue ? records.reverseObjectEnumerator : records.objectEnumerator;
        for (CSMessageStatisticsRecord *record in ordered)
            Check([aggregator addRecord:record],@"visible record is accepted");
        Check(![aggregator addRecord:Record(@"other",end,9,9,CSMessageStatisticsCategoryText)],@"end boundary is excluded");
        Check(![aggregator addRecord:Record(@"unexpected",start,9,9,CSMessageStatisticsCategoryText)],@"private stats accept only the pinned participants");
        Check(![aggregator addRecord:Record(@"",start,9,9,CSMessageStatisticsCategoryText)],@"a record requires a sender");

        CSMessageStatisticsResult *result=[aggregator resultWithCurrentMemberIDs:@[@"silent"]];
        Check(result.totalCount==6 && result.selfCount==2 && result.otherCount==4,@"alias bridge merges two prior rows and preserves local ID reuse and identifier-less messages");
        Check(result.speakerCount==2 && [result.ranking.firstObject.senderID isEqualToString:@"other"],@"private rows rank by true send count");
        Check(result.silentMemberIDs==nil,@"private results omit group-only roster");
        Check([result.categoryCounts[@(CSMessageStatisticsCategoryText)] unsignedIntegerValue]==2 &&
              [result.categoryCounts[@(CSMessageStatisticsCategoryOther)] unsignedIntegerValue]==1 &&
              [result.categoryCounts[@(CSMessageStatisticsCategoryVoice)] unsignedIntegerValue]==2,@"duplicates retain known category and invalid categories enter Other");
        Check([result.categoryLeaders[@(CSMessageStatisticsCategoryText)].senderID isEqualToString:@"other"],@"equal category counts resolve by stable sender ID");
    }
}

static void TestGroupRanking(CSMessageStatisticsRange *range) {
    int64_t start=Timestamp(range.startDate);
    int64_t end=Timestamp(range.endDate);
    CSMessageStatisticsAggregator *aggregator=Aggregator(YES,range);
    for (NSUInteger index=0;index<12;index++) {
        NSString *sender=[NSString stringWithFormat:@"member%02lu",(unsigned long)index];
        [aggregator addRecord:Record(sender,start+index,index+1,100+index,CSMessageStatisticsCategoryText)];
    }
    [aggregator addRecord:Record(@"member11",start+100,20,200,CSMessageStatisticsCategoryImage)];
    [aggregator addRecord:Record(@"member11",end-1,21,201,CSMessageStatisticsCategoryImage)];
    [aggregator addRecord:Record(@"self",end-1,22,202,CSMessageStatisticsCategoryOther)];

    NSArray *roster=@[@"member01",@"member11",@"member20",@"member21",@"member20",@"", @"self"];
    CSMessageStatisticsResult *result=[aggregator resultWithCurrentMemberIDs:roster];
    Check(result.totalCount==15 && result.selfCount==1 && result.otherCount==14,@"aggregate uses a shared total");
    Check(result.speakerCount==13 && result.ranking.count==13 && result.top10.count==10,@"Top 10 is a prefix of the full speaker ranking");
    Check([result.ranking[1].senderID isEqualToString:@"member00"] && [result.top10.lastObject.senderID isEqualToString:@"member08"],@"equal rank counts have stable lexical order");
    CSMessageStatisticsSpeaker *first=result.ranking.firstObject;
    Check([first.senderID isEqualToString:@"member11"] && first.messageCount==3 && first.activeDayCount==2 &&
          first.latestTimestamp==end-1 && fabs(first.share-.2)<.00001,@"speaker count, share, day count and latest timestamp use the selected range");
    CSMessageStatisticsSpeaker *imageLeader=result.categoryLeaders[@(CSMessageStatisticsCategoryImage)];
    Check([imageLeader.senderID isEqualToString:@"member11"] && imageLeader.messageCount==2 && imageLeader.activeDayCount==2 &&
          imageLeader.latestTimestamp==end-1 && imageLeader.share==1,@"category leader uses its own days, count and denominator");
    NSUInteger categorySum=0;
    for (NSNumber *count in result.categoryCounts.allValues) categorySum+=count.unsignedIntegerValue;
    Check(categorySum==result.totalCount,@"base category totals account for every accepted message");
    Check([result.silentMemberIDs isEqualToArray:@[@"member20",@"member21"]],@"silent roster subtracts speakers and removes repeat IDs");
    Check([aggregator resultWithCurrentMemberIDs:nil].silentMemberIDs==nil,@"unavailable roster remains unavailable");
    Check([[aggregator resultWithCurrentMemberIDs:@[]].silentMemberIDs isEqualToArray:@[]],@"known empty roster remains an empty result");
    CSMessageStatisticsResult *empty=[Aggregator(YES,range) resultWithCurrentMemberIDs:@[@"member01"]];
    Check(empty.totalCount==0 && empty.ranking.count==0 && empty.categoryLeaders.count==0 &&
          [empty.silentMemberIDs isEqualToArray:@[@"member01"]],@"an empty scan has no synthetic speaker or category leader");
}

static void TestAdditionalMetrics(CSMessageStatisticsRange *range) {
    CSMessageStatisticsTextSignals question=CSMessageStatisticsTextSignalQuestion;
    CSMessageStatisticsTextSignals request=CSMessageStatisticsTextSignalShareRequest;
    Check(CSMessageStatisticsTextSignalsForText(@"什么时候到？")==question,@"plain question mark identifies a question");
    Check(CSMessageStatisticsTextSignalsForText(@"能发我链接吗？")== (question|request),@"a single text can match both metrics");
    Check(CSMessageStatisticsTextSignalsForText(@"求原文")==request,@"explicit wording can request a share without question punctuation");
    Check(CSMessageStatisticsTextSignalsForText(@"我发了链接")==0,@"mentioning a link does not imply a request");
    Check(CSMessageStatisticsTextSignalsForText(@"链接在 https://example.com/page?v=1")==0,@"URL parameters do not turn a statement into a question");
    Check(CSMessageStatisticsTransferFen(@"￥1.15",@"115",@"CNY")==115,@"matched transfer fields convert to the same integer cents");
    Check(CSMessageStatisticsTransferFen(@"人民币 1.2 元",nil,nil)==120,@"explicit yuan notation supplies currency and scale");
    Check(CSMessageStatisticsTransferFen(nil,@"15",@"CNY")==15,@"an explicit CNY total fee is in cents");
    Check(CSMessageStatisticsTransferFen(@"¥1.15",nil,nil)==0,@"ambiguous currency symbol alone is insufficient");
    Check(CSMessageStatisticsTransferFen(@"¥1.15",@"115",@"JPY")==0,@"foreign currency is excluded");
    Check(CSMessageStatisticsTransferFen(@"¥1.15",@"116",@"CNY")==0,@"conflicting fee fields are excluded");
    Check(CSMessageStatisticsTransferFen(@"¥1.125",nil,@"CNY")==0,@"amounts with sub-cent precision are excluded");

    int64_t start=Timestamp(range.startDate);
    CSMessageStatisticsAggregator *aggregator=Aggregator(YES,range);
    for (NSNumber *reverse in @[@NO,@YES]) {
        aggregator=Aggregator(YES,range);
        NSArray *records=@[
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"a" timestamp:start localID:1 serverID:0 category:CSMessageStatisticsCategoryText textSignals:question transferAmountFen:0],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"a" timestamp:start localID:1 serverID:10 category:CSMessageStatisticsCategoryText textSignals:question|request transferAmountFen:0],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"b" timestamp:start localID:2 serverID:20 category:CSMessageStatisticsCategoryText textSignals:question transferAmountFen:0],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"a" timestamp:start localID:3 serverID:30 category:CSMessageStatisticsCategoryTransfer textSignals:0 transferAmountFen:125],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"a" timestamp:start localID:4 serverID:30 category:CSMessageStatisticsCategoryTransfer textSignals:0 transferAmountFen:125],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"b" timestamp:start localID:5 serverID:50 category:CSMessageStatisticsCategoryTransfer textSignals:0 transferAmountFen:500],
            [[CSMessageStatisticsRecord alloc] initWithSenderID:@"b" timestamp:start localID:5 serverID:50 category:CSMessageStatisticsCategoryTransfer textSignals:0 transferAmountFen:600],
            Record(@"b",start,6,60,CSMessageStatisticsCategoryTap),
            Record(@"b",start,7,70,CSMessageStatisticsCategoryRedPacket),
        ];
        NSEnumerator *ordered=reverse.boolValue ? records.reverseObjectEnumerator : records.objectEnumerator;
        for (CSMessageStatisticsRecord *record in ordered) [aggregator addRecord:record];
        CSMessageStatisticsResult *result=[aggregator resultWithCurrentMemberIDs:nil];
        Check(result.totalCount==6 && result.questionLeader.messageCount==1 && [result.questionLeader.senderID isEqual:@"a"],@"question leader counts deduplicated messages and applies stable tie order");
        Check(result.shareRequestLeader.messageCount==1 && [result.shareRequestLeader.senderID isEqual:@"a"],@"duplicate metadata supplements a single share request");
        Check(result.transferAmountTotalFen==125 && result.transferAmountRecognizedCount==1,@"transfer total counts duplicates once and excludes conflicting amounts");
        Check(result.categoryLeaders[@(CSMessageStatisticsCategoryTap)].messageCount==1 &&
              result.categoryLeaders[@(CSMessageStatisticsCategoryRedPacket)].messageCount==1 &&
              result.categoryLeaders[@(CSMessageStatisticsCategoryTransfer)].messageCount==1,@"single sender category ranking uses deduplicated events");
    }
}

int main(void) {
    @autoreleasepool {
        TestDateRanges();
        TestCategories();
        NSTimeZone *timeZone=[NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
        NSDate *now=LocalDate(timeZone,2026,12,8,12);
        CSMessageStatisticsRange *range=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetLast7Days now:now timeZone:timeZone];
        TestPrivateAndAliases(range);
        TestGroupRanking(range);
        TestAdditionalMetrics(range);
        printf("Message statistics policy: %lu checks, %lu failures\n",(unsigned long)checks,(unsigned long)failures);
    }
    return failures ? 1 : 0;
}
