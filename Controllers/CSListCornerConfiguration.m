#import "CSListCornerConfiguration.h"
#import <math.h>
NSString * const kListCornerRadiusEnabledKey = @"com.wechat.enhance.list_corner_radius.enabled";
NSString * const kListCornerRadiusKey = @"com.wechat.enhance.list_corner_radius.radius";
NSString * const kListLeftMarginKey = @"com.wechat.enhance.list_corner_radius.left_margin";
NSString * const kListRightMarginKey = @"com.wechat.enhance.list_corner_radius.right_margin";
NSString * const kListTopSessionTopMarginKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin";
NSString * const kListNormalSessionTopMarginKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin";
NSString * const kListLightModeBgColorRedKey = @"com.wechat.enhance.list_corner_radius.light_bg_color.red";
NSString * const kListLightModeBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.light_bg_color.green";
NSString * const kListLightModeBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.light_bg_color.blue";
NSString * const kListLightModeBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.light_bg_color.alpha";
NSString * const kListDarkModeBgColorRedKey = @"com.wechat.enhance.list_corner_radius.dark_bg_color.red";
NSString * const kListDarkModeBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.dark_bg_color.green";
NSString * const kListDarkModeBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.dark_bg_color.blue";
NSString * const kListDarkModeBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.dark_bg_color.alpha";
NSString * const kTopSessionTopMarginLightBgColorRedKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_light_bg_color.red";
NSString * const kTopSessionTopMarginLightBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_light_bg_color.green";
NSString * const kTopSessionTopMarginLightBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_light_bg_color.blue";
NSString * const kTopSessionTopMarginLightBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_light_bg_color.alpha";
NSString * const kTopSessionTopMarginDarkBgColorRedKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_dark_bg_color.red";
NSString * const kTopSessionTopMarginDarkBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_dark_bg_color.green";
NSString * const kTopSessionTopMarginDarkBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_dark_bg_color.blue";
NSString * const kTopSessionTopMarginDarkBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.top_session_top_margin_dark_bg_color.alpha";
NSString * const kNormalSessionTopMarginLightBgColorRedKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_light_bg_color.red";
NSString * const kNormalSessionTopMarginLightBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_light_bg_color.green";
NSString * const kNormalSessionTopMarginLightBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_light_bg_color.blue";
NSString * const kNormalSessionTopMarginLightBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_light_bg_color.alpha";
NSString * const kNormalSessionTopMarginDarkBgColorRedKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_dark_bg_color.red";
NSString * const kNormalSessionTopMarginDarkBgColorGreenKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_dark_bg_color.green";
NSString * const kNormalSessionTopMarginDarkBgColorBlueKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_dark_bg_color.blue";
NSString * const kNormalSessionTopMarginDarkBgColorAlphaKey = @"com.wechat.enhance.list_corner_radius.normal_session_top_margin_dark_bg_color.alpha";
const CGFloat kDefaultCornerRadius = 10.0;
const CGFloat kDefaultLeftMargin = 15.0;
const CGFloat kDefaultRightMargin = 15.0;
const CGFloat kDefaultTopSessionTopMargin = 10.0;
const CGFloat kDefaultNormalSessionTopMargin = 10.0;

NSRange CSListCornerNumberRange(NSString *key) {
    if ([key isEqualToString:kListCornerRadiusKey]) return NSMakeRange(5, 25);
    if ([key isEqualToString:kListLeftMarginKey] || [key isEqualToString:kListRightMarginKey]) return NSMakeRange(1, 29);
    return NSMakeRange(0, 50);
}

static CGFloat CSListCornerClampNumber(CGFloat value, NSString *key) {
    NSRange range = CSListCornerNumberRange(key);
    return MIN(NSMaxRange(range), MAX((CGFloat)range.location, value));
}

static CGFloat CSListCornerReadNumber(id<CSListCornerDefaults> defaults, NSString *key, CGFloat fallback) {
    NSNumber *stored = [defaults objectForKey:key];
    if (![stored isKindOfClass:NSNumber.class]) return fallback;
    CGFloat value = stored.floatValue;
    return isfinite(value) ? CSListCornerClampNumber(value, key) : fallback;
}

static NSUInteger CSListCornerColorIndex(CSListCornerColorRole role, UIUserInterfaceStyle style) {
    return 2 * role + (style == UIUserInterfaceStyleDark);
}

static NSArray<NSArray<NSString *> *> *CSListCornerColorKeys(void) {
    static NSArray<NSArray<NSString *> *> *keys;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        keys = @[
            @[kListLightModeBgColorRedKey, kListLightModeBgColorGreenKey, kListLightModeBgColorBlueKey, kListLightModeBgColorAlphaKey],
            @[kListDarkModeBgColorRedKey, kListDarkModeBgColorGreenKey, kListDarkModeBgColorBlueKey, kListDarkModeBgColorAlphaKey],
            @[kTopSessionTopMarginLightBgColorRedKey, kTopSessionTopMarginLightBgColorGreenKey, kTopSessionTopMarginLightBgColorBlueKey, kTopSessionTopMarginLightBgColorAlphaKey],
            @[kTopSessionTopMarginDarkBgColorRedKey, kTopSessionTopMarginDarkBgColorGreenKey, kTopSessionTopMarginDarkBgColorBlueKey, kTopSessionTopMarginDarkBgColorAlphaKey],
            @[kNormalSessionTopMarginLightBgColorRedKey, kNormalSessionTopMarginLightBgColorGreenKey, kNormalSessionTopMarginLightBgColorBlueKey, kNormalSessionTopMarginLightBgColorAlphaKey],
            @[kNormalSessionTopMarginDarkBgColorRedKey, kNormalSessionTopMarginDarkBgColorGreenKey, kNormalSessionTopMarginDarkBgColorBlueKey, kNormalSessionTopMarginDarkBgColorAlphaKey],
        ];
    });
    return keys;
}

static UIColor *CSListCornerDefaultColor(NSUInteger index) {
    if (index == 0) return [UIColor colorWithRed:1 green:1 blue:1 alpha:1];
    if (index == 1) return [UIColor colorWithRed:0.11f green:0.11f blue:0.12f alpha:1];
    return [UIColor colorWithRed:0 green:0 blue:0 alpha:0];
}

@interface CSListCornerSnapshot ()
@property(nonatomic) BOOL enabled;
@property(nonatomic) CGFloat radius, leftMargin, rightMargin, pinnedGap, normalGap;
@property(nonatomic, copy) NSArray<UIColor *> *colors;
@end
@implementation CSListCornerSnapshot
- (BOOL)matchesAppearance:(CSListCornerSnapshot *)other {
    return other && self.enabled==other.enabled && self.radius==other.radius &&
           self.leftMargin==other.leftMargin && self.rightMargin==other.rightMargin &&
           self.pinnedGap==other.pinnedGap && self.normalGap==other.normalGap &&
           [self.colors isEqualToArray:other.colors];
}
- (UIColor *)backgroundForStyle:(UIUserInterfaceStyle)style { return self.colors[CSListCornerColorIndex(CSListCornerColorCard, style)]; }
- (UIColor *)pinnedColorForStyle:(UIUserInterfaceStyle)style { return self.colors[CSListCornerColorIndex(CSListCornerColorPinnedGap, style)]; }
- (UIColor *)normalColorForStyle:(UIUserInterfaceStyle)style { return self.colors[CSListCornerColorIndex(CSListCornerColorNormalGap, style)]; }
@end

static UIColor *CSListCornerLoadColor(id<CSListCornerDefaults> defaults, NSUInteger index, NSArray<NSString *> *keys) {
    CGFloat components[4];
    for (NSUInteger component = 0; component < 4; component++) {
        NSNumber *stored = [defaults objectForKey:keys[component]];
        if (![stored isKindOfClass:NSNumber.class]) return CSListCornerDefaultColor(index);
        components[component] = stored.floatValue;
        if (!isfinite(components[component])) return CSListCornerDefaultColor(index);
    }
    CGFloat alpha = components[3];
    if (alpha < 0 || alpha > 1) return CSListCornerDefaultColor(index);
    return [UIColor colorWithRed:components[0] green:components[1] blue:components[2] alpha:alpha];
}

static BOOL CSListCornerWriteColor(id<CSListCornerDefaults> defaults, UIColor *color, NSUInteger index) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha]) return NO;
    NSArray<NSString *> *keys = CSListCornerColorKeys()[index];
    [defaults setFloat:red forKey:keys[0]];
    [defaults setFloat:green forKey:keys[1]];
    [defaults setFloat:blue forKey:keys[2]];
    [defaults setFloat:alpha forKey:keys[3]];
    return YES;
}
@interface CSListCornerConfiguration () {
    id<CSListCornerDefaults> _defaults;
    CSListCornerSnapshot *_cached;
    NSUInteger _revision, _cachedRevision;
}
@end
@implementation CSListCornerConfiguration
+ (instancetype)sharedConfiguration {
    static CSListCornerConfiguration *configuration; static dispatch_once_t once;
    dispatch_once(&once, ^{ configuration=[[self alloc] initWithDefaults:(id)[NSUserDefaults standardUserDefaults]]; });
    return configuration;
}
- (instancetype)initWithDefaults:(id<CSListCornerDefaults>)defaults {
    if ((self=[super init])) {
        _defaults=defaults;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(defaultsChanged:) name:NSUserDefaultsDidChangeNotification object:defaults];
    } return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)defaultsChanged:(NSNotification *)notification { [self invalidate]; }
- (void)invalidate { @synchronized(self) { _revision++; } }
- (void)saveNumber:(CGFloat)value forKey:(NSString *)key {
    if (!isfinite(value)) return;
    [_defaults setFloat:CSListCornerClampNumber(value, key) forKey:key];
    [_defaults synchronize];
    [self invalidate];
}
- (void)saveEnabled:(BOOL)value { [_defaults setBool:value forKey:kListCornerRadiusEnabledKey]; [_defaults synchronize]; [self invalidate]; }
- (void)saveColor:(UIColor *)color forRole:(CSListCornerColorRole)role style:(UIUserInterfaceStyle)style {
    if (!CSListCornerWriteColor(_defaults, color, CSListCornerColorIndex(role, style))) return;
    [_defaults synchronize];
    [self invalidate];
}
- (void)resetAppearance {
    [_defaults setFloat:kDefaultCornerRadius forKey:kListCornerRadiusKey];
    [_defaults setFloat:kDefaultLeftMargin forKey:kListLeftMarginKey];
    [_defaults setFloat:kDefaultRightMargin forKey:kListRightMarginKey];
    [_defaults setFloat:kDefaultTopSessionTopMargin forKey:kListTopSessionTopMarginKey];
    [_defaults setFloat:kDefaultNormalSessionTopMargin forKey:kListNormalSessionTopMarginKey];
    for (NSUInteger index = 0; index < CSListCornerColorKeys().count; index++) {
        CSListCornerWriteColor(_defaults, CSListCornerDefaultColor(index), index);
    }
    [_defaults synchronize];
    [self invalidate];
}
- (CSListCornerSnapshot *)snapshot {
    NSUInteger revision;
    @synchronized(self) {
        revision=_revision;
        if (_cached && _cachedRevision==revision) return _cached;
    }
    // Never hold the publication lock across a defaults read.
    id<CSListCornerDefaults> defaults=_defaults;
    CSListCornerSnapshot *s=[CSListCornerSnapshot new];
    s.enabled=[defaults boolForKey:kListCornerRadiusEnabledKey];
    s.radius=CSListCornerReadNumber(defaults, kListCornerRadiusKey, kDefaultCornerRadius);
    s.leftMargin=CSListCornerReadNumber(defaults, kListLeftMarginKey, kDefaultLeftMargin);
    s.rightMargin=CSListCornerReadNumber(defaults, kListRightMarginKey, kDefaultRightMargin);
    s.pinnedGap=CSListCornerReadNumber(defaults, kListTopSessionTopMarginKey, kDefaultTopSessionTopMargin);
    s.normalGap=CSListCornerReadNumber(defaults, kListNormalSessionTopMarginKey, kDefaultNormalSessionTopMargin);
    NSArray<NSArray<NSString *> *> *colorKeys = CSListCornerColorKeys();
    NSMutableArray<UIColor *> *colors = [NSMutableArray arrayWithCapacity:colorKeys.count];
    [colorKeys enumerateObjectsUsingBlock:^(NSArray<NSString *> *keys, NSUInteger index, BOOL *stop) {
        (void)stop;
        [colors addObject:CSListCornerLoadColor(defaults, index, keys)];
    }];
    s.colors = colors;
    @synchronized(self) {
        // A later defaults write invalidated this pass. Leave it dirty for the next caller.
        if (revision!=_revision) return _cached ?: s;
        if (![_cached matchesAppearance:s]) _cached=s;
        _cachedRevision=revision;
        return _cached;
    }
}
@end
