#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const CSCalendarMemosDidChangeNotification;
FOUNDATION_EXPORT NSString *CSCalendarMemoDateKey(NSDate *date);
FOUNDATION_EXPORT NSDate * _Nullable CSCalendarMemoDateFromKey(NSString *key);

/// Main-thread only. A handle expires on logout, even if the same owner logs in again.
@interface CSCalendarMemoStore : NSObject
+ (nullable instancetype)currentStore;
- (instancetype)init NS_UNAVAILABLE;
@property(nonatomic, readonly) BOOL isCurrent;
@property(nonatomic, readonly) NSUInteger count;
/// 0 = empty, 1 = pending, 2 = all completed.
- (NSInteger)markerForDate:(NSString *)dateKey;
- (NSArray<NSDictionary *> *)memosForDate:(nullable NSString *)dateKey;
- (BOOL)saveMemoID:(nullable NSString *)identifier date:(NSString *)dateKey content:(NSString *)content error:(NSError **)error;
- (BOOL)saveMemoID:(nullable NSString *)identifier date:(NSString *)dateKey content:(NSString *)content
              time:(nullable NSString *)time source:(nullable NSDictionary *)source error:(NSError **)error;
- (nullable NSDictionary *)memoForSource:(NSDictionary *)source;
- (BOOL)setCompleted:(BOOL)completed memoID:(NSString *)identifier error:(NSError **)error;
- (BOOL)deleteMemoID:(NSString *)identifier error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
