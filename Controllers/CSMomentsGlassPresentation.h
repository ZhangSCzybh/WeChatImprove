#import <UIKit/UIKit.h>

@interface CSMomentsGlassPresentation : NSObject
- (void)applyToOwner:(UIViewController *)owner feed:(UIScrollView *)feed;
- (void)suppressDecoration:(UIView *)view;
- (void)restore;
@end
