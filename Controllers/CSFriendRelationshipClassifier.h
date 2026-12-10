#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, CSFriendRelationshipStatus) {
    CSFriendRelationshipStatusMutual = 0,
    CSFriendRelationshipStatusRemovedOrBlocked = 1,
    CSFriendRelationshipStatusAccountAbnormal = 2,
    CSFriendRelationshipStatusUnknown = 3,
    CSFriendRelationshipStatusSkipped = 4,
};

/// Classifies one owned prepay reply. The caller enforces request and account identity.
FOUNDATION_EXPORT NSDictionary *CSFriendRelationshipClassify(NSDictionary *payload, BOOL transportFailed);

NS_ASSUME_NONNULL_END
