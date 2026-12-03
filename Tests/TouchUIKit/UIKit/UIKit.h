#import "../../TabBarUIKit/UIKit/UIKit.h"
extern NSString *const UIScreenCapturedDidChangeNotification;
typedef NS_ENUM(NSInteger, UIEventType) { UIEventTypeTouches, UIEventTypeMotion };
@interface UIEvent (TouchTest)
@property(nonatomic) UIEventType type;
@end
@interface UIColor (TouchTest)
+ (instancetype)redColor;
+ (instancetype)whiteColor;
@end
@interface UIView (TouchTest)
+ (void)animateWithDuration:(double)duration animations:(void (^)(void))animations completion:(void (^)(BOOL))completion;
@end
@interface UIApplication (TouchTest)
- (void)sendEvent:(UIEvent *)event;
@end
