#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

static NSString *const CSCalendarImageEnabledKey = @"com.wechat.enhance.calendar_image.image_enabled";
static NSString *const CSCalendarEnabledKey = @"com.wechat.enhance.calendar_image.calendar_enabled";
static NSString *const CSCalendarAboveKey = @"com.wechat.enhance.calendar_image.above";
static NSString *const CSCalendarImagePathKey = @"com.wechat.enhance.calendar_image.image_path";
static NSString *const CSCalendarTopGapKey = @"com.wechat.enhance.calendar_image.top_gap";
static NSString *const CSCalendarBottomGapKey = @"com.wechat.enhance.calendar_image.bottom_gap";
static NSString *const CSCalendarTodayRGBKey = @"com.wechat.enhance.calendar_image.today_rgb";
static NSString *const CSWeatherEnabledKey = @"com.wechat.enhance.calendar_image.weather_enabled";
static NSString *const CSWeatherStyleKey = @"com.wechat.enhance.calendar_image.weather_style";
static NSString *const CSWeatherSourceKey = @"com.wechat.enhance.calendar_image.weather_source";
static NSString *const CSWeatherCityKey = @"com.wechat.enhance.calendar_image.weather_city";
static NSString *const CSWeatherCountKey = @"com.wechat.enhance.calendar_image.weather_count";
static NSString *const CSWeatherDetailCountKey = @"com.wechat.enhance.calendar_image.weather_detail_count";
static NSString *const CSWeatherAirKey = @"com.wechat.enhance.calendar_image.weather_air";
static NSString *const CSWeatherRemindKey = @"com.wechat.enhance.calendar_image.weather_remind";
static NSString *const CSCalendarShowEventsKey = @"com.wechat.enhance.calendar_image.show_events";
static NSString *const CSCalendarMessageMemoKey = @"com.wechat.enhance.calendar_image.message_memo";
static NSString *const CSCalendarRecognizeTimeKey = @"com.wechat.enhance.calendar_image.recognize_time";
static NSString *const CSTimeMachineEnabledKey = @"com.wechat.enhance.calendar_image.time_enabled";
static NSString *const CSTimeMachineConfigKey = @"com.wechat.enhance.calendar_image.time_config";
static const NSInteger CSCalendarMaxGap = 60;
static const NSInteger CSCalendarDefaultTodayRGB = 0x08B366;

NS_INLINE NSInteger CSCalendarNumber(NSUserDefaults *defaults, NSString *key, NSInteger limit, NSInteger fallback) {
    NSNumber *value = [defaults objectForKey:key];
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID()) return fallback;
    double number = value.doubleValue;
    return number >= 0 && number <= limit && number == value.integerValue ? value.integerValue : fallback;
}

// Preserve beta23's existing gaps until the user overrides them, including an explicit zero.
NS_INLINE NSInteger CSCalendarTopGap(NSUserDefaults *defaults, BOOL belowGroups) {
    return CSCalendarNumber(defaults, CSCalendarTopGapKey, CSCalendarMaxGap, belowGroups ? 10 : 0);
}
NS_INLINE NSInteger CSCalendarBottomGap(NSUserDefaults *defaults) {
    return CSCalendarNumber(defaults, CSCalendarBottomGapKey, CSCalendarMaxGap, 10);
}
NS_INLINE NSInteger CSCalendarTodayRGB(NSUserDefaults *defaults) {
    return CSCalendarNumber(defaults, CSCalendarTodayRGBKey, 0xffffff, CSCalendarDefaultTodayRGB);
}

NS_INLINE BOOL CSCalendarImageAbove(NSUserDefaults *defaults) {
    id value = [defaults objectForKey:CSCalendarAboveKey];
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : YES;
}

// A partial restore may leave both raw flags set. Always render a single card.
NS_INLINE BOOL CSCalendarIsVisible(NSUserDefaults *defaults) {
    return ![defaults boolForKey:CSTimeMachineEnabledKey] && ![defaults boolForKey:CSWeatherEnabledKey] && [defaults boolForKey:CSCalendarEnabledKey];
}
NS_INLINE void CSCalendarSetSwitch(NSUserDefaults *defaults, NSString *key, BOOL enabled) {
    NSArray *modes = @[CSCalendarEnabledKey, CSWeatherEnabledKey, CSTimeMachineEnabledKey];
    if (enabled && [modes containsObject:key]) {
        for (NSString *other in modes) if (![key isEqual:other]) [defaults setBool:NO forKey:other];
    }
    if (!enabled && [key isEqual:CSWeatherEnabledKey] && [defaults boolForKey:CSWeatherEnabledKey])
        [defaults setBool:NO forKey:CSCalendarEnabledKey];
    [defaults setBool:enabled forKey:key];
}
NS_INLINE NSInteger CSWeatherStyle(NSUserDefaults *defaults) {
    return CSCalendarNumber(defaults, CSWeatherStyleKey, 2, 0);
}
NS_INLINE NSInteger CSWeatherSource(NSUserDefaults *defaults) {
    return CSCalendarNumber(defaults, CSWeatherSourceKey, 2, 0);
}
NS_INLINE BOOL CSWeatherUsesEvents(NSUserDefaults *defaults) {
    return CSWeatherSource(defaults) != 0;
}
NS_INLINE NSInteger CSWeatherCount(NSUserDefaults *defaults) {
    NSInteger count = CSCalendarNumber(defaults, CSWeatherCountKey, 3, 3);
    return count ?: 3;
}
NS_INLINE NSArray<NSNumber *> *CSWeatherDetailCountOptions(void) {
    static NSArray<NSNumber *> *values;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ values = @[@3, @5, @10, @15, @20, @30]; });
    return values;
}
NS_INLINE NSInteger CSWeatherDetailCount(NSUserDefaults *defaults) {
    NSArray<NSNumber *> *options = CSWeatherDetailCountOptions();
    NSInteger value = CSCalendarNumber(defaults, CSWeatherDetailCountKey, options.lastObject.integerValue, 10);
    return [options containsObject:@(value)] ? value : 10;
}
NS_INLINE BOOL CSWeatherShowAir(NSUserDefaults *defaults) {
    return ![defaults objectForKey:CSWeatherAirKey] || [defaults boolForKey:CSWeatherAirKey];
}
NS_INLINE BOOL CSWeatherRemind(NSUserDefaults *defaults) {
    return ![defaults objectForKey:CSWeatherRemindKey] || [defaults boolForKey:CSWeatherRemindKey];
}
NS_INLINE BOOL CSWeatherValidCity(id value) {
    return [value isKindOfClass:NSString.class] && [value length] <= 64 &&
        [value rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound &&
        [value isEqual:[value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
}
NS_INLINE NSString *CSWeatherCity(NSUserDefaults *defaults) {
    id city = [defaults objectForKey:CSWeatherCityKey];
    return CSWeatherValidCity(city) ? city : @"";
}

NS_ASSUME_NONNULL_END
