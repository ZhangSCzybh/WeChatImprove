#import "CSMessageStatisticsCommand.h"

static NSUInteger CSMessageStatisticsPositiveDays(NSString *argument) {
    NSUInteger days=0;
    for (NSUInteger index=0;index<argument.length;index++) {
        unichar digit=[argument characterAtIndex:index];
        if (digit<'0' || digit>'9') return 0;
        NSUInteger value=digit-'0';
        // Calendar day offsets use signed NSInteger values.
        if (days>((NSUInteger)NSIntegerMax-value)/10) return 0;
        days=days*10+value;
    }
    return days;
}

BOOL CSMessageStatisticsParseCommand(id text, CSMessageStatisticsPreset *preset, NSUInteger *customDays) {
    if (![text isKindOfClass:NSString.class]) return NO;
    NSString *prefix=@"/zybh xxtj ";
    NSString *command=text;
    if (![command hasPrefix:prefix]) return NO;
    NSString *argument=[command substringFromIndex:prefix.length];
    CSMessageStatisticsPreset selection;
    NSUInteger days=0;
    if ([argument isEqualToString:@"d1"]) selection=CSMessageStatisticsPresetToday;
    else if ([argument isEqualToString:@"d2"]) selection=CSMessageStatisticsPresetYesterday;
    else if ([argument isEqualToString:@"d3"]) selection=CSMessageStatisticsPresetLast7Days;
    else if ([argument isEqualToString:@"d4"]) selection=CSMessageStatisticsPresetLast30Days;
    else {
        days=CSMessageStatisticsPositiveDays(argument);
        if (days==0) return NO;
        selection=CSMessageStatisticsPresetCustomDays;
    }
    if (preset) *preset=selection;
    if (customDays) *customDays=days;
    return YES;
}

BOOL CSMessageStatisticsParseAICommand(id text, NSUInteger *days) {
    if (![text isKindOfClass:NSString.class]) return NO;
    NSString *command=text;
    NSString *prefix=@"/zybh aifx ";
    NSUInteger selection=1;
    if (![command isEqualToString:@"/zybh aifx"]) {
        if (![command hasPrefix:prefix]) return NO;
        selection=CSMessageStatisticsPositiveDays([command substringFromIndex:prefix.length]);
        if (selection==0) return NO;
    }
    if (days) *days=selection;
    return YES;
}
