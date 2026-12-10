#import <Foundation/Foundation.h>
#import "CSFriendRelationshipClassifier.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const CSFriendRelationshipDidChangeNotification;

@interface CSFriendRelationshipCoordinator : NSObject
+ (instancetype)shared;
@property(nonatomic, readonly) BOOL running;
@property(nonatomic, copy, readonly) NSString *accountID;
@property(nonatomic, copy, readonly) NSArray<NSString *> *targets;
@property(nonatomic, copy, readonly) NSDictionary<NSString *, NSDictionary *> *results;
@property(nonatomic, copy, readonly) NSString *pauseReason;
- (NSArray<NSString *> *)eligibleContactNames;
- (BOOL)isEligibleContactName:(NSString *)name;
- (NSString *)displayNameForContact:(NSString *)name;
- (BOOL)startNames:(NSArray<NSString *> *)names error:(NSError **)error;
- (BOOL)resume:(NSError **)error;
- (BOOL)recheck:(NSError **)error;
- (void)pause;
- (void)clear;
@end
NS_ASSUME_NONNULL_END
