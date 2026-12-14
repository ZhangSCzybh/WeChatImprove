#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Retained by the native menu item for the lifetime of a single long press.
@interface CSBackupFileHelperMenu : NSObject
+ (nullable instancetype)targetForCell:(id)cell;
- (void)cs_restoreBackup:(nullable id)sender;
@end
NS_ASSUME_NONNULL_END
