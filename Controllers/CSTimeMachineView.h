#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
@interface CSTimeMachineView : UIView
/// The settings preview reports the final result only, after bounded retries.
@property(nonatomic, copy, nullable) void (^onImageRead)(NSString *reference, BOOL loaded);
- (instancetype)initWithPreferences:(NSUserDefaults *)preferences preview:(BOOL)preview;
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)reloadWithPreferences:(NSUserDefaults *)preferences;
@end

FOUNDATION_EXPORT UIViewController *CSTimeMachineSettings(NSUserDefaults *preferences);
FOUNDATION_EXPORT void CSTimePresentMemories(UIViewController *host, NSDictionary *config);
NS_ASSUME_NONNULL_END
