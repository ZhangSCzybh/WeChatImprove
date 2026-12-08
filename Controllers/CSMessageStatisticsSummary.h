#import "CSMessageStatisticsPolicy.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *CSMessageStatisticsFormatSummary(
    CSMessageStatisticsResult *result, NSString * _Nullable conversationName, NSString * _Nullable selfName, BOOL group,
    CSMessageStatisticsRange *range, CSMessageStatisticsPreset preset, NSUInteger customDays,
    int64_t lastIncludedTimestamp, BOOL incomplete,
    NSString * _Nullable (^nameForSender)(NSString *senderID));
NS_ASSUME_NONNULL_END
