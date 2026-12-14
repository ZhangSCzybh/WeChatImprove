#import <Foundation/Foundation.h>

static NSString *const CSHideHomePlusEnabledKey = @"com.wechat.tweak.hide_home_plus_enabled";
static NSString *const CSHideContactsSearchBarEnabledKey = @"com.wechat.tweak.hide_contacts_search_bar_enabled";
static NSString *const CSHideDesktopLoginEnabledKey = @"com.wechat.tweak.hide_desktop_login_enabled";

static inline BOOL CSUICleanHideDesktopLoginEnabled(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:CSHideDesktopLoginEnabledKey];
}

static inline void CSUICleanSetHideDesktopLoginEnabled(BOOL enabled) {
    [NSUserDefaults.standardUserDefaults setBool:enabled forKey:CSHideDesktopLoginEnabledKey];
    [NSNotificationCenter.defaultCenter postNotificationName:@"com.wechat.tweak.local_settings_changed" object:nil];
}
