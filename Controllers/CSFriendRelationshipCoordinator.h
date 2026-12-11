#import <Foundation/Foundation.h>
#import "CSFriendRelationshipClassifier.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CSFriendRelationshipDidChangeNotification;
FOUNDATION_EXPORT BOOL CSFriendRelationshipCategoryAllowsBatchDeletion(CSFriendRelationshipStatus category);

@interface CSFriendRelationshipProgressSnapshot : NSObject
@property(nonatomic, copy, readonly) NSString *accountID;
@property(nonatomic, readonly) NSUInteger accountEpoch;
@property(nonatomic, readonly) NSUInteger generation;
@property(nonatomic, readonly) BOOL running;
@property(nonatomic, readonly) NSUInteger completedCount;
@property(nonatomic, readonly) NSUInteger totalCount;
@property(nonatomic, readonly) BOOL hasRecheckableResults;
@property(nonatomic, copy, readonly) NSArray<NSNumber *> *categoryCounts;
@property(nonatomic, copy, readonly) NSString *pauseReason;
@end

@interface CSFriendRelationshipCoordinator : NSObject
+ (instancetype)shared;
@property(nonatomic, readonly) BOOL running;
@property(nonatomic, copy, readonly) NSString *accountID;
@property(nonatomic, copy, readonly) NSArray<NSString *> *targets;
@property(nonatomic, copy, readonly) NSDictionary<NSString *, NSDictionary *> *results;
@property(nonatomic, copy, readonly) NSString *pauseReason;
- (CSFriendRelationshipProgressSnapshot *)progressSnapshot;
- (void)invalidateProgressSnapshot;
- (NSArray<NSString *> *)eligibleContactNames;
- (BOOL)isEligibleContactName:(NSString *)name;
- (NSString *)displayNameForContact:(NSString *)name;
- (nullable NSDictionary *)visibleResultForContact:(NSString *)name;
- (BOOL)removeResultForContact:(NSString *)name
                       category:(CSFriendRelationshipStatus)category
                        account:(NSString *)account
                          epoch:(NSUInteger)epoch;
/// Deletes eligible contacts from the confirmed page snapshot on the main queue.
- (void)deleteContacts:(NSArray<NSString *> *)names
              category:(CSFriendRelationshipStatus)category
               account:(NSString *)account
                 epoch:(NSUInteger)epoch
            completion:(void (^)(NSUInteger removed, NSUInteger remaining, NSError * _Nullable error))completion;
/// Deletes eligible contacts explicitly selected in the native friend picker and confirmed on the main queue.
- (void)deleteSelectedContacts:(NSArray<NSString *> *)names
                       account:(NSString *)account
                         epoch:(NSUInteger)epoch
                    completion:(void (^)(NSUInteger removed, NSUInteger remaining, NSError * _Nullable error))completion;
- (BOOL)startNames:(NSArray<NSString *> *)names error:(NSError **)error;
- (BOOL)resume:(NSError **)error;
- (BOOL)recheck:(NSError **)error;
- (void)pause;
- (void)clear;
@end
NS_ASSUME_NONNULL_END
