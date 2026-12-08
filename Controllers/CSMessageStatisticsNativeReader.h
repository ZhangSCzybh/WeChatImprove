#import <Foundation/Foundation.h>
#include <stdint.h>

@class CSMessageStatisticsRecord;

NS_ASSUME_NONNULL_BEGIN

// A reader belongs to one account epoch and one frozen, half-open time range.
// All methods that call the native service run on the main thread.
@interface CSMessageStatisticsNativeReader : NSObject
@property(nonatomic, readonly, getter=isFinished) BOOL finished;
// Counts valid, in-range rows whose sender could not be attributed safely.
@property(nonatomic, readonly) NSUInteger unresolvedRecordCount;

- (instancetype)initWithConversationID:(NSString *)conversationID accountID:(NSString *)accountID
    epoch:(NSUInteger)epoch startTimestamp:(int64_t)startTimestamp endTimestamp:(int64_t)endTimestamp NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
- (BOOL)isCurrent;
- (nullable NSArray<CSMessageStatisticsRecord *> *)readNextPageWithError:(NSError * _Nullable * _Nullable)error;
// Optional per-page plain text. Keys are local IDs of emitted records. Repeated IDs are omitted.
- (nullable NSArray<CSMessageStatisticsRecord *> *)readNextPageWithTextBodies:
    (NSDictionary<NSNumber *, NSString *> * _Nullable * _Nullable)textBodies error:(NSError * _Nullable * _Nullable)error;
- (nullable NSDictionary<NSString *, NSString *> *)currentRosterWithError:(NSError * _Nullable * _Nullable)error;
// Uses the reader's conversation to resolve group member names.
- (nullable NSString *)displayNameForUserID:(NSString *)userID prefersRemark:(BOOL)prefersRemark;
- (nullable NSString *)conversationDisplayNamePreferringRemark:(BOOL)prefersRemark;
@end

NS_ASSUME_NONNULL_END
