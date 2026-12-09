#import "CSSessionTableSurface.h"

NSArray<UITableViewCell *> *CSSessionTableAttachedCells(UITableView *table) {
    UIView *background = table.backgroundView;
    UIView *header = table.tableHeaderView;
    UIView *footer = table.tableFooterView;
    NSMutableArray<UIView *> *views = [table.subviews mutableCopy];
    NSMutableArray<UITableViewCell *> *cells = [NSMutableArray array];
    for (NSUInteger index = 0; index < views.count; index++) {
        UIView *view = views[index];
        if (view == background || view == header || view == footer || [view isKindOfClass:UITableView.class]) continue;
        if ([view isKindOfClass:UITableViewCell.class]) {
            [cells addObject:(UITableViewCell *)view];
        } else {
            [views addObjectsFromArray:view.subviews];
        }
    }
    return cells;
}

@interface CSSessionTableCardReference : NSObject
@property(nonatomic, weak) UIView *surface;
@end
@implementation CSSessionTableCardReference @end

static char CardKey, CardLayoutKey;

static BOOL CSSessionTableOwnsSurface(UITableViewCell *cell, UIView *surface) {
    for (UIView *view = surface; view; view = view.superview) {
        if ([view isKindOfClass:UITableViewCell.class]) return view == cell && view != surface;
        if ([view isKindOfClass:UITableView.class]) break;
    }
    return NO;
}

UIView *CSSessionTableCardSurface(UITableViewCell *cell) {
    CSSessionTableCardReference *reference = objc_getAssociatedObject(cell, &CardKey);
    UIView *surface = reference.surface;
    return CSSessionTableOwnsSurface(cell, surface) ? surface : nil;
}

static void CSSessionTableNotifyCardLayout(UITableViewCell *cell) {
    CSSessionTableCardLayoutHandler handler = objc_getAssociatedObject(cell, &CardLayoutKey);
    if (handler) handler(cell);
}

void CSSessionTableRegisterCardSurface(UITableViewCell *cell, UIView *surface) {
    if (!CSSessionTableOwnsSurface(cell, surface)) return;
    CSSessionTableCardReference *reference = objc_getAssociatedObject(cell, &CardKey);
    if (!reference) {
        reference = [CSSessionTableCardReference new];
        objc_setAssociatedObject(cell, &CardKey, reference, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    reference.surface = surface;
    CSSessionTableNotifyCardLayout(cell);
}

void CSSessionTableUnregisterCardSurface(UITableViewCell *cell, UIView *surface) {
    CSSessionTableCardReference *reference = objc_getAssociatedObject(cell, &CardKey);
    if (!surface || reference.surface != surface) return;
    objc_setAssociatedObject(cell, &CardKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CSSessionTableNotifyCardLayout(cell);
}

void CSSessionTableSetCardLayoutHandler(UITableViewCell *cell, CSSessionTableCardLayoutHandler handler) {
    objc_setAssociatedObject(cell, &CardLayoutKey, handler, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
