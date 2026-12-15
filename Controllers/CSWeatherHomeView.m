#import "CSWeatherHomeView.h"
#import "CSWeatherAccess.h"
#import "CSWeatherAgenda.h"
#import "CSWeatherConditions.h"
#import "CSCalendarProfile.h"
#import "CSCalendarImagePreferences.h"
#import "CSWeatherAgendaCache.h"
#import "CSBackupBootstrap.h"

/// Only used in the non-interactive settings preview. No real data or permissions here.
static NSDictionary *WeatherExample(NSInteger source, NSUInteger count) {
    NSDate *now=NSDate.date;
    NSArray *items=source ?
        @[@{@"title":@"项目周会",@"time":@"明天 10:00 – 11:00",@"short":@"明天 10:00"},
          @{@"title":@"团队午餐",@"time":@"后天 12:00 – 13:00",@"short":@"后天 12:00"},
          @{@"title":@"周末出游",@"time":@"还有 5 天",@"short":@"5 天后"}] :
        @[@{@"title":@"整理会议纪要",@"time":@"今天 16:00",@"short":@"今天 16:00"},
          @{@"title":@"取快递",@"time":@"明天 12:00",@"short":@"明天 12:00"},
          @{@"title":@"预订车票",@"time":@"后天 10:00",@"short":@"后天 10:00"}];
    if (source==2) items=@[@{@"title":@"整理会议纪要",@"time":@"今天 16:00",@"short":@"今天 16:00"},
                           @{@"title":@"项目周会",@"time":@"明天 10:00 – 11:00",@"short":@"明天 10:00",@"system":@YES},
                           @{@"title":@"周末出游",@"time":@"还有 5 天",@"short":@"5 天后"}];
    NSMutableArray *hours=[NSMutableArray array], *days=[NSMutableArray array];
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSInteger hour=[calendar component:NSCalendarUnitHour fromDate:now];
    NSInteger weekday=[calendar component:NSCalendarUnitWeekday fromDate:now];
    for (NSInteger i=0;i<6;i++) {
        NSString *time=i ? [NSString stringWithFormat:@"%ld时",(long)((hour+2*i)%24)] : @"现在";
        [hours addObject:@{@"time":time,@"symbol":i ? @"cloud.fill":@"cloud.rain.fill",@"temp":@[@12,@11,@10,@10,@10,@9][i]}];
    }
    for (NSInteger i=0;i<3;i++) {
        [days addObject:@{@"day":@[@"周日",@"周一",@"周二",@"周三",@"周四",@"周五",@"周六"][(weekday+i)%7],
                          @"low":@(7-i),@"high":@(10-i),@"condition":@"小雨",@"symbol":@"cloud.rain.fill"}];
    }
    return @{@"temp":@12,@"low":@10,@"high":@12,@"symbol":@"cloud.rain.fill",@"condition":@"小雨",
             @"air":@"优 14",@"place":@"临平区",@"summary":@"约 1 小时 30 分钟后雨停",
             @"items":[items subarrayWithRange:NSMakeRange(0,MIN(count,items.count))],@"hours":hours,@"days":days};
}

@interface CSWeatherHomeView ()
@property(nonatomic) BOOL preview,air,remind,needsSnapshot;
@property(nonatomic) NSUInteger boundEpoch;
@property(nonatomic) NSInteger style,agendaSource;
@property(nonatomic) NSUInteger count,detailCount;
@property(nonatomic,copy) NSString *city;
@property(nonatomic,strong) CSWeatherConditions *conditions;
@property(nonatomic,strong) CSWeatherAgendaCache *agenda;
@property(nonatomic,strong) NSTimer *timer;
@end

@implementation CSWeatherHomeView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        _preview=YES;
        UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(showWeather)];
        [self addGestureRecognizer:tap];
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        [center addObserver:self selector:@selector(conditionsChanged:) name:CSWeatherConditionsChanged object:nil];
        for (NSString *name in @[UIApplicationDidBecomeActiveNotification,UIApplicationDidEnterBackgroundNotification,
                                 NSCalendarDayChangedNotification,UIApplicationSignificantTimeChangeNotification,
                                 NSSystemTimeZoneDidChangeNotification,CSWeatherAccessChanged,
                                 CSWeatherAgendaCacheChanged,@"CSBackupAccountChanged"]) {
            [center addObserver:self selector:@selector(changed:) name:name object:nil];
        }
    }
    return self;
}
- (void)dealloc {
    [_timer invalidate];
}
- (CGFloat)cardHeight { return [CSWeatherCardView heightForStyle:self.style]; }
- (void)detailsVisibilityChanged { [self updateActivity]; }
- (BOOL)live {
    return !self.preview && (self.window || self.showingDetails) && UIApplication.sharedApplication.applicationState==UIApplicationStateActive &&
        CSBackupIsReady() && !CSBackupAccountIsSuspended() && [(self.preferences ?: NSUserDefaults.standardUserDefaults) boolForKey:CSWeatherEnabledKey];
}
- (void)showWeather {
    if (!self.live) return;
    UIResponder *owner=self;
    while (owner && ![owner isKindOfClass:UIViewController.class]) owner=owner.nextResponder;
    if (owner) [self presentDetailsFrom:(UIViewController *)owner];
}
- (BOOL)accessibilityActivate { [self showWeather]; return !self.preview; }
- (void)publish {
    NSMutableDictionary *s=[NSMutableDictionary dictionary];
    if (self.preview) {
        [s addEntriesFromDictionary:WeatherExample(self.agendaSource,self.count)];
    } else {
        if (self.conditions.forecast) [s addEntriesFromDictionary:self.conditions.forecast];
        s[@"place"]=self.conditions.place ?: (self.city.length ? self.city : @"当前位置");
        s[@"status"]=self.conditions.status;
        NSArray *items=[self.agenda itemsWithLimit:self.detailCount];
        [s addEntriesFromDictionary:CSWeatherAgendaSnapshot(items,self.count)];
        s[@"empty"]=self.agenda.empty ?: (items ? nil : @"正在读取事项…");
        if (self.conditions.updated) s[@"updated"]=CSWeatherClock(self.conditions.updated);
    }
    s[@"style"]=@(self.style);
    s[@"source"]=CSWeatherSourceNames()[self.agendaSource];
    if (self.agendaSource==2 && !self.preview && !CSWeatherAccess.canReadEvents) s[@"source"]=@"备忘录 · 日历未授权";
    s[@"showAir"]=@(self.air);
    s[@"remind"]=@(self.remind);
    [self applySnapshot:s];
}
- (void)conditionsChanged:(NSNotification *)note {
    if (note.object!=self.conditions) return;
    self.needsSnapshot=YES;
    if (self.live) [self refreshIfNeeded];
}
- (void)reloadForPreview:(BOOL)preview {
    NSUserDefaults *d=self.preferences ?: NSUserDefaults.standardUserDefaults;
    NSInteger style=CSWeatherStyle(d);
    NSUInteger count=CSWeatherCount(d),detailCount=CSWeatherDetailCount(d);
    NSInteger source=CSWeatherSource(d);
    BOOL air=CSWeatherShowAir(d),remind=CSWeatherRemind(d);
    NSString *city=CSWeatherCity(d);
    BOOL locationChanged=![city isEqual:self.city];
    BOOL weatherChanged=locationChanged || preview!=self.preview || air!=self.air;
    BOOL agendaChanged=source!=self.agendaSource || detailCount!=self.detailCount || preview!=self.preview;
    if (!weatherChanged && !agendaChanged && count==self.count && style==self.style && remind==self.remind) return;
    self.style=style;
    self.preview=preview;
    self.userInteractionEnabled=!preview;
    self.count=count;
    self.detailCount=detailCount;
    self.air=air;
    self.remind=remind;
    self.agendaSource=source;
    self.city=city;
    self.needsSnapshot=YES;
    if (weatherChanged) self.conditions=nil;
    if (agendaChanged) self.agenda=nil;
    // Bind shared data before publishing the first live snapshot on a group switch.
    if (preview) [self publish];
    [self updateActivity];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !self.preview) [self reloadForPreview:NO];
    [self updateActivity];
}
- (void)updateActivity {
    if (!self.live) {
        [self.timer invalidate];
        self.timer=nil;
        return;
    }
    if (!self.timer) {
        __weak typeof(self) weakSelf=self;
        self.timer=[NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer){
            [weakSelf refreshIfNeeded];
        }];
        self.timer.tolerance=6;
    }
    [self refreshIfNeeded];
}
- (void)changed:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self changed:note]; });
        return;
    }
    if (self.preview) return;
    NSString *name=note.name;
    if ([name isEqual:CSWeatherAgendaCacheChanged] && note.object!=self.agenda) return;
    if ([name isEqual:@"CSBackupAccountChanged"] && self.boundEpoch!=CSBackupAccountEpoch()) {
        self.conditions=nil;
        self.agenda=nil;
        self.needsSnapshot=YES;
        [self publish];
    } else if ([name isEqual:CSWeatherAgendaCacheChanged]) self.needsSnapshot=YES;
    [self updateActivity];
}
- (void)refreshIfNeeded {
    if (!self.live) return;
    NSString *account=[self.preferences isKindOfClass:CSCalendarProfile.class] ? ((CSCalendarProfile *)self.preferences).account : nil;
    CSWeatherAgendaCache *agenda=[CSWeatherAgendaCache agendaForAccount:account source:self.agendaSource];
    CSWeatherConditions *conditions=agenda ? [CSWeatherConditions conditionsForAccount:account city:self.city
                                                                                   air:self.air reusing:self.conditions] : nil;
    // Foregrounding must recheck identity, permissions and expiry, but doesn't
    // itself change what an already populated card or its detail page displays.
    if (self.needsSnapshot || agenda!=self.agenda || conditions!=self.conditions) {
        self.needsSnapshot=NO;
        self.boundEpoch=CSBackupAccountEpoch();
        self.agenda=agenda;
        self.conditions=conditions;
        [self publish];
    }
    [conditions refreshIfNeeded];
}
@end
