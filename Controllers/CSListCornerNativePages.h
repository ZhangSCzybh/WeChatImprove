#import <UIKit/UIKit.h>
#import "CSListCornerSectionPolicy.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT void CSListCornerNativeInstallPageHooks(void);

// Page/manager callbacks and their synchronous native delivery scope.
FOUNDATION_EXPORT void CSListCornerNativeVisitPage(id owner, CSListCornerPage page);
FOUNDATION_EXPORT void CSListCornerNativePageAppeared(id owner, CSListCornerPage page);
FOUNDATION_EXPORT void CSListCornerNativeTableLayout(UITableView *table);
FOUNDATION_EXPORT void CSListCornerNativeTableAttached(UITableView *table);
FOUNDATION_EXPORT void CSListCornerNativeTablePaint(UITableView *table);
FOUNDATION_EXPORT BOOL CSListCornerNativeObservesUpdates(UITableView *table);
FOUNDATION_EXPORT void CSListCornerNativeTableDidCommitUpdates(UITableView *table);
FOUNDATION_EXPORT UITableViewCell * _Nullable CSListCornerNativeProvide(id source, UITableView *table, NSIndexPath *path,
    UITableViewCell * _Nullable (^native)(void));
FOUNDATION_EXPORT void CSListCornerNativeDisplay(id source, UITableView *table, UITableViewCell *cell, NSIndexPath *path, void (^native)(void));
FOUNDATION_EXPORT void CSListCornerNativeEndDisplay(id source, UITableView *table, UITableViewCell *cell, NSIndexPath *path, void (^native)(void));
FOUNDATION_EXPORT void CSListCornerNativeBeforeRedesign(id source, UITableViewCell *cell, NSIndexPath *path, id _Nullable info);
FOUNDATION_EXPORT void CSListCornerNativeObservedCount(id source, UITableView *table, NSInteger section, NSInteger count);
FOUNDATION_EXPORT CGFloat CSListCornerNativeSectionHeight(id source, UITableView *table, NSInteger section, BOOL footer, CGFloat original);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerNativeSectionView(id source, UITableView *table, NSInteger section, BOOL footer, UIView * _Nullable original);
FOUNDATION_EXPORT void CSListCornerNativeContactsCount(id owner, UITableView *table);
FOUNDATION_EXPORT void CSListCornerNativeObservedProfileContent(id owner, UIView * _Nullable avatar, UIView * _Nullable nickname,
    UIView * _Nullable account, UIView * _Nullable qrCode, UIView * _Nullable arrow);
FOUNDATION_EXPORT void CSListCornerNativePrepareProfileHeader(id owner, UIView *header);
FOUNDATION_EXPORT void CSListCornerNativeInstalledProfileHeader(id owner, UIView *header);
FOUNDATION_EXPORT void CSListCornerNativeMadeProfileRow(id owner, UITableViewCell *cell, id info);
FOUNDATION_EXPORT void CSListCornerNativeReapplyProfile(id owner);
NS_ASSUME_NONNULL_END
