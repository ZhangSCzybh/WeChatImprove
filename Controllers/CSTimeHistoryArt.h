#import <UIKit/UIKit.h>
@class CSTimeHistoryIndex;
FOUNDATION_EXPORT UIView *CSTimeTrendChart(CSTimeHistoryIndex *index);
FOUNDATION_EXPORT void CSTimeRecolorActivityChart(UIView *chart, UIColor *color);
FOUNDATION_EXPORT UIView *CSTimeActivityChart(CSTimeHistoryIndex *result, NSArray<NSDate *> *days, NSInteger filter,
    UIColor *color, void (^select)(NSDate *day));
FOUNDATION_EXPORT UIImage *CSTimeYearImage(CSTimeHistoryIndex *result, NSInteger year, NSString *name, NSString *caption,
    UIImage *photo, BOOL details);
