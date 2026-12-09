#import "CSListCornerConfiguration.h"

// A read-only sample: no host cells, accounts or conversation data are accessed.
@interface CSListCornerPreviewView : UIView
- (void)configureWithSnapshot:(CSListCornerSnapshot *)snapshot;
// Color-picker changes are illustrative only until its existing save callback runs.
- (void)previewColor:(UIColor *)color role:(CSListCornerColorRole)role style:(UIUserInterfaceStyle)style;
@end
