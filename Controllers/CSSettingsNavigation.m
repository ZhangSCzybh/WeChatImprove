#import "CSSettingsNavigation.h"

@interface WCUIConfig : NSObject
+ (BOOL)isLiquidGlassRedesignEnabled;
@end

BOOL CSSettingsUsesGlassNavigation(void) {
    if (@available(iOS 26.0, *)) {
        Class config = NSClassFromString(@"WCUIConfig");
        return [config respondsToSelector:@selector(isLiquidGlassRedesignEnabled)] &&
            [config isLiquidGlassRedesignEnabled];
    }
    return NO;
}

static UINavigationBarAppearance *CSSettingsGlassAppearance(UINavigationBarAppearance *source) {
    UINavigationBarAppearance *appearance = [source copy] ?: [UINavigationBarAppearance new];
    [appearance configureWithTransparentBackground];
    return appearance;
}

void CSSettingsPrepareGlassNavigation(UIViewController *controller) {
    if (!CSSettingsUsesGlassNavigation()) return;
    controller.edgesForExtendedLayout |= UIRectEdgeTop;
    controller.extendedLayoutIncludesOpaqueBars = YES;

    // Keep titles and button attributes from the host. Only this item loses the
    // bar fill and separator so UIKit can render the scroll edge behind it.
    UINavigationItem *item = controller.navigationItem;
    UINavigationBar *bar = controller.navigationController.navigationBar;
    UINavigationBarAppearance *standard = item.standardAppearance ?: bar.standardAppearance;
    UINavigationBarAppearance *compact = item.compactAppearance ?: bar.compactAppearance;
    UINavigationBarAppearance *scrollEdge = item.scrollEdgeAppearance ?: bar.scrollEdgeAppearance;
    UINavigationBarAppearance *compactScrollEdge = item.compactScrollEdgeAppearance ?: bar.compactScrollEdgeAppearance;
    item.standardAppearance = CSSettingsGlassAppearance(standard);
    item.compactAppearance = CSSettingsGlassAppearance(compact ?: standard);
    item.scrollEdgeAppearance = CSSettingsGlassAppearance(scrollEdge ?: standard);
    item.compactScrollEdgeAppearance = CSSettingsGlassAppearance(compactScrollEdge ?: scrollEdge ?: compact ?: standard);
}

void CSSettingsConnectGlassScrollView(UIViewController *controller, UIScrollView *scrollView) {
    if (@available(iOS 26.0, *)) {
        if (!CSSettingsUsesGlassNavigation()) return;
        scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAutomatic;
        scrollView.automaticallyAdjustsScrollIndicatorInsets = YES;
        scrollView.topEdgeEffect.style = UIScrollEdgeEffectStyle.softStyle;
        [controller setContentScrollView:scrollView forEdge:NSDirectionalRectEdgeTop];
    }
}
