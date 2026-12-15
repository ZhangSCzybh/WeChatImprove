#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
NS_INLINE NSArray<NSString *> *CSWeatherSourceNames(void) {
    return @[@"备忘录", @"系统日历", @"备忘录与系统日历"];
}
/// The query is already bounded by the detail setting (at least 3).
/// Keep both lists in the same order and expose only the home subset on the card.
NS_INLINE NSDictionary *CSWeatherAgendaSnapshot(NSArray * _Nullable items, NSUInteger homeCount) {
    NSArray *details = items ?: @[];
    NSArray *home = details.count <= homeCount ? details : [details subarrayWithRange:NSMakeRange(0,homeCount)];
    return @{@"items":home, @"detailItems":details};
}
/// Only incomplete local memos. Built-in festival dates belong to the two-week calendar.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSWeatherMemoItems(NSArray<NSDictionary *> *memos, NSDate *now, NSUInteger limit);
/// EventKit entries are converted to immutable values on the event store's queue.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSWeatherEventItems(NSArray<NSDictionary *> *events, NSDate *now, NSUInteger limit);
/// Combine before applying the display limit. Sources remain separate in storage.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSWeatherCombinedItems(NSArray<NSDictionary *> *memos, NSArray<NSDictionary *> *events,
                                                                  NSDate *now, NSUInteger limit);
/// Local holidays and read-only events, indexed by civil day. Includes events that ended earlier that day.
FOUNDATION_EXPORT NSDictionary<NSString *, NSArray<NSDictionary *> *> *CSCalendarDayEntries(NSDate *firstDay, NSUInteger count,
                                                                                            NSArray<NSDictionary *> *events);
FOUNDATION_EXPORT NSString *CSWeatherClock(NSDate *date);
NS_ASSUME_NONNULL_END
