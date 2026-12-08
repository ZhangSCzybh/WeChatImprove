#import "CSMessageStatisticsTranscript.h"

NSUInteger const CSMessageStatisticsTranscriptLimit=100000;

static NSString *CSStatisticsPrefixWithinLength(NSString *text, NSUInteger maximum) {
    if (text.length<=maximum) return text;
    if (!maximum) return @"";
    return [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:maximum].location];
}

BOOL CSMessageStatisticsAppendTranscriptLine(NSMutableString *transcript, NSString *nickname, NSString *body) {
    if (transcript.length>=CSMessageStatisticsTranscriptLimit) return NO;
    NSString *name=CSStatisticsPrefixWithinLength(nickname,64);
    name=[[name componentsSeparatedByCharactersInSet:NSCharacterSet.controlCharacterSet] componentsJoinedByString:@" "];
    NSString *prefix=[NSString stringWithFormat:@"%@%@: ",transcript.length ? @"\n" : @"",name.length ? name : @"会话成员"];
    NSUInteger remaining=CSMessageStatisticsTranscriptLimit-transcript.length;
    if (prefix.length>=remaining) return NO;
    NSString *clipped=CSStatisticsPrefixWithinLength(body,remaining-prefix.length);
    if (!clipped.length) return NO;
    NSString *line=[[clipped componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsJoinedByString:@" "];
    [transcript appendString:prefix];
    [transcript appendString:line];
    return clipped.length==body.length;
}
