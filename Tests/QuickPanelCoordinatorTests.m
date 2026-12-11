#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <math.h>
#import <objc/runtime.h>
#import "CSQuickPanelGesturePolicy.h"

@class UIView,UIViewController,UINavigationController,UIWindow,UIWindowScene,UIGestureRecognizer,UITouch,UIEvent;
typedef struct { CGFloat top,left,bottom,right; } UIEdgeInsets;
typedef NS_ENUM(NSInteger,UIGestureRecognizerState) { UIGestureRecognizerStatePossible,UIGestureRecognizerStateBegan,UIGestureRecognizerStateChanged,UIGestureRecognizerStateEnded,UIGestureRecognizerStateCancelled,UIGestureRecognizerStateFailed,UIGestureRecognizerStateRecognized=UIGestureRecognizerStateEnded };
typedef NS_ENUM(NSInteger,UIApplicationState) { UIApplicationStateActive,UIApplicationStateInactive,UIApplicationStateBackground };
typedef NS_ENUM(NSInteger,UISceneActivationState) { UISceneActivationStateForegroundActive,UISceneActivationStateForegroundInactive };
typedef NS_OPTIONS(NSUInteger,CSQuickPanelTriggerLocations) { CSQuickPanelTriggerHome=1,CSQuickPanelTriggerChat=2 };
enum { UITouchTypeDirect=0, UIAccessibilityTraitButton, UIControlEventTouchUpInside,
       UIScrollViewContentInsetAdjustmentNever, UIAccessibilityAnnouncementNotification,
       UIAccessibilityScreenChangedNotification, UIImpactFeedbackStyleLight, UIViewAnimationOptionCurveEaseOut,
       UIViewAutoresizingFlexibleWidth=1, UIViewAutoresizingFlexibleHeight=2 };
static NSString *const kCACornerCurveContinuous=@"continuous";
@interface UIColor:NSObject
+ (UIColor *)clearColor;
+ (UIColor *)whiteColor;
+ (UIColor *)blackColor;
+ (UIColor *)tertiaryLabelColor;
+ (UIColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha;
@end
@implementation UIColor
+ (UIColor *)clearColor {return [self new];}
+ (UIColor *)whiteColor {return [self new];}
+ (UIColor *)blackColor {return [self new];}
+ (UIColor *)tertiaryLabelColor {return [self new];}
+ (UIColor *)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha {return [self new];}
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha {return self;}
@end
@interface ViewLayer:NSObject
@property(nonatomic) CGFloat cornerRadius;
@property(nonatomic,copy) NSString *cornerCurve;
- (void)removeAllAnimations;
@end
@implementation ViewLayer
- (void)removeAllAnimations {}
@end
@protocol UIGestureRecognizerDelegate <NSObject>
@optional
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture;
@end
@interface UIResponder:NSObject
@property(nonatomic,weak) UIResponder *nextResponder;
@end
@implementation UIResponder @end
@interface UIView:UIResponder
@property(nonatomic) CGRect frame,bounds;
@property(nonatomic) CGPoint center;
@property(nonatomic) CGAffineTransform transform;
@property(nonatomic) UIEdgeInsets safeAreaInsets;
@property(nonatomic) BOOL hidden,userInteractionEnabled,accessibilityViewIsModal,clipsToBounds;
@property(nonatomic) CGFloat alpha;
@property(nonatomic) NSUInteger autoresizingMask;
@property(nonatomic,strong) UIColor *backgroundColor;
@property(nonatomic,strong) ViewLayer *layer;
@property(nonatomic,weak) UIView *superview;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic,strong) NSMutableArray<UIView *> *subviews;
@property(nonatomic,strong) NSMutableArray<UIGestureRecognizer *> *gestureRecognizers;
- (void)addSubview:(UIView *)view;
- (void)bringSubviewToFront:(UIView *)view;
- (void)removeFromSuperview;
- (void)layoutIfNeeded;
- (instancetype)initWithFrame:(CGRect)frame;
- (BOOL)endEditing:(BOOL)force;
- (void)addGestureRecognizer:(UIGestureRecognizer *)gesture;
- (BOOL)isDescendantOfView:(UIView *)view;
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view;
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event;
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event;
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations;
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations completion:(void (^)(BOOL))completion;
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(NSUInteger)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion;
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
@property(nonatomic,strong) NSMutableArray<UIViewController *> *children;
- (void)viewDidLoad;
- (void)viewDidLayoutSubviews;
- (void)addChildViewController:(UIViewController *)child;
- (void)didMoveToParentViewController:(UIViewController *)parent;
- (void)willMoveToParentViewController:(UIViewController *)parent;
- (void)removeFromParentViewController;
@end
@implementation UIViewController
@synthesize view=_view,children=_children;
- (UIView *)view {
    if (!_view) {
        _view=[UIView new];
        _view.nextResponder=self;
        [self viewDidLoad];
    }
    return _view;
}
- (UIView *)viewIfLoaded {return _view;}
- (void)viewDidLoad {}
- (void)viewDidLayoutSubviews {}
- (NSMutableArray *)children {
    if (!_children) _children=[NSMutableArray new];
    return _children;
}
- (void)addChildViewController:(UIViewController *)child {child.parentViewController=self;[self.children addObject:child];}
- (void)didMoveToParentViewController:(UIViewController *)parent {}
- (void)willMoveToParentViewController:(UIViewController *)parent {}
- (void)removeFromParentViewController {[self.parentViewController.children removeObjectIdenticalTo:self];self.parentViewController=nil;}
@end
@interface UIAlertController:UIViewController @end
@implementation UIAlertController @end
@interface UIControl:UIView
@property(nonatomic,copy) NSString *accessibilityLabel;
@property(nonatomic) NSUInteger accessibilityTraits;
- (void)addTarget:(id)target action:(SEL)action forControlEvents:(NSUInteger)events;
@end
@implementation UIControl
- (void)addTarget:(id)target action:(SEL)action forControlEvents:(NSUInteger)events {}
@end
@interface UIScrollView:UIView
@property(nonatomic) BOOL scrollEnabled,alwaysBounceVertical,showsVerticalScrollIndicator;
@property(nonatomic) NSUInteger contentInsetAdjustmentBehavior;
@property(nonatomic) CGSize contentSize;
@end
@implementation UIScrollView @end
@interface CSQuickPanelBackgroundView:UIView
@property(nonatomic,copy) void (^appearanceChanged)(BOOL lightContent);
- (void)reloadAppearance;
@end
@implementation CSQuickPanelBackgroundView
- (void)reloadAppearance {}
@end
@interface CSQuickPanelContentView:UIView
@property(nonatomic) CGFloat preferredHeight;
@property(nonatomic) BOOL backgroundUsesLightContent;
@property(nonatomic,copy) void (^actionHandler)(NSString *identifier);
- (CGFloat)preferredHeightForWidth:(CGFloat)width;
- (void)reloadContent;
@end
@implementation CSQuickPanelContentView
- (CGFloat)preferredHeightForWidth:(CGFloat)width {return self.preferredHeight;}
- (void)reloadContent {if (!self.preferredHeight) self.preferredHeight=270;}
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
@interface UITapGestureRecognizer:UIGestureRecognizer @end
@implementation UITapGestureRecognizer @end
@interface UIPanGestureRecognizer:UIGestureRecognizer
@property(nonatomic) CGPoint velocity,translation;
- (CGPoint)velocityInView:(UIView *)view;
- (CGPoint)translationInView:(UIView *)view;
@end
@implementation UIPanGestureRecognizer
- (CGPoint)velocityInView:(UIView *)view {return self.velocity;}
- (CGPoint)translationInView:(UIView *)view {return self.translation;}
@end
@interface UIScreenEdgePanGestureRecognizer:UIPanGestureRecognizer @end
@implementation UIScreenEdgePanGestureRecognizer @end
@implementation UIView
@synthesize window=_window,safeAreaInsets=_safeAreaInsets;
- (instancetype)init {return [self initWithFrame:CGRectMake(0,0,390,83)];}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super init])) {
        self.frame=frame;
        _layer=[ViewLayer new];
        _transform=CGAffineTransformIdentity;
        _alpha=1;
        _userInteractionEnabled=YES;
        _subviews=[NSMutableArray array];
        _gestureRecognizers=[NSMutableArray array];
    }
    return self;
}
- (void)setFrame:(CGRect)frame {
    _frame=frame;
    _bounds.size=frame.size;
    _center=CGPointMake(CGRectGetMidX(frame),CGRectGetMidY(frame));
}
- (void)setBounds:(CGRect)bounds {
    _bounds=bounds;
    _frame=CGRectMake(_center.x-CGRectGetWidth(bounds)/2,_center.y-CGRectGetHeight(bounds)/2,bounds.size.width,bounds.size.height);
}
- (void)setCenter:(CGPoint)center {
    _center=center;
    _frame.origin=CGPointMake(center.x-CGRectGetWidth(self.bounds)/2,center.y-CGRectGetHeight(self.bounds)/2);
}
- (UIWindow *)window {return [self isKindOfClass:UIWindow.class] ? (id)self : (_window ?: self.superview.window);}
- (UIEdgeInsets)safeAreaInsets {return self.superview ? self.superview.safeAreaInsets : _safeAreaInsets;}
- (void)addSubview:(UIView *)view {[view removeFromSuperview];[self.subviews addObject:view];view.superview=self;}
- (void)bringSubviewToFront:(UIView *)view {if (view.superview==self) [self addSubview:view];}
- (void)removeFromSuperview {[self.superview.subviews removeObjectIdenticalTo:self];self.superview=nil;}
- (void)layoutIfNeeded {
    if ([self.nextResponder isKindOfClass:UIViewController.class]) [(UIViewController *)self.nextResponder viewDidLayoutSubviews];
}
- (BOOL)endEditing:(BOOL)force {return YES;}
- (void)addGestureRecognizer:(UIGestureRecognizer *)gesture {[self.gestureRecognizers addObject:gesture];gesture.view=self;}
- (BOOL)isDescendantOfView:(UIView *)view {for(UIView *part=self;part;part=part.superview)if(part==view)return YES;return NO;}
- (CGPoint)rootOrigin {
    CGPoint origin=CGPointZero;
    for (UIView *view=self;view;view=view.superview) {
        origin.x+=view.frame.origin.x-view.bounds.origin.x+view.transform.tx;
        origin.y+=view.frame.origin.y-view.bounds.origin.y+view.transform.ty;
    }
    return origin;
}
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view {
    CGPoint from=[self rootOrigin],to=[view rootOrigin];
    return CGRectOffset(rect,from.x-to.x,from.y-to.y);
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(self.bounds,point);
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || !self.userInteractionEnabled || self.alpha<.01 || ![self pointInside:point withEvent:event]) return nil;
    for (UIView *subview in self.subviews.reverseObjectEnumerator) {
        CGPoint childPoint=[self convertRect:(CGRect){point,CGSizeZero} toView:subview].origin;
        UIView *hit=[subview hitTest:childPoint withEvent:event];
        if (hit) return hit;
    }
    return self;
}
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations {animations();}
+ (void)animateWithDuration:(NSTimeInterval)duration animations:(void (^)(void))animations completion:(void (^)(BOOL))completion {
    [self animateWithDuration:duration delay:0 options:0 animations:animations completion:completion];
}
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(NSUInteger)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion {
    animations();
    if (completion) completion(YES);
}
@end
@implementation UIWindow
- (void)setRootViewController:(UIViewController *)controller {
    [_rootViewController.view removeFromSuperview];
    _rootViewController=controller;
    controller.view.frame=self.bounds;
    [self addSubview:controller.view];
}
@end
@interface UIImpactFeedbackGenerator:NSObject
- (instancetype)initWithStyle:(NSUInteger)style;
- (void)impactOccurred;
@end
@implementation UIImpactFeedbackGenerator
- (instancetype)initWithStyle:(NSUInteger)style {return [self init];}
- (void)impactOccurred {}
@end
@interface CSQuickPanelActionRouter:NSObject
+ (void)performActionWithIdentifier:(NSString *)identifier fromViewController:(UIViewController *)source;
@end
@implementation CSQuickPanelActionRouter
+ (void)performActionWithIdentifier:(NSString *)identifier fromViewController:(UIViewController *)source {}
@end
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
@interface WCLiquidGlassTabBarView:UIView
@property(nonatomic) NSUInteger cancellations;
- (void)cancelInteraction;
@end
@implementation WCLiquidGlassTabBarView
- (void)cancelInteraction {self.cancellations++;}
@end
static BOOL backupReady=YES,backupSuspended;
static BOOL CSBackupIsReady(void){return backupReady;}
static BOOL CSBackupAccountIsSuspended(void){return backupSuspended;}
static NSUInteger CSBackupAccountEpoch(void){return 1;}
static BOOL styledHitHandled;
static CGRect styledHitRect;
static BOOL CSTabBarContainsPoint(id bar,CGPoint point,BOOL *handled){*handled=styledHitHandled;return CGRectContainsPoint(styledHitRect,point);}
static BOOL UIAccessibilityIsReduceMotionEnabled(void){return NO;}
static void UIAccessibilityPostNotification(NSUInteger notification,id detail) {}
@class CSQuickPanelOverlayViewController;
@interface CSQuickPanelCoordinator:NSObject
@property(nonatomic) BOOL enabled;
@property(nonatomic) CSQuickPanelTriggerLocations locations;
@property(nonatomic) NSUInteger showCalls;
@property(nonatomic,weak) UIViewController *shownSource;
@property(nonatomic) BOOL shownFromHomeBar;
@property(nonatomic) BOOL exercisePresentation;
@property(nonatomic,strong) NSMapTable<UIWindow *,CSQuickPanelOverlayViewController *> *overlays;
@property(nonatomic,strong) NSHashTable<UIView *> *homeBars;
@property(nonatomic,strong) NSHashTable<UIViewController *> *chatControllers;
+ (instancetype)shared;
- (CSQuickPanelOverlayViewController *)overlayForWindow:(UIWindow *)window;
- (void)showFromController:(UIViewController *)source preview:(BOOL)preview fromHomeBar:(BOOL)fromHomeBar;
- (void)exerciseShowFromController:(UIViewController *)source preview:(BOOL)preview fromHomeBar:(BOOL)fromHomeBar;
@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#import "QuickPanelCoordinatorProduction.h"
#import "QuickPanelOverlayProduction.h"
#pragma clang diagnostic pop

@implementation CSQuickPanelCoordinator
#import "QuickPanelPresentationProduction.h"
- (void)showFromController:(UIViewController *)source preview:(BOOL)preview fromHomeBar:(BOOL)fromHomeBar {
    self.showCalls++;
    self.shownSource=source;
    self.shownFromHomeBar=fromHomeBar;
    if (self.exercisePresentation) [self exerciseShowFromController:source preview:preview fromHomeBar:fromHomeBar];
}
@end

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
    WCLiquidGlassTabBarView *glass=modern ? [WCLiquidGlassTabBarView new] : nil;
    UIView *bar=glass ?: [UIView new];bar.window=window;bar.nextResponder=owner;
    UIView *lens=[UIView new];[bar addSubview:lens];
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
    Check([binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:nativePrivate]==modern);
    Check([binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:nativePan]==modern);
    Check([binding gestureRecognizer:binding.recognizer shouldBeRequiredToFailByGestureRecognizer:nativePan]==!modern);
    Check([binding gestureRecognizer:binding.recognizer shouldBeRequiredToFailByGestureRecognizer:legacyPan]==!modern);
    Check([binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:legacyPan]==modern);
    Check(![binding gestureRecognizer:binding.recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:unrelatedPan]);
    // Taps, downward movement and horizontal lens dragging retain native tracking.
    Begin(binding.recognizer,touch,event);[binding.recognizer touchesEnded:event.allTouches withEvent:event];Check(coordinator.showCalls==0 && glass.cancellations==0);
    Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,70,20);Check(binding.recognizer.state==UIGestureRecognizerStateFailed && coordinator.showCalls==0 && glass.cancellations==0);
    touch.point=CGPointMake(40,20);Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,40,32);Check(binding.recognizer.state==UIGestureRecognizerStateFailed && coordinator.showCalls==0);
    touch.point=CGPointMake(40,20);Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,42,-27);Check(binding.recognizer.state==UIGestureRecognizerStatePossible && coordinator.showCalls==0 && glass.cancellations==0);
    Move(binding.recognizer,touch,event,42,-28);Check(binding.recognizer.state==UIGestureRecognizerStateRecognized && coordinator.showCalls==1 && coordinator.shownSource==page && coordinator.shownFromHomeBar && glass.cancellations==modern);
    Move(binding.recognizer,touch,event,42,-80);Check(coordinator.showCalls==1 && glass.cancellations==modern);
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
    NSUInteger calls=coordinator.showCalls;UITouch *touch=Touch(30,20);UIEvent *event=[UIEvent new];Begin(binding.recognizer,touch,event);Move(binding.recognizer,touch,event,30,-28);Check(coordinator.showCalls==calls+1 && coordinator.shownSource==chat && !coordinator.shownFromHomeBar);
}

@interface TabBarFixtureView:UIView @end
@implementation TabBarFixtureView
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CSQPHomePointInside(self,point);
}
@end

static void TestHomeOverlayLayering(BOOL styled) {
    CSQuickPanelCoordinator *coordinator=CSQuickPanelCoordinator.shared;
    coordinator.enabled=YES;
    coordinator.exercisePresentation=YES;
    UIWindow *window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,430,932)];
    window.safeAreaInsets=(UIEdgeInsets){59,0,34,0};
    UIViewController *host=[UIViewController new];
    window.rootViewController=host;
    TabBarFixtureView *bar=[[TabBarFixtureView alloc] initWithFrame:CGRectMake(0,849,430,83)];
    [host.view addSubview:bar];
    UIControl *tabButton=[[UIControl alloc] initWithFrame:CGRectMake(0,styled ? -45 : 0,110,83)];
    [bar addSubview:tabButton];
    styledHitHandled=styled;
    styledHitRect=CGRectMake(0,-45,430,83);
    CGPoint tabPoint=CGPointMake(50,styled ? 825 : 880);
    Check([window hitTest:tabPoint withEvent:nil]==tabButton);

    [coordinator showFromController:host preview:NO fromHomeBar:YES];
    CSQuickPanelOverlayViewController *panel=[coordinator overlayForWindow:window];
    Check(panel && !panel.entering && !panel.closing);
    // Reorder the native bar as its host could during a layout pass.
    [host.view bringSubviewToFront:bar];
    UIView *hit=[window hitTest:tabPoint withEvent:nil];
    Check([hit isDescendantOfView:panel.view] && hit!=tabButton);
    Check(window.subviews.lastObject==panel.view && panel.view.superview==window);
    Check(panel.parentViewController==nil && host.children.count==0);
    Check(panel.view.accessibilityViewIsModal && CGRectEqualToRect(panel.backdrop.frame,window.bounds));
    Check(CGRectGetMaxY(panel.card.frame)==890 && !panel.scrollView.scrollEnabled);
    Check([window hitTest:CGPointMake(5,300) withEvent:nil]==panel.backdrop);
    Check(CGRectEqualToRect(bar.frame,CGRectMake(0,849,430,83)));
    Check([coordinator overlayForWindow:window]==panel);
    [coordinator showFromController:host preview:NO fromHomeBar:YES];
    Check([coordinator overlayForWindow:window]==panel && window.subviews.count==2);

    panel.contentView.preferredHeight=1300;
    [panel viewDidLayoutSubviews];
    Check(panel.scrollView.scrollEnabled && panel.scrollView.contentSize.height==1300);
    CGFloat maximumOffset=panel.scrollView.contentSize.height-CGRectGetHeight(panel.scrollView.bounds);
    Check(maximumOffset>0 && CGRectGetMaxY(panel.contentView.frame)-maximumOffset==CGRectGetHeight(panel.scrollView.bounds));

    UIPanGestureRecognizer *pan=[UIPanGestureRecognizer new];
    pan.velocity=CGPointMake(0,90);
    Check([panel gestureRecognizerShouldBegin:pan]);
    pan.state=UIGestureRecognizerStateChanged;
    pan.translation=CGPointMake(0,50);
    [panel panCard:pan];
    Check(panel.card.transform.ty==50 && panel.backdrop.alpha<1);
    pan.state=UIGestureRecognizerStateEnded;
    [panel panCard:pan];
    Check(CGAffineTransformIsIdentity(panel.card.transform) && panel.backdrop.alpha==1 && !panel.closing);
    pan.translation=CGPointMake(0,73);
    [panel panCard:pan];
    Check(panel.removed && panel.view.superview==nil && ![coordinator overlayForWindow:window]);
    Check(window.subviews.count==1 && window.subviews.lastObject==host.view);
    Check([window hitTest:tabPoint withEvent:nil]==tabButton);
    styledHitHandled=NO;
    coordinator.exercisePresentation=NO;
}

static void TestContainedOverlay(BOOL preview) {
    CSQuickPanelCoordinator *coordinator=CSQuickPanelCoordinator.shared;
    coordinator.enabled=YES;
    coordinator.exercisePresentation=YES;
    UIWindow *window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,430,932)];
    window.safeAreaInsets=(UIEdgeInsets){59,0,34,0};
    UIViewController *host=preview ? [UIViewController new] : [BaseMsgContentViewController new];
    window.rootViewController=host;
    [coordinator showFromController:host preview:preview fromHomeBar:NO];
    CSQuickPanelOverlayViewController *panel=[coordinator overlayForWindow:window];
    Check(panel.parentViewController==host && host.children.firstObject==panel);
    Check(panel.view.superview==host.view && window.subviews.count==1);
    Check(panel.preview==preview && panel.view.accessibilityViewIsModal);
    [panel dismissAnimated:NO completion:nil];
    Check(panel.parentViewController==nil && host.children.count==0);
    Check(panel.view.superview==nil && ![coordinator overlayForWindow:window]);
    coordinator.exercisePresentation=NO;
}

int main(void) {
    @autoreleasepool {
        TestModernCompatibilityClaim();
        TestNativeSwipe(NO);
        TestNativeSwipe(YES);
        TestChatScope();
        TestHomeOverlayLayering(NO);
        TestHomeOverlayLayering(YES);
        TestContainedOverlay(NO);
        TestContainedOverlay(YES);
        printf("Quick panel coordinator, native swipe and window layering: %lu checks passed.\n",(unsigned long)checks);
    }
    return 0;
}
