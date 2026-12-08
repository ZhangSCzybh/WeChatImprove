#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT UITableView * _Nullable CSListCornerTableForView(UIView *view);
// Snapshot only cells already attached to this table's view hierarchy.
FOUNDATION_EXPORT NSArray<UITableViewCell *> *CSListCornerAttachedCells(UITableView *table);
FOUNDATION_EXPORT UITableView * _Nullable CSListCornerOwnedTable(id owner, CSListCornerPage page);
FOUNDATION_EXPORT BOOL CSListCornerOwnsTable(id owner, UITableView *table, CSListCornerPage page);
FOUNDATION_EXPORT id _Nullable CSListCornerOwnerForTable(UITableView *table, CSListCornerPage page);
FOUNDATION_EXPORT UIColor *CSListCornerCanvasColor(void);
FOUNDATION_EXPORT UIColor *CSListCornerCanvasColorForStyle(UIUserInterfaceStyle style);
FOUNDATION_EXPORT UIColor *CSListCornerSessionTableColor(UITableView *table);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerNativeContent(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerPrepareTable(id owner, CSListCornerPage page, BOOL initial);
// Refresh existing non-session surfaces after native layout/theme propagation; no row queries.
FOUNDATION_EXPORT BOOL CSListCornerRefreshPageAppearance(id owner, CSListCornerPage page);
// Register only plugin-created noninteractive canvas views, including native-cached footers.
FOUNDATION_EXPORT void CSListCornerTrackPageCanvas(UITableView *table, UIView *view);
FOUNDATION_EXPORT void CSListCornerRepairCellLayout(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerRepairCellSelection(UITableViewCell *cell, UITableView *table);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerViewIvar(id object, const char *name, UIView *container);
FOUNDATION_EXPORT BOOL CSListCornerBeginOperation(id _Nullable object);
FOUNDATION_EXPORT void CSListCornerEndOperation(id object);
FOUNDATION_EXPORT UIView *CSListCornerOwnedBackground(UIView *container);
FOUNDATION_EXPORT BOOL CSListCornerValidRect(CGRect rect);
// Layout-only repair using an existing card role; never queries table rows or paths.
FOUNDATION_EXPORT void CSListCornerRefreshSessionGeometry(UITableViewCell *cell);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerExistingSessionBackground(UITableViewCell *cell);
FOUNDATION_EXPORT void CSListCornerRemoveSessionAppearance(UITableViewCell *cell);
@interface CSListCornerPageContext : NSObject
@property(nonatomic, readonly) UIView *content;
@property(nonatomic, readonly) CSListCornerSnapshot *configuration;
@property(nonatomic, readonly) CGRect cardFrame;
+ (instancetype _Nullable)contextForCell:(UITableViewCell *)cell table:(UITableView *)table indexPath:(NSIndexPath *)path page:(CSListCornerPage)page owner:(id _Nullable)owner;
- (BOOL)nativeFirst:(BOOL *)first last:(BOOL *)last;
- (void)renderFirst:(BOOL)first last:(BOOL)last;
@end
// Preserve native role classification and spacing across repeated decoration without native relayout.
FOUNDATION_EXPORT CGRect CSListCornerNativeFrame(UIView *view);
FOUNDATION_EXPORT void CSListCornerSetFrame(UIView *view, CGRect frame);
FOUNDATION_EXPORT void CSListCornerRecordFrame(UIView *view, CGRect nativeFrame, CGRect appliedFrame);
NS_ASSUME_NONNULL_END
