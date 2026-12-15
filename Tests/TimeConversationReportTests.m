// All messages are synthetic. No native services, accounts or database access.
#import "CSTimeConversationReport.h"

static NSCalendar *cal;
static NSDate *Monday;
static NSDate *Day(NSInteger offset) {
    return [cal dateByAddingUnit:NSCalendarUnitDay value:offset toDate:Monday options:0];
}
static NSUInteger checks;
#define Check(x) do { ++checks; if (!(x)) { fprintf(stderr,"FAIL at line %d: %s\n",__LINE__,#x); abort(); } } while (0)
static void Add(CSTimeConversationReport *report, NSString *sender, NSDate *day, NSInteger second,
                CSMessageStatisticsCategory category, NSString *text) {
    static NSUInteger n;
    CSMessageStatisticsRecord *r=[[CSMessageStatisticsRecord alloc] initWithSenderID:sender
        timestamp:(int64_t)day.timeIntervalSince1970+second localID:++n serverID:0 category:category];
    [report addRecord:r body:text];
}
static CSTimeConversationReport *Report(NSDate *start, NSDate *end) {
    return [[CSTimeConversationReport alloc] initWithCalendar:cal account:@"me" start:start end:end];
}

int main(void) { @autoreleasepool {
    cal=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone=[NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    Monday=[cal dateWithEra:1 year:2026 month:12 day:14 hour:0 minute:0 second:0 nanosecond:0];
    CSTimeConversationReport *report=Report(Monday,Day(7));
    Add(report,@"me",Monday,-1,CSMessageStatisticsCategoryImage,nil);
    Add(report,@"me",Monday,84600,CSMessageStatisticsCategoryText,@"晚安晚安");
    Add(report,@"other",Day(1),0,CSMessageStatisticsCategoryImage,@"晚安");
    Add(report,@"me",Day(1),1800,CSMessageStatisticsCategoryImage,nil);
    Add(report,@"other",Day(1),3601,CSMessageStatisticsCategoryText,@"晚安");
    Add(report,@"other",Day(1),4000,CSMessageStatisticsCategoryImage,nil);
    Add(report,@"other",Day(3),0,CSMessageStatisticsCategoryText,@"晚安");
    for (NSUInteger i=0;i<12;++i) Add(report,@"me",Day(6),i*900,CSMessageStatisticsCategorySticker,nil);
    Add(report,@"me",Day(7),0,CSMessageStatisticsCategoryText,@"晚安");
    [report finish];
    Check([report.goodNights[@"me"] integerValue]==1 && [report.goodNights[@"other"] integerValue]==2);
    Check([report.images[@"me"] integerValue]==1 && [report.images[@"other"] integerValue]==2);
    Check([report.longestStart isEqual:[Monday dateByAddingTimeInterval:84600]]);
    Check([report.longestEnd isEqual:[Day(1) dateByAddingTimeInterval:1800]]);
    Check(report.longestDuration==3600 && report.longestMessageCount==3);
    Check(report.halfDays==3 && report.earlierCount==5 && report.laterCount==12);
    NSArray *expected=@[@1,@4,@0,@1,@0,@0,@12];
    Check([report.weekdayCounts isEqual:expected] && [report.trendCounts isEqual:expected]);
    Check([report.trendDates[0] isEqual:Monday] && [report.trendDates[6] isEqual:Day(6)]);
    Add(report,@"me",Monday,20,CSMessageStatisticsCategoryText,@"晚安");[report finish];
    Check([report.goodNights[@"me"] integerValue]==1);
    report=Report(Monday,Day(30));
    for (NSUInteger i=0;i<3;++i) {
        Add(report,@"me",Monday,i*2,CSMessageStatisticsCategoryText,@"咖啡 咖啡，好的！");
        Add(report,@"room_a",Monday,i*2+1,CSMessageStatisticsCategoryText,@"谢谢你");
    }
    for (NSUInteger i=0;i<2;++i) {
        Add(report,@"room_b",Day(1),i*5,CSMessageStatisticsCategoryText,@"地址 https://example.org");
        Add(report,@"room_b",Day(1),i*5+1,CSMessageStatisticsCategoryText,@"邮箱 test@example.org");
        Add(report,@"room_b",Day(1),i*5+2,CSMessageStatisticsCategoryText,@"手机号  13900000000");
        Add(report,@"room_b",Day(1),i*5+3,CSMessageStatisticsCategoryText,@"密码很重要");
        Add(report,@"room_b",Day(1),i*5+4,CSMessageStatisticsCategoryText,@"我们 咖啡");
    }
    Add(report,@"room_a",Day(2),0,CSMessageStatisticsCategoryImage,nil);
    Add(report,@"room_b",Day(2),0,CSMessageStatisticsCategoryImage,nil);
    Add(report,@"room_b",Day(29),0,CSMessageStatisticsCategoryText,@"晚安");
    [report finish];
    Check([report.myWords[@"咖啡"] integerValue]==3 && [report.otherWords[@"咖啡"] integerValue]==2);
    Check([report.myPhrases[@"咖啡 咖啡，好的"] integerValue]==3);
    Check([report.otherPhrases[@"谢谢你"] integerValue]==3 && report.otherPhrases.count==2);
    Check(!report.otherWords[@"我们"] && !report.otherWords[@"密码"] && !report.otherWords[@"邮箱"]);
    Check([report.images[@"room_a"] integerValue]==1 && [report.images[@"room_b"] integerValue]==1);
    Check([report.goodNights[@"room_b"] integerValue]==1 && !report.goodNights[@"me"]);
    Check(report.longestMessageCount==6 && report.longestDuration==5);
    Check(report.trendDates.count==10 && report.trendCounts.count==10);
    Check([report.trendCounts.firstObject integerValue]==18 && [report.trendCounts.lastObject integerValue]==1);
    Check(report.earlierCount==18 && report.laterCount==1);
    report=Report([NSDate dateWithTimeIntervalSince1970:1],Day(9));
    [report finish];
    Check(!report.longestStart && !report.longestEnd && !report.trendCounts.count);
    report=Report([NSDate dateWithTimeIntervalSince1970:1],Day(9));
    Add(report,@"me",Monday,33,CSMessageStatisticsCategoryText,@"今天");
    Add(report,@"me",Day(4),233,CSMessageStatisticsCategoryText,@"今天");
    [report finish];
    Check(!report.longestStart && !report.longestEnd && report.trendCounts.count==5);
    cal.timeZone=[NSTimeZone timeZoneWithName:@"America/New_York"];
    Monday=[cal dateWithEra:1 year:2026 month:3 day:2 hour:0 minute:0 second:0 nanosecond:0];
    report=Report(Monday,Day(9));
    Add(report,@"me",Day(6),7199,CSMessageStatisticsCategoryText,nil);
    Add(report,@"other",Day(6),7201,CSMessageStatisticsCategoryText,nil);
    Add(report,@"other",Day(7),0,CSMessageStatisticsCategoryText,nil);
    [report finish];
    Check(report.longestDuration==2 && report.longestMessageCount==2);
    Check([report.weekdayCounts[6] integerValue]==2 && [report.weekdayCounts[0] integerValue]==1);
    Check([report.trendDates[7] isEqual:Day(7)] && [report.trendCounts[7] integerValue]==1);
    report=Report(Monday,Day(365));
    for (NSInteger i=0;i<4500;i++) {
        NSString *text=[NSString stringWithFormat:@"coffee %c%c%c",(int)('a'+i/676),(int)('a'+i/26%26),(int)('a'+i%26)];
        Add(report,@"me",Monday,i,CSMessageStatisticsCategoryText,text);
        Add(report,@"me",Monday,i,CSMessageStatisticsCategoryText,text);
    }
    [report finish];
    Check(report.myWords.count<=20 && report.myPhrases.count==20 && report.otherPhrases.count==0);
    Check([report.myWords[@"coffee"] integerValue]==9000);
    printf("PASS %lu checks of conversation report, synthetic records only.\n",(unsigned long)checks);
}return 0;}
