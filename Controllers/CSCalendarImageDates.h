#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Calendar arithmetic keeps the two rows on matching local weekdays across DST.
NS_INLINE NSArray<NSDateComponents *> *CSCalendarImageDates(NSDate *today, NSTimeZone *zone) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = zone;
    NSCalendarUnit units = NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay | NSCalendarUnitWeekday;
    NSDate *start = [calendar startOfDayForDate:today];
    NSMutableArray *days = [NSMutableArray arrayWithCapacity:14];
    for (NSInteger offset = 0; offset < 14; offset++) {
        NSDate *date = [calendar dateByAddingUnit:NSCalendarUnitDay value:offset toDate:start options:0];
        [days addObject:[calendar components:units fromDate:date]];
    }
    return days;
}

NS_INLINE NSString *CSCalendarImagePeriodTitle(NSArray<NSDateComponents *> *days) {
    NSDateComponents *first = days.firstObject, *last = days.lastObject;
    if (first.month == last.month) {
        return [NSString stringWithFormat:@"%ld年%ld月", (long)first.year, (long)first.month];
    }
    return [NSString stringWithFormat:@"%ld月%ld日 – %ld月%ld日", (long)first.month, (long)first.day,
            (long)last.month, (long)last.day];
}

NS_INLINE NSString *CSCalendarImageLunarTitle(NSDate *today, NSTimeZone *zone) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierChinese];
    calendar.timeZone = zone;
    NSDateComponents *date = [calendar components:NSCalendarUnitMonth | NSCalendarUnitDay fromDate:today];
    // Keep the compact Chinese month and day names independent of the device language.
    NSString * const months[] = {@"正月", @"二月", @"三月", @"四月", @"五月", @"六月",
                                 @"七月", @"八月", @"九月", @"十月", @"冬月", @"腊月"};
    NSString * const days[] = {@"初一", @"初二", @"初三", @"初四", @"初五", @"初六", @"初七", @"初八", @"初九", @"初十",
                               @"十一", @"十二", @"十三", @"十四", @"十五", @"十六", @"十七", @"十八", @"十九", @"二十",
                               @"廿一", @"廿二", @"廿三", @"廿四", @"廿五", @"廿六", @"廿七", @"廿八", @"廿九", @"三十"};
    if (date.month < 1 || date.month > 12 || date.day < 1 || date.day > 30) return @"";
    return [NSString stringWithFormat:@"农历 %@%@%@", date.isLeapMonth ? @"闰" : @"", months[date.month - 1], days[date.day - 1]];
}

NS_ASSUME_NONNULL_END
