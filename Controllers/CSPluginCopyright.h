#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

static inline NSString *CSPluginCopyrightText(NSDate *date, NSTimeZone *timeZone) {
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=timeZone;
    NSInteger year=[calendar component:NSCalendarUnitYear fromDate:date];
    return [NSString stringWithFormat:@"© %ld 再也不会 All rights reserved.",(long)year];
}

NS_ASSUME_NONNULL_END
