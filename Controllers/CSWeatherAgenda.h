#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Merge the store's day/creation-ordered memos with local festival dates, without writing either source.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSWeatherMemoItems(NSArray<NSDictionary *> *memos, NSDate *now, NSUInteger limit);
/// EventKit entries are converted to immutable values on the event store's queue.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSWeatherEventItems(NSArray<NSDictionary *> *events, NSDate *now, NSUInteger limit);
FOUNDATION_EXPORT NSString *CSWeatherClock(NSDate *date);
NS_ASSUME_NONNULL_END
