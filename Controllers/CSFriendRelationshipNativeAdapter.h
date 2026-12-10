#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeAvailable(void);
FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeBusy(void);
/// Submission and invalidation belong to the main queue. Completion is asynchronous on main.
FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeSubmit(NSString *name,
    void (^completion)(NSDictionary *payload, BOOL transportFailed));
FOUNDATION_EXPORT void CSFriendRelationshipNativeInvalidate(void);

/// Uses the native contact manager on the main queue.
FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeCanDeleteContacts(id _Nullable manager);
FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeDeleteContact(id manager, id contact);

/// Hook boundaries retain ownership after cancellation so late replies remain isolated.
FOUNDATION_EXPORT void CSFriendRelationshipNativeSetHooksReady(BOOL ready);
FOUNDATION_EXPORT void CSFriendRelationshipNativeCapture(id request);
FOUNDATION_EXPORT BOOL CSFriendRelationshipNativeConsume(id _Nullable response, id request,
    BOOL failed, BOOL systemError);

NS_ASSUME_NONNULL_END
