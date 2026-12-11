#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>

NS_ASSUME_NONNULL_BEGIN

// Appearance preferences follow the existing global group colors and haptics.
static NSString *const CSGroupTabFontSizeKey = @"com.wechat.enhance.chat_group.tab_font_size";
static NSString *const CSGroupSearchButtonVisibleKey = @"com.wechat.enhance.chat_group.show_search_button";
static NSString *const CSGroupSearchIconHiddenKey = @"com.wechat.enhance.chat_group.hide_search_icon";
static NSString *const CSGroupRegionBackgroundColorKey = @"com.wechat.enhance.chat_group.region_background_color";
static NSString *const CSGroupRegionBackgroundColorDarkKey = @"com.wechat.enhance.chat_group.region_background_color_dark";
static NSString *const CSGroupRegionCornerPercentKey = @"com.wechat.enhance.chat_group.region_corner_percent";
static NSString *const CSGroupRegionHorizontalInsetKey = @"com.wechat.enhance.chat_group.region_horizontal_inset";
static NSString *const CSGroupPageTransitionEnabledKey = @"com.wechat.enhance.chat_group.page_transition_enabled";
static NSString *const CSGroupIndicatorAnimationEnabledKey = @"com.wechat.enhance.chat_group.indicator_animation_enabled";
// Use a new key: an abandoned release used indicator_animation_style for other motions.
static NSString *const CSGroupIndicatorStyleKey = @"com.wechat.enhance.chat_group.selection_indicator_style";
typedef NS_ENUM(NSInteger, CSGroupIndicatorStyle) {
    CSGroupIndicatorStyleNone = 0,
    CSGroupIndicatorStyleUnderline = 1,
    CSGroupIndicatorStyleCapsule = 2,
};
static NSInteger const CSGroupDefaultTabFontSize = 18;
static NSInteger const CSGroupMinTabFontSize = 12;
static NSInteger const CSGroupMaxTabFontSize = 28;
static NSInteger const CSGroupRegionMaxHorizontalInset = 30;

NS_INLINE BOOL CSGroupValidRegionNumber(id _Nullable value, double maximum) {
    if (![value isKindOfClass:NSNumber.class] || CFGetTypeID((__bridge CFTypeRef)value) == CFBooleanGetTypeID())
        return NO;
    double number = [value doubleValue];
    return isfinite(number) && number >= 0 && number <= maximum;
}

NS_INLINE BOOL CSGroupValidRegionCornerPercent(id _Nullable value) {
    return CSGroupValidRegionNumber(value, 100);
}

NS_INLINE BOOL CSGroupValidRegionHorizontalInset(id _Nullable value) {
    return CSGroupValidRegionNumber(value, CSGroupRegionMaxHorizontalInset);
}

NS_INLINE NSNumber * _Nullable CSGroupRegionCornerPercent(NSUserDefaults *defaults) {
    id value = [defaults objectForKey:CSGroupRegionCornerPercentKey];
    return CSGroupValidRegionCornerPercent(value) ? value : nil;
}

NS_INLINE NSNumber * _Nullable CSGroupRegionHorizontalInset(NSUserDefaults *defaults) {
    id value = [defaults objectForKey:CSGroupRegionHorizontalInsetKey];
    return CSGroupValidRegionHorizontalInset(value) ? value : nil;
}

NS_INLINE NSInteger CSGroupTabFontSize(NSUserDefaults *defaults) {
    id stored = [defaults objectForKey:CSGroupTabFontSizeKey];
    if (![stored isKindOfClass:NSNumber.class]) return CSGroupDefaultTabFontSize;
    double size = [stored doubleValue];
    if (!isfinite(size) || size < CSGroupMinTabFontSize || size > CSGroupMaxTabFontSize || floor(size) != size)
        return CSGroupDefaultTabFontSize;
    return (NSInteger)size;
}

NS_INLINE BOOL CSGroupSearchButtonVisible(NSUserDefaults *defaults) {
    id stored = [defaults objectForKey:CSGroupSearchButtonVisibleKey];
    return [stored isKindOfClass:NSNumber.class] ? [stored boolValue] : YES;
}

NS_INLINE BOOL CSGroupSearchIconHidden(NSUserDefaults *defaults) {
    id stored = [defaults objectForKey:CSGroupSearchIconHiddenKey];
    return [stored isKindOfClass:NSNumber.class] && [stored boolValue];
}

NS_INLINE BOOL CSGroupSearchIconVisible(NSUserDefaults *defaults) {
    return CSGroupSearchButtonVisible(defaults) && !CSGroupSearchIconHidden(defaults);
}

NS_INLINE BOOL CSGroupNativeSearchHeaderHidden(NSUserDefaults *defaults) {
    return CSGroupSearchButtonVisible(defaults) || CSGroupSearchIconHidden(defaults);
}

NS_INLINE BOOL CSGroupPageTransitionEnabled(NSUserDefaults *defaults) {
    id stored = [defaults objectForKey:CSGroupPageTransitionEnabledKey];
    return [stored isKindOfClass:NSNumber.class] && [stored doubleValue] == 1.0;
}

NS_INLINE CSGroupIndicatorStyle CSGroupCurrentIndicatorStyle(NSUserDefaults *defaults) {
    id style = [defaults objectForKey:CSGroupIndicatorStyleKey];
    if ([style isKindOfClass:NSNumber.class]) {
        double value = [style doubleValue];
        if (isfinite(value) && floor(value) == value && value >= CSGroupIndicatorStyleNone && value <= CSGroupIndicatorStyleCapsule)
            return (CSGroupIndicatorStyle)value;
    }
    id stored = [defaults objectForKey:CSGroupIndicatorAnimationEnabledKey];
    return [stored isKindOfClass:NSNumber.class] && ![stored boolValue] ? CSGroupIndicatorStyleNone : CSGroupIndicatorStyleUnderline;
}

NS_INLINE BOOL CSGroupIndicatorAnimationEnabled(NSUserDefaults *defaults) {
    return CSGroupCurrentIndicatorStyle(defaults) != CSGroupIndicatorStyleNone;
}

NS_INLINE NSString *CSGroupIndicatorStyleName(CSGroupIndicatorStyle style) {
    switch (style) {
        case CSGroupIndicatorStyleNone: return @"关闭";
        case CSGroupIndicatorStyleCapsule: return @"胶囊包裹";
        default: return @"下划线";
    }
}

NS_INLINE void CSGroupSetIndicatorStyle(NSUserDefaults *defaults, CSGroupIndicatorStyle style) {
    if (style < CSGroupIndicatorStyleNone || style > CSGroupIndicatorStyleCapsule) return;
    [defaults setInteger:style forKey:CSGroupIndicatorStyleKey];
    // Keep downgrades compatible with the original on/off setting.
    [defaults setBool:style != CSGroupIndicatorStyleNone forKey:CSGroupIndicatorAnimationEnabledKey];
}

NS_ASSUME_NONNULL_END
