#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/runtime.h>
#import "CSQuickPanelGesturePolicy.h"

@class UIView,UIViewController,UINavigationController,UIWindow,UIWindowScene,UIGestureRecognizer,UITouch,UIEvent;
typedef NS_ENUM(NSInteger,UIGestureRecognizerState) { UIGestureRecognizerStatePossible,UIGestureRecognizerStateBegan,UIGestureRecognizerStateChanged,UIGestureRecognizerStateEnded,UIGestureRecognizerStateCancelled,UIGestureRecognizerStateFailed,UIGestureRecognizerStateRecognized=UIGestureRecognizerStateEnded };
typedef NS_ENUM(NSInteger,UIApplicationState) { UIApplicationStateActive,UIApplicationStateInactive,UIApplicationStateBackground };
typedef NS_ENUM(NSInteger,UISceneActivationState) { UISceneActivationStateForegroundActive,UISceneActivationStateForegroundInactive };
typedef NS_OPTIONS(NSUInteger,CSQuickPanelTriggerLocations) { CSQuickPanelTriggerHome=1,CSQuickPanelTriggerChat=2 };
enum { UITouchTypeDirect=0 };
@protocol UIGestureRecognizerDelegate <NSObject>
@optional
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture;
@end
@interface UIResponder:NSObject
@property(nonatomic,weak) UIResponder *nextResponder;
@end
@implementation UIResponder @end
@interface UIView:UIResponder
@property(nonatomic) CGRect bounds;
@property(nonatomic) BOOL hidden,userInteractionEnabled;
@property(nonatomic) CGFloat alpha;
@property(nonatomic,weak) UIView *superview;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) NSMutableArray<UIView *> *subviews;
@property(nonatomic,strong) NSMutableArray<UIGestureRecognizer *> *gestureRecognizers;
- (void)addSubview:(UIView *)view;
- (void)addGestureRecognizer:(UIGestureRecognizer *)gesture;
- (BOOL)isDescendantOfView:(UIView *)view;
@end
@interface UIWindow:UIView
@property(nonatomic,strong) UIWindowScene *windowScene;
@property(nonatomic,strong) UIViewController *rootViewController;
@end
@interface UIWindowScene:NSObject
@property(nonatomic) UISceneActivationState activationState;
@end
@implementation UIWindowScene @end
@interface UIApplication:NSObject
@property(nonatomic) UIApplicationState applicationState;
+ (instancetype)sharedApplication;
@end
@implementation UIApplication
+ (instancetype)sharedApplication { static UIApplication *app;static dispatch_once_t once;dispatch_once(&once,^{app=[self new];});return app; }
@end
@interface UIViewController:UIResponder
@property(nonatomic,strong) UIView *view;
@property(nonatomic,readonly) UIView *viewIfLoaded;
@property(nonatomic,weak) UIViewController *parentViewController;
@property(nonatomic,weak) UINavigationController *navigationController;
@property(nonatomic,strong) UIViewController *presentedViewController;
@property(nonatomic,strong) id transitionCoordinator;
@property(nonatomic) BOOL isBeingDismissed,isBeingPresented;
@end
@implementation UIViewController
- (instancetype)init {if((self=[super init])){_view=[UIView new];_view.nextResponder=self;}return self;}
- (UIView *)viewIfLoaded {return self.view;}
@end
@interface UINavigationController:UIViewController
@property(nonatomic,strong) UIViewController *visibleViewController;
@property(nonatomic,copy) NSArray *viewControllers;
@end
@implementation UINavigationController @end
@interface UITabBarController:UIViewController
@property(nonatomic,strong) UIViewController *selectedViewController;
@end
@implementation UITabBarController @end
@interface MMTabBarController:UITabBarController @end
@implementation MMTabBarController @end
// Match the host's UIKit compatibility claim without implementing its selectors.
@interface WCTabBarController:UIViewController @end
@implementation WCTabBarController
- (BOOL)isKindOfClass:(Class)cls {return cls==UITabBarController.class || [super isKindOfClass:cls];}
@end
@interface NewMainTabBarViewController:WCTabBarController
@property(nonatomic,strong) UIViewController *selectedViewController;
@end
@implementation NewMainTabBarViewController @end
@interface BaseMsgContentViewController:UIViewController
@property(nonatomic,strong) id toolView;
@end
@implementation BaseMsgContentViewController @end
@interface TextTool:NSObject
@property(nonatomic,strong) UIView *textView;
@end
@implementation TextTool @end
@interface UIGestureRecognizer:NSObject
@property(nonatomic,weak) UIView *view;
@property(nonatomic,weak) id<UIGestureRecognizerDelegate> delegate;
@property(nonatomic) UIGestureRecognizerState state;
@property(nonatomic) BOOL enabled,cancelsTouchesInView,delaysTouchesBegan,delaysTouchesEnded;
@property(nonatomic,copy) NSArray *allowedTouchTypes;
@property(nonatomic,copy) NSString *name;
@property(nonatomic,weak) id target;
@property(nonatomic) SEL action;
- (instancetype)initWithTarget:(id)target action:(SEL)action;
- (void)reset;
@end
@implementation UIGestureRecognizer
- (instancetype)initWithTarget:(id)target action:(SEL)action {if((self=[super init])){_target=target;_action=action;_enabled=YES;}return self;}
- (void)setState:(UIGestureRecognizerState)value {
    if(value==UIGestureRecognizerStateRecognized && [self.delegate respondsToSelector:@selector(gestureRecognizerShouldBegin:)] && ![self.delegate gestureRecognizerShouldBegin:self])value=UIGestureRecognizerStateFailed;
    _state=value;
    if(value==UIGestureRecognizerStateRecognized && self.target && self.action) ((void(*)(id,SEL,id))[self.target methodForSelector:self.action])(self.target,self.action,self);
}
- (void)reset {self.state=UIGestureRecognizerStatePossible;}
@end
@interface UIPanGestureRecognizer:UIGestureRecognizer @end
@implementation UIPanGestureRecognizer @end
@interface UIScreenEdgePanGestureRecognizer:UIPanGestureRecognizer @end
@implementation UIScreenEdgePanGestureRecognizer @end
@implementation UIView
- (instancetype)init {if((self=[super init])){_bounds=CGRectMake(0,0,390,83);_alpha=1;_userInteractionEnabled=YES;_subviews=[NSMutableArray array];_gestureRecognizers=[NSMutableArray array];}return self;}
- (UIWindow *)window {return _window ?: self.superview.window;}
- (void)addSubview:(UIView *)view {[self.subviews addObject:view];view.superview=self;}
- (void)addGestureRecognizer:(UIGestureRecognizer *)gesture {[self.gestureRecognizers addObject:gesture];gesture.view=self;}
- (BOOL)isDescendantOfView:(UIView *)view {for(UIView *part=self;part;part=part.superview)if(part==view)return YES;return NO;}
@end
@implementation UIWindow @end
@interface UITouch:NSObject
@property(nonatomic) CGPoint point;
- (CGPoint)locationInView:(UIView *)view;
@end
@implementation UITouch
- (CGPoint)locationInView:(UIView *)view {return self.point;}
@end
@interface UIEvent:NSObject
@property(nonatomic,copy) NSSet *allTouches;
@end
@implementation UIEvent @end
@interface CSTabBarSystemGlass:UIView
@property(nonatomic) NSUInteger cancellations;
- (void)invalidateInteraction;
@end
@implementation CSTabBarSystemGlass
- (void)invalidateInteraction {self.cancellations++;}
@end
static BOOL backupReady=YES,backupSuspended;
static BOOL CSBackupIsReady(void){return backupReady;}
static BOOL CSBackupAccountIsSuspended(void){return backupSuspended;}
static BOOL styledHitHandled;
static CGRect styledHitRect;
static BOOL CSTabBarContainsPoint(id bar,CGPoint point,BOOL *handled){*handled=styledHitHandled;return CGRectContainsPoint(styledHitRect,point);}
@class CSQuickPanelOverlayViewController;
@interface CSQuickPanelCoordinator:NSObject
@property(nonatomic) BOOL enabled;
@property(nonatomic) CSQuickPanelTriggerLocations locations;
@property(nonatomic) NSUInteger showCalls;
@property(nonatomic,weak) UIViewController *shownSource;
@property(nonatomic,strong) CSQuickPanelOverlayViewController *shownOverlay;
+ (instancetype)shared;
- (CSQuickPanelOverlayViewController *)overlayForWindow:(UIWindow *)window;
- (void)showFromController:(UIViewController *)source preview:(BOOL)preview;
@end
@implementation CSQuickPanelCoordinator
+ (instancetype)shared {static CSQuickPanelCoordinator *coordinator;static dispatch_once_t once;dispatch_once(&once,^{coordinator=[self new];});return coordinator;}
- (CSQuickPanelOverlayViewController *)overlayForWindow:(UIWindow *)window {return window ? self.shownOverlay:nil;}
- (void)showFromController:(UIViewController *)source preview:(BOOL)preview {self.showCalls++;self.shownSource=source;}
@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "QuickPanelCoordinatorProduction.h"
#pragma clang diagnostic pop

static NSUInteger checks;
#define Check(value) do{checks++;if(!(value)){NSLog(@"QuickPanel coordinator FAIL line %d: %s",__LINE__,#value);exit(1);}}while(0)
static UITouch *Touch(CGFloat x,CGFloat y){UITouch *touch=[UITouch new];touch.point=CGPointMake(x,y);return touch;}
static void Move(CSQuickPanelSwipeRecognizer *recognizer,UITouch *touch,UIEvent *event,CGFloat x,CGFloat y){touch.point=CGPointMake(x,y);[recognizer touchesMoved:event.allTouches withEvent:event];}
static void Begin(CSQuickPanelSwipeRecognizer *recognizer,UITouch *touch,UIEvent *event){[recognizer reset];event.allTouches=[NSSet setWithObject:touch];[recognizer touchesBegan:event.allTouches withEvent:event];}

static void TestNativeSwipe(BOOL modern) {
    CSQuickPanelCoordinator *coordinator=CSQuickPanelCoordinator.shared;coordinator.enabled=YES;coordinator.locations=CSQuickPanelTriggerHome|CSQuickPanelTriggerChat;coordinator.showCalls=0;
    UIWindow *window=[UIWindow new];UIWindowScene *scene=[UIWindowScene new];window.windowScene=scene;
    UIViewController *owner=modern ? (id)[NewMainTabBarViewController new]:[MMTabBarController new];window.rootViewController=owner;owner.view.window=window;
    UIViewController *page=[UIViewController new];page.view.window=window;
    UINavigationController *navigation=[UINavigationController new];navigation.visibleViewController=page;navigation.viewControllers=@[page];page.navigationController=navigation;page.parentViewController=navigation;navigation.parentViewController=owner;
    if(modern)[(NewMainTabBarViewController *)owner setSelectedViewController:navigation];else[(MMTabBarController *)owner setSelectedViewController:navigation];
    UIView *bar=[UIView new];bar.window=window;bar.nextResponder=owner;
    CSTabBarSystemGlass *glass=[CSTabBarSystemGlass new];[bar addSubview:glass];UIView *lens=[UIView new];[glass addSubview:lens];
    CSQuickPanelGestureBinding *binding=[[CSQuickPanelGestureBinding alloc]initWithView:bar chatController:nil];
    Check(CSQPVisibleController(owner)==page);Check([binding sourceController]==page);
    UITouch *touch=Touch(40,20);UIEvent *event=[UIEvent new];
    styledHitHandled=NO;Check([binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);
    // A lifted floating bar can receive a hit above the original 83pt host bounds.
    styledHitHandled=YES;styledHitRect=CGRectMake(15,-30,340,60);touch.point=CGPointMake(40,-15);
    Check([binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);touch.point=CGPointMake(5,-15);Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);
    styledHitHandled=NO;touch.point=CGPointMake(40,20);
    UIGestureRecognizer *nativePrivate=[UIGestureRecognizer new];[lens addGestureRecognizer:nativePrivate];
    UIPanGestureRecognizer *nativePan=[UIPanGestureRecognizer new];[lens addGestureRecognizer:nativePan];
    UIPanGestureRecognizer *legacyPan=[UIPanGestureRecognizer new];[bar addGestureRecognizer:legacyPan];
    UIView *unrelated=[UIView new];UIPanGestureRecognizer *unrelatedPan=[UIPanGestureRecognizer new];[unrelated addGestureRecognizer:unrelatedPan];
    Check([binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:nativePrivate]);
    Check([binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:nativePan]);
    Check(![binding gestureRecognizer:binding.recognizer shouldBeRequiredToFailByGestureRecognizer:nativePan]);
    Check([binding gestureRecognizer:binding.recognizer shouldBeRequiredToFailByGestureRecognizer:legacyPan]);
    Check(![binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:legacyPan]);
    Check(![binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:unrelatedPan]);
    // Taps, downward movement and horizontal lens dragging retain native tracking.
    Begin(binding.recognizer,touch,event);[binding.recognizer touchesEnded:event.allTouches withEvent:event];Check(coordinator.showCalls==0 && glass.cancellations==0);
    Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,70,20);Check(binding.recognizer.state==UIGestureRecognizerStateFailed && coordinator.showCalls==0 && glass.cancellations==0);
    touch.point=CGPointMake(40,20);Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,40,32);Check(binding.recognizer.state==UIGestureRecognizerStateFailed && coordinator.showCalls==0);
    touch.point=CGPointMake(40,20);Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,42,-27);Check(binding.recognizer.state==UIGestureRecognizerStatePossible && coordinator.showCalls==0 && glass.cancellations==0);
    Move(binding.recognizer,touch,event,42,-28);Check(binding.recognizer.state==UIGestureRecognizerStateRecognized && coordinator.showCalls==1 && coordinator.shownSource==page && glass.cancellations==1);
    Move(binding.recognizer,touch,event,42,-80);Check(coordinator.showCalls==1 && glass.cancellations==1);
    // Multiple fingers, cancellation, inactive scenes and suspended accounts do not open.
    touch.point=CGPointMake(40,20);Begin(binding.recognizer,touch,event);[binding.recognizer touchesCancelled:event.allTouches withEvent:event];Check(binding.recognizer.state==UIGestureRecognizerStateFailed && coordinator.showCalls==1);
    [binding.recognizer reset];event.allTouches=[NSSet setWithObjects:touch,Touch(60,20),nil];[binding.recognizer touchesBegan:event.allTouches withEvent:event];Check(binding.recognizer.state==UIGestureRecognizerStateFailed);
    scene.activationState=UISceneActivationStateForegroundInactive;Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);scene.activationState=UISceneActivationStateForegroundActive;
    backupSuspended=YES;Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);backupSuspended=NO;
    bar.hidden=YES;Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);bar.hidden=NO;
    coordinator.locations=CSQuickPanelTriggerChat;Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:touch]);coordinator.locations|=CSQuickPanelTriggerHome;
}
static void TestModernCompatibilityClaim(void) {
    WCTabBarController *owner=[WCTabBarController new];Check([owner isKindOfClass:UITabBarController.class]);
    Check(![owner respondsToSelector:@selector(selectedViewController)]);Check(CSQPVisibleController(owner)==owner);
}
static void TestChatScope(void) {
    CSQuickPanelCoordinator *coordinator=CSQuickPanelCoordinator.shared;coordinator.enabled=YES;coordinator.locations=CSQuickPanelTriggerChat;
    UIWindow *window=[UIWindow new];BaseMsgContentViewController *chat=[BaseMsgContentViewController new];chat.view.window=window;window.rootViewController=chat;
    TextTool *tool=[TextTool new];tool.textView=[UIView new];tool.textView.bounds=CGRectMake(0,0,300,40);[chat.view addSubview:tool.textView];chat.toolView=tool;
    CSQuickPanelGestureBinding *binding=[[CSQuickPanelGestureBinding alloc]initWithView:chat.view chatController:chat];
    UIPanGestureRecognizer *inputPan=[UIPanGestureRecognizer new];[tool.textView addGestureRecognizer:inputPan];
    UIGestureRecognizer *other=[UIGestureRecognizer new];[chat.view addGestureRecognizer:other];
    Check([binding gestureRecognizer:binding.recognizer shouldReceiveTouch:Touch(30,20)]);
    Check(![binding gestureRecognizer:binding.recognizer shouldReceiveTouch:Touch(30,80)]);
    Check([binding gestureRecognizer:binding.recognizer shouldBeRequiredToFailByGestureRecognizer:inputPan]);
    Check(![binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:other]);
    NSUInteger calls=coordinator.showCalls;UITouch *touch=Touch(30,20);UIEvent *event=[UIEvent new];Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,30,-28);Check(coordinator.showCalls==calls+1 && coordinator.shownSource==chat);
}
int main(void){@autoreleasepool{TestModernCompatibilityClaim();TestNativeSwipe(NO);TestNativeSwipe(YES);TestChatScope();printf("Quick panel coordinator/native swipe: %lu checks passed.\n",(unsigned long)checks);}return 0;}
