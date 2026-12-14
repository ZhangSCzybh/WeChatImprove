#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT BOOL CSSettingsUsesGlassNavigation(void);
FOUNDATION_EXPORT void CSSettingsPrepareGlassNavigation(UIViewController *controller);
FOUNDATION_EXPORT void CSSettingsConnectGlassScrollView(UIViewController *controller, UIScrollView *scrollView);

NS_ASSUME_NONNULL_END
