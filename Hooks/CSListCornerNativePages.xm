#import "CSListCornerNativePages.h"
#import <objc/runtime.h>

@protocol CSListCornerPageCallbacks
- (void)initTableView;
- (void)viewWillAppear:(BOOL)animated;
- (void)viewDidLayoutSubviews;
- (void)traitCollectionDidChange:(UITraitCollection *)previous;
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path;
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section;
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section;
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section;
- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section;
- (void)initCountLabel:(id)table;
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table;
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section;
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path;
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell indexPath:(NSIndexPath *)path;
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell cellManager:(id)manager indexPath:(NSIndexPath *)path;
- (void)initView;
- (void)setFrontTableView:(UITableView *)table;
- (void)makeHeaderView;
- (void)updateProfileStatusHeaderDragGeometry;
- (CGFloat)layoutProfileCardMainContentWithAvatar:(UIView *)avatar nickname:(UIView *)nickname account:(UIView *)account
    qrCode:(UIView *)qrCode arrow:(UIView *)arrow;
- (void)installProfileHeaderView:(UIView *)header;
- (void)makeProfileCardCell:(UITableViewCell *)cell cellInfo:(id)info;
- (void)layoutSubviews;
- (void)didMoveToWindow;
- (void)setBackgroundColor:(UIColor *)color;
- (void)setBackgroundView:(UIView *)view;
@end

%group CSNativeListSessionPage

%hook NewMainFrameViewController
- (void)initTableView {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageSession);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CSListCornerNativePageAppeared(self, CSListCornerPageSession);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageSession);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageSession);
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeDisplay(self, table, cell, path, ^{ %orig; });
}
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeEndDisplay(self, table, cell, path, ^{ %orig; });
}
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, NO, native);
}
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, NO, native);
}
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, YES, native);
}
- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, YES, native);
}
%end

%end

%group CSNativeListContactsPage
%hook ContactsViewController
- (void)initTableView {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageContacts);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CSListCornerNativePageAppeared(self, CSListCornerPageContacts);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageContacts);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageContacts);
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeDisplay(self, table, cell, path, ^{ %orig; });
}
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeEndDisplay(self, table, cell, path, ^{ %orig; });
}
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, NO, native);
}
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, NO, native);
}
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, YES, native);
}
- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, YES, native);
}
%end

%end

%group CSNativeListDiscoverPage
%hook FindFriendEntryViewController
- (void)initTableView {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageDiscover);
}
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CSListCornerNativePageAppeared(self, CSListCornerPageDiscover);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageDiscover);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageDiscover);
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    NSInteger count = %orig;
    CSListCornerNativeObservedCount(self, table, -1, count);
    return count;
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    NSInteger count = %orig;
    CSListCornerNativeObservedCount(self, table, section, count);
    return count;
}
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    return CSListCornerNativeProvide(self, table, path, ^UITableViewCell *{ return %orig; });
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeDisplay(self, table, cell, path, ^{ %orig; });
}
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeEndDisplay(self, table, cell, path, ^{ %orig; });
}
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, NO, native);
}
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, NO, native);
}
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, YES, native);
}
- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, YES, native);
}
%end

%end

%group CSNativeListMorePage
%hook MoreViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CSListCornerNativePageAppeared(self, CSListCornerPageMore);
}
- (void)viewDidLayoutSubviews {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageMore);
}
- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageMore);
}
%end

%end

%group CSNativeListMoreManager
%hook WCTableViewManager
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    NSInteger count = %orig;
    CSListCornerNativeObservedCount(self, table, -1, count);
    return count;
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    NSInteger count = %orig;
    CSListCornerNativeObservedCount(self, table, section, count);
    return count;
}
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    return CSListCornerNativeProvide(self, table, path, ^UITableViewCell *{ return %orig; });
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeDisplay(self, table, cell, path, ^{ %orig; });
}
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    CSListCornerNativeEndDisplay(self, table, cell, path, ^{ %orig; });
}
- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, NO, native);
}
- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, NO, native);
}
- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    CGFloat native = %orig;
    return CSListCornerNativeSectionHeight(self, table, section, YES, native);
}
- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    UIView *native = %orig;
    return CSListCornerNativeSectionView(self, table, section, YES, native);
}
%end

%end

%group CSNativeListTableAppearance
// The three controller tables and the More manager table descend from MMTableView.
// Even the paint setters only act on an already registered main-table instance.
%hook MMTableView
- (void)layoutSubviews {
    %orig;
    CSListCornerNativeTableLayout((UITableView *)self);
}
- (void)setBackgroundColor:(UIColor *)color {
    %orig;
    CSListCornerNativeTablePaint((UITableView *)self);
}
- (void)setBackgroundView:(UIView *)view {
    %orig;
    CSListCornerNativeTablePaint((UITableView *)self);
}
%end
%end

%group CSNativeListTableAttachment
%hook MMTableView
- (void)didMoveToWindow {
    %orig;
    CSListCornerNativeTableAttached((UITableView *)self);
}
%end
%end

%group CSNativeListContactsCount
%hook ContactsViewController
- (void)initCountLabel:(id)table {
    %orig;
    CSListCornerNativeContactsCount(self, table);
}
%end
%end

%group CSNativeListDiscoverRedesign
%hook FindFriendEntryViewController
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell indexPath:(NSIndexPath *)path {
    CSListCornerNativeBeforeRedesign(self, cell, path, nil);
    %orig;
}
%end
%end

%group CSNativeListMoreRedesign
%hook WCTableViewManager
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell cellManager:(id)manager indexPath:(NSIndexPath *)path {
    CSListCornerNativeBeforeRedesign(self, cell, path, manager);
    %orig;
}
%end
%end

%group CSNativeListMoreHeader
%hook MoreViewController
- (void)installProfileHeaderView:(UIView *)header {
    CSListCornerNativePrepareProfileHeader(self, header);
    %orig;
    CSListCornerNativeInstalledProfileHeader(self, header);
}
%end
%end

%group CSNativeListMoreProfileRow
%hook MoreViewController
- (void)makeProfileCardCell:(UITableViewCell *)cell cellInfo:(id)info {
    %orig;
    CSListCornerNativeMadeProfileRow(self, cell, info);
}
%end
%end

%group CSNativeListMoreProfileContent
%hook MoreViewController
- (CGFloat)layoutProfileCardMainContentWithAvatar:(UIView *)avatar nickname:(UIView *)nickname account:(UIView *)account
    qrCode:(UIView *)qrCode arrow:(UIView *)arrow {
    CGFloat bottom = %orig;
    CSListCornerNativeObservedProfileContent(self, avatar, nickname, account, qrCode, arrow);
    return bottom;
}
%end
%end

%group CSNativeListMoreInit
%hook MoreViewController
- (void)initView {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageMore);
}
%end
%end

%group CSNativeListMoreFront
%hook MoreViewController
- (void)setFrontTableView:(UITableView *)table {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageMore);
}
%end
%end

%group CSNativeListMoreMakeHeader
%hook MoreViewController
- (void)makeHeaderView {
    %orig;
    CSListCornerNativeVisitPage(self, CSListCornerPageMore);
}
%end
%end

%group CSNativeListMoreProfileGeometry
%hook MoreViewController
- (void)updateProfileStatusHeaderDragGeometry {
    %orig;
    CSListCornerNativeReapplyProfile(self);
}
%end
%end

// Intercept mutations on UITableView itself so inherited methods keep the
// same hook chain as the grouping adapter.
%group CSNativeListTableUpdates
%hook UITableView
- (void)endUpdates {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)reloadData {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)performBatchUpdates:(void (^)(void))updates completion:(void (^)(BOOL))completion {
    if (!CSListCornerNativeObservesUpdates(self)) {
        %orig;
        return;
    }
    void (^afterUpdate)(BOOL) = ^(BOOL finished) {
        if (completion) completion(finished);
        CSListCornerNativeTableDidCommitUpdates(self);
    };
    %orig(updates, afterUpdate);
}
- (void)insertRowsAtIndexPaths:(NSArray<NSIndexPath *> *)paths withRowAnimation:(UITableViewRowAnimation)animation {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)deleteRowsAtIndexPaths:(NSArray<NSIndexPath *> *)paths withRowAnimation:(UITableViewRowAnimation)animation {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)moveRowAtIndexPath:(NSIndexPath *)source toIndexPath:(NSIndexPath *)destination {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)insertSections:(NSIndexSet *)sections withRowAnimation:(UITableViewRowAnimation)animation {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)deleteSections:(NSIndexSet *)sections withRowAnimation:(UITableViewRowAnimation)animation {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
- (void)moveSection:(NSInteger)section toSection:(NSInteger)destination {
    %orig;
    CSListCornerNativeTableDidCommitUpdates(self);
}
%end
%end

// Some injection shims patch only local slots. Preserve the actual inherited
// implementation and its ABI when adding a slot to an identified page class.
static BOOL CSNativeListPrepareHooks(Class target, NSArray<NSString *> *names) {
    if (!target) return NO;
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(target, selector);
        struct objc_method_description expected = protocol_getMethodDescription(@protocol(CSListCornerPageCallbacks), selector, YES, YES);
        if (!method || !expected.types || strcmp(method_getTypeEncoding(method), expected.types)) return NO;
    }
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(target, selector);
        class_addMethod(target, selector, method_getImplementation(method), method_getTypeEncoding(method));
    }
    return YES;
}

static void CSNativeListEmptyEndDisplay(id self, SEL cmd, id table, id cell, id path) {}

static BOOL CSNativeListPreparePage(Class target, NSArray<NSString *> *names) {
    if (!CSNativeListPrepareHooks(target, names)) return NO;
    SEL end = @selector(tableView:didEndDisplayingCell:forRowAtIndexPath:);
    if (!class_getInstanceMethod(target, end)) {
        struct objc_method_description expected = protocol_getMethodDescription(@protocol(CSListCornerPageCallbacks), end, YES, YES);
        class_addMethod(target, end, (IMP)CSNativeListEmptyEndDisplay, expected.types);
    }
    return CSNativeListPrepareHooks(target, @[NSStringFromSelector(end)]);
}

void CSListCornerNativeInstallPageHooks(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSString *> *page = @[@"initTableView", @"viewWillAppear:", @"viewDidLayoutSubviews", @"traitCollectionDidChange:",
            @"tableView:willDisplayCell:forRowAtIndexPath:",
            @"tableView:heightForHeaderInSection:", @"tableView:viewForHeaderInSection:",
            @"tableView:heightForFooterInSection:", @"tableView:viewForFooterInSection:"];
        Class session = NSClassFromString(@"NewMainFrameViewController");
        Class contacts = NSClassFromString(@"ContactsViewController");
        Class discover = NSClassFromString(@"FindFriendEntryViewController");
        Class more = NSClassFromString(@"MoreViewController");
        Class manager = NSClassFromString(@"WCTableViewManager");
        if (CSNativeListPreparePage(session, page)) { %init(CSNativeListSessionPage); }
        if (CSNativeListPreparePage(contacts, page)) {
            %init(CSNativeListContactsPage);
            if (CSNativeListPrepareHooks(contacts, @[@"initCountLabel:"])) { %init(CSNativeListContactsCount); }
        }
        if (CSNativeListPreparePage(discover, [page arrayByAddingObjectsFromArray:@[@"numberOfSectionsInTableView:",
            @"tableView:numberOfRowsInSection:", @"tableView:cellForRowAtIndexPath:"]])) {
            %init(CSNativeListDiscoverPage);
            if (CSNativeListPrepareHooks(discover, @[@"configureRedesignAppearanceForCell:indexPath:"])) { %init(CSNativeListDiscoverRedesign); }
        }
        if (CSNativeListPrepareHooks(more, @[@"viewWillAppear:", @"viewDidLayoutSubviews", @"traitCollectionDidChange:"]) &&
            CSNativeListPreparePage(manager, @[@"numberOfSectionsInTableView:", @"tableView:numberOfRowsInSection:", @"tableView:cellForRowAtIndexPath:",
                @"tableView:willDisplayCell:forRowAtIndexPath:",
                @"tableView:heightForHeaderInSection:", @"tableView:viewForHeaderInSection:",
                @"tableView:heightForFooterInSection:", @"tableView:viewForFooterInSection:"])) {
            %init(CSNativeListMorePage);
            %init(CSNativeListMoreManager);
            if (CSNativeListPrepareHooks(more, @[@"initView"])) { %init(CSNativeListMoreInit); }
            if (CSNativeListPrepareHooks(more, @[@"setFrontTableView:"])) { %init(CSNativeListMoreFront); }
            if (CSNativeListPrepareHooks(manager, @[@"configureRedesignAppearanceForCell:cellManager:indexPath:"])) { %init(CSNativeListMoreRedesign); }
        }
        if (CSNativeListPrepareHooks(more, @[@"makeHeaderView"])) { %init(CSNativeListMoreMakeHeader); }
        if (CSNativeListPrepareHooks(more, @[@"installProfileHeaderView:"])) { %init(CSNativeListMoreHeader); }
        if (CSNativeListPrepareHooks(more, @[@"makeProfileCardCell:cellInfo:"])) { %init(CSNativeListMoreProfileRow); }
        if (CSNativeListPrepareHooks(more, @[@"layoutProfileCardMainContentWithAvatar:nickname:account:qrCode:arrow:"])) { %init(CSNativeListMoreProfileContent); }
        if (CSNativeListPrepareHooks(more, @[@"updateProfileStatusHeaderDragGeometry"])) { %init(CSNativeListMoreProfileGeometry); }
        if (CSNativeListPrepareHooks(NSClassFromString(@"MMTableView"), @[@"layoutSubviews", @"setBackgroundColor:", @"setBackgroundView:"])) {
            %init(CSNativeListTableAppearance);
        }
        if (CSNativeListPrepareHooks(NSClassFromString(@"MMTableView"), @[@"didMoveToWindow"])) {
            %init(CSNativeListTableAttachment);
        }
        %init(CSNativeListTableUpdates);
    });
}
