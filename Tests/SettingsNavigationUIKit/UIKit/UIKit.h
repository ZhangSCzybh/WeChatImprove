#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

typedef NS_OPTIONS(NSUInteger, UIRectEdge) {
    UIRectEdgeNone = 0,
    UIRectEdgeTop = 1 << 0,
    UIRectEdgeLeft = 1 << 1,
    UIRectEdgeBottom = 1 << 2,
    UIRectEdgeRight = 1 << 3,
    UIRectEdgeAll = UIRectEdgeTop | UIRectEdgeLeft | UIRectEdgeBottom | UIRectEdgeRight,
};

typedef NS_OPTIONS(NSUInteger, NSDirectionalRectEdge) {
    NSDirectionalRectEdgeTop = 1 << 0,
    NSDirectionalRectEdgeBottom = 1 << 2,
};

typedef struct { CGFloat top, left, bottom, right; } UIEdgeInsets;
static inline UIEdgeInsets UIEdgeInsetsMake(CGFloat top, CGFloat left, CGFloat bottom, CGFloat right) {
    return (UIEdgeInsets){top, left, bottom, right};
}

typedef NS_ENUM(NSInteger, UIScrollViewContentInsetAdjustmentBehavior) {
    UIScrollViewContentInsetAdjustmentAutomatic,
    UIScrollViewContentInsetAdjustmentScrollableAxes,
    UIScrollViewContentInsetAdjustmentNever,
    UIScrollViewContentInsetAdjustmentAlways,
};

typedef NS_ENUM(NSInteger, UINavigationItemLargeTitleDisplayMode) {
    UINavigationItemLargeTitleDisplayModeAutomatic,
    UINavigationItemLargeTitleDisplayModeAlways,
    UINavigationItemLargeTitleDisplayModeNever,
};

typedef NS_ENUM(NSInteger, UITableViewStyle) { UITableViewStylePlain };

@interface UIColor : NSObject
@property (class, nonatomic, readonly) UIColor *clearColor;
@end

@interface UINavigationBarAppearance : NSObject <NSCopying>
@property (nonatomic, strong) id backgroundEffect;
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic, strong) UIColor *shadowColor;
@property (nonatomic, strong) id backgroundImage;
@property (nonatomic, strong) id shadowImage;
@property (nonatomic, copy) NSDictionary *titleTextAttributes;
- (void)configureWithTransparentBackground;
@end

@interface UINavigationBar : NSObject
@property (nonatomic, copy) UINavigationBarAppearance *standardAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *scrollEdgeAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *compactAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *compactScrollEdgeAppearance;
@end

@interface UINavigationItem : NSObject
@property (nonatomic) UINavigationItemLargeTitleDisplayMode largeTitleDisplayMode;
@property (nonatomic, copy) UINavigationBarAppearance *standardAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *scrollEdgeAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *compactAppearance;
@property (nonatomic, copy) UINavigationBarAppearance *compactScrollEdgeAppearance;
@end

@interface UIScrollEdgeEffectStyle : NSObject
@property (class, nonatomic, readonly) UIScrollEdgeEffectStyle *softStyle;
@end

@interface UIScrollEdgeEffect : NSObject
@property (nonatomic, strong) UIScrollEdgeEffectStyle *style;
@property (nonatomic, getter=isHidden) BOOL hidden;
@end

@interface UIView : NSObject
@property (nonatomic) UIEdgeInsets safeAreaInsets;
@end

@interface UIScrollView : UIView
@property (nonatomic) UIEdgeInsets adjustedContentInset;
@property (nonatomic) UIEdgeInsets contentInset;
@property (nonatomic) UIEdgeInsets verticalScrollIndicatorInsets;
@property (nonatomic) CGPoint contentOffset;
@property (nonatomic) UIScrollViewContentInsetAdjustmentBehavior contentInsetAdjustmentBehavior;
@property (nonatomic) BOOL automaticallyAdjustsScrollIndicatorInsets;
@property (nonatomic, readonly) UIScrollEdgeEffect *topEdgeEffect;
@end

@interface UITableView : UIScrollView
@end

@class UINavigationController;
@interface UIViewController : NSObject
@property (nonatomic, strong) UIView *view;
@property (nonatomic, readonly) UINavigationItem *navigationItem;
@property (nonatomic, weak) UINavigationController *navigationController;
@property (nonatomic, weak) UIViewController *parentViewController;
@property (nonatomic) UIRectEdge edgesForExtendedLayout;
@property (nonatomic) BOOL extendedLayoutIncludesOpaqueBars;
@property (nonatomic) BOOL automaticallyAdjustsScrollViewInsets;
@property (nonatomic, readonly) BOOL hidesBottomBarWhenPushed;
- (void)setContentScrollView:(UIScrollView *)scrollView forEdge:(NSDirectionalRectEdge)edge;
- (UIScrollView *)contentScrollViewForEdge:(NSDirectionalRectEdge)edge;
- (void)viewDidLoad;
- (void)viewSafeAreaInsetsDidChange;
- (void)viewDidLayoutSubviews;
@end

@interface UINavigationController : UIViewController
@property (nonatomic, readonly) UINavigationBar *navigationBar;
@end

@interface UITableViewController : UIViewController
@property (nonatomic, strong) UITableView *tableView;
- (instancetype)initWithStyle:(UITableViewStyle)style;
- (instancetype)initWithCoder:(NSCoder *)coder;
@end
