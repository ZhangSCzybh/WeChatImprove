#import <Foundation/Foundation.h>
#import "CSMessageStatisticsSummary.h"
#import "CSMessageStatisticsTranscript.h"

static NSUInteger checks;

static void Check(BOOL passed, NSString *message) {
    checks++;
    if (!passed) {
        fprintf(stderr,"FAIL: %s\n",message.UTF8String);
        exit(1);
    }
}

static void AddRecord(CSMessageStatisticsAggregator *aggregator, NSString *sender, int64_t time, uint64_t identifier,
                      CSMessageStatisticsCategory category, CSMessageStatisticsTextSignals signals, uint64_t amount) {
    Check([aggregator addRecord:[[CSMessageStatisticsRecord alloc] initWithSenderID:sender timestamp:time localID:identifier
        serverID:identifier category:category textSignals:signals transferAmountFen:amount]],@"fixture record accepted");
}

int main(void) {
    @autoreleasepool {
        NSMutableString *transcript=[NSMutableString string];
        Check(CSMessageStatisticsAppendTranscriptLine(transcript,@"张\n三",@"第一行\n第二行") &&
            [transcript isEqualToString:@"张 三: 第一行 第二行"],@"AI 正文自己换行时保持昵称和正文对应");
        NSString *longBody=[@"" stringByPaddingToLength:CSMessageStatisticsTranscriptLimit+10 withString:@"🙂" startingAtIndex:0];
        Check(!CSMessageStatisticsAppendTranscriptLine(transcript,@"成员",longBody) &&
            transcript.length<=CSMessageStatisticsTranscriptLimit &&
            [transcript dataUsingEncoding:NSUTF8StringEncoding]!=nil,@"正文截断不超过上限并保留完整字符");
        NSMutableString *full=[[@"" stringByPaddingToLength:CSMessageStatisticsTranscriptLimit withString:@"字" startingAtIndex:0] mutableCopy];
        Check(!CSMessageStatisticsAppendTranscriptLine(full,@"成员",@"正文") &&
            full.length==CSMessageStatisticsTranscriptLimit,@"正文达到上限后保持长度");
        NSTimeZone *zone=[NSTimeZone timeZoneWithName:@"Asia/Shanghai"];
        NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        calendar.timeZone=zone;
        NSDate *now=[calendar dateWithEra:1 year:2026 month:12 day:8 hour:10 minute:16 second:42 nanosecond:0];
        int64_t cutoff=(int64_t)now.timeIntervalSince1970;
        CSMessageStatisticsRange *today=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetToday now:now timeZone:zone];
        CSMessageStatisticsRange *yesterday=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetYesterday now:now timeZone:zone];
        CSMessageStatisticsRange *week=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetLast7Days now:now timeZone:zone];
        CSMessageStatisticsRange *month=[CSMessageStatisticsRange rangeForPreset:CSMessageStatisticsPresetLast30Days now:now timeZone:zone];
        CSMessageStatisticsRange *custom=[CSMessageStatisticsRange rangeForRecentDays:3 now:now timeZone:zone];
        Check((int64_t)today.startDate.timeIntervalSince1970-(int64_t)custom.startDate.timeIntervalSince1970==2*86400,@"custom three days includes today and two earlier days");
        Check((int64_t)today.startDate.timeIntervalSince1970-(int64_t)month.startDate.timeIntervalSince1970==29*86400,@"near month includes thirty natural dates");
        Check([CSMessageStatisticsRange rangeForRecentDays:1 now:now timeZone:zone].startDate.timeIntervalSince1970==today.startDate.timeIntervalSince1970,@"custom one day starts at today's midnight");
        Check(![CSMessageStatisticsRange rangeForRecentDays:0 now:now timeZone:zone] &&
              ![CSMessageStatisticsRange rangeForRecentDays:NSUIntegerMax now:now timeZone:zone],@"reject nonrepresentable custom ranges");

        NSString *(^names)(NSString *)=^NSString *(NSString *sender) {
            return @{@"alpha":@"豆包\n表妹",@"beta":@"JOJO",@"mine":@"自己的昵称"}[sender];
        };
        CSMessageStatisticsAggregator *aggregator=[[CSMessageStatisticsAggregator alloc] initWithAccountID:@"mine"
            conversationID:@"group@chatroom" group:YES range:today];
        AddRecord(aggregator,@"alpha",cutoff,1,CSMessageStatisticsCategoryText,CSMessageStatisticsTextSignalQuestion,0);
        AddRecord(aggregator,@"alpha",cutoff,2,CSMessageStatisticsCategoryRedPacket,0,0);
        AddRecord(aggregator,@"beta",cutoff,3,CSMessageStatisticsCategoryTap,0,0);
        AddRecord(aggregator,@"alpha",cutoff,4,CSMessageStatisticsCategoryTransfer,0,990);
        AddRecord(aggregator,@"beta",cutoff,5,CSMessageStatisticsCategoryText,CSMessageStatisticsTextSignalShareRequest,0);
        CSMessageStatisticsResult *result=[aggregator resultWithCurrentMemberIDs:nil];
        NSString *summary=CSMessageStatisticsFormatSummary(result,@"再也不会测试群",nil,YES,today,CSMessageStatisticsPresetToday,0,cutoff,NO,names);
        NSString *expected=@"再也不会测试群\n消息统计(今天)\n------------\n时间起: 2026-12-08 00:00:00\n时间止: 2026-12-08 10:16:42\n------------\n文本消息: 2\n拍了拍: 1\n微信红包: 1\n微信转账: 1\n转账总计: 9.9元\n发言人数: 2\n总消息: 5\n------------\n发言Top10\n1.豆包 表妹【3】\n2.JOJO【2】\n------------\nTop1名单\n【JOJO】拍了拍1次\n【豆包 表妹】发红包1次\n【豆包 表妹】转账1次\n【豆包 表妹】提问题1次\n【JOJO】求分享1次";
        Check([summary isEqualToString:expected],summary);
        NSMutableSet<NSString *> *resolvedNames=[NSMutableSet set];
        NSString *(^remarkNames)(NSString *)=^NSString *(NSString *sender) {
            Check(![resolvedNames containsObject:sender],@"Top10 and Top1 share the resolved name");
            [resolvedNames addObject:sender];
            return @{@"alpha":@"本机\n备注", @"beta":@"朋友备注"}[sender];
        };
        NSString *withRemarks=CSMessageStatisticsFormatSummary(result,@"群备注",nil,YES,today,
            CSMessageStatisticsPresetToday,0,cutoff,NO,remarkNames);
        NSString *expectedRemarks=[[[expected stringByReplacingOccurrencesOfString:@"再也不会测试群" withString:@"群备注"]
            stringByReplacingOccurrencesOfString:@"豆包 表妹" withString:@"本机 备注"]
            stringByReplacingOccurrencesOfString:@"JOJO" withString:@"朋友备注"];
        Check([withRemarks isEqualToString:expectedRemarks],@"The title, Top10 and all Top1 leaders use the selected display names");
        NSString *daily=CSMessageStatisticsFormatSummary(result,@"测试群",nil,YES,yesterday,CSMessageStatisticsPresetYesterday,0,
            (int64_t)yesterday.endDate.timeIntervalSince1970-1,NO,names);
        Check([daily containsString:@"时间止: 2026-12-07 23:59:59"] && ![daily containsString:@"活跃"],@"yesterday ends in its final second and omits active days");
        NSString *weekly=CSMessageStatisticsFormatSummary(result,@"测试群",nil,YES,week,CSMessageStatisticsPresetLast7Days,0,cutoff,NO,names);
        Check([weekly containsString:@"消息统计(近1周)"] && [weekly containsString:@"· 活跃 1 天"],@"weekly summary prints active days");
        NSString *monthly=CSMessageStatisticsFormatSummary(result,@"测试群",nil,YES,month,CSMessageStatisticsPresetLast30Days,0,cutoff,NO,names);
        Check([monthly containsString:@"消息统计(近1月)"] && [monthly containsString:@"时间起: 2026-11-09 00:00:00"],@"monthly summary uses the displayed month boundary");
        NSString *recent=CSMessageStatisticsFormatSummary(result,@"测试群",nil,YES,custom,CSMessageStatisticsPresetCustomDays,3,cutoff,NO,names);
        Check([recent containsString:@"消息统计(近3天)"] && [recent containsString:@"时间起: 2026-12-06 00:00:00"],@"custom summary shows actual day count and boundary");

        AddRecord(aggregator,@"beta",cutoff,6,CSMessageStatisticsCategoryTransfer,0,0);
        NSString *partial=CSMessageStatisticsFormatSummary([aggregator resultWithCurrentMemberIDs:nil],nil,nil,YES,today,
            CSMessageStatisticsPresetToday,0,cutoff,YES,names);
        Check([partial hasPrefix:@"群聊\n"] && [partial containsString:@"已识别转账金额: 9.9元"] &&
              ![partial containsString:@"转账总计:"],@"unavailable amounts do not look like the complete total");
        Check(![partial containsString:@"未发言人数:"],@"unavailable roster has no inferred count");

        AddRecord(aggregator,@"mine",cutoff,7,CSMessageStatisticsCategoryImage,0,0);
        CSMessageStatisticsResult *groupWithRoster=[aggregator resultWithCurrentMemberIDs:@[@"alpha",@"mine",@"silent"]];
        NSString *groupNames=CSMessageStatisticsFormatSummary(groupWithRoster,@"测试群",nil,YES,today,
            CSMessageStatisticsPresetToday,0,cutoff,NO,names);
        Check([groupNames containsString:@"自己的昵称【1】"] && [groupNames containsString:@"未发言人数: 1"] &&
              ![groupNames containsString:@"silent"],@"group rank uses resolved nickname and reports only the silent count");
        NSString *activeRoster=CSMessageStatisticsFormatSummary([aggregator resultWithCurrentMemberIDs:@[@"alpha",@"mine"]],
            @"测试群",nil,YES,today,CSMessageStatisticsPresetToday,0,cutoff,NO,names);
        Check([activeRoster containsString:@"未发言人数: 0"],@"resolved roster displays a known zero count");

        CSMessageStatisticsAggregator *privateChat=[[CSMessageStatisticsAggregator alloc] initWithAccountID:@"mine"
            conversationID:@"alpha" group:NO range:today];
        AddRecord(privateChat,@"mine",cutoff,1,CSMessageStatisticsCategoryImage,0,0);
        AddRecord(privateChat,@"alpha",cutoff,2,CSMessageStatisticsCategoryText,0,0);
        CSMessageStatisticsResult *privateResult=[privateChat resultWithCurrentMemberIDs:nil];
        NSString *direct=CSMessageStatisticsFormatSummary(privateResult,@"豆包\n表妹",@"自己的\t昵称",NO,today,
            CSMessageStatisticsPresetToday,0,cutoff,NO,names);
        Check([direct hasPrefix:@"豆包 表妹\n消息统计(今天)\n"] &&
              [direct containsString:@"自己的 昵称发送: 1\n豆包 表妹发送: 1\n总消息: 2"],@"private title and directional count names are single-line");
        NSString *unnamed=CSMessageStatisticsFormatSummary(privateResult,@"\n ",nil,NO,today,
            CSMessageStatisticsPresetToday,0,cutoff,NO,names);
        Check([unnamed hasPrefix:@"私聊\n"] && [unnamed containsString:@"本人发送: 1\n对方发送: 1"],
              @"missing private names use directional labels");
    }
    printf("Message statistics summary: %lu checks passed.\n",(unsigned long)checks);
    return 0;
}
