#import "CSMessageStatisticsPolicy.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT BOOL CSMessageStatisticsParseCommand(id _Nullable text, CSMessageStatisticsPreset * _Nullable preset,
                                                       NSUInteger * _Nullable customDays);
FOUNDATION_EXPORT BOOL CSMessageStatisticsParseAICommand(id _Nullable text, NSUInteger * _Nullable days);

NS_ASSUME_NONNULL_END
