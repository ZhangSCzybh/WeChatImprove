#import <objc/runtime.h>
#import "CSSettingsNavigation.h"
#import "CSSettingsTableViewController.h"

#define CHECK(condition) do { \
    if (!(condition)) { \
        NSLog(@"FAIL line %d: %s", __LINE__, #condition); \
        exit(1); \
    } \
} while (0)

@implementation UIColor
+ (UIColor *)clearColor {
    static UIColor *color;
    if (!color) color = [UIColor new];
    return color;
}
@end

@implementation UINavigationBarAppearance
- (id)copyWithZone:(NSZone *)zone {
    UINavigationBarAppearance *copy = [[[self class] allocWithZone:zone] init];
    copy.backgroundEffect = self.backgroundEffect;
    copy.backgroundColor = self.backgroundColor;
    copy.shadowColor = self.shadowColor;
    copy.backgroundImage = self.backgroundImage;
    copy.shadowImage = self.shadowImage;
    copy.titleTextAttributes = self.titleTextAttributes;
    return copy;
}
- (void)configureWithTransparentBackground {
    self.backgroundEffect = nil;
    self.backgroundColor = UIColor.clearColor;
    self.shadowColor = UIColor.clearColor;
    self.backgroundImage = nil;
    self.shadowImage = nil;
}
@end

@implementation UINavigationBar @end
@implementation UINavigationItem @end

@implementation UIScrollEdgeEffectStyle
+ (UIScrollEdgeEffectStyle *)softStyle {
    static UIScrollEdgeEffectStyle *style;
    if (!style) style = [UIScrollEdgeEffectStyle new];
    return style;
}
@end

@implementation UIScrollEdgeEffect @end
@implementation UIView @end

@implementation UIScrollView
- (instancetype)init {
    if ((self = [super init])) _topEdgeEffect = [UIScrollEdgeEffect new];
    return self;
}
@end

@implementation UITableView @end

@implementation UIViewController {
    UIScrollView *_topScrollView;
    UIScrollView *_bottomScrollView;
}
- (instancetype)init {
    if ((self = [super init])) {
        _navigationItem = [UINavigationItem new];
        _edgesForExtendedLayout = UIRectEdgeAll;
        _automaticallyAdjustsScrollViewInsets = YES;
    }
    return self;
}
- (BOOL)hidesBottomBarWhenPushed { return NO; }
- (void)setContentScrollView:(UIScrollView *)scrollView forEdge:(NSDirectionalRectEdge)edge {
    if (edge & NSDirectionalRectEdgeTop) _topScrollView = scrollView;
    if (edge & NSDirectionalRectEdgeBottom) _bottomScrollView = scrollView;
}
- (UIScrollView *)contentScrollViewForEdge:(NSDirectionalRectEdge)edge {
    return edge == NSDirectionalRectEdgeTop ? _topScrollView : _bottomScrollView;
}
- (void)viewDidLoad {}
- (void)viewSafeAreaInsetsDidChange {}
- (void)viewDidLayoutSubviews {}
@end

@implementation UINavigationController
- (instancetype)init {
    if ((self = [super init])) _navigationBar = [UINavigationBar new];
    return self;
}
@end

@implementation UITableViewController
- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super init])) {
        _tableView = [UITableView new];
        self.view = _tableView;
    }
    return self;
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithStyle:UITableViewStylePlain];
}
@end

static BOOL GlassEnabled;

@interface SettingsGlassConfigurationProbe : NSObject
+ (BOOL)isLiquidGlassRedesignEnabled;
@end

@implementation SettingsGlassConfigurationProbe
+ (BOOL)isLiquidGlassRedesignEnabled { return GlassEnabled; }
@end

static void TestLegacyTable(void) {
    CSSettingsTableViewController *page = [[CSSettingsTableViewController alloc] initWithStyle:UITableViewStylePlain];
    CHECK(page.hidesBottomBarWhenPushed);
    CHECK(page.edgesForExtendedLayout == UIRectEdgeNone && !page.extendedLayoutIncludesOpaqueBars);
    CHECK(!page.automaticallyAdjustsScrollViewInsets);
    CHECK(page.navigationItem.largeTitleDisplayMode == UINavigationItemLargeTitleDisplayModeNever);

    UITableView *table = page.tableView;
    table.adjustedContentInset = UIEdgeInsetsMake(80, 0, 0, 0);
    table.contentOffset = CGPointMake(3, -80);
    table.contentInset = UIEdgeInsetsMake(12, 3, 7, 4);
    table.verticalScrollIndicatorInsets = UIEdgeInsetsMake(12, 3, 5, 4);
    table.safeAreaInsets = UIEdgeInsetsMake(0, 0, 34, 0);
    [page viewDidLoad];

    CHECK(table.contentInsetAdjustmentBehavior == UIScrollViewContentInsetAdjustmentNever);
    CHECK(!table.automaticallyAdjustsScrollIndicatorInsets);
    CHECK(table.topEdgeEffect.style == nil && [page contentScrollViewForEdge:NSDirectionalRectEdgeTop] == nil);
    CHECK(page.navigationItem.standardAppearance == nil);
    CHECK(table.contentInset.top == 0 && table.contentInset.bottom == 41);
    CHECK(table.verticalScrollIndicatorInsets.top == 0 && table.verticalScrollIndicatorInsets.bottom == 39);
    CHECK(table.contentOffset.x == 3 && table.contentOffset.y == 0);

    table.contentOffset = CGPointMake(3, 120);
    table.contentInset = UIEdgeInsetsMake(0, 3, 100, 4);
    [page viewDidLayoutSubviews];
    CHECK(table.contentInset.bottom == 100 && table.contentOffset.y == 120);
    table.safeAreaInsets = UIEdgeInsetsMake(0, 0, 20, 0);
    [page viewSafeAreaInsetsDidChange];
    CHECK(table.contentInset.bottom == 86 && table.contentOffset.y == 120);
    CHECK(table.verticalScrollIndicatorInsets.bottom == 25);

    CSSettingsTableViewController *restored = [[CSSettingsTableViewController alloc] initWithStyle:UITableViewStylePlain];
    restored.tableView.adjustedContentInset = UIEdgeInsetsMake(80, 0, 0, 0);
    restored.tableView.contentOffset = CGPointMake(0, 120);
    [restored viewDidLoad];
    CHECK(restored.tableView.contentOffset.y == 120);
}

static void TestDisabledGlassHelpers(void) {
    UIViewController *page = [UIViewController new];
    page.edgesForExtendedLayout = UIRectEdgeBottom;
    UIScrollView *scroll = [UIScrollView new];
    scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;

    CSSettingsPrepareGlassNavigation(page);
    CSSettingsConnectGlassScrollView(page, scroll);

    CHECK(page.edgesForExtendedLayout == UIRectEdgeBottom);
    CHECK(!page.extendedLayoutIncludesOpaqueBars && page.navigationItem.standardAppearance == nil);
    CHECK([page contentScrollViewForEdge:NSDirectionalRectEdgeTop] == nil);
    CHECK(scroll.contentInsetAdjustmentBehavior == UIScrollViewContentInsetAdjustmentNever);
    CHECK(!scroll.automaticallyAdjustsScrollIndicatorInsets && scroll.topEdgeEffect.style == nil);
}

static void TestGlassNavigation(void) {
    UIViewController *page = [UIViewController new];
    UINavigationController *navigation = [UINavigationController new];
    page.navigationController = navigation;
    page.edgesForExtendedLayout = UIRectEdgeBottom;

    UINavigationBarAppearance *original = [UINavigationBarAppearance new];
    original.backgroundColor = [UIColor new];
    original.shadowColor = [UIColor new];
    original.backgroundEffect = [NSObject new];
    original.backgroundImage = [NSObject new];
    original.shadowImage = [NSObject new];
    original.titleTextAttributes = @{@"title": @"existing appearance"};
    navigation.navigationBar.standardAppearance = original;
    page.navigationItem.standardAppearance = original;

    CSSettingsPrepareGlassNavigation(page);
    CHECK(page.edgesForExtendedLayout == (UIRectEdgeTop | UIRectEdgeBottom));
    CHECK(page.extendedLayoutIncludesOpaqueBars);
    UINavigationItem *item = page.navigationItem;
    CHECK(item.standardAppearance && item.scrollEdgeAppearance && item.compactAppearance && item.compactScrollEdgeAppearance);
    for (UINavigationBarAppearance *appearance in @[item.standardAppearance, item.scrollEdgeAppearance, item.compactAppearance, item.compactScrollEdgeAppearance]) {
        CHECK(appearance.backgroundColor == UIColor.clearColor);
        CHECK(appearance.backgroundImage == nil && appearance.backgroundEffect == nil);
        CHECK(appearance.shadowColor == UIColor.clearColor && appearance.shadowImage == nil);
    }
    CHECK([item.standardAppearance.titleTextAttributes isEqual:original.titleTextAttributes]);
    CHECK(navigation.navigationBar.standardAppearance.backgroundColor == original.backgroundColor);
    CHECK(navigation.navigationBar.standardAppearance.backgroundEffect == original.backgroundEffect);

    UIScrollView *scroll = [UIScrollView new];
    UIScrollView *bottomScroll = [UIScrollView new];
    [page setContentScrollView:bottomScroll forEdge:NSDirectionalRectEdgeBottom];
    CSSettingsConnectGlassScrollView(page, scroll);
    CHECK([page contentScrollViewForEdge:NSDirectionalRectEdgeTop] == scroll);
    CHECK([page contentScrollViewForEdge:NSDirectionalRectEdgeBottom] == bottomScroll);
    CHECK(scroll.topEdgeEffect.style == UIScrollEdgeEffectStyle.softStyle);
    CHECK(scroll.automaticallyAdjustsScrollIndicatorInsets);
    CHECK(scroll.contentInsetAdjustmentBehavior == UIScrollViewContentInsetAdjustmentAutomatic);
}

static void TestGlassTable(void) {
    CSSettingsTableViewController *page = [[CSSettingsTableViewController alloc] initWithStyle:UITableViewStylePlain];
    CHECK(page.hidesBottomBarWhenPushed);
    CHECK(page.edgesForExtendedLayout & UIRectEdgeTop);

    UITableView *table = page.tableView;
    table.adjustedContentInset = UIEdgeInsetsMake(80, 0, 34, 0);
    table.contentOffset = CGPointMake(3, -80);
    table.contentInset = UIEdgeInsetsMake(12, 3, 7, 4);
    table.verticalScrollIndicatorInsets = UIEdgeInsetsMake(12, 3, 5, 4);
    table.safeAreaInsets = UIEdgeInsetsMake(80, 0, 34, 0);
    [page viewDidLoad];

    CHECK(table.contentInsetAdjustmentBehavior == UIScrollViewContentInsetAdjustmentAutomatic);
    CHECK(table.automaticallyAdjustsScrollIndicatorInsets);
    CHECK(table.topEdgeEffect.style == UIScrollEdgeEffectStyle.softStyle);
    CHECK([page contentScrollViewForEdge:NSDirectionalRectEdgeTop] == table);
    CHECK(table.contentInset.top == 12 && table.contentInset.bottom == 7);
    CHECK(table.verticalScrollIndicatorInsets.top == 12 && table.verticalScrollIndicatorInsets.bottom == 5);
    CHECK(table.contentOffset.x == 3 && table.contentOffset.y == -80);

    table.contentOffset = CGPointMake(3, 120);
    [page viewDidLayoutSubviews];
    table.safeAreaInsets = UIEdgeInsetsMake(80, 0, 20, 0);
    [page viewSafeAreaInsetsDidChange];
    CHECK(table.contentInset.bottom == 7 && table.verticalScrollIndicatorInsets.bottom == 5);
    CHECK(table.contentOffset.y == 120);
}

int main(void) {
    @autoreleasepool {
        CHECK(!CSSettingsUsesGlassNavigation());
        TestDisabledGlassHelpers();
        Class config = objc_allocateClassPair(NSObject.class, "WCUIConfig", 0);
        CHECK(config != Nil);
        objc_registerClassPair(config);
        CHECK(!CSSettingsUsesGlassNavigation());

        SEL selector = @selector(isLiquidGlassRedesignEnabled);
        Method method = class_getClassMethod(SettingsGlassConfigurationProbe.class, selector);
        CHECK(class_addMethod(object_getClass(config), selector, method_getImplementation(method), method_getTypeEncoding(method)));
        CHECK(!CSSettingsUsesGlassNavigation());
        TestDisabledGlassHelpers();
        TestLegacyTable();

        GlassEnabled = YES;
        CHECK(CSSettingsUsesGlassNavigation());
        TestGlassNavigation();
        TestGlassTable();
    }
    puts("Settings navigation regressions passed");
    return 0;
}
