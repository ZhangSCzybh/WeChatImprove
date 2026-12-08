#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSUInteger const CSMessageStatisticsTranscriptLimit;
// Returns NO if part of this line did not fit.
FOUNDATION_EXPORT BOOL CSMessageStatisticsAppendTranscriptLine(NSMutableString *transcript, NSString *nickname, NSString *body);
NS_ASSUME_NONNULL_END
