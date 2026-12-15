#import <Foundation/Foundation.h>
#import "CSCalendarMemoSchema.h"

NS_INLINE NSArray<NSString *> *CSTimeStyles(void) {
    return @[@"classic",@"simple",@"memory",@"heat",@"milestone",@"capsule",@"quotes",@"wish"];
}
NS_INLINE NSString *CSTimeStyleName(NSString *style) {
    return @{@"classic":@"经典统计",@"simple":@"极简纪念",@"memory":@"每日回忆",@"heat":@"聊天热力图",
             @"milestone":@"纪念日倒计时",@"capsule":@"时间胶囊",@"quotes":@"经典语录",@"wish":@"愿望清单",
             @"blind":@"时光盲盒",@"after":@"后来呢"}[style ?: @""] ?: @"经典统计";
}

/// Only user-entered settings go into backups. Metrics and message bodies are never serialized.
NS_INLINE BOOL CSTimeMachineConfigValid(id value) {
    if (![value isKindOfClass:NSDictionary.class] || !CSCalendarMemoValidSourceText(value[@"account"])) return NO;
    for (NSString *key in (NSDictionary *)value) {
        id field = value[key];
        if ([key isEqual:@"account"]) continue;
        if ([key isEqual:@"conversation"]) {
            if (!CSCalendarMemoValidSourceText(field)) return NO;
        } else if ([key isEqual:@"start"]) {
            if (!CSCalendarMemoValidDay(field)) return NO;
        } else if ([key isEqual:@"caption"]) {
            if (!CSCalendarMemoValidSourceText(field) || [field length] > 80) return NO;
        } else if ([key isEqual:@"style"]) {
            if (![CSTimeStyles() containsObject:field]) return NO;
        } else if (![@[@"days", @"first", @"month", @"streak", @"memory", @"previewText", @"rotate"] containsObject:key] ||
                   ![field isKindOfClass:NSNumber.class] ||
                   CFGetTypeID((__bridge CFTypeRef)field) != CFBooleanGetTypeID()) return NO;
    }
    return YES;
}

NS_INLINE BOOL CSTimeMachineShows(NSDictionary *config, NSString *field) {
    return config[field] ? [config[field] boolValue] : ![field isEqual:@"previewText"] && ![field isEqual:@"rotate"];
}
