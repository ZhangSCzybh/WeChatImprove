#import <UIKit/UIKit.h>

@class CSCalendarImageCropSource;

@interface CSCalendarImageCropViewController : UIViewController
- (instancetype)initWithSource:(CSCalendarImageCropSource *)source
                       account:(NSString *)account
                    completion:(void (^)(NSString *path))completion;
@end
