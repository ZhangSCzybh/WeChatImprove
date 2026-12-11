#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CSUICleanPreferences.h"

@interface UIView : NSObject
@property(nonatomic, weak) UIView *superview;
- (BOOL)isDescendantOfView:(UIView *)view;
@end
@implementation UIView
- (BOOL)isDescendantOfView:(UIView *)view {
    for (UIView *current = self; current; current = current.superview) {
        if (current == view) return YES;
    }
    return NO;
}
@end

@interface UIScrollView : UIView @end
@implementation UIScrollView @end

@interface UITableView : UIScrollView
@property(nonatomic, strong) UIView *tableHeaderView;
@end
@implementation UITableView
- (void)setTableHeaderView:(UIView *)header {
    _tableHeaderView.superview = nil;
    _tableHeaderView = header;
    header.superview = self;
}
@end

@interface LegacyContactsTable : UITableView {
    UIView *_wrappedHeader;
}
@end
@implementation LegacyContactsTable
- (void)setTableHeaderView:(UIView *)header {
    _wrappedHeader.superview = nil;
    _wrappedHeader = header;
    UIView *container = header ? [UIView new] : nil;
    header.superview = container;
    [super setTableHeaderView:container];
}
@end

@interface MMTableView : LegacyContactsTable
@property(nonatomic, readonly) UIView *tableHeaderContentView;
@end
@implementation MMTableView
- (UIView *)tableHeaderContentView { return _wrappedHeader; }
@end

@interface UIBarButtonItem : NSObject @end
@implementation UIBarButtonItem @end

@interface UINavigationItem : NSObject
@property(nonatomic, copy) NSArray<UIBarButtonItem *> *rightBarButtonItems;
@end
@implementation UINavigationItem @end

@interface UIViewController : NSObject
@property(nonatomic, strong) UINavigationItem *navigationItem;
@property(nonatomic, strong) UITableView *testTable;
@end
@implementation UIViewController @end

enum { CSListCornerPageContacts };
static UITableView *CSListCornerOwnedTable(UIViewController *owner, int page) {
    return page == CSListCornerPageContacts ? owner.testTable : nil;
}

#include "HideContactsSearchBarProduction.inc"

@interface ContactsViewController ()
@property(nonatomic, strong) UIView *searchBar;
@property(nonatomic) NSUInteger nativeTaps;
@property(nonatomic) BOOL tapSourceAttached;
- (void)initSearchBar;
- (void)viewWillAppear:(BOOL)animated;
- (void)onSearchBarTapAction:(UIView *)searchBar;
- (void)SearchBarBecomeUnActive;
@end

@implementation ContactsViewController
- (void)nativeInitSearchBar {
    self.testTable.tableHeaderView = self.searchBar;
}

- (void)nativeViewWillAppear:(BOOL)animated {
    (void)animated;
}
- (void)nativeSearchTap:(UIView *)searchBar {
    self.nativeTaps++;
    self.tapSourceAttached = [searchBar isDescendantOfView:self.testTable];
}
- (void)nativeSearchEnded {}

#include "HideContactsSearchBarCallbacks.inc"
@end

static NSUInteger checks;
#define CHECK(condition) do { \
    checks++; \
    if (!(condition)) { \
        fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #condition); \
        exit(1); \
    } \
} while (0)

static NSUserDefaults *testDefaults;
static NSUserDefaults *FixtureDefaults(__unused id cls, __unused SEL selector) { return testDefaults; }

static void SetHideSearch(BOOL hidden) {
    [testDefaults setBool:hidden forKey:CSHideContactsSearchBarEnabledKey];
}

static ContactsViewController *Owner(UITableView *table) {
    ContactsViewController *owner = [ContactsViewController new];
    owner.navigationItem = [UINavigationItem new];
    owner.testTable = table;
    owner.searchBar = [UIView new];
    table.tableHeaderView = owner.searchBar;
    return owner;
}

static void CheckWrappedHeader(void) {
    MMTableView *table = [MMTableView new];
    ContactsViewController *owner = Owner(table);
    UIBarButtonItem *searchItem = [UIBarButtonItem new];
    NSArray *initialItems = @[[UIBarButtonItem new], [UIBarButtonItem new]];
    NSArray *withSearch = [initialItems arrayByAddingObject:searchItem];
    owner.navigationItem.rightBarButtonItems = initialItems;
    CHECK(table.tableHeaderContentView == owner.searchBar && table.tableHeaderView != owner.searchBar);
    SetHideSearch(NO);
    [owner viewWillAppear:NO];
    CHECK([owner.searchBar isDescendantOfView:table]);
    CHECK([owner.navigationItem.rightBarButtonItems isEqualToArray:initialItems]);

    SetHideSearch(YES);
    [owner viewWillAppear:NO];
    CHECK(!table.tableHeaderView && !table.tableHeaderContentView);
    CHECK(!owner.searchBar.superview && [owner.navigationItem.rightBarButtonItems isEqualToArray:initialItems]);

    // Native scrolling may display or remove the navigation search button.
    owner.navigationItem.rightBarButtonItems = withSearch;
    [owner viewWillAppear:NO];
    CHECK([owner.navigationItem.rightBarButtonItems isEqualToArray:withSearch]);

    [owner onSearchBarTapAction:owner.searchBar];
    CHECK(owner.nativeTaps == 1 && owner.tapSourceAttached);
    CHECK(table.tableHeaderView != owner.searchBar && table.tableHeaderContentView == owner.searchBar);
    [owner viewWillAppear:NO];
    CHECK([owner.searchBar isDescendantOfView:table]);
    [owner SearchBarBecomeUnActive];
    CHECK(!table.tableHeaderView && !table.tableHeaderContentView);
    CHECK([owner.navigationItem.rightBarButtonItems isEqualToArray:withSearch]);
    owner.navigationItem.rightBarButtonItems = initialItems;
    [owner viewWillAppear:NO];
    CHECK([owner.navigationItem.rightBarButtonItems isEqualToArray:initialItems]);

    SetHideSearch(NO);
    [owner viewWillAppear:NO];
    CHECK(table.tableHeaderContentView == owner.searchBar);
    CHECK([owner.navigationItem.rightBarButtonItems isEqualToArray:initialItems]);
    SetHideSearch(YES);
    [owner viewWillAppear:NO];
    UITableView *foreignTable = [UITableView new];
    UIView *foreignHeader = [UIView new];
    table.tableHeaderView = foreignHeader;
    foreignTable.tableHeaderView = [UIView new];
    UIView *outsideHeader = foreignTable.tableHeaderView;
    SetHideSearch(NO);
    [owner viewWillAppear:NO];
    CHECK(table.tableHeaderContentView == foreignHeader);
    CHECK(foreignTable.tableHeaderView == outsideHeader);
    SetHideSearch(YES);
    [owner viewWillAppear:NO];
    CHECK(table.tableHeaderContentView == foreignHeader);
}

static void CheckDirectHeader(void) {
    UITableView *table = [UITableView new];
    ContactsViewController *owner = Owner(table);
    SetHideSearch(YES);
    [owner initSearchBar];
    CHECK(!table.tableHeaderView && owner.navigationItem.rightBarButtonItems == nil);
    SetHideSearch(NO);
    [owner viewWillAppear:NO];
    CHECK(table.tableHeaderView == owner.searchBar);
}

static void CheckLegacyWrappedHeader(void) {
    UITableView *table = [LegacyContactsTable new];
    ContactsViewController *owner = Owner(table);
    CHECK(![table respondsToSelector:@selector(tableHeaderContentView)]);
    CHECK(table.tableHeaderView != owner.searchBar && [owner.searchBar isDescendantOfView:table.tableHeaderView]);

    SetHideSearch(YES);
    [owner viewWillAppear:NO];
    CHECK(!table.tableHeaderView);
    [owner onSearchBarTapAction:owner.searchBar];
    CHECK(owner.nativeTaps == 1 && owner.tapSourceAttached);
    CHECK(table.tableHeaderView != owner.searchBar && [owner.searchBar isDescendantOfView:table.tableHeaderView]);
    [owner SearchBarBecomeUnActive];
    CHECK(!table.tableHeaderView);

    table.tableHeaderView = [UIView new];
    UIView *unrelatedHeader = table.tableHeaderView;
    SetHideSearch(NO);
    [owner viewWillAppear:NO];
    CHECK(table.tableHeaderView == unrelatedHeader && !owner.searchBar.superview);
}

int main(void) {
    @autoreleasepool {
        NSString *suite = [@"wechat-hide-contacts-search-" stringByAppendingString:NSUUID.UUID.UUIDString];
        testDefaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        Method getter = class_getClassMethod(NSUserDefaults.class, @selector(standardUserDefaults));
        IMP original = method_setImplementation(getter, (IMP)FixtureDefaults);
        CheckDirectHeader();
        CheckWrappedHeader();
        CheckLegacyWrappedHeader();
        method_setImplementation(getter, original);
        [testDefaults removePersistentDomainForName:suite];
        printf("Contacts search header and navigation: %lu checks passed.\n", (unsigned long)checks);
        return 0;
    }
}
