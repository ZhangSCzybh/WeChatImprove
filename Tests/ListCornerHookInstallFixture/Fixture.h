#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CSBackupBootstrap.h"
#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
#import "CSListCornerHookInstallation.h"
#import "CSListCornerPageContext.h"
#import "CSListCornerContactsAdapter.h"
#import "CSListCornerSessionRestore.h"

@interface MMUIViewController : UIViewController
- (CGFloat)tableView:(id)table heightForHeaderInSection:(NSInteger)section;
- (UIView *)tableView:(id)table viewForHeaderInSection:(NSInteger)section;
@end
@interface MMTabBarBaseViewController : MMUIViewController @end
@interface NewMainFrameViewController : MMTabBarBaseViewController {
@public UITableView *m_tableView;
}
@end
