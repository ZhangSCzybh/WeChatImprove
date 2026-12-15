#import "CSMessageStatisticsPolicy.h"

// The history worker supplies visible, deduplicated records in chronological
// order. No record wrappers or full transcripts are kept in the finished report.
@interface CSTimeConversationReport : NSObject
@property(nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *goodNights, *images;
// Monday through Sunday, including zeroes.
@property(nonatomic, readonly) NSArray<NSNumber *> *weekdayCounts;
@property(nonatomic, readonly) NSDate *longestStart, *longestEnd;
@property(nonatomic, readonly) NSTimeInterval longestDuration;
@property(nonatomic, readonly) NSUInteger longestMessageCount;
// Each bucket starts on its corresponding local day. For the comparison
// exclude the middle day of odd ranges so each side covers the same day count.
@property(nonatomic, readonly) NSArray<NSDate *> *trendDates;
@property(nonatomic, readonly) NSArray<NSNumber *> *trendCounts;
@property(nonatomic, readonly) NSUInteger halfDays, earlierCount, laterCount;
@property(nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *myWords, *otherWords, *myPhrases, *otherPhrases;

- (instancetype)initWithCalendar:(NSCalendar *)calendar account:(NSString *)account
                           start:(NSDate *)start end:(NSDate *)end;
- (void)addRecord:(CSMessageStatisticsRecord *)record body:(NSString *)body;
- (void)finish;
@end
