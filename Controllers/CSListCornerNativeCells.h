#import <UIKit/UIKit.h>
#import "CSListCornerSectionPolicy.h"

NS_ASSUME_NONNULL_BEGIN
// Only pages that have verified both the owner and the actual main table bind cells.
FOUNDATION_EXPORT BOOL CSListCornerNativeSupportsHost(void);
FOUNDATION_EXPORT BOOL CSListCornerNativeCanBindCell(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeInstallCellHooks(void);
FOUNDATION_EXPORT void CSListCornerNativeBindCell(UITableViewCell *cell, UITableView *table, CSListCornerPage page, BOOL first, BOOL last);
FOUNDATION_EXPORT void CSListCornerNativeFinishCell(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeRepairCell(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeRepairCardLayout(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeRepairCellPaint(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeSuspendTable(UITableView *table, BOOL suspended);
FOUNDATION_EXPORT NSUInteger CSListCornerNativeSeparatorEdges(UITableViewCell *cell, NSUInteger edges,
                                                               UIEdgeInsets top, UIEdgeInsets bottom, UIColor * _Nullable color);
FOUNDATION_EXPORT void CSListCornerNativeRepairSelection(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeRepairItem(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativeResetCell(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerNativePrepareForReuse(UITableViewCell *cell);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerNativeCardSurface(UITableViewCell *cell);

// Bracket a configuration the host was already going to perform. Save its own arguments
// so a reused cell can be returned to its host appearance without reconstructing a row.
typedef struct { CGFloat inset, leading; BOOL first, last, separator; } CSListCornerNativeArguments;
FOUNDATION_EXPORT BOOL CSListCornerNativeBeginNative(UITableViewCell *cell, CSListCornerNativeArguments *arguments, UIColor * _Nullable __autoreleasing * _Nonnull color);
FOUNDATION_EXPORT void CSListCornerNativeEndNative(UITableViewCell *cell);
NS_ASSUME_NONNULL_END
