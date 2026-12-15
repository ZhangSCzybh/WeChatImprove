#import "CSMessageStatisticsPolicy.h"

NS_ASSUME_NONNULL_BEGIN

/// A single chronological scan of visible, deduplicated records. Read the
/// bounded sample arrays after finish and keep them in foreground memory only.
@interface CSTimeBlindSamples : NSObject
@property(nonatomic, readonly) NSArray<NSDictionary *> *oldMessages;
@property(nonatomic, readonly) NSArray<NSArray<NSDictionary *> *> *nightChats;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCalendar:(NSCalendar *)calendar referenceDate:(NSDate *)referenceDate;
- (void)addRecord:(CSMessageStatisticsRecord *)record body:(nullable NSString *)body;
- (void)finish;
@end

NS_ASSUME_NONNULL_END
