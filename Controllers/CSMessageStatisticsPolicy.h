#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, CSMessageStatisticsPreset) {
    CSMessageStatisticsPresetToday,
    CSMessageStatisticsPresetYesterday,
    CSMessageStatisticsPresetLast7Days,
    CSMessageStatisticsPresetLast30Days,
    CSMessageStatisticsPresetCustomDays,
};

typedef NS_ENUM(NSUInteger, CSMessageStatisticsCategory) {
    CSMessageStatisticsCategoryText,
    CSMessageStatisticsCategoryImage,
    CSMessageStatisticsCategoryVoice,
    CSMessageStatisticsCategoryContact,
    CSMessageStatisticsCategoryVideo,
    CSMessageStatisticsCategorySticker,
    CSMessageStatisticsCategoryLocation,
    CSMessageStatisticsCategoryCall,
    CSMessageStatisticsCategoryFile,
    CSMessageStatisticsCategoryTap,
    CSMessageStatisticsCategoryMusic,
    CSMessageStatisticsCategoryRedPacket,
    CSMessageStatisticsCategoryTransfer,
    CSMessageStatisticsCategoryLink,
    CSMessageStatisticsCategoryOther,
    CSMessageStatisticsCategoryCount,
};

FOUNDATION_EXPORT NSString *CSMessageStatisticsCategoryName(CSMessageStatisticsCategory category);
FOUNDATION_EXPORT BOOL CSMessageStatisticsIsOrdinaryMessageType(NSUInteger messageType);
FOUNDATION_EXPORT CSMessageStatisticsCategory CSMessageStatisticsCategoryForTypes(NSUInteger messageType,
                                                                                  NSUInteger appMessageType,
                                                                                  NSUInteger paymentSubtype);

typedef NS_OPTIONS(NSUInteger, CSMessageStatisticsTextSignals) {
    CSMessageStatisticsTextSignalQuestion = 1 << 0,
    CSMessageStatisticsTextSignalShareRequest = 1 << 1,
};

FOUNDATION_EXPORT CSMessageStatisticsTextSignals CSMessageStatisticsTextSignalsForText(NSString * _Nullable text);
FOUNDATION_EXPORT uint64_t CSMessageStatisticsTransferFen(NSString * _Nullable feeDescription,
                                                        NSString * _Nullable totalFee, NSString * _Nullable currency);

@interface CSMessageStatisticsRange : NSObject
@property(nonatomic, readonly, copy) NSDate *startDate;
@property(nonatomic, readonly, copy) NSDate *endDate;
@property(nonatomic, readonly, copy) NSDate *now;
@property(nonatomic, readonly, copy) NSTimeZone *timeZone;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)rangeForPreset:(CSMessageStatisticsPreset)preset now:(NSDate *)now timeZone:(NSTimeZone *)timeZone;
+ (nullable instancetype)rangeForRecentDays:(NSUInteger)days now:(NSDate *)now timeZone:(NSTimeZone *)timeZone;
+ (nullable instancetype)rangeFromDay:(NSDate *)firstDay throughDay:(NSDate *)lastDay
                                 now:(NSDate *)now timeZone:(NSTimeZone *)timeZone;
- (BOOL)containsTimestamp:(int64_t)timestamp;
@end

@interface CSMessageStatisticsRecord : NSObject
@property(nonatomic, readonly, copy) NSString *senderID;
@property(nonatomic, readonly) int64_t timestamp;
@property(nonatomic, readonly) uint64_t localID;
@property(nonatomic, readonly) uint64_t serverID;
@property(nonatomic, readonly) CSMessageStatisticsCategory category;
@property(nonatomic, readonly) CSMessageStatisticsTextSignals textSignals;
@property(nonatomic, readonly) uint64_t transferAmountFen;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithSenderID:(NSString *)senderID timestamp:(int64_t)timestamp localID:(uint64_t)localID
                        serverID:(uint64_t)serverID category:(CSMessageStatisticsCategory)category;
- (instancetype)initWithSenderID:(NSString *)senderID timestamp:(int64_t)timestamp localID:(uint64_t)localID
                        serverID:(uint64_t)serverID category:(CSMessageStatisticsCategory)category
                     textSignals:(CSMessageStatisticsTextSignals)textSignals transferAmountFen:(uint64_t)transferAmountFen NS_DESIGNATED_INITIALIZER;
@end

@interface CSMessageStatisticsSpeaker : NSObject
@property(nonatomic, readonly, copy) NSString *senderID;
@property(nonatomic, readonly) NSUInteger messageCount;
@property(nonatomic, readonly) NSUInteger activeDayCount;
@property(nonatomic, readonly) int64_t latestTimestamp;
@property(nonatomic, readonly) double share;
@end

@interface CSMessageStatisticsResult : NSObject
@property(nonatomic, readonly) NSUInteger totalCount;
@property(nonatomic, readonly) NSUInteger selfCount;
@property(nonatomic, readonly) NSUInteger otherCount;
@property(nonatomic, readonly) NSUInteger speakerCount;
@property(nonatomic, readonly, copy) NSDictionary<NSNumber *, NSNumber *> *categoryCounts;
@property(nonatomic, readonly, copy) NSDictionary<NSNumber *, CSMessageStatisticsSpeaker *> *categoryLeaders;
@property(nonatomic, readonly, strong, nullable) CSMessageStatisticsSpeaker *questionLeader;
@property(nonatomic, readonly, strong, nullable) CSMessageStatisticsSpeaker *shareRequestLeader;
@property(nonatomic, readonly) uint64_t transferAmountTotalFen;
@property(nonatomic, readonly) NSUInteger transferAmountRecognizedCount;
@property(nonatomic, readonly, copy) NSArray<CSMessageStatisticsSpeaker *> *ranking;
@property(nonatomic, readonly, copy) NSArray<CSMessageStatisticsSpeaker *> *top10;
// A nil roster makes this metric unavailable. An empty array is a known empty roster.
@property(nonatomic, readonly, copy, nullable) NSArray<NSString *> *silentMemberIDs;
@end

// Instances are confined to the queue performing one scan. The caller supplies
// only records and roster IDs permitted by the scan's privacy policy.
@interface CSMessageStatisticsAggregator : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithAccountID:(NSString *)accountID conversationID:(NSString *)conversationID group:(BOOL)group
                            range:(CSMessageStatisticsRange *)range NS_DESIGNATED_INITIALIZER;
// YES indicates the metadata was accepted for aggregation, including duplicates.
- (BOOL)addRecord:(CSMessageStatisticsRecord *)record;
- (CSMessageStatisticsResult *)resultWithCurrentMemberIDs:(nullable NSArray<NSString *> *)memberIDs;
@end

NS_ASSUME_NONNULL_END
