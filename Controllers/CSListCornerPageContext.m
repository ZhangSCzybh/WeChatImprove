#import "CSListCornerPageContext.h"
#import <objc/runtime.h>

static char OperationKey;

BOOL CSListCornerBeginOperation(id object) {
    if (!object || [objc_getAssociatedObject(object,&OperationKey) boolValue]) return NO;
    objc_setAssociatedObject(object,&OperationKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC); return YES;
}
void CSListCornerEndOperation(id object) { objc_setAssociatedObject(object,&OperationKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC); }
static NSString *CSListCornerOwnerName(CSListCornerPage page) {
    switch (page) {
        case CSListCornerPageSession:break; // Handled by CSSessionTableForMainOwner.
        case CSListCornerPageContacts:return @"ContactsViewController";
        case CSListCornerPageDiscover:return @"FindFriendEntryViewController";
        case CSListCornerPageMore:return @"MoreViewController";
    } return nil;
}
static id CSListCornerObjectIvar(id object, const char *name) {
    Ivar ivar=class_getInstanceVariable([object class],name);
    // Reject non-object ivars before using ARC's object_getIvar.
    const char *type=ivar ? ivar_getTypeEncoding(ivar) : NULL;
    return type && type[0]=='@' ? object_getIvar(object,ivar) : nil;
}
UITableView *CSListCornerOwnedTable(id owner, CSListCornerPage page) {
    if (page==CSListCornerPageSession) return CSSessionTableForMainOwner(owner);
    NSString *ownerClass=CSListCornerOwnerName(page);
    Class cls=ownerClass ? NSClassFromString(ownerClass) : Nil;
    if (!cls || ![owner isKindOfClass:cls]) return nil;
    id table=CSListCornerObjectIvar(owner,page==CSListCornerPageMore ? "_frontTableView" : "m_tableView");
    return [table isKindOfClass:UITableView.class] ? table : nil;
}
BOOL CSListCornerOwnsTable(id owner, UITableView *table, CSListCornerPage page) { return table && CSListCornerOwnedTable(owner,page)==table; }
id CSListCornerOwnerForTable(UITableView *table, CSListCornerPage page) {
    if (page<CSListCornerPageSession || page>CSListCornerPageMore) return nil;
    // Follow the responder chain, then verify the owner's actual main-table ivar.
    id responder=table;
    for (NSUInteger depth=0; responder && depth<128; depth++) {
        if ([responder isKindOfClass:UIViewController.class] && CSListCornerOwnsTable(responder,table,page)) return responder;
        if (![responder respondsToSelector:@selector(nextResponder)]) break;
        id next=[responder nextResponder]; if (next==responder) break; responder=next;
    } return nil;
}
UITableView *CSListCornerTableForView(UIView *view) {
    for (UIView *parent=view.superview;parent;parent=parent.superview) if ([parent isKindOfClass:UITableView.class]) return (UITableView *)parent;
    return nil;
}
UIView *CSListCornerViewIvar(id object, const char *name, UIView *container) {
    id view=CSListCornerObjectIvar(object,name);
    return [view isKindOfClass:UIView.class] && [view isDescendantOfView:container] ? view : nil;
}
