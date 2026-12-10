#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CSFriendRelationshipProgressOverlay : NSObject
+ (instancetype)shared;
- (void)settingsPageVisibilityChanged:(UIViewController *)page account:(NSString *)account epoch:(NSUInteger)epoch;
@end

FOUNDATION_EXPORT void CSFriendRelationshipProgressWindowDidChange(UIWindow *window);

NS_ASSUME_NONNULL_END
