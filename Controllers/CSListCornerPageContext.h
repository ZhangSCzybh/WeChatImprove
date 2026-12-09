#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
#import "CSListCornerRenderer.h"
#import "CSSessionTableSurface.h"

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT UITableView * _Nullable CSListCornerTableForView(UIView *view);
FOUNDATION_EXPORT UITableView * _Nullable CSListCornerOwnedTable(id owner, CSListCornerPage page);
FOUNDATION_EXPORT BOOL CSListCornerOwnsTable(id owner, UITableView *table, CSListCornerPage page);
FOUNDATION_EXPORT id _Nullable CSListCornerOwnerForTable(UITableView *table, CSListCornerPage page);
FOUNDATION_EXPORT UIView * _Nullable CSListCornerViewIvar(id object, const char *name, UIView *container);
FOUNDATION_EXPORT BOOL CSListCornerBeginOperation(id _Nullable object);
FOUNDATION_EXPORT void CSListCornerEndOperation(id object);
NS_ASSUME_NONNULL_END
