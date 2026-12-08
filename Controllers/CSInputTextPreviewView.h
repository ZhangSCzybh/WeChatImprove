#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CSInputTextPreviewView : UIView
@property(nonatomic, readonly) BOOL showsModeSelector;
@property(nonatomic, readonly) CGFloat preferredRowHeight;
- (void)reloadWithDefaults:(NSUserDefaults *)defaults
                 textColor:(UIColor *)textColor
               borderColor:(UIColor *)borderColor
           backgroundColor:(UIColor * _Nullable)backgroundColor;
@end

NS_ASSUME_NONNULL_END
