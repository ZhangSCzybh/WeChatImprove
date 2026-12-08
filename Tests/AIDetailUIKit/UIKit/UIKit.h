#import <Foundation/Foundation.h>
typedef NS_ENUM(NSInteger,UIApplicationState){UIApplicationStateActive,UIApplicationStateInactive,UIApplicationStateBackground};
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property(nonatomic) UIApplicationState applicationState;
@end
@interface UIView : NSObject
@property(nonatomic,strong) id window;
@end
@interface UISwitch : UIView
@property(nonatomic,getter=isOn) BOOL on;
@end
@interface UITableView : UIView
@property(nonatomic) NSUInteger reloadCount;
- (void)reloadData;
@end
@class UINavigationController;
@protocol UIViewControllerTransitionCoordinatorContext <NSObject>
@property(nonatomic,readonly,getter=isCancelled) BOOL cancelled;
@end
@protocol UIViewControllerTransitionCoordinator <NSObject>
- (BOOL)animateAlongsideTransition:(void(^)(id<UIViewControllerTransitionCoordinatorContext> context))animation
    completion:(void(^)(id<UIViewControllerTransitionCoordinatorContext> context))completion;
@end
@interface UIViewController : NSObject
@property(nonatomic,strong) UIView *view;
@property(nonatomic,strong) UIViewController *presentedViewController;
@property(nonatomic,weak) UIViewController *presentingViewController,*parentViewController;
@property(nonatomic,weak) UINavigationController *navigationController;
@property(nonatomic,readonly,getter=isViewLoaded) BOOL viewLoaded;
@property(nonatomic,getter=isBeingDismissed) BOOL beingDismissed;
@property(nonatomic,getter=isMovingFromParentViewController) BOOL movingFromParentViewController;
@property(nonatomic,strong) id<UIViewControllerTransitionCoordinator> transitionCoordinator;
@property(nonatomic,copy) void (^fixtureDismissalCompletion)(void);
- (void)presentViewController:(UIViewController *)controller animated:(BOOL)animated completion:(void(^)(void))completion;
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void(^)(void))completion;
- (void)completeFixtureDismissal;
@end
@interface UINavigationController : UIViewController
@property(nonatomic,strong) UIViewController *topViewController;
@end
@interface UITableViewController : UIViewController @end
typedef NS_ENUM(NSInteger,UIAlertControllerStyle){UIAlertControllerStyleActionSheet,UIAlertControllerStyleAlert};
typedef NS_ENUM(NSInteger,UIAlertActionStyle){UIAlertActionStyleDefault,UIAlertActionStyleCancel};
@interface UIAlertAction : NSObject
@property(nonatomic,copy) NSString *title;
@property(nonatomic) UIAlertActionStyle style;
@property(nonatomic,copy) void (^handler)(UIAlertAction *action);
+ (instancetype)actionWithTitle:(NSString *)title style:(UIAlertActionStyle)style handler:(void(^)(UIAlertAction *))handler;
@end
@interface UIAlertController : UIViewController
@property(nonatomic,copy) NSString *title,*message;
@property(nonatomic) UIAlertControllerStyle preferredStyle;
@property(nonatomic,strong) NSMutableArray<UIAlertAction *> *actions;
+ (instancetype)alertControllerWithTitle:(NSString *)title message:(NSString *)message preferredStyle:(UIAlertControllerStyle)style;
- (void)addAction:(UIAlertAction *)action;
@end
FOUNDATION_EXPORT NSNotificationName const UIApplicationDidBecomeActiveNotification;
FOUNDATION_EXPORT NSNotificationName const UIApplicationDidEnterBackgroundNotification;
FOUNDATION_EXPORT NSNotificationName const UIApplicationWillEnterForegroundNotification;
FOUNDATION_EXPORT NSNotificationName const UIApplicationSignificantTimeChangeNotification;
FOUNDATION_EXPORT NSNotificationName const UIApplicationProtectedDataDidBecomeAvailable;
