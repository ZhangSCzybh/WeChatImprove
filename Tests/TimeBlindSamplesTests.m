#import "CSTimeBlindSamples.h"

static NSCalendar *calendar;
static NSDate *Day(NSInteger month,NSInteger day,NSInteger hour,NSInteger minute) {
    return [calendar dateWithEra:1 year:2026 month:month day:day hour:hour minute:minute second:0 nanosecond:0];
}
static void Add(CSTimeBlindSamples *pool,NSDate *date,NSString *sender,uint64_t local,uint64_t server,
                CSMessageStatisticsCategory category,NSString *body) {
    CSMessageStatisticsRecord *r=[[CSMessageStatisticsRecord alloc] initWithSenderID:sender
        timestamp:(int64_t)date.timeIntervalSince1970 localID:local serverID:server category:category];
    [pool addRecord:r body:body];
}
static void Text(CSTimeBlindSamples *pool,NSDate *date,NSString *sender,uint64_t local) {
    Add(pool,date,sender,local,0,CSMessageStatisticsCategoryText,@"晚安");
}
static void Boundaries(void) {
    CSTimeBlindSamples *p=[[CSTimeBlindSamples alloc] initWithCalendar:calendar referenceDate:Day(12,15,13,0)];
    Text(p,Day(12,12,22,59),@"A",1);
    Text(p,Day(12,12,23,0),@"B",2); // no other speaker inside the night
    Text(p,Day(12,12,23,30),@"B",3);
    Text(p,[Day(12,13,0,0) dateByAddingTimeInterval:1],@"A",4); // 1801 seconds
    Text(p,Day(12,13,4,59),@"B",5);
    Text(p,Day(12,13,5,0),@"A",6);
    Text(p,Day(12,13,23,30),@"A",7);
    Text(p,Day(12,14,0,0),@"B",8); // inclusive 30 minutes
    [p finish];[p finish];
    assert(!p.oldMessages.count && p.nightChats.count==1);
    assert(([[p.nightChats.firstObject valueForKey:@"localID"] isEqual:@[@7,@8]]));
}
static void Messages(void) {
    NSDate *ref=Day(12,15,13,0);
    NSDate *boundary=[calendar dateByAddingUnit:NSCalendarUnitDay value:-179 toDate:[calendar startOfDayForDate:ref] options:0];
    NSDate *old=[boundary dateByAddingTimeInterval:-1];
    CSTimeBlindSamples *p=[[CSTimeBlindSamples alloc] initWithCalendar:calendar referenceDate:ref];
    NSString *longText=[[@"a" stringByPaddingToLength:299 withString:@"a" startingAtIndex:0] stringByAppendingString:@"🥳!"];
    Add(p,old,@"A",1,0,CSMessageStatisticsCategoryText,longText);
    Add(p,old,@"A",0,98,CSMessageStatisticsCategoryImage,@"sensitive image metadata");
    Add(p,old,@"A",3,0,CSMessageStatisticsCategoryVoice,nil);
    Add(p,old,@"A",4,0,CSMessageStatisticsCategoryVideo,nil);
    Add(p,old,@"A",5,0,CSMessageStatisticsCategorySticker,nil);
    Add(p,old,@"A",6,0,CSMessageStatisticsCategoryText,@" \n");
    Add(p,old,@"A",7,0,CSMessageStatisticsCategoryTransfer,@"ignored");
    Add(p,old,@"A",0,0,CSMessageStatisticsCategoryImage,nil);
    Add(p,old,@"A",UINT64_MAX,1,CSMessageStatisticsCategoryImage,nil);
    Text(p,boundary,@"A",10);
    [p finish];
    assert(([[p.oldMessages valueForKey:@"messageType"] isEqual:@[@1,@3,@34,@43,@47]]));
    assert([p.oldMessages[0][@"body"] length]==300 && [p.oldMessages[0][@"text"] boolValue]);
    assert([p.oldMessages[1][@"body"] isEqual:@"[图片]"] && ![p.oldMessages[1][@"text"] boolValue]);
    assert([p.oldMessages[1][@"serverID"] intValue]==98 && !p.nightChats.count);
}
static void Volume(void) {
    CSTimeBlindSamples *p=[[CSTimeBlindSamples alloc] initWithCalendar:calendar referenceDate:Day(12,15,0,0)];
    for (NSUInteger i=0;i<100;i++) @autoreleasepool {
        NSDate *night=[calendar dateByAddingUnit:NSCalendarUnitDay value:i toDate:Day(1,1,23,58) options:0];
        for (NSUInteger j=0;j<40;j++) Text(p,[night dateByAddingTimeInterval:j*5],j==30 ? @"B":@"A",40*i+j+1);
    }
    [p finish];
    assert(p.oldMessages.count==60 && p.nightChats.count==20);
    assert([NSSet setWithArray:[p.oldMessages valueForKey:@"localID"]].count==60);
    NSMutableSet *episodes=[NSMutableSet set];
    for (NSArray *chat in p.nightChats) {
        assert(chat.count==6 && [NSSet setWithArray:[chat valueForKey:@"senderID"]].count==2);
        [episodes addObject:chat.firstObject[@"date"]];
    }
    assert(episodes.count==20);
}
int main(void) { @autoreleasepool {
    calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=[NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
    Boundaries();Messages();Volume();
    calendar.timeZone=[NSTimeZone timeZoneWithName:@"America/New_York"];
    Messages();
    puts("PASS blind samples: local calendar age, DST, midnight, gaps, speaker changes, five native types, bounded pools");
}return 0;}
