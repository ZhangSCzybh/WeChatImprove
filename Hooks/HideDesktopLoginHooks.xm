#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CSBackupBootstrap.h"
#import "CSCloseFriendSignatures.h"
#import "CSGroupNativeBridge.h"
#import "CSSessionTableSurface.h"
#import "CSUICleanPreferences.h"

@interface MainFrameHeaderLogic : NSObject
- (NSUInteger)bannerCount;
- (id)getBanner:(NSUInteger)row;
@end

@interface NewMainFrameViewController : UIViewController
- (void)reloadAll;
@end

static NSHashTable<NewMainFrameViewController *> *CSDesktopLoginOwners;
static NSHashTable<UIView *> *CSDesktopLoginHiddenButtons;
static BOOL CSDesktopLoginLastPreference;
static char CSDesktopLoginHiddenByPlugin;

static UIView *CSDesktopLoginBanner(NewMainFrameViewController *owner, UITableView *table, NSIndexPath *path) {
    // The group-table proxy has already translated projected positions to
    // native positions when it calls the main controller's table delegate.
    if (!NSThread.isMainThread || path.length!=2 || path.section!=0 ||
        path.row<0 || !table || table!=CSSessionTableForMainOwner(owner)) return nil;

    MainFrameHeaderLogic *header=CSGroupReadObject(owner,@"m_headerLogic");
    if (![header isKindOfClass:NSClassFromString(@"MainFrameHeaderLogic")] ||
        (NSUInteger)path.row>=[header bannerCount]) return nil;
    id button=[header getBanner:(NSUInteger)path.row];
    if (![button isKindOfClass:NSClassFromString(@"MFWebMMBtn")] || ![button isKindOfClass:UIView.class]) return nil;
    id desktop=CSGroupReadObject(header,@"m_webMMBtn");
    return !desktop || desktop==button ? button : nil;
}

static void CSDesktopLoginSetHidden(UIView *button, BOOL hidden) {
    if (hidden) {
        if (!button || button.hidden) return;
        objc_setAssociatedObject(button,&CSDesktopLoginHiddenByPlugin,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CSDesktopLoginHiddenButtons addObject:button];
        button.hidden=YES;
    } else if (objc_getAssociatedObject(button,&CSDesktopLoginHiddenByPlugin)) {
        objc_setAssociatedObject(button,&CSDesktopLoginHiddenByPlugin,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CSDesktopLoginHiddenButtons removeObject:button];
        button.hidden=NO;
    }
}

static void CSDesktopLoginRefresh(void) {
    BOOL hidden=CSUICleanHideDesktopLoginEnabled();
    if (hidden==CSDesktopLoginLastPreference) return;
    CSDesktopLoginLastPreference=hidden;
    if (!hidden) {
        for (UIView *button in CSDesktopLoginHiddenButtons.allObjects) CSDesktopLoginSetHidden(button,NO);
    }
    for (NewMainFrameViewController *owner in CSDesktopLoginOwners.allObjects) {
        if (CSSessionTableForMainOwner(owner)) [owner reloadAll];
    }
}

static void CSDesktopLoginSettingsChanged(__unused CFNotificationCenterRef center, __unused void *observer,
    __unused CFStringRef name, __unused const void *object, __unused CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ CSDesktopLoginRefresh(); });
}

%group CSHideDesktopLoginBanner
%hook NewMainFrameViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    if (CSSessionTableForMainOwner(self)) [CSDesktopLoginOwners addObject:self];
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    if (CSUICleanHideDesktopLoginEnabled() && CSDesktopLoginBanner(self,table,path)) return 0;
    return %orig;
}

- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    %orig;
    if (CSUICleanHideDesktopLoginEnabled()) CSDesktopLoginSetHidden(CSDesktopLoginBanner(self,table,path),YES);
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    if (CSUICleanHideDesktopLoginEnabled() && CSDesktopLoginBanner(self,table,path)) return;
    %orig;
}
%end
%end

%ctor {
    CSBackupWhenReady(^{
        Class owner=NSClassFromString(@"NewMainFrameViewController");
        Class header=NSClassFromString(@"MainFrameHeaderLogic");
        Class banner=NSClassFromString(@"MFWebMMBtn");
        if (![banner isSubclassOfClass:UIView.class] ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(header,@selector(bannerCount)),"Q@:") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(header,@selector(getBanner:)),"@@:Q") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(owner,@selector(reloadAll)),"v@:") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(owner,@selector(viewWillAppear:)),"v@:B") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(owner,@selector(tableView:heightForRowAtIndexPath:)),"d@:@@") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(owner,@selector(tableView:willDisplayCell:forRowAtIndexPath:)),"v@:@@@") ||
            !CSCloseFriendMethodMatches(class_getInstanceMethod(owner,@selector(tableView:didSelectRowAtIndexPath:)),"v@:@@")) return;
        CSDesktopLoginOwners=[NSHashTable weakObjectsHashTable];
        CSDesktopLoginHiddenButtons=[NSHashTable weakObjectsHashTable];
        CSDesktopLoginLastPreference=CSUICleanHideDesktopLoginEnabled();
        %init(CSHideDesktopLoginBanner);

        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSString *name in @[@"com.wechat.tweak.local_settings_changed",@"CSPreferencesDidRestoreNotification"]) {
            [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                dispatch_async(dispatch_get_main_queue(), ^{ CSDesktopLoginRefresh(); });
            }];
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),NULL,CSDesktopLoginSettingsChanged,
            CFSTR("com.wechat.tweak.settings_changed"),NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
    });
}
