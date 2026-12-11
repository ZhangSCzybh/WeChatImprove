// Host-side behavioral doubles. They do not simulate UIKit rendering or WeChat transitions.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>
typedef struct { CGFloat top,left,bottom,right; } UIEdgeInsets;
typedef struct { CGFloat top,leading,bottom,trailing; } NSDirectionalEdgeInsets;
static const NSDirectionalEdgeInsets NSDirectionalEdgeInsetsZero={0,0,0,0};
typedef NSUInteger UIAccessibilityTraits;
static const UIAccessibilityTraits UIAccessibilityTraitButton=1;
typedef NS_ENUM(NSInteger, UIViewContentMode) { UIViewContentModeScaleToFill, UIViewContentModeScaleAspectFit, UIViewContentModeCenter=4 };
typedef NS_ENUM(NSInteger, UIUserInterfaceLayoutDirection) { UIUserInterfaceLayoutDirectionLeftToRight, UIUserInterfaceLayoutDirectionRightToLeft };
typedef NS_ENUM(NSInteger, UIUserInterfaceStyle) { UIUserInterfaceStyleUnspecified,UIUserInterfaceStyleLight,UIUserInterfaceStyleDark };
typedef NS_ENUM(NSInteger, UIImpactFeedbackStyle) { UIImpactFeedbackStyleLight,UIImpactFeedbackStyleMedium,UIImpactFeedbackStyleHeavy,UIImpactFeedbackStyleSoft };
typedef NS_OPTIONS(NSUInteger, UIControlEvents) {
    UIControlEventTouchDown=1<<0,
    UIControlEventTouchDragInside=1<<2,
    UIControlEventTouchDragOutside=1<<3,
    UIControlEventTouchUpInside=1<<6,
    UIControlEventTouchUpOutside=1<<7,
    UIControlEventTouchCancel=1<<8,
    UIControlEventAllEvents=0xFFFFFFFFU,
};
typedef NS_OPTIONS(NSUInteger, UIControlState) {
    UIControlStateNormal=0, UIControlStateHighlighted=1<<0, UIControlStateDisabled=1<<1, UIControlStateSelected=1<<2
};
typedef NS_ENUM(NSInteger, UITabBarItemPositioning) { UITabBarItemPositioningAutomatic,UITabBarItemPositioningFill,UITabBarItemPositioningCentered };
static const UIEdgeInsets UIEdgeInsetsZero={0,0,0,0};
typedef NS_OPTIONS(NSUInteger, UIViewAnimationOptions) {
    UIViewAnimationOptionAllowUserInteraction=1<<1,
    UIViewAnimationOptionBeginFromCurrentState=1<<2,
    UIViewAnimationOptionCurveEaseInOut=0<<16,
    UIViewAnimationOptionCurveEaseIn=1<<16,
    UIViewAnimationOptionCurveEaseOut=2<<16,
    UIViewAnimationOptionCurveLinear=3<<16,
};
@interface CSTestViewAnimation : NSObject
@property(nonatomic) NSTimeInterval duration,delay;
@property(nonatomic) CGFloat damping,velocity;
@property(nonatomic) UIViewAnimationOptions options;
@property(nonatomic) BOOL spring;
@end
extern NSMutableArray<CSTestViewAnimation *> *CSTestViewAnimations;
// 0=direct write, 1=ordinary animation, 2=spring animation for the visible indicator.
extern NSMutableArray<NSNumber *> *CSTestIndicatorFrameWrites;
typedef NS_ENUM(NSInteger, UIBlurEffectStyle) { UIBlurEffectStyleSystemMaterial, UIBlurEffectStyleSystemUltraThinMaterial };
extern NSString *const UIAccessibilityReduceMotionStatusDidChangeNotification;
extern NSString *const UIAccessibilityReduceTransparencyStatusDidChangeNotification;
extern NSString *const UIApplicationDidBecomeActiveNotification;
extern NSString *const UISceneDidActivateNotification;
extern BOOL CSTestReduceMotionEnabled;
extern BOOL CSTestReduceTransparencyEnabled;
extern BOOL CSTestGlassAvailable;
extern BOOL CSTestGlassButtonConfigurationAvailable;
// The native UITabBar provider is unavailable by default; legacy suites exercise
// the supported compatibility path explicitly. Native bridge tests opt in.
extern BOOL CSTestSystemGlassAvailable;
extern NSUInteger CSTestSystemGlassProviderRequests;
// 0 creates glass, 1 returns nil, 2 raises an unsupported-effect exception.
extern NSUInteger CSTestGlassCreationMode, CSTestGlassCreationCount, CSTestBlurCreationCount;
extern NSUInteger CSTestHapticCount;
extern NSString *const UIApplicationWillResignActiveNotification;
extern NSString *const UISceneWillDeactivateNotification;
typedef NS_ENUM(NSInteger, UIApplicationState) { UIApplicationStateActive, UIApplicationStateInactive, UIApplicationStateBackground };
typedef NS_ENUM(NSInteger, UISceneActivationState) { UISceneActivationStateForegroundActive, UISceneActivationStateForegroundInactive, UISceneActivationStateBackground };
@interface UIApplication : NSObject
@property(nonatomic) UIApplicationState applicationState;
+ (instancetype)sharedApplication;
@end
@interface UIWindowScene : NSObject
@property(nonatomic) UISceneActivationState activationState;
@end
BOOL UIAccessibilityIsReduceMotionEnabled(void);
BOOL UIAccessibilityIsReduceTransparencyEnabled(void);
@interface NSValue (CSTestUIKitGeometry)
+ (NSValue *)valueWithCGRect:(CGRect)rect;
- (CGRect)CGRectValue;
@end
@class UIWindow, UIColor, UIViewController, UIGestureRecognizer;
@interface UITraitCollection : NSObject
@property(nonatomic) UIUserInterfaceStyle userInterfaceStyle;
@end
@interface UIColor : NSObject
@property(nonatomic,readonly) CGColorRef CGColor;
@property(nonatomic) CGFloat red,green,blue,alpha;
+ (instancetype)clearColor;
+ (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a;
+ (instancetype)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha;
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha;
- (UIColor *)resolvedColorWithTraitCollection:(UITraitCollection *)trait;
@end
@interface UIView : NSObject
+ (void)performWithoutAnimation:(void (^)(void))actions;
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(UIViewAnimationOptions)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion;
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay usingSpringWithDamping:(CGFloat)damping initialSpringVelocity:(CGFloat)velocity options:(UIViewAnimationOptions)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion;
@property(nonatomic) CGRect frame,bounds;
@property(nonatomic) CGPoint center;
@property(nonatomic) CGAffineTransform transform;
@property(nonatomic) CGFloat alpha;
@property(nonatomic) BOOL hidden,clipsToBounds,userInteractionEnabled,isAccessibilityElement,accessibilityElementsHidden;
@property(nonatomic) UIViewContentMode contentMode;
@property(nonatomic,copy) NSString *accessibilityLabel,*accessibilityIdentifier;
@property(nonatomic) UIAccessibilityTraits accessibilityTraits;
@property(nonatomic) UIUserInterfaceLayoutDirection effectiveUserInterfaceLayoutDirection;
@property(nonatomic,strong) CALayer *layer;
@property(nonatomic,strong) UIColor *backgroundColor;
@property(nonatomic,strong) UIColor *tintColor;
@property(nonatomic,strong) UIView *maskView;
@property(nonatomic) UIEdgeInsets safeAreaInsets;
@property(nonatomic) UIEdgeInsets layoutMargins;
@property(nonatomic) BOOL insetsLayoutMarginsFromSafeArea;
@property(nonatomic,strong) NSArray<UIGestureRecognizer *> *gestureRecognizers;
@property(nonatomic,strong) UITraitCollection *traitCollection;
@property(nonatomic,weak) UIView *superview;
@property(nonatomic,readonly) UIWindow *window;
@property(nonatomic,strong) NSMutableArray<UIView *> *subviews;
- (instancetype)initWithFrame:(CGRect)frame;
- (void)addSubview:(UIView *)view;
- (void)insertSubview:(UIView *)view atIndex:(NSInteger)index;
- (void)bringSubviewToFront:(UIView *)view;
- (void)removeFromSuperview;
- (BOOL)isDescendantOfView:(UIView *)view;
- (CGRect)convertRect:(CGRect)rect toView:(UIView *)view;
- (CGPoint)convertPoint:(CGPoint)point toView:(UIView *)view;
- (CGRect)convertRect:(CGRect)rect fromView:(UIView *)view;
- (CGPoint)convertPoint:(CGPoint)point fromView:(UIView *)view;
- (UIView *)hitTest:(CGPoint)point withEvent:(id)event;
- (void)setNeedsLayout;
- (void)layoutSubviews;
- (void)layoutIfNeeded;
- (void)didMoveToWindow;
- (CGSize)sizeThatFits:(CGSize)size;
- (UIView *)snapshotViewAfterScreenUpdates:(BOOL)afterUpdates;
@end
@interface UIWindow : UIView
@property(nonatomic,strong) UIWindowScene *windowScene;
@end
typedef NS_ENUM(NSInteger, UITouchPhase) { UITouchPhaseBegan, UITouchPhaseMoved, UITouchPhaseStationary, UITouchPhaseEnded, UITouchPhaseCancelled };
@interface UITouch : NSObject
@property(nonatomic) UITouchPhase phase;
@property(nonatomic,weak) UIWindow *window;
@property(nonatomic) CGPoint testLocation;
@property(nonatomic,weak) UIView *testView;
- (CGPoint)locationInView:(UIView *)view;
@end
@interface UIEvent : NSObject
@property(nonatomic,copy) NSSet<UITouch *> *allTouches;
- (NSSet<UITouch *> *)touchesForView:(UIView *)view;
@end
#ifndef CS_INPUT_GESTURE_RUNTIME_TEST
@interface UIGestureRecognizer : NSObject
@property(nonatomic) BOOL enabled;
@end
#endif
typedef NS_ENUM(NSInteger, UIImageRenderingMode) { UIImageRenderingModeAutomatic,UIImageRenderingModeAlwaysOriginal,UIImageRenderingModeAlwaysTemplate };
@interface UIImage : NSObject
@property(nonatomic,copy) NSString *path;
@property(nonatomic,strong) UIImage *sourceImage;
@property(nonatomic,strong) UIColor *appliedTint;
@property(nonatomic) CGSize renderedSize;
@property(nonatomic) CGSize size;
@property(nonatomic) CGFloat scale;
@property(nonatomic) UIImageRenderingMode renderingMode;
+ (instancetype)imageWithContentsOfFile:(NSString *)path;
+ (instancetype)systemImageNamed:(NSString *)name;
- (UIImage *)imageWithTintColor:(UIColor *)color renderingMode:(NSInteger)mode;
- (UIImage *)imageWithRenderingMode:(UIImageRenderingMode)mode;
- (void)drawInRect:(CGRect)rect;
@end
@interface UIGraphicsImageRendererFormat : NSObject
@property(nonatomic) CGFloat scale;
@property(nonatomic) BOOL opaque;
+ (instancetype)preferredFormat;
@end
@interface UIGraphicsImageRendererContext : NSObject
@property(nonatomic,readonly) CGContextRef CGContext;
@end
@interface UIGraphicsImageRenderer : NSObject
- (instancetype)initWithSize:(CGSize)size;
- (instancetype)initWithSize:(CGSize)size format:(UIGraphicsImageRendererFormat *)format;
- (UIImage *)imageWithActions:(void (^)(UIGraphicsImageRendererContext *context))actions;
@end
@interface UIImageView : UIView
@property(nonatomic,strong) UIImage *image;
@end
@interface UIFont : NSObject
@property(nonatomic) CGFloat lineHeight;
@property(nonatomic) BOOL testBold;
@end
@interface UILabel : UIView
@property(nonatomic,strong) UIFont *font;
@property(nonatomic,strong) UIColor *textColor;
@property(nonatomic,copy) NSString *text;
@end
@interface UIControl : UIView
@property(nonatomic,strong) NSMutableArray *actions;
@property(nonatomic) BOOL enabled;
- (void)addTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)events;
- (void)removeTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)events;
- (void)sendActionsForControlEvents:(UIControlEvents)events;
- (void)sendActionsForControlEvents:(UIControlEvents)events withEvent:(UIEvent *)event;
- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event;
- (void)cancelTrackingWithEvent:(UIEvent *)event;
@end
typedef NS_ENUM(NSInteger, UIButtonType) { UIButtonTypeCustom };
typedef NS_ENUM(NSInteger, UIButtonConfigurationCornerStyle) {
    UIButtonConfigurationCornerStyleDynamic=0,
    UIButtonConfigurationCornerStyleCapsule=4,
};
@interface UIButtonConfiguration : NSObject
@property(nonatomic) UIButtonConfigurationCornerStyle cornerStyle;
@property(nonatomic) NSDirectionalEdgeInsets contentInsets;
+ (instancetype)glassButtonConfiguration;
@end
@interface UIButton : UIControl
@property(nonatomic,strong) UIButtonConfiguration *configuration;
@property(nonatomic,getter=isHighlighted) BOOL highlighted;
@property(nonatomic,readonly) UIControlState state;
@property(nonatomic,readonly) UIImageView *imageView;
@property(nonatomic,readonly) UIImage *currentImage;
@property(nonatomic,readonly) UIImage *currentBackgroundImage;
@property(nonatomic,readonly) NSString *currentTitle;
@property(nonatomic,readonly) NSAttributedString *currentAttributedTitle;
+ (instancetype)buttonWithType:(UIButtonType)type;
- (void)setImage:(UIImage *)image forState:(UIControlState)state;
- (UIImage *)imageForState:(UIControlState)state;
- (void)setTitle:(NSString *)title forState:(UIControlState)state;
- (NSString *)titleForState:(UIControlState)state;
- (void)setAttributedTitle:(NSAttributedString *)title forState:(UIControlState)state;
- (NSAttributedString *)attributedTitleForState:(UIControlState)state;
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state;
- (UIImage *)backgroundImageForState:(UIControlState)state;
@end
@interface UITabBarItem : NSObject
@property(nonatomic,copy) NSString *title,*badgeValue,*accessibilityLabel,*accessibilityHint,*accessibilityValue,*accessibilityIdentifier;
@property(nonatomic) BOOL isAccessibilityElement;
@property(nonatomic,strong) UIImage *image,*selectedImage;
@property(nonatomic,strong) UIColor *badgeColor;
@property(nonatomic,getter=isEnabled) BOOL enabled;
@property(nonatomic) NSInteger tag;
- (instancetype)initWithTitle:(NSString *)title image:(UIImage *)image tag:(NSInteger)tag;
- (NSDictionary *)titleTextAttributesForState:(UIControlState)state;
- (void)setTitleTextAttributes:(NSDictionary *)attributes forState:(UIControlState)state;
- (NSDictionary *)badgeTextAttributesForState:(UIControlState)state;
- (void)setBadgeTextAttributes:(NSDictionary *)attributes forState:(UIControlState)state;
@end
@class UITabBar;
@protocol UITabBarDelegate <NSObject>
@optional
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item;
@end
@interface UITabBar : UIView
@property(nonatomic,copy) NSArray<UITabBarItem *> *items;
@property(nonatomic,strong) UITabBarItem *selectedItem;
@property(nonatomic,weak) id<UITabBarDelegate> delegate;
@property(nonatomic) NSUInteger testHitCount;
@property(nonatomic) BOOL translucent;
@property(nonatomic) UITabBarItemPositioning itemPositioning;
@property(nonatomic) BOOL testNativeRowMode;
@property(nonatomic) NSInteger testNativeControlCountAdjustment;
@property(nonatomic) UIEdgeInsets testNativeLayoutInsets,testNativeItemPadding;
@property(nonatomic) CGFloat testNativeRowHeight,testNativeMaximumRowWidth;
@property(nonatomic,strong) UIView *testNativeItemRow;
@property(nonatomic,copy) NSArray<UIControl *> *testNativeControls;
@property(nonatomic,strong) UIView *testNativeGlassBackground;
@property(nonatomic) UIEdgeInsets testNativeGlassBackgroundInsets;
@property(nonatomic,strong) CALayer *testNativeGlassLayer;
/// Explicit native-provider fixture modes: 0 bounded platter, 1 untrusted
/// oversized carrier, 2 carrier mask, 3 shape-path mask, 4 ancestor clipping,
/// 5 shape-path carrier.
@property(nonatomic) NSUInteger testNativeGlassCarrierMode;
@property(nonatomic,strong) CALayer *testNativeGlassClipLayer;
@property(nonatomic) BOOL testNativeOverrideGeometryOnNextLayout;
@property(nonatomic) NSUInteger testNativeLayoutsBeforeOverride;
@property(nonatomic) CGPoint testNativeLateCenter;
@property(nonatomic) CGAffineTransform testNativeLateTransform;
- (void)setItems:(NSArray<UITabBarItem *> *)items animated:(BOOL)animated;
@end
@interface UIScreen : NSObject
@property(nonatomic) CGFloat scale;
@property(nonatomic) BOOL isCaptured;
+ (instancetype)mainScreen;
@end
@interface UIViewController : NSObject
@property(nonatomic,strong) UIView *view;
@property(nonatomic,readonly) UIView *viewIfLoaded;
@end
@interface UITabBarController : UIViewController
@property(nonatomic,strong) UIViewController *selectedViewController;
@property(nonatomic) NSUInteger selectedIndex;
@property(nonatomic,strong) UITabBar *tabBar;
@end
@interface UINavigationController : UIViewController
@property(nonatomic,strong) NSArray *viewControllers;
@property(nonatomic,strong) UIViewController *topViewController;
@end
@interface UIScrollView : UIView
@property(nonatomic) UIEdgeInsets contentInset,verticalScrollIndicatorInsets;
@property(nonatomic) CGFloat systemBottom;
@property(nonatomic,readonly) UIEdgeInsets adjustedContentInset;
@end
@interface UITableView : UIScrollView @end
@interface UIVisualEffect : NSObject @end
@interface UIBlurEffect : UIVisualEffect
@property(nonatomic) UIBlurEffectStyle style;
+ (instancetype)effectWithStyle:(UIBlurEffectStyle)style;
@end
@interface UIGlassEffect : UIVisualEffect
@property(nonatomic,getter=isInteractive) BOOL interactive;
@property(nonatomic) NSInteger style;
+ (instancetype)effectWithStyle:(NSInteger)style;
@end
@interface UIVisualEffectView : UIView
@property(nonatomic,strong) UIVisualEffect *effect;
@property(nonatomic,strong,readonly) UIView *contentView;
- (instancetype)initWithEffect:(UIVisualEffect *)effect;
@end
@interface UIBezierPath : NSObject
@property(nonatomic,readonly) CGPathRef CGPath;
+ (instancetype)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)radius;
- (BOOL)containsPoint:(CGPoint)point;
@end
@interface UIImpactFeedbackGenerator : NSObject
- (instancetype)initWithStyle:(UIImpactFeedbackStyle)style;
- (void)impactOccurred;
@end
