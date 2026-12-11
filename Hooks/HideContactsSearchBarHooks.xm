#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CSBackupBootstrap.h"
#import "CSListCornerPageContext.h"
#import "CSUICleanPreferences.h"

@interface ContactsViewController : UIViewController
@property (nonatomic, readonly) UIView *searchBar;
@end

static char CSContactsDetachedSearchBarKey;
static char CSContactsSearchingKey;

@protocol CSContactsHeaderTable <NSObject>
- (UIView *)tableHeaderContentView;
@end

static UIView *CSContactsTableHeaderContent(UITableView *table, UIView *searchBar) {
    // Newer MMTableView exposes the original content. Older versions can also wrap it.
    if ([table respondsToSelector:@selector(tableHeaderContentView)]) {
        return [(id<CSContactsHeaderTable>)table tableHeaderContentView];
    }
    UIView *header = table.tableHeaderView;
    if (header && [searchBar isDescendantOfView:header]) return searchBar;
    return header;
}

static void CSContactsRestoreSearchBar(ContactsViewController *owner, UITableView *table) {
    UIView *detached = objc_getAssociatedObject(table, &CSContactsDetachedSearchBarKey);
    if (!detached) return;
    objc_setAssociatedObject(table, &CSContactsDetachedSearchBarKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (detached == owner.searchBar && !CSContactsTableHeaderContent(table, detached)) table.tableHeaderView = detached;
}

static void CSContactsRefreshSearchBar(ContactsViewController *owner) {
    UITableView *table = CSListCornerOwnedTable(owner, CSListCornerPageContacts);
    if (!table) return;
    BOOL hidden = [NSUserDefaults.standardUserDefaults boolForKey:CSHideContactsSearchBarEnabledKey];
    if (!hidden || objc_getAssociatedObject(owner, &CSContactsSearchingKey)) {
        CSContactsRestoreSearchBar(owner, table);
        return;
    }
    UIView *searchBar = owner.searchBar;
    if (searchBar && CSContactsTableHeaderContent(table, searchBar) == searchBar) {
        objc_setAssociatedObject(table, &CSContactsDetachedSearchBarKey, searchBar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        table.tableHeaderView = nil;
    }
}

%group CSHideContactsSearchBar
%hook ContactsViewController

- (void)initSearchBar {
    %orig;
    CSContactsRefreshSearchBar(self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    CSContactsRefreshSearchBar(self);
}

- (void)onSearchBarTapAction:(UIView *)searchBar {
    UITableView *table = CSListCornerOwnedTable(self, CSListCornerPageContacts);
    if (searchBar && objc_getAssociatedObject(table, &CSContactsDetachedSearchBarKey) == searchBar) {
        // Native search uses this view as its transition source.
        objc_setAssociatedObject(self, &CSContactsSearchingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        CSContactsRestoreSearchBar(self, table);
    }
    %orig;
}

- (void)SearchBarBecomeUnActive {
    %orig;
    objc_setAssociatedObject(self, &CSContactsSearchingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CSContactsRefreshSearchBar(self);
}

%end
%end

%ctor {
    CSBackupWhenReady(^{
        Class contacts = NSClassFromString(@"ContactsViewController");
        if (!contacts) return;
        SEL selectors[] = {@selector(searchBar), @selector(initSearchBar), @selector(viewWillAppear:),
            @selector(onSearchBarTapAction:), @selector(SearchBarBecomeUnActive)};
        for (NSUInteger index = 0; index < sizeof(selectors) / sizeof(selectors[0]); index++) {
            if (!class_getInstanceMethod(contacts, selectors[index])) return;
        }
        %init(CSHideContactsSearchBar);
    });
}
