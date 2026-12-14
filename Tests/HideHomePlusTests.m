#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CSUICleanPreferences.h"

@interface UIView : NSObject
@property(nonatomic) BOOL hidden;
@end
@implementation UIView @end
@interface WAMainFrameTaskBarView : UIView
@property(nonatomic,strong) UIView *fakeNavigationBarRightButton,*fakeNavigationBarRightButtonHost;
@end
@implementation WAMainFrameTaskBarView @end

@interface UIBarButtonItem : NSObject
@property(nonatomic, strong) UIView *customView;
@end
@implementation UIBarButtonItem @end

@interface NewMainFrameViewController : NSObject
@property(nonatomic, copy) NSArray<UIBarButtonItem *> *displayedItems;
@property(nonatomic) NSUInteger replayCount;
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated;
@end

@interface NewMainFrameRightTopMenuBtn : UIView
@property(nonatomic, weak) id delegate;
@property(nonatomic, strong) UIView *m_addButton;
@property(nonatomic, strong) UIBarButtonItem *searchBarButtonItem;
@end
@implementation NewMainFrameRightTopMenuBtn @end

@interface WCUIConfig : NSObject
+ (BOOL)isLiquidGlassRedesignEnabled;
@end

static BOOL glassActive;
@implementation WCUIConfig
+ (BOOL)isLiquidGlassRedesignEnabled { return glassActive; }
@end

#include "HideHomePlusProduction.inc"

@implementation NewMainFrameViewController
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated {
    NSCAssert(!animated, @"A preference replay should be nonanimated");
    self.replayCount++;
    BOOL glass = CSHomePlusUsesGlass();
    if (glass && items.count) {
        [CSHomePlusNativeItems setObject:[items copy] forKey:self];
        CSHomePlusObserveItems(items, self);
    } else {
        [CSHomePlusNativeItems removeObjectForKey:self];
    }
    self.displayedItems = CSHomePlusFilteredItems(items, self, glass);
}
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
static NSUserDefaults *TestDefaults(__unused id cls, __unused SEL selector) { return testDefaults; }

static UIBarButtonItem *Item(UIView *view) {
    UIBarButtonItem *item = [UIBarButtonItem new];
    item.customView = view;
    return item;
}

static NewMainFrameRightTopMenuBtn *Wrapper(id owner) {
    NewMainFrameRightTopMenuBtn *wrapper = [NewMainFrameRightTopMenuBtn new];
    wrapper.delegate = owner;
    wrapper.m_addButton = [UIView new];
    return wrapper;
}

int main(void) { @autoreleasepool {
    NSString *suite = [@"wechat-home-plus-tests-" stringByAppendingString:NSUUID.UUID.UUIDString];
    testDefaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    Method getter = class_getClassMethod(NSUserDefaults.class, @selector(standardUserDefaults));
    IMP original = method_setImplementation(getter, (IMP)TestDefaults);
    CSHomePlusWrappers = [NSHashTable weakObjectsHashTable];
    CSHomePlusPullBars = [NSHashTable weakObjectsHashTable];
    WAMainFrameTaskBarView *pull=[WAMainFrameTaskBarView new];
    pull.fakeNavigationBarRightButton=[UIView new];
    pull.fakeNavigationBarRightButtonHost=[UIView new];
    CSHomePlusUpdatePullBar(pull);
    CSHomePlusNativeItems = [NSMapTable weakToStrongObjectsMapTable];

    NewMainFrameViewController *owner = [NewMainFrameViewController new];
    NewMainFrameViewController *otherOwner = [NewMainFrameViewController new];
    NSObject *unrelatedOwner = [NSObject new];
    NewMainFrameRightTopMenuBtn *plus = Wrapper(owner);
    NewMainFrameRightTopMenuBtn *nativeHidden = Wrapper(owner);
    nativeHidden.m_addButton.hidden = YES;
    NewMainFrameRightTopMenuBtn *unrelated = Wrapper(unrelatedOwner);
    NewMainFrameRightTopMenuBtn *foreignHome = Wrapper(otherOwner);
    UIView *otherHit = [UIView new];
    UIBarButtonItem *leading = Item([UIView new]);
    UIBarButtonItem *plusItem = Item(plus);
    UIBarButtonItem *differentPlus = Item(foreignHome);
    UIBarButtonItem *trailing = Item(nil);
    NSArray *items = @[leading, plusItem, differentPlus, trailing];
    NSArray *filtered = @[leading, differentPlus, trailing];
    [CSHomePlusNativeItems setObject:items forKey:owner];
    [CSHomePlusWrappers addObject:plus];
    [CSHomePlusWrappers addObject:nativeHidden];
    [CSHomePlusWrappers addObject:unrelated];

    glassActive = YES;
    CHECK(CSHomePlusFilteredItems(items, owner, YES) == items);
    CHECK(CSHomePlusFilterHit(plus, plus.m_addButton) == plus.m_addButton);
    [testDefaults setBool:YES forKey:CSHideHomePlusEnabledKey];
    CSHomePlusReload();
    CHECK(plus.m_addButton.hidden && nativeHidden.m_addButton.hidden);
    CHECK(pull.fakeNavigationBarRightButton.hidden && pull.fakeNavigationBarRightButtonHost.hidden);
    pull.fakeNavigationBarRightButton.hidden=NO;
    CSHomePlusUpdatePullBar(pull);
    CHECK(pull.fakeNavigationBarRightButton.hidden);
    CHECK(!unrelated.m_addButton.hidden && !foreignHome.m_addButton.hidden);
    CHECK(owner.replayCount == 1 && [owner.displayedItems isEqualToArray:filtered]);
    CHECK([CSHomePlusNativeItems objectForKey:owner] == items);
    CHECK(CSHomePlusFilteredItems(items, unrelatedOwner, YES) == items);
    CHECK(CSHomePlusFilteredItems(items, owner, NO) == items);
    CHECK(CSHomePlusFilteredItems(filtered, owner, YES) == filtered);
    CHECK(CSHomePlusFilterHit(plus, plus.m_addButton) == nil);
    CHECK(CSHomePlusFilterHit(plus, otherHit) == otherHit);
    CHECK(CSHomePlusFilterHit(unrelated, unrelated.m_addButton) == unrelated.m_addButton);
    CSHomePlusReload();
    CHECK(owner.replayCount == 1);

    NewMainFrameRightTopMenuBtn *lateWrapper = Wrapper(owner);
    CSHomePlusUpdateWrapper(lateWrapper);
    CHECK(lateWrapper.m_addButton.hidden);
    CHECK(CSHomePlusFilterHit(lateWrapper, lateWrapper.m_addButton) == nil);
    lateWrapper.delegate = unrelatedOwner;
    CSHomePlusUpdateWrapper(lateWrapper);
    CHECK(!lateWrapper.m_addButton.hidden);

    [testDefaults setBool:NO forKey:CSHideHomePlusEnabledKey];
    CSHomePlusReload();
    CHECK(!plus.m_addButton.hidden && nativeHidden.m_addButton.hidden);
    CHECK(!pull.fakeNavigationBarRightButton.hidden && !pull.fakeNavigationBarRightButtonHost.hidden);
    CHECK(CSHomePlusFilterHit(plus, plus.m_addButton) == plus.m_addButton);
    CHECK(owner.replayCount == 2 && [owner.displayedItems isEqualToArray:items]);

    glassActive = NO;
    [testDefaults setBool:YES forKey:CSHideHomePlusEnabledKey];
    CSHomePlusReload();
    CHECK(plus.m_addButton.hidden && owner.replayCount == 2);
    CHECK(CSHomePlusFilteredItems(items, owner, CSHomePlusUsesGlass()) == items);

    CSHomePlusObserveSearchAlpha(plus, 1);
    CHECK(!plus.m_addButton.hidden && nativeHidden.m_addButton.hidden);
    CHECK(CSHomePlusFilterHit(plus, plus.m_addButton) == plus.m_addButton);
    CSHomePlusObserveSearchAlpha(plus, 0);
    CHECK(plus.m_addButton.hidden && CSHomePlusFilterHit(plus, plus.m_addButton) == nil);

    glassActive = YES;
    plus.searchBarButtonItem = Item([UIView new]);
    foreignHome.searchBarButtonItem = Item([UIView new]);
    NSArray *foreignSearchItems = @[leading, plusItem, foreignHome.searchBarButtonItem, trailing];
    NSArray *filteredForeignSearchItems = @[leading, foreignHome.searchBarButtonItem, trailing];
    [owner setRightBarButtonItems:foreignSearchItems animated:NO];
    CHECK(plus.m_addButton.hidden && [owner.displayedItems isEqualToArray:filteredForeignSearchItems]);

    NSArray *scrolledItems = @[leading, plusItem, plus.searchBarButtonItem, trailing];
    [owner setRightBarButtonItems:scrolledItems animated:NO];
    CHECK([owner.displayedItems isEqualToArray:scrolledItems]);
    CHECK(pull.fakeNavigationBarRightButton.hidden && pull.fakeNavigationBarRightButtonHost.hidden);
    CHECK(!plus.m_addButton.hidden && CSHomePlusFilterHit(plus, plus.m_addButton) == plus.m_addButton);
    CHECK(nativeHidden.m_addButton.hidden);
    [testDefaults setBool:NO forKey:CSHideHomePlusEnabledKey];
    CSHomePlusReload();
    [testDefaults setBool:YES forKey:CSHideHomePlusEnabledKey];
    CSHomePlusReload();
    CHECK(!plus.m_addButton.hidden && [owner.displayedItems isEqualToArray:scrolledItems]);

    [owner setRightBarButtonItems:items animated:NO];
    CHECK(plus.m_addButton.hidden && CSHomePlusFilterHit(plus, plus.m_addButton) == nil);
    CHECK([owner.displayedItems isEqualToArray:filtered]);

    method_setImplementation(getter, original);
    [testDefaults removePersistentDomainForName:suite];
    printf("Home plus visibility, ownership and tap routing: %lu checks passed.\n", (unsigned long)checks);
    return 0;
} }
