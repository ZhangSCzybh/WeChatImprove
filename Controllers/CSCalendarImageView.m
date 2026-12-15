#import "CSCalendarImageView.h"
#import "CSTimeMachineView.h"
#import "CSCalendarImageDates.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarImageStore.h"
#import "CSManagedImageLoad.h"
#import "CSCalendarMemoStore.h"
#import "CSWeatherHomeView.h"
#import "CSWeatherAccess.h"
#import "CSBackupBootstrap.h"
#import <EventKit/EventKit.h>
#import "CSListCornerConfiguration.h"
#import <math.h>

static const CGFloat CSCalendarGridHeight = 148;

@interface CSCalendarDayButton : UIButton
@property(nonatomic,copy) NSString *dateKey;
@end
@implementation CSCalendarDayButton
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor=highlighted ? UIColor.tertiarySystemFillColor : UIColor.clearColor;
}
@end

@interface CSCalendarFortnightView : UIView
@property(nonatomic, strong) UILabel *period, *today;
@property(nonatomic, copy) NSArray<UILabel *> *weekdays, *numbers;
@property(nonatomic, copy) NSArray<NSArray<UIView *> *> *dots;
@property(nonatomic, copy) NSSet<NSString *> *eventDays, *festivalDays;
@property(nonatomic, copy) NSArray *markerScope;
@property(nonatomic, copy) NSString *gridTimeZone;
@property(nonatomic) NSUInteger markerGeneration;
@property(nonatomic, copy) NSArray<CSCalendarDayButton *> *buttons;
@property(nonatomic, copy) void (^onSelectDate)(NSString *);
@property(nonatomic) NSInteger todayRGB;
@end

@implementation CSCalendarFortnightView

- (UILabel *)labelWithSize:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    label.textAlignment = NSTextAlignmentCenter;
    [self addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _period = [self labelWithSize:15 weight:UIFontWeightSemibold];
        _period.textAlignment = NSTextAlignmentLeft;
        _today = [self labelWithSize:12.5 weight:UIFontWeightRegular];
        _today.textAlignment = NSTextAlignmentRight;
        _today.textColor = UIColor.secondaryLabelColor;
        NSMutableArray *weekdays = [NSMutableArray arrayWithCapacity:7];
        NSMutableArray *numbers = [NSMutableArray arrayWithCapacity:14];
        for (NSUInteger i = 0; i < 7; i++) {
            UILabel *label = [self labelWithSize:12 weight:UIFontWeightRegular];
            label.isAccessibilityElement = NO;
            [weekdays addObject:label];
        }
        NSMutableArray *buttons=[NSMutableArray array], *dots=[NSMutableArray array];
        for (NSUInteger i = 0; i < 14; i++) {
            UILabel *number=[self labelWithSize:15.5 weight:UIFontWeightMedium];
            number.isAccessibilityElement=NO;
            [numbers addObject:number];
            NSArray *markers=@[[UIView new],[UIView new],[UIView new]];
            for (UIView *dot in markers) {
                dot.layer.cornerRadius=2;
                [self addSubview:dot];
            }
            [dots addObject:markers];
            CSCalendarDayButton *button=[CSCalendarDayButton new];
            button.layer.cornerRadius=12;
            [button addTarget:self action:@selector(selectDay:) forControlEvents:UIControlEventTouchUpInside];
            [buttons addObject:button];
            [self addSubview:button];
        }
        _buttons=buttons.copy;
        _dots=dots.copy;
        _weekdays = weekdays.copy;
        _numbers = numbers.copy;
        _todayRGB=CSCalendarTodayRGB(NSUserDefaults.standardUserDefaults);
        _numbers.firstObject.clipsToBounds = YES;
        for (NSNotificationName name in @[NSCalendarDayChangedNotification, NSSystemTimeZoneDidChangeNotification,
                                          UIApplicationSignificantTimeChangeNotification, UIApplicationDidBecomeActiveNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshDates:) name:name object:nil];
        }
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshMarkers:)
            name:CSCalendarMemosDidChangeNotification object:nil];
        for (NSString *name in @[@"CSBackupAccountChanged", @"CSCalendarFortnightChanged", CSWeatherAccessChanged,
                                 @"com.wechat.tweak.settings_changed"])
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refreshCalendar:) name:name object:nil];
        [self refreshDates:nil];
    }
    return self;
}

- (void)selectDay:(CSCalendarDayButton *)button {
    if (self.onSelectDate && button.dateKey.length) self.onSelectDate(button.dateKey);
}

- (void)setOnSelectDate:(void (^)(NSString *))onSelectDate {
    BOOL changed=(!_onSelectDate != !onSelectDate);
    _onSelectDate=[onSelectDate copy];
    if (changed) [self refreshCalendar:nil];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self refreshDates:nil];
    else ++self.markerGeneration;
}

- (void)refreshCalendar:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshCalendar:notification]; });
        return;
    }
    NSUInteger generation=++self.markerGeneration;
    NSUInteger epoch=CSBackupAccountEpoch();
    BOOL ready=self.onSelectDate && CSBackupIsReady() && !CSBackupAccountIsSuspended();
    BOOL readable=ready && CSWeatherAccess.showCalendarEvents && CSWeatherAccess.canReadEvents;
    NSArray *scope=@[@(epoch),@(ready),@(readable),@(self.onSelectDate!=nil),self.buttons.firstObject.dateKey ?: @"",self.gridTimeZone ?: @""];
    if (![self.markerScope isEqual:scope]) {
        self.markerScope=scope;
        self.eventDays=nil;
        self.festivalDays=nil;
        [self refreshMarkers:nil];
    }
    if (!ready || !self.window) return;
    __weak typeof(self) weakSelf=self;
    [CSWeatherAccess loadCalendarFrom:NSDate.date days:14 completion:^(NSDictionary *entries) {
        CSCalendarFortnightView *view=weakSelf;
        if (!view || view.markerGeneration!=generation || epoch!=CSBackupAccountEpoch() || CSBackupAccountIsSuspended()) return;
        if (readable!=(CSWeatherAccess.showCalendarEvents && CSWeatherAccess.canReadEvents)) {
            [view refreshCalendar:nil];
            return;
        }
        NSMutableSet *events=[NSMutableSet set], *festivals=[NSMutableSet set];
        for (NSString *day in entries) {
            for (NSDictionary *entry in entries[day]) {
                if ([entry[@"holiday"] boolValue]) [festivals addObject:day];
                else [events addObject:day];
            }
        }
        if ([view.eventDays isEqual:events] && [view.festivalDays isEqual:festivals]) return;
        view.eventDays=events;
        view.festivalDays=festivals;
        [view refreshMarkers:nil];
    }];
}

- (void)refreshMarkers:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshMarkers:nil]; });
        return;
    }
    // The settings preview never reads memo contents or the real set of dates.
    CSCalendarMemoStore *store=self.onSelectDate && CSBackupIsReady() && !CSBackupAccountIsSuspended() ? [CSCalendarMemoStore currentStore] : nil;
    for (NSUInteger i=0; i<self.buttons.count; i++) {
        CSCalendarDayButton *button=self.buttons[i];
        NSInteger state=self.onSelectDate ? [store markerForDate:button.dateKey] : (i==2 ? 1 : i==9 ? 2 : 0);
        BOOL event=self.onSelectDate ? [self.eventDays containsObject:button.dateKey] : (i==2 || i==5);
        BOOL holiday=self.onSelectDate ? [self.festivalDays containsObject:button.dateKey] : i==11;
        NSArray<UIView *> *markers=self.dots[i];
        markers[0].hidden=state==0;
        markers[0].backgroundColor=state==1 ? UIColor.systemGreenColor : UIColor.systemGrayColor;
        markers[1].hidden=!event;
        markers[1].backgroundColor=UIColor.systemBlueColor;
        markers[2].hidden=!holiday;
        markers[2].backgroundColor=UIColor.systemOrangeColor;
        NSMutableArray *labels=[NSMutableArray array];
        if (state) [labels addObject:state==1 ? @"有未完成备忘录" : @"备忘录已完成"];
        if (event) [labels addObject:@"有系统日程"];
        if (holiday) [labels addObject:@"节日"];
        button.accessibilityValue=[labels componentsJoinedByString:@"，"];
        button.accessibilityHint=@"轻点查看日程和备忘录";
    }
    [self setNeedsLayout];
}

- (void)applyTodayColor {
    NSInteger rgb=self.todayRGB;
    self.numbers.firstObject.backgroundColor=CSCalendarColor(rgb);
    CGFloat brightness=(299*((rgb>>16)&255)+587*((rgb>>8)&255)+114*(rgb&255))/1000.0;
    self.numbers.firstObject.textColor=brightness>=145 ? UIColor.blackColor : UIColor.whiteColor;
}

- (void)refreshDates:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf refreshDates:nil]; });
        return;
    }
    NSDate *today = NSDate.date;
    NSTimeZone *zone = NSTimeZone.localTimeZone;
    if ([self.gridTimeZone isEqual:zone.name] && [self.buttons.firstObject.dateKey isEqual:CSCalendarMemoDateKey(today)]) {
        [self refreshCalendar:nil];
        return;
    }
    self.gridTimeZone=zone.name;
    NSArray<NSDateComponents *> *days = CSCalendarImageDates(today, zone);
    NSArray *names = @[@"日", @"一", @"二", @"三", @"四", @"五", @"六"];
    self.period.text = CSCalendarImagePeriodTitle(days);
    self.today.text = CSCalendarImageLunarTitle(today, zone);
    UIColor *green = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ?
            [UIColor colorWithRed:0.24 green:0.84 blue:0.56 alpha:1] : [UIColor colorWithRed:0.04 green:0.54 blue:0.34 alpha:1];
    }];
    for (NSUInteger i = 0; i < days.count; i++) {
        NSDateComponents *date = days[i];
        NSString *weekday = names[date.weekday - 1];
        BOOL weekend = date.weekday == 1 || date.weekday == 7;
        if (i < 7) {
            self.weekdays[i].text = weekday;
            self.weekdays[i].textColor = weekend ? green : UIColor.secondaryLabelColor;
        }
        BOOL newMonth = i > 0 && date.day == 1;
        UILabel *label = self.numbers[i];
        label.font = [UIFont monospacedDigitSystemFontOfSize:newMonth ? 12 : 15.5 weight:i ? UIFontWeightMedium : UIFontWeightSemibold];
        label.text = newMonth ? [NSString stringWithFormat:@"%ld月1日", (long)date.month] : @(date.day).stringValue;
        label.textColor = weekend || newMonth ? green : UIColor.labelColor;
        self.buttons[i].dateKey=[NSString stringWithFormat:@"%04ld-%02ld-%02ld",(long)date.year,(long)date.month,(long)date.day];
        self.buttons[i].accessibilityLabel = [NSString stringWithFormat:@"%@%ld年%ld月%ld日，星期%@", i ? @"" : @"今天，",
                                    (long)date.year, (long)date.month, (long)date.day, weekday];
    }
    [self applyTodayColor];
    [self refreshCalendar:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat available = MAX(0, width - 40);
    self.period.frame = CGRectMake(20, 10, available * 0.58, 22);
    self.today.frame = CGRectMake(20 + available * 0.58, 10, available * 0.42, 22);
    CGFloat column = MAX(0, width - 24) / 7;
    CGFloat diameter = MIN(column, 28);
    for (NSUInteger i=0; i<14; i++) {
        CGFloat x=12+column*(i%7), y=54+44*(i/7);
        if (i<7) self.weekdays[i].frame=CGRectMake(x,35,column,19);
        self.numbers[i].frame=i ? CGRectMake(x,y+3,column,28) :
            CGRectMake(x+(column-diameter)/2,y+17-diameter/2,diameter,diameter);
        NSUInteger visible=0;
        for (UIView *dot in self.dots[i]) if (!dot.hidden) visible++;
        CGFloat origin=x+column/2-(7.0*visible-3)/2;
        for (UIView *dot in self.dots[i]) if (!dot.hidden) {
            dot.frame=CGRectMake(origin,y+34,4,4);
            origin+=7;
        }
        self.buttons[i].frame=CGRectMake(x,y,column,44);
    }
    self.numbers.firstObject.layer.cornerRadius = diameter / 2;
}
@end

@interface CSCalendarImageView ()
@property(nonatomic, strong) UIImageView *banner;
@property(nonatomic, strong) CSTimeMachineView *machine;
@property(nonatomic, strong) NSCache<NSString *,UIImage *> *bannerCache;
@property(nonatomic) BOOL awaitingBanner, bannerFailed;
@property(nonatomic, strong) CSCalendarFortnightView *calendar;
@property(nonatomic, strong) CSWeatherHomeView *weather;
@property(nonatomic, copy) NSString *requestedPath;
@property(nonatomic) NSUInteger imageGeneration;
@end

@implementation CSCalendarImageView
- (void)setOnSelectDate:(void (^)(NSString *))onSelectDate {
    _onSelectDate=[onSelectDate copy];
    self.calendar.onSelectDate=_onSelectDate;
    [self.calendar refreshMarkers:nil];
    [self.weather reloadForPreview:!_onSelectDate];
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.clipsToBounds = YES;
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        _banner = [UIImageView new];
        _banner.contentMode = UIViewContentModeScaleAspectFill;
        _banner.clipsToBounds = YES;
        [self addSubview:_banner];
        _bannerCache = [NSCache new];
        _bannerCache.countLimit = 6;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(retryFailedBanner:)
            name:UIApplicationDidBecomeActiveNotification object:nil];
    }
    return self;
}

- (void)setPreferences:(NSUserDefaults *)preferences {
    if (_preferences == preferences) return;
    _preferences = preferences;
    [self.weather removeFromSuperview];
    self.weather = nil;
    // The next reload rebinds the active time machine, even across group changes.
    [self.calendar removeFromSuperview];
    self.calendar = nil;
    [self setNeedsLayout];
}

- (void)reloadPreferences {
    NSUserDefaults *defaults = self.preferences ?: NSUserDefaults.standardUserDefaults;
    BOOL showMachine = [defaults boolForKey:CSTimeMachineEnabledKey];
    if (showMachine && !self.machine) {
        self.machine = [[CSTimeMachineView alloc] initWithPreferences:defaults preview:!self.onSelectDate];
        self.machine.onImageRead = self.onImageRead;
        [self addSubview:self.machine];
        [self setNeedsLayout];
    } else if (showMachine) {
        [self.machine reloadWithPreferences:defaults];
    } else if (self.machine) {
        [self.machine removeFromSuperview];
        self.machine = nil;
        [self setNeedsLayout];
    }
    CSListCornerSnapshot *style = CSListCornerConfiguration.sharedConfiguration.snapshot;
    CGFloat radius = style.enabled ? style.radius : 12;
    if (self.layer.cornerRadius != radius) self.layer.cornerRadius = radius;
    BOOL showCalendar = CSCalendarIsVisible(defaults);
    BOOL showWeather = !showMachine && [defaults boolForKey:CSWeatherEnabledKey];
    CGFloat oldHeight = self.weather.cardHeight;
    if (showWeather) {
        if (!self.weather) {
            self.weather=[CSWeatherHomeView new];
            [self addSubview:self.weather];
        }
        self.weather.preferences = defaults;
        [self.weather reloadForPreview:!self.onSelectDate];
    } else if (self.weather) {
        [self.weather removeFromSuperview];
        self.weather=nil;
    }
    if (oldHeight!=self.weather.cardHeight) [self setNeedsLayout];
    if (showCalendar && !self.calendar) {
        self.calendar = [CSCalendarFortnightView new];
        self.calendar.onSelectDate=self.onSelectDate;
        if (self.onSelectDate) [self.calendar refreshMarkers:nil];
        [self addSubview:self.calendar];
        [self setNeedsLayout];
    } else if (!showCalendar && self.calendar) {
        [self.calendar removeFromSuperview];
        self.calendar = nil;
        [self setNeedsLayout];
    }
    if (self.calendar && self.calendar.todayRGB!=CSCalendarTodayRGB(defaults)) {
        self.calendar.todayRGB=CSCalendarTodayRGB(defaults);
        [self.calendar applyTodayColor];
    }
    NSString *path = !showMachine && [defaults boolForKey:CSCalendarImageEnabledKey] ? [defaults stringForKey:CSCalendarImagePathKey] : nil;
    if (!path.length) path = nil;
    if (self.requestedPath == path || [self.requestedPath isEqualToString:path]) return;
    self.requestedPath = path;
    self.imageGeneration++;
    self.bannerFailed = NO;
    UIImage *cached = path ? [self.bannerCache objectForKey:path] : nil;
    self.awaitingBanner = path && !cached;
    self.banner.image = cached;
    if (cached) [self fadeInBanner];
    [self setNeedsLayout];
    if (self.awaitingBanner) [self loadBannerAtPath:path generation:self.imageGeneration];
}

- (void)fadeInBanner {
    if (UIAccessibilityIsReduceMotionEnabled() || !self.window) return;
    self.banner.alpha = 0;
    [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
        animations:^{ self.banner.alpha = 1; } completion:nil];
}

- (void)retryFailedBanner:(NSNotification *)note {
    // A banner-only card is detached at zero height. Keep it collapsed until a
    // retry succeeds, then ask the owner to reattach it.
    if (!self.bannerFailed || !self.requestedPath.length) return;
    self.bannerFailed = NO;
    [self loadBannerAtPath:self.requestedPath generation:self.imageGeneration];
}

- (void)loadBannerAtPath:(NSString *)path generation:(NSUInteger)generation {
    __weak typeof(self) weakSelf = self;
    CSManagedImageLoad(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^BOOL{
        CSCalendarImageView *view = weakSelf;
        if (!view || generation != view.imageGeneration) return NO;
        NSUserDefaults *defaults = view.preferences ?: NSUserDefaults.standardUserDefaults;
        return ![defaults boolForKey:CSTimeMachineEnabledKey] && [defaults boolForKey:CSCalendarImageEnabledKey] &&
            [[defaults stringForKey:CSCalendarImagePathKey] isEqual:path];
    }, ^UIImage *{
        NSData *data = [CSCalendarImageStore imageDataAtPath:path];
        UIImage *source = data.length ? [UIImage imageWithData:data] : nil;
        return [source imageByPreparingThumbnailOfSize:CGSizeMake(1536, 1536)];
    }, ^(UIImage *image) {
        CSCalendarImageView *view = weakSelf;
        BOOL heightChanged = view.awaitingBanner != (image != nil);
        view.awaitingBanner = NO;
        view.bannerFailed = !image;
        view.banner.image = image;
        if (image) {
            [view.bannerCache setObject:image forKey:path];
            [view fadeInBanner];
        }
        [view setNeedsLayout];
        if (view.onImageRead) view.onImageRead(path, image != nil);
        if (heightChanged && view.onHeightChanged) view.onHeightChanged();
    });
}

- (CGFloat)bannerHeightForWidth:(CGFloat)width {
    return self.banner.image || self.awaitingBanner ? round(width * 86 / 360) : 0;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    if (!isfinite(width) || width <= 0) return 0;
    if (self.machine) return [self.machine heightForWidth:width];
    return [self bannerHeightForWidth:width] + (self.calendar ? CSCalendarGridHeight : self.weather.cardHeight);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat bannerHeight = [self bannerHeightForWidth:width];
    self.machine.frame = self.bounds;
    self.banner.frame = CGRectMake(0, 0, width, bannerHeight);
    self.calendar.frame = CGRectMake(0, bannerHeight, width, CSCalendarGridHeight);
    self.weather.frame = CGRectMake(0, bannerHeight, width, self.weather.cardHeight);
}
@end
