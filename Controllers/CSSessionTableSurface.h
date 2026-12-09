#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

/// The main session controller's actual table, including on subclasses. Getters and delegates may be proxies.
NS_INLINE UITableView * _Nullable CSSessionTableForMainOwner(id _Nullable owner) {
    Class mainOwner = NSClassFromString(@"NewMainFrameViewController");
    if (!mainOwner || ![owner isKindOfClass:mainOwner]) return nil;
    Ivar ivar = class_getInstanceVariable(mainOwner, "m_tableView");
    const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
    id table = type && type[0] == '@' ? object_getIvar(owner, ivar) : nil;
    return [table isKindOfClass:UITableView.class] ? table : nil;
}

/// Snapshot mounted rows, including offscreen/wrapped cells, without asking the data source or UIKit for rows.
FOUNDATION_EXPORT NSArray<UITableViewCell *> *CSSessionTableAttachedCells(UITableView * _Nullable table);

/// Main-thread view state. Register after applying the card and its final geometry.
/// Unregister the same surface on removal. A late removal of a replaced surface is ignored.
FOUNDATION_EXPORT void CSSessionTableRegisterCardSurface(UITableViewCell *cell, UIView *surface);
FOUNDATION_EXPORT void CSSessionTableUnregisterCardSurface(UITableViewCell *cell, UIView *surface);
/// A weak, cell-local geometry reference. A foreground overlay must have its own parent.
FOUNDATION_EXPORT UIView * _Nullable CSSessionTableCardSurface(UITableViewCell *cell);

/// The cell's foreground presentation can follow final card geometry in either layout order.
/// The handler runs synchronously on registration/removal and is cleared by its owner on reuse.
typedef void (^CSSessionTableCardLayoutHandler)(UITableViewCell *cell);
FOUNDATION_EXPORT void CSSessionTableSetCardLayoutHandler(UITableViewCell *cell, CSSessionTableCardLayoutHandler _Nullable handler);

NS_ASSUME_NONNULL_END
