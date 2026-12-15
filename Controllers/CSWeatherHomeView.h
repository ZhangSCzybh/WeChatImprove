#import "CSWeatherCardView.h"

@interface CSWeatherHomeView : CSWeatherCardView
@property(nonatomic, strong) NSUserDefaults *preferences;
@property(nonatomic, readonly) CGFloat cardHeight;
- (void)reloadForPreview:(BOOL)preview;
@end
