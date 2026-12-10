#import <UIKit/UIKit.h>
#import "CSFriendRelationshipProgressOverlay.h"

%hook UIWindow
- (void)didAddSubview:(UIView *)subview {
    %orig;
    CSFriendRelationshipProgressWindowDidChange(self);
}
%end
