#import "CSWeatherConditions.h"
#import "CSWeatherAccess.h"
#import "CSWeatherForecast.h"
#import "CSBackupBootstrap.h"
#import <CoreLocation/CoreLocation.h>

NSNotificationName const CSWeatherConditionsChanged=@"CSWeatherConditionsChanged";

@interface CSWeatherConditions () <CLLocationManagerDelegate>
@property(nonatomic) BOOL air;
@property(nonatomic) NSUInteger weatherID,epoch,revision;
@property(nonatomic,copy) NSArray *scope;
@property(nonatomic,copy) NSString *city;
@property(nonatomic,copy,readwrite) NSString *place,*status;
@property(nonatomic,copy,readwrite) NSDictionary *forecast;
@property(nonatomic,strong,readwrite) NSDate *updated;
@property(nonatomic,strong) NSDate *nextWeather;
@property(nonatomic,strong) CLLocationManager *locator;
@property(nonatomic) CLAuthorizationStatus locationAuthorization;
@property(nonatomic,strong) CLGeocoder *geocoder;
@property(nonatomic,strong) CLLocation *cityLocation;
@end

@implementation CSWeatherConditions
static NSUInteger weatherRevision;
static NSCache *conditionsCache;

+ (void)invalidate {
    ++weatherRevision;
    [conditionsCache removeAllObjects];
}

+ (instancetype)conditionsForAccount:(NSString *)account city:(NSString *)city air:(BOOL)air {
    return [self conditionsForAccount:account city:city air:air reusing:nil];
}
+ (instancetype)conditionsForAccount:(NSString *)account city:(NSString *)city air:(BOOL)air
                             reusing:(CSWeatherConditions *)attached {
    if (!conditionsCache) {
        conditionsCache=[NSCache new];
        conditionsCache.countLimit=16;
    }
    // Only request inputs vary the cache. Group identity, agenda source and visual
    // style must have no effect on geocoding or network work.
    NSUInteger epoch=CSBackupAccountEpoch();
    static CLLocationManager *authorization;
    if (!city.length && !authorization) authorization=[CLLocationManager new];
    NSInteger auth=city.length ? -1 : (NSInteger)authorization.authorizationStatus;
    NSCalendar *calendar=NSCalendar.currentCalendar;
    NSArray *key=@[account ?: @"",@(epoch),city ?: @"",@(air),@(auth),
                   [calendar startOfDayForDate:NSDate.date],calendar.timeZone.name];
    CSWeatherConditions *entry=[conditionsCache objectForKey:key];
    if (!entry) {
        // NSCache is allowed to evict even a visible card during suspension.
        // Reattach its live result or in-flight request after rechecking the scope.
        if ([attached.scope isEqual:key] && attached.current) entry=attached;
        else {
            entry=[self new];
            entry.scope=key;
            entry.epoch=epoch;
            entry.revision=weatherRevision;
            entry.city=city;
            entry.air=air;
        }
        [conditionsCache setObject:entry forKey:key];
    }
    return entry;
}
- (void)dealloc {
    [_geocoder cancelGeocode];
    _locator.delegate=nil;
}
- (BOOL)current {
    return self.revision==weatherRevision && self.epoch==CSBackupAccountEpoch() && CSBackupIsReady() && !CSBackupAccountIsSuspended();
}
- (BOOL)live {
    return self.current && UIApplication.sharedApplication.applicationState==UIApplicationStateActive;
}
- (void)publish {
    if (self.current) [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherConditionsChanged object:self];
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
    if (!self.live) { self.nextWeather=nil; return; }
    if (!location || !CLLocationCoordinate2DIsValid(coord)) { [self failed:@"无法定位，请手动填写城市"]; return; }
    // Do not access the keychain or perform network work from table layout.
    __weak typeof(self) weakSelf=self;
    BOOL air=self.air;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        NSString *token=CSWeatherAccess.token;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (weakSelf.weatherID!=request || !weakSelf.current) return;
            if (!weakSelf.live) { weakSelf.nextWeather=nil; return; }
            [CSWeatherForecast fetchLatitude:coord.latitude longitude:coord.longitude token:token includeAir:air
                                  completion:^(NSDictionary *data) {
                CSWeatherConditions *view=weakSelf;
                if (!view || view.weatherID!=request || !view.current) return;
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
- (void)refreshIfNeeded {
    if (!self.live || self.nextWeather.timeIntervalSinceNow>0) return;
    NSUInteger request=++self.weatherID;
    if (self.updated && (self.updated.timeIntervalSinceNow < -3600 || ![NSCalendar.currentCalendar isDateInToday:self.updated])) {
        self.updated=nil;
        self.forecast=nil;
        self.place=nil;
    }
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
        [self.geocoder geocodeAddressString:self.city completionHandler:^(NSArray<CLPlacemark *> *results, __unused NSError *error) {
            CSWeatherConditions *view=weakSelf;
            if (!view || view.weatherID!=request || !view.current) return;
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
    self.locator.delegate=nil;
    self.locator=nil;
    self.weatherID++;
    self.forecast=nil;
    self.place=nil;
    self.updated=nil;
    self.nextWeather=nil;
    [self publish];
}
- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    if (manager!=self.locator || !self.current) return;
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
        completionHandler:^(NSArray<CLPlacemark *> *results, __unused NSError *error) {
            if (weakSelf.weatherID!=request || !weakSelf.current) return;
            CLPlacemark *place=results.firstObject;
            weakSelf.place=place.subLocality ?: place.locality ?: place.administrativeArea;
            [weakSelf publish];
        }];
    [self fetchForLocation:location];
}
- (void)locationManager:(CLLocationManager *)manager didFailWithError:(NSError *)error {
    if (manager!=self.locator || !self.current) return;
    manager.delegate=nil;
    self.locator=nil;
    [self failed:@"无法定位，请手动填写城市"];
}
@end
