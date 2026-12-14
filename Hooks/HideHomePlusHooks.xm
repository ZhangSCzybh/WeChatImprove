#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CSBackupBootstrap.h"
#import "CSUICleanPreferences.h"

@interface NewMainFrameViewController : UIViewController
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated;
@end

@interface NewMainFrameRightTopMenuBtn : UIView
@property(nonatomic, readonly, weak) id delegate;
@property(nonatomic, readonly) UIView *m_addButton;
@property(nonatomic, readonly) UIBarButtonItem *searchBarButtonItem;
@end

@interface WCUIConfig : NSObject
+ (BOOL)isLiquidGlassRedesignEnabled;
@end

@interface WAMainFrameTaskBarView : UIView
@property(nonatomic,readonly) UIView *fakeNavigationBarRightButton;
@property(nonatomic,readonly) UIView *fakeNavigationBarRightButtonHost;
@end

static BOOL CSHomePlusHidden;
static char CSHomePlusHiddenByPluginKey;
static char CSHomePlusScrolledKey;
static NSHashTable<NewMainFrameRightTopMenuBtn *> *CSHomePlusWrappers;
static NSHashTable<WAMainFrameTaskBarView *> *CSHomePlusPullBars;
static NSMapTable<NewMainFrameViewController *, NSArray<UIBarButtonItem *> *> *CSHomePlusNativeItems;

static BOOL CSHomePlusIsOwner(id owner) {
    return [owner isKindOfClass:NSClassFromString(@"NewMainFrameViewController")];
}

static BOOL CSHomePlusUsesGlass(void) {
    Class config=NSClassFromString(@"WCUIConfig");
    return [config respondsToSelector:@selector(isLiquidGlassRedesignEnabled)] && [config isLiquidGlassRedesignEnabled];
}

static BOOL CSHomePlusShouldHide(id owner) {
    return CSHomePlusHidden && CSHomePlusIsOwner(owner) && !objc_getAssociatedObject(owner, &CSHomePlusScrolledKey);
}

static void CSHomePlusSetHidden(UIView *button, BOOL hidden) {
    if (![button isKindOfClass:UIView.class]) return;
    if (hidden) {
        if (!button.hidden) {
            objc_setAssociatedObject(button,&CSHomePlusHiddenByPluginKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            button.hidden=YES;
        }
    } else if (objc_getAssociatedObject(button,&CSHomePlusHiddenByPluginKey)) {
        objc_setAssociatedObject(button,&CSHomePlusHiddenByPluginKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        button.hidden=NO;
    }
}

static void CSHomePlusUpdateWrapper(NewMainFrameRightTopMenuBtn *wrapper) {
    if (![wrapper respondsToSelector:@selector(m_addButton)] || ![wrapper respondsToSelector:@selector(delegate)]) return;
    CSHomePlusSetHidden(wrapper.m_addButton,CSHomePlusShouldHide(wrapper.delegate));
}

// The pull-down bar has its own add-only button and glass host. It never
// represents the normal scrolled search/add pair.
static void CSHomePlusUpdatePullBar(WAMainFrameTaskBarView *bar) {
    if (![bar respondsToSelector:@selector(fakeNavigationBarRightButton)]) return;
    [CSHomePlusPullBars addObject:bar];
    CSHomePlusSetHidden(bar.fakeNavigationBarRightButton,CSHomePlusHidden);
    if ([bar respondsToSelector:@selector(fakeNavigationBarRightButtonHost)])
        CSHomePlusSetHidden(bar.fakeNavigationBarRightButtonHost,CSHomePlusHidden);
}

static void CSHomePlusObserveItems(NSArray<UIBarButtonItem *> *items, id owner) {
    Class wrapperClass = NSClassFromString(@"NewMainFrameRightTopMenuBtn");
    for (UIBarButtonItem *item in items) {
        NewMainFrameRightTopMenuBtn *wrapper = (id)item.customView;
        if (![wrapper isKindOfClass:wrapperClass] || wrapper.delegate != owner) continue;
        // WeChat uses the same add item in both states and adds its search item on scroll.
        if ([wrapper respondsToSelector:@selector(searchBarButtonItem)]) {
            UIBarButtonItem *search = wrapper.searchBarButtonItem;
            BOOL scrolled = search && [items indexOfObjectIdenticalTo:search] != NSNotFound;
            objc_setAssociatedObject(owner, &CSHomePlusScrolledKey, scrolled ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CSHomePlusUpdateWrapper(wrapper);
        break;
    }
}

static void CSHomePlusObserveSearchAlpha(NewMainFrameRightTopMenuBtn *wrapper, CGFloat alpha) {
    id owner = wrapper.delegate;
    if (!CSHomePlusIsOwner(owner) || CSHomePlusUsesGlass()) return;
    objc_setAssociatedObject(owner, &CSHomePlusScrolledKey, alpha > 0 ? @YES : nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CSHomePlusUpdateWrapper(wrapper);
}

static NSArray<UIBarButtonItem *> *CSHomePlusFilteredItems(NSArray<UIBarButtonItem *> *items, id owner, BOOL glass) {
    if (!glass || !CSHomePlusShouldHide(owner)) return items;
    Class wrapperClass=NSClassFromString(@"NewMainFrameRightTopMenuBtn");
    NSMutableArray<UIBarButtonItem *> *filtered=nil;
    for (UIBarButtonItem *item in items) {
        NewMainFrameRightTopMenuBtn *wrapper=(id)item.customView;
        if ([wrapper isKindOfClass:wrapperClass] && [wrapper respondsToSelector:@selector(delegate)] && wrapper.delegate==owner) {
            if (!filtered) filtered=[items mutableCopy];
            [filtered removeObjectIdenticalTo:item];
        }
    }
    return filtered ?: items;
}

static UIView *CSHomePlusFilterHit(NewMainFrameRightTopMenuBtn *wrapper, UIView *hit) {
    if (CSHomePlusShouldHide(wrapper.delegate) && hit==wrapper.m_addButton) return nil;
    return hit;
}

static void CSHomePlusReload(void) {
    BOOL hidden=[NSUserDefaults.standardUserDefaults boolForKey:CSHideHomePlusEnabledKey];
    if (hidden==CSHomePlusHidden) return;
    CSHomePlusHidden=hidden;
    for (WAMainFrameTaskBarView *bar in CSHomePlusPullBars.allObjects) CSHomePlusUpdatePullBar(bar);
    for (NewMainFrameRightTopMenuBtn *wrapper in CSHomePlusWrappers.allObjects) CSHomePlusUpdateWrapper(wrapper);
    if (!CSHomePlusUsesGlass()) return;
    for (NewMainFrameViewController *owner in CSHomePlusNativeItems.keyEnumerator.allObjects) {
        [owner setRightBarButtonItems:[CSHomePlusNativeItems objectForKey:owner] animated:NO];
    }
}

static void CSHomePlusSettingsChanged(CFNotificationCenterRef center, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ CSHomePlusReload(); });
}

%group CSHomePlusNavigation
%hook NewMainFrameViewController
- (void)setRightBarButtonItems:(NSArray<UIBarButtonItem *> *)items animated:(BOOL)animated {
    BOOL glass=CSHomePlusUsesGlass();
    if (glass && items.count) {
        [CSHomePlusNativeItems setObject:[items copy] forKey:self];
        CSHomePlusObserveItems(items, self);
    } else {
        [CSHomePlusNativeItems removeObjectForKey:self];
    }
    %orig(CSHomePlusFilteredItems(items,self,glass),animated);
}
%end

%hook NewMainFrameRightTopMenuBtn
- (void)setDelegate:(id)delegate {
    %orig(delegate);
    if (CSHomePlusIsOwner(delegate)) [CSHomePlusWrappers addObject:self];
    else [CSHomePlusWrappers removeObject:self];
    CSHomePlusUpdateWrapper(self);
}

- (void)setM_addButton:(UIView *)button {
    UIView *previous=self.m_addButton;
    if (previous!=button && objc_getAssociatedObject(previous,&CSHomePlusHiddenByPluginKey)) {
        objc_setAssociatedObject(previous,&CSHomePlusHiddenByPluginKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        previous.hidden=NO;
    }
    %orig(button);
    CSHomePlusUpdateWrapper(self);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return CSHomePlusFilterHit(self,%orig(point,event));
}
%end
%end

%group CSHomePlusPullNavigation
%hook WAMainFrameTaskBarView
- (void)initFakeNavigationBarView {
    %orig;
    CSHomePlusUpdatePullBar(self);
}
- (void)layoutFakeNavigationBarRightButton {
    %orig;
    CSHomePlusUpdatePullBar(self);
}
%end
%end

%group CSHomePlusLegacyScroll
%hook NewMainFrameRightTopMenuBtn
- (void)setSearchBtnAlpha:(CGFloat)alpha animated:(BOOL)animated completion:(void (^)(void))completion {
    %orig;
    CSHomePlusObserveSearchAlpha(self, alpha);
}
%end
%end

%ctor {
    CSBackupWhenReady(^{
        Class menu = NSClassFromString(@"NewMainFrameRightTopMenuBtn");
        if (!NSClassFromString(@"NewMainFrameViewController") || !menu) return;
        CSHomePlusWrappers=[NSHashTable weakObjectsHashTable];
        CSHomePlusNativeItems=[NSMapTable weakToStrongObjectsMapTable];
        CSHomePlusReload();
        %init(CSHomePlusNavigation);
        Class pullBar=NSClassFromString(@"WAMainFrameTaskBarView");
        if (class_getInstanceMethod(pullBar,@selector(initFakeNavigationBarView)) &&
            class_getInstanceMethod(pullBar,@selector(layoutFakeNavigationBarRightButton))) {
            CSHomePlusPullBars=[NSHashTable weakObjectsHashTable];
            %init(CSHomePlusPullNavigation);
        }
        if (class_getInstanceMethod(menu, @selector(setSearchBtnAlpha:animated:completion:))) {
            %init(CSHomePlusLegacyScroll);
        }
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSString *name in @[@"com.wechat.tweak.local_settings_changed",@"CSPreferencesDidRestoreNotification"]) {
            [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                CSHomePlusReload();
            }];
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,CSHomePlusSettingsChanged,
                                       CFSTR("com.wechat.tweak.settings_changed"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}
