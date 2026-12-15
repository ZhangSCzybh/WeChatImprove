#import "CSCalendarImagePreferences.h"

static NSString *const CSCalendarProfilePrefix = @"com.wechat.enhance.calendar_image.profiles.";
static NSString *const CSCalendarDefaultTab = @"preset_0";
static NSString *const CSCalendarFollowKey = @"follow";
static NSString *const CSCalendarAlbumKey = @"album";
static NSString *const CSCalendarPhotoKey = @"photo";

NS_INLINE NSString *CSCalendarProfileKey(NSString *account) {
    return account.length ? [CSCalendarProfilePrefix stringByAppendingString:account] : nil;
}
NS_INLINE NSString *CSCalendarProfileOwner(NSString *key) {
    return [key hasPrefix:CSCalendarProfilePrefix] ? [key substringFromIndex:CSCalendarProfilePrefix.length] : nil;
}
NS_INLINE NSArray<NSString *> *CSCalendarLocalKeys(void) {
    static NSArray *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @[CSCalendarImageEnabledKey, CSCalendarImagePathKey, CSCalendarEnabledKey, CSCalendarTodayRGBKey,
                 CSWeatherEnabledKey, CSWeatherStyleKey, CSWeatherSourceKey, CSWeatherCityKey, CSWeatherCountKey,
                 CSWeatherDetailCountKey, CSWeatherAirKey, CSWeatherRemindKey];
    });
    return keys;
}
NS_INLINE BOOL CSCalendarHasActiveProfile(NSDictionary *profiles, BOOL groups) {
    if (![profiles isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *tab in profiles) {
        NSDictionary *p = profiles[tab];
        if (![p isKindOfClass:NSDictionary.class] || [p[CSCalendarFollowKey] boolValue]) continue;
        if (![tab isEqual:CSCalendarDefaultTab] && !groups) continue;
        if ([p[CSTimeMachineEnabledKey] boolValue] || [p[CSCalendarEnabledKey] boolValue] ||
            [p[CSWeatherEnabledKey] boolValue] || [p[CSCalendarImageEnabledKey] boolValue]) return YES;
    }
    return NO;
}

/// The default tab keeps the original appearance keys. Personal photos and
/// conversation bindings always belong to an account, even on the default tab.
@interface CSCalendarProfile : NSUserDefaults
@property(nonatomic, readonly, copy) NSString *account;
@property(nonatomic, readonly, copy) NSString *tab;
@property(nonatomic) BOOL following;
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults account:(NSString *)account tab:(NSString *)tab;
- (void)refresh;
- (NSDictionary *)timeMachineConfigForConversation:(NSString *)chat;
- (BOOL)saveTimeMachineStyle:(NSString *)style conversation:(NSString *)chat;
- (BOOL)referencesImage:(NSString *)path;
@end

// Selecting the current style again also dismisses a temporary swipe override.
NS_INLINE void CSTimePostStyleSelection(CSCalendarProfile *profile) {
    [NSNotificationCenter.defaultCenter postNotificationName:@"com.wechat.tweak.settings_changed"
        object:nil userInfo:@{@"timeStyleTab":profile.tab,@"timeStyleAccount":profile.account}];
}
