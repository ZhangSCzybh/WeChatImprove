#import <Foundation/Foundation.h>
#import "CSTimeMachineConfig.h"

static NSString *const CSTimeBookPrefix=@"com.wechat.enhance.time_machine.book.";
static NSString *const CSTimeOptionsKey=@"com.wechat.enhance.time_machine.options";

// Persist stable identifiers so a reordered palette does not change old choices.
NS_INLINE NSArray<NSString *> *CSTimeHeatKeys(void) {
    return @[@"teal",@"mint",@"green",@"cyan",@"blue",@"indigo",
             @"purple",@"pink",@"red",@"orange",@"yellow",@"brown"];
}

NS_INLINE NSString *CSTimeBookKey(NSString *account) {
    return CSCalendarMemoValidSourceText(account) ? [CSTimeBookPrefix stringByAppendingString:account] : nil;
}
NS_INLINE BOOL CSTimeOptionsValid(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *key in (NSDictionary *)value) {
        id item=value[key];
        if ([key isEqual:@"style"]) {
            if (![CSTimeStyles() containsObject:item]) return NO;
        } else if ([key isEqual:@"priority"]) {
            if (![item isKindOfClass:NSArray.class] || [item count]!=5 ||
                ![[NSSet setWithArray:item] isEqual:[NSSet setWithArray:@[@"milestone",@"capsule",@"after",@"memory",@"blind"]]]) return NO;
        } else if (![@[@"enabled",@"single",@"group",@"message",@"lock",@"hideText"] containsObject:key] ||
            ![item isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)item)!=CFBooleanGetTypeID()) return NO;
    }
    return YES;
}
NS_INLINE BOOL CSTimeBookValid(id value, NSString *account) {
    if (!CSTimeBookKey(account) || ![value isKindOfClass:NSDictionary.class] || [value count]>4096) return NO;
    for (NSString *chat in (NSDictionary *)value) {
        NSDictionary *entry=value[chat];
        if (![entry isKindOfClass:NSDictionary.class] || !CSTimeMachineConfigValid(entry[@"config"]) ||
            ![entry[@"config"][@"account"] isEqual:account] || ![entry[@"config"][@"conversation"] isEqual:chat]) return NO;
        for (NSString *key in entry) {
            id item=entry[key];
            if ([key isEqual:@"config"]) continue;
            if ([key isEqual:@"heatColor"]) {
                if (![CSTimeHeatKeys() containsObject:item]) return NO;
            } else if ([key isEqual:@"photo"]) {
                if (![item isKindOfClass:NSString.class] || ![item length] || [item length]>1024) return NO;
            } else if ([key isEqual:@"milestones"]) {
                if (![item isKindOfClass:NSArray.class] || [item count]>32) return NO;
                for (NSNumber *n in item) if (![n isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)n)==CFBooleanGetTypeID() ||
                    n.integerValue<1 || n.integerValue>99999 || n.integerValue!=n.doubleValue) return NO;
            } else if ([key isEqual:@"greeting"]) {
                if (!CSCalendarMemoValidSourceText(item) || [item length]>80) return NO;
            } else return NO;
        }
    }
    return YES;
}
NS_INLINE NSDictionary *CSTimeOptions(void) {
    NSDictionary *options=[NSUserDefaults.standardUserDefaults dictionaryForKey:CSTimeOptionsKey];
    return CSTimeOptionsValid(options) ? options : @{};
}
NS_INLINE BOOL CSTimeOption(NSString *name) {
    id value=CSTimeOptions()[name];
    return value ? [value boolValue] : [@[@"single",@"group",@"message"] containsObject:name];
}
FOUNDATION_EXPORT NSDictionary *CSTimeBooks(NSUserDefaults *defaults,NSString *account);
FOUNDATION_EXPORT NSDictionary *CSTimeEntry(NSUserDefaults *defaults,NSString *account,NSString *chat);
FOUNDATION_EXPORT BOOL CSTimeSaveEntry(NSUserDefaults *defaults,NSDictionary *entry);
FOUNDATION_EXPORT BOOL CSTimeBind(NSUserDefaults *defaults, NSDictionary *entry, NSString *tab);
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSTimeMilestones(NSDate *start,NSDate *today,NSDictionary *entry);
