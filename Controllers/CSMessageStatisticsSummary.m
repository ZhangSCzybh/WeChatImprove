#import "CSMessageStatisticsSummary.h"

static NSString *CSStatisticsSummaryName(NSString *name, NSString *fallback) {
    NSString *singleLine=[[name componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
    singleLine=[singleLine stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (singleLine.length>64)
        singleLine=[singleLine substringToIndex:[singleLine rangeOfComposedCharacterSequenceAtIndex:64].location];
    return singleLine.length ? singleLine : fallback;
}

static NSString *CSStatisticsRangeTitle(CSMessageStatisticsPreset preset, NSUInteger customDays) {
    switch (preset) {
        case CSMessageStatisticsPresetToday: return @"今天";
        case CSMessageStatisticsPresetYesterday: return @"昨天";
        case CSMessageStatisticsPresetLast7Days: return @"近1周";
        case CSMessageStatisticsPresetLast30Days: return @"近1月";
        case CSMessageStatisticsPresetCustomDays: return [NSString stringWithFormat:@"近%lu天",(unsigned long)customDays];
    }
}

static NSString *CSStatisticsYuan(uint64_t totalFen) {
    unsigned long long yuan=totalFen/100;
    unsigned long long fen=totalFen%100;
    if (fen==0) return [NSString stringWithFormat:@"%llu元",yuan];
    if (fen%10==0) return [NSString stringWithFormat:@"%llu.%llu元",yuan,fen/10];
    return [NSString stringWithFormat:@"%llu.%02llu元",yuan,fen];
}

NSString *CSMessageStatisticsFormatSummary(CSMessageStatisticsResult *result, NSString *conversationName, NSString *selfName, BOOL group,
    CSMessageStatisticsRange *range, CSMessageStatisticsPreset preset, NSUInteger customDays,
    int64_t lastIncludedTimestamp, BOOL incomplete, NSString *(^nameForSender)(NSString *)) {
    NSString *separator=@"------------";
    NSDateFormatter *date=[NSDateFormatter new];
    date.locale=[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    date.calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    date.timeZone=range.timeZone;
    date.dateFormat=@"yyyy-MM-dd HH:mm:ss";
    NSString *first=[date stringFromDate:range.startDate];
    NSString *last=[date stringFromDate:[NSDate dateWithTimeIntervalSince1970:lastIncludedTimestamp]];
    NSMutableArray<NSString *> *lines=[NSMutableArray arrayWithArray:@[
        CSStatisticsSummaryName(conversationName,group ? @"群聊" : @"私聊"),
        [NSString stringWithFormat:@"消息统计(%@)",CSStatisticsRangeTitle(preset,customDays)],
        separator,
        [@"时间起: " stringByAppendingString:first],
        [@"时间止: " stringByAppendingString:last],
        separator
    ]];
    NSArray<NSString *> *categoryLabels=@[@"文本消息",@"图片消息",@"语音消息",@"名片消息",@"视频消息",@"表情包",@"位置消息",@"通话消息",
        @"文件消息",@"拍了拍",@"音乐分享",@"微信红包",@"微信转账",@"链接消息",@"其他消息"];
    for (NSUInteger category=0; category<categoryLabels.count; category++) {
        NSUInteger count=[result.categoryCounts[@(category)] unsignedIntegerValue];
        if (count) [lines addObject:[NSString stringWithFormat:@"%@: %lu",categoryLabels[category],(unsigned long)count]];
    }
    NSUInteger transfers=[result.categoryCounts[@(CSMessageStatisticsCategoryTransfer)] unsignedIntegerValue];
    if (result.transferAmountRecognizedCount) {
        NSString *label=result.transferAmountRecognizedCount==transfers ? @"转账总计" : @"已识别转账金额";
        [lines addObject:[NSString stringWithFormat:@"%@: %@",label,CSStatisticsYuan(result.transferAmountTotalFen)]];
    }
    if (group) {
        [lines addObject:[NSString stringWithFormat:@"发言人数: %lu",(unsigned long)result.speakerCount]];
    } else {
        [lines addObject:[NSString stringWithFormat:@"%@发送: %lu",CSStatisticsSummaryName(selfName,@"本人"),(unsigned long)result.selfCount]];
        [lines addObject:[NSString stringWithFormat:@"%@发送: %lu",CSStatisticsSummaryName(conversationName,@"对方"),(unsigned long)result.otherCount]];
    }
    [lines addObject:[NSString stringWithFormat:@"总消息: %lu",(unsigned long)result.totalCount]];
    if (group && result.silentMemberIDs)
        [lines addObject:[NSString stringWithFormat:@"未发言人数: %lu",(unsigned long)result.silentMemberIDs.count]];
    if (incomplete) [lines addObject:@"部分记录无法确认发言人，以上仅统计已识别记录。"];

    NSMutableDictionary<NSString *, NSString *> *names=[NSMutableDictionary dictionary];
    NSString *(^speakerName)(NSString *)=^NSString *(NSString *senderID) {
        NSString *name=names[senderID];
        if (!name) {
            name=CSStatisticsSummaryName(nameForSender(senderID),group ? @"群成员" : @"对方");
            names[senderID]=name;
        }
        return name;
    };
    if (group && result.top10.count) {
        BOOL showsActiveDays=preset==CSMessageStatisticsPresetLast7Days || preset==CSMessageStatisticsPresetLast30Days || customDays>1;
        [lines addObjectsFromArray:@[separator,@"发言Top10"]];
        [result.top10 enumerateObjectsUsingBlock:^(CSMessageStatisticsSpeaker *speaker, NSUInteger index, BOOL *stop) {
            NSString *line=[NSString stringWithFormat:@"%lu.%@【%lu】",(unsigned long)(index+1),speakerName(speaker.senderID),(unsigned long)speaker.messageCount];
            if (showsActiveDays) line=[line stringByAppendingFormat:@"· 活跃 %lu 天",(unsigned long)speaker.activeDayCount];
            [lines addObject:line];
        }];
    }
    NSMutableArray<NSString *> *leaders=[NSMutableArray array];
    void (^addLeader)(CSMessageStatisticsSpeaker *,NSString *)=^(CSMessageStatisticsSpeaker *speaker, NSString *action) {
        if (speaker)
            [leaders addObject:[NSString stringWithFormat:@"【%@】%@%lu次",speakerName(speaker.senderID),action,(unsigned long)speaker.messageCount]];
    };
    addLeader(result.categoryLeaders[@(CSMessageStatisticsCategoryTap)],@"拍了拍");
    addLeader(result.categoryLeaders[@(CSMessageStatisticsCategoryRedPacket)],@"发红包");
    addLeader(result.categoryLeaders[@(CSMessageStatisticsCategoryTransfer)],@"转账");
    addLeader(result.questionLeader,@"提问题");
    addLeader(result.shareRequestLeader,@"求分享");
    if (leaders.count) {
        [lines addObjectsFromArray:@[separator,@"Top1名单"]];
        [lines addObjectsFromArray:leaders];
    }
    return [lines componentsJoinedByString:@"\n"];
}
