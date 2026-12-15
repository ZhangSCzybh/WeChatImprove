#import <Foundation/Foundation.h>
#import "CSMessageStatisticsPolicy.h"

/// A single snapshot in the device's civil time zone. Inputs are already filtered by account and privacy.
@interface CSTimeMachineTimeline : NSObject
@property(nonatomic, readonly) NSCalendar *calendar;
@property(nonatomic, readonly) NSDate *today, *monthStart;
@property(nonatomic, readonly) NSUInteger monthCount, streak;
@property(nonatomic, readonly) BOOL streakThroughYesterday;
- (instancetype)initWithDate:(NSDate *)now zone:(NSTimeZone *)zone;
- (NSInteger)daysSince:(NSDate *)date;
- (void)addRecord:(CSMessageStatisticsRecord *)record;
- (BOOL)needsEarlierDaysThan:(NSDate *)start;
- (NSArray<NSDate *> *)anniversaries;
- (NSArray<NSArray<NSDictionary *> *> *)memorySections:(NSArray<NSDictionary *> *)items;
@end
