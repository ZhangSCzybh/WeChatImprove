#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@class CSListCornerSnapshot;

FOUNDATION_EXPORT BOOL CSListCornerValidRect(CGRect rect);
FOUNDATION_EXPORT UIColor *CSListCornerCanvasColor(void);
FOUNDATION_EXPORT UIColor *CSListCornerCanvasColorForStyle(UIUserInterfaceStyle style);

/// Follow conversation-card margins and use an optional 0–100% corner override.
FOUNDATION_EXPORT void CSListApplyGroupRegionBackground(UIView *background, CGRect bounds,
                                                       CSListCornerSnapshot *configuration,
                                                       NSNumber * _Nullable cornerPercent, UIColor * _Nullable color);
NS_ASSUME_NONNULL_END
