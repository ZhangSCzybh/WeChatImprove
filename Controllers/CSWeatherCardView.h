#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Draws the current weather and agenda without accessing location, calendar or account data.
@interface CSWeatherCardView : UIView
+ (CGFloat)heightForStyle:(NSInteger)style;
- (void)applySnapshot:(NSDictionary *)snapshot;
- (void)presentDetailsFrom:(UIViewController *)owner;
/// While a pushed details page is visible the home table can leave its window.
@property(nonatomic, readonly) BOOL showingDetails;
- (void)detailsVisibilityChanged;
@end

NS_ASSUME_NONNULL_END
