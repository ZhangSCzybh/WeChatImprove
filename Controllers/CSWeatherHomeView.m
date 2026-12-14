#import "CSWeatherHomeView.h"
#import "CSWeatherAccess.h"
#import "CSWeatherAgenda.h"
#import "CSWeatherForecast.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarMemoStore.h"
#import "CSBackupBootstrap.h"
#import <CoreLocation/CoreLocation.h>
#import <EventKit/EventKit.h>

/// Only used in the non-interactive settings preview. No real data or permissions here.
static NSDictionary *WeatherExample(BOOL events, NSUInteger count) {
    NSDate *now=NSDate.date;
    NSArray *items=events ?
        @[@{@"title":@"项目周会",@"time":@"明天 10:00 – 11:00",@"short":@"明天 10:00"},
          @{@"title":@"团队午餐",@"time":@"后天 12:00 – 13:00",@"short":@"后天 12:00"},
          @{@"title":@"周末出游",@"time":@"还有 5 天",@"short":@"5 天后"}] :
        CSWeatherMemoItems(@[@{@"date":CSCalendarMemoDateKey(now),@"content":@"整理会议纪要"}],now,count);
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

@interface CSWeatherHomeView () <CLLocationManagerDelegate>
@property(nonatomic) BOOL preview,events,air,remind;
@property(nonatomic) NSInteger style;
@property(nonatomic) NSUInteger count,weatherID,agendaID;
@property(nonatomic,copy) NSString *city,*place,*status,*empty;
@property(nonatomic,copy) NSDictionary *forecast;
@property(nonatomic,copy) NSArray *items;
@property(nonatomic,strong) NSDate *updated,*nextWeather,*nextAgenda;
@property(nonatomic,strong) CLLocationManager *locator;
@property(nonatomic) CLAuthorizationStatus locationAuthorization;
@property(nonatomic,strong) CLGeocoder *geocoder;
@property(nonatomic,strong) CLLocation *cityLocation;
@property(nonatomic,strong) NSTimer *timer;
@end

@implementation CSWeatherHomeView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        _preview=YES;
        UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(showWeather)];
        [self addGestureRecognizer:tap];
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSString *name in @[UIApplicationDidBecomeActiveNotification,UIApplicationDidEnterBackgroundNotification,
                                 NSCalendarDayChangedNotification,UIApplicationSignificantTimeChangeNotification,
                                 NSSystemTimeZoneDidChangeNotification,CSWeatherAccessChanged,CSCalendarMemosDidChangeNotification,
                                 EKEventStoreChangedNotification,@"CSBackupAccountChanged"]) {
            [center addObserver:self selector:@selector(changed:) name:name object:nil];
        }
    }
    return self;
}
- (void)dealloc {
    [_timer invalidate];
    [_geocoder cancelGeocode];
    _locator.delegate=nil;
}
- (CGFloat)cardHeight { return [CSWeatherCardView heightForStyle:self.style]; }
- (void)detailsVisibilityChanged { [self updateActivity]; }
- (BOOL)live {
    return !self.preview && (self.window || self.showingDetails) && UIApplication.sharedApplication.applicationState==UIApplicationStateActive &&
        CSBackupIsReady() && !CSBackupAccountIsSuspended() && [NSUserDefaults.standardUserDefaults boolForKey:CSWeatherEnabledKey];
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
        [s addEntriesFromDictionary:WeatherExample(self.events,self.count)];
    } else {
        if (self.forecast) [s addEntriesFromDictionary:self.forecast];
        s[@"place"]=self.place ?: (self.city.length ? self.city : @"当前位置");
        s[@"status"]=self.status;
        s[@"items"]=self.items ?: @[];
        s[@"empty"]=self.empty;
        if (self.updated) s[@"updated"]=CSWeatherClock(self.updated);
    }
    s[@"style"]=@(self.style);
    s[@"source"]=self.events ? @"系统日历" : @"备忘录与节假日";
    s[@"showAir"]=@(self.air);
    s[@"remind"]=@(self.remind);
    [self applySnapshot:s];
}
- (void)resetWeather {
    self.weatherID++;
    self.locator.delegate=nil;
    self.locator=nil;
    [self.geocoder cancelGeocode];
    self.geocoder=nil;
    self.nextWeather=nil;
    self.forecast=nil;
    self.place=nil;
    self.updated=nil;
    self.status=nil;
}
- (void)reloadForPreview:(BOOL)preview {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    NSInteger style=CSWeatherStyle(d);
    NSUInteger count=CSWeatherCount(d);
    BOOL events=CSWeatherUsesEvents(d),air=CSWeatherShowAir(d),remind=CSWeatherRemind(d);
    NSString *city=CSWeatherCity(d);
    BOOL locationChanged=![city isEqual:self.city];
    BOOL weatherChanged=locationChanged || preview!=self.preview || air!=self.air;
    BOOL agendaChanged=count!=self.count || events!=self.events || preview!=self.preview;
    if (!weatherChanged && !agendaChanged && style==self.style && remind==self.remind) return;
    self.style=style;
    self.preview=preview;
    self.userInteractionEnabled=!preview;
    self.count=count;
    self.air=air;
    self.remind=remind;
    self.events=events;
    self.city=city;
    if (locationChanged) self.cityLocation=nil;
    if (weatherChanged) [self resetWeather];
    if (agendaChanged) {
        self.agendaID++;
        self.items=nil;
        self.empty=nil;
        self.nextAgenda=nil;
    }
    [self publish];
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
    if ([name isEqual:UIApplicationDidBecomeActiveNotification] && !self.city.length &&
        self.locationAuthorization!=[CLLocationManager new].authorizationStatus) [self resetWeather];
    if ([name isEqual:@"CSBackupAccountChanged"]) {
        self.items=nil;
        self.empty=nil;
        self.agendaID++;
        [self publish];
    } else if ([name isEqual:CSWeatherAccessChanged] || [name isEqual:NSCalendarDayChangedNotification] ||
               [name isEqual:NSSystemTimeZoneDidChangeNotification] || [name isEqual:UIApplicationSignificantTimeChangeNotification]) {
        [self resetWeather];
        [self setNeedsDisplay];
    } else if ([name isEqual:EKEventStoreChangedNotification] && !self.events) return;
    else if ([name isEqual:CSCalendarMemosDidChangeNotification] && self.events) return;
    self.nextAgenda=nil;
    [self updateActivity];
}
- (void)refreshIfNeeded {
    if (!self.live) return;
    if (self.nextAgenda.timeIntervalSinceNow<=0) [self refreshAgenda];
    if (self.nextWeather.timeIntervalSinceNow<=0) [self refreshWeather];
}
- (void)refreshAgenda {
    NSUInteger request=++self.agendaID, epoch=CSBackupAccountEpoch(), limit=self.count;
    NSDate *now=NSDate.date;
    self.empty=nil;
    if (!self.events) {
        // Memo edits and midnight each invalidate this list independently of the weather.
        self.nextAgenda=NSDate.distantFuture;
        CSCalendarMemoStore *store=[CSCalendarMemoStore currentStore];
        self.items=CSWeatherMemoItems([store memosForDate:nil],now,limit);
        if (!store) { self.empty=@"备忘录暂不可用"; self.nextAgenda=[NSDate dateWithTimeIntervalSinceNow:60]; }
        [self publish];
        return;
    }
    self.nextAgenda=[NSDate dateWithTimeIntervalSinceNow:900];
    if (!CSWeatherAccess.canReadEvents) {
        self.items=nil;
        self.empty=@"未获得日历读取权限";
        [self publish];
        return;
    }
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        @autoreleasepool {
            EKEventStore *store=[EKEventStore new];
            NSCalendar *cal=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
            NSDate *end=[cal dateByAddingUnit:NSCalendarUnitDay value:360 toDate:now options:0];
            NSPredicate *predicate=[store predicateForEventsWithStartDate:now endDate:end calendars:nil];
            NSMutableArray *entries=[NSMutableArray array];
            NSDate *nextCheck=[now dateByAddingTimeInterval:900];
            for (EKEvent *event in [store eventsMatchingPredicate:predicate]) {
                if (event.status==EKEventStatusCanceled || !event.startDate || !event.endDate ||
                    [event.endDate compare:now]!=NSOrderedDescending || [event.title hasPrefix:@"Canceled:"]) continue;
                nextCheck=[nextCheck earlierDate:event.endDate];
                [entries addObject:@{@"start":event.startDate,@"end":event.endDate,@"allDay":@(event.allDay),
                                     @"title":event.title ?: @""}];
            }
            NSArray *items=CSWeatherEventItems(entries,now,limit);
            dispatch_async(dispatch_get_main_queue(), ^{
                CSWeatherHomeView *view=weakSelf;
                if (!view || view.agendaID!=request || epoch!=CSBackupAccountEpoch() || !CSWeatherAccess.canReadEvents) return;
                view.nextAgenda=nextCheck;
                view.items=items;
                [view publish];
            });
        }
    });
}

- (void)failed:(NSString *)message {
    // Never attach yesterday's forecast to the new day or leave a stale warning active.
    if (self.updated && (self.updated.timeIntervalSinceNow < -3600 ||
        ![NSCalendar.currentCalendar isDateInToday:self.updated])) {
        self.forecast=nil;
        self.updated=nil;
    }
    self.status=self.forecast ? @"更新失败，显示上次天气" : message;
    self.nextWeather=[NSDate dateWithTimeIntervalSinceNow:120];
    [self publish];
}
- (void)fetchForLocation:(CLLocation *)location {
    CLLocationCoordinate2D coord=location.coordinate;
    NSUInteger request=self.weatherID;
    if (!self.live || !location || !CLLocationCoordinate2DIsValid(coord)) {
        self.nextWeather=nil;
        return;
    }
    // Do not access the keychain or perform network work from table layout.
    __weak typeof(self) weakSelf=self;
    BOOL air=self.air;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSString *token=CSWeatherAccess.token;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.weatherID!=request) return;
            if (!weakSelf.live) { weakSelf.nextWeather=nil; return; }
            [CSWeatherForecast fetchLatitude:coord.latitude longitude:coord.longitude token:token includeAir:air
                                  completion:^(NSDictionary *data) {
                CSWeatherHomeView *view=weakSelf;
                if (!view || view.weatherID!=request) return;
                if (!data) {
                    [view failed:token.length ? @"天气获取失败，请检查网络或彩云密钥" : @"天气获取失败，稍后自动重试"];
                    return;
                }
                view.forecast=data;
                view.updated=NSDate.date;
                view.nextWeather=[NSDate dateWithTimeIntervalSinceNow:900];
                view.status=nil;
                [view publish];
            }];
        });
    });
}
- (void)refreshWeather {
    NSUInteger request=++self.weatherID;
    // Bounded retry even if a platform service never delivers its callback.
    self.nextWeather=[NSDate dateWithTimeIntervalSinceNow:90];
    if (!self.forecast) {
        self.status=@"正在更新天气…";
        [self publish];
    }
    [self.geocoder cancelGeocode];
    self.geocoder=[CLGeocoder new];
    if (self.city.length) {
        if (self.cityLocation) { [self fetchForLocation:self.cityLocation]; return; }
        __weak typeof(self) weakSelf=self;
        [self.geocoder geocodeAddressString:self.city completionHandler:^(NSArray<CLPlacemark *> *results, NSError *error) {
            CSWeatherHomeView *view=weakSelf;
            if (!view || view.weatherID!=request) return;
            CLLocation *location=results.firstObject.location;
            if (!location) { [view failed:@"无法查询城市，请检查城市名和网络"]; return; }
            view.cityLocation=location;
            [view fetchForLocation:location];
        }];
        return;
    }
    self.locator.delegate=nil;
    self.locator=[CLLocationManager new];
    CLAuthorizationStatus auth=self.locator.authorizationStatus;
    self.locationAuthorization=auth;
    self.locator.delegate=self;
    if (auth!=kCLAuthorizationStatusAuthorizedWhenInUse && auth!=kCLAuthorizationStatusAuthorizedAlways) {
        self.updated=nil;
        self.forecast=nil;
        self.place=nil;
        [self failed:@"请手动填写城市或允许微信定位"];
        self.nextWeather=NSDate.distantFuture;
        return;
    }
    self.locator.desiredAccuracy=kCLLocationAccuracyKilometer;
    [self.locator requestLocation];
}
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    if (manager!=self.locator || manager.authorizationStatus==self.locationAuthorization) return;
    [self resetWeather];
    [self updateActivity];
}
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    if (manager!=self.locator) return;
    manager.delegate=nil;
    self.locator=nil;
    CLLocation *location=locations.lastObject;
    if (!location || location.horizontalAccuracy<0 || location.timestamp.timeIntervalSinceNow < -900) {
        [self failed:@"无法定位，请手动填写城市"];
        return;
    }
    if (!self.live) { self.nextWeather=nil; return; }
    NSUInteger request=self.weatherID;
    __weak typeof(self) weakSelf=self;
    [self.geocoder reverseGeocodeLocation:location preferredLocale:[NSLocale localeWithLocaleIdentifier:@"zh_CN"]
        completionHandler:^(NSArray<CLPlacemark *> *results, NSError *error) {
            if (weakSelf.weatherID!=request) return;
            CLPlacemark *place=results.firstObject;
            weakSelf.place=place.subLocality ?: place.locality ?: place.administrativeArea;
            [weakSelf publish];
        }];
    [self fetchForLocation:location];
}
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if (manager!=self.locator) return;
    manager.delegate=nil;
    self.locator=nil;
    [self failed:@"无法定位，请手动填写城市"];
}
@end
