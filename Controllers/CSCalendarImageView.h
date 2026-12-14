#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

NS_INLINE UIColor *CSCalendarColor(NSInteger rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0
                            blue:(rgb & 255) / 255.0 alpha:1];
}

/// Shared by the conversation header and its settings preview. The owner supplies
/// horizontal margins, group placement, and any gap around the combined card.
@interface CSCalendarImageView : UIView
/// Invoked on the main thread when asynchronous banner loading changes the height.
@property(nonatomic, copy, nullable) void (^onHeightChanged)(void);
/// A nil callback designates a settings preview and uses sample markers only.
@property(nonatomic, copy, nullable) void (^onSelectDate)(NSString *dateKey);
- (void)reloadPreferences;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

NS_ASSUME_NONNULL_END
