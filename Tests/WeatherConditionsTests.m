#import "CSWeatherConditions.h"
#import "CSWeatherForecast.h"

static NSUInteger epoch=1, weatherCalls, lookups, locations;
static BOOL active=YES;
static NSUInteger CSBackupAccountEpoch(void) { return epoch; }
static BOOL CSBackupAccountIsSuspended(void) { return NO; }
static BOOL CSBackupIsReady(void) { return YES; }
enum {UIApplicationStateActive=1};
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property(nonatomic,readonly) NSInteger applicationState;
@end
@implementation UIApplication
+ (instancetype)sharedApplication { return [self new]; }
- (NSInteger)applicationState { return active; }
@end
@interface CSWeatherAccess : NSObject
+ (NSString *)token;
@end
@implementation CSWeatherAccess
+ (NSString *)token { return nil; }
@end
static void (^finish)(NSDictionary *);
@implementation CSWeatherForecast
+ (void)fetchLatitude:(double)latitude longitude:(double)longitude token:(NSString *)token
           includeAir:(BOOL)air completion:(void (^)(NSDictionary *))completion {
    ++weatherCalls;
    finish=[completion copy];
}
@end
typedef NSInteger CLAuthorizationStatus;
enum {kCLAuthorizationStatusAuthorizedWhenInUse=1,kCLAuthorizationStatusAuthorizedAlways=2,kCLLocationAccuracyKilometer=1000};
typedef struct { double latitude, longitude; } CLLocationCoordinate2D;
static BOOL CLLocationCoordinate2DIsValid(CLLocationCoordinate2D c) { return c.latitude!=0; }
@interface CLLocation : NSObject
@property(nonatomic) CLLocationCoordinate2D coordinate;
@property(nonatomic) double horizontalAccuracy;
@property(nonatomic,strong) NSDate *timestamp;
@end
@implementation CLLocation
- (instancetype)init {
    if ((self=[super init])) { _timestamp=NSDate.date; _coordinate=(CLLocationCoordinate2D){31,120}; }
    return self;
}
@end
@interface CLPlacemark : NSObject
@property(nonatomic,strong) CLLocation *location;
@property(nonatomic,copy) NSString *subLocality,*locality,*administrativeArea;
@end
@implementation CLPlacemark
@end
@interface CLGeocoder : NSObject
@end
@implementation CLGeocoder
- (void)cancelGeocode {}
- (void)geocodeAddressString:(NSString *)city completionHandler:(void (^)(NSArray *, NSError *))callback {
    ++lookups;
    CLPlacemark *place=[CLPlacemark new];
    place.location=[CLLocation new];
    callback(@[place],nil);
}
- (void)reverseGeocodeLocation:(CLLocation *)location preferredLocale:(NSLocale *)locale completionHandler:(void (^)(NSArray *,NSError *))callback {
    CLPlacemark *place=[CLPlacemark new]; place.locality=@"测试城市";
    callback(@[place],nil);
}
@end
@protocol CLLocationManagerDelegate
@end
static NSInteger auth=kCLAuthorizationStatusAuthorizedWhenInUse;
@interface CLLocationManager : NSObject
@property(nonatomic,weak) id delegate;
@property(nonatomic) double desiredAccuracy;
@property(nonatomic,readonly) NSInteger authorizationStatus;
@end
@implementation CLLocationManager
- (NSInteger)authorizationStatus { return auth; }
- (void)requestLocation { ++locations; }
@end
#import "Conditions.inc"

static void waitForRequest(NSUInteger expected) {
    NSDate *stop=[NSDate dateWithTimeIntervalSinceNow:2];
    while (weatherCalls<expected && stop.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(weatherCalls==expected);
}
static CSWeatherConditions *openGroup(NSString *city) {
    CSWeatherConditions *entry=[CSWeatherConditions conditionsForAccount:@"A" city:city air:YES];
    [entry refreshIfNeeded];
    return entry;
}
int main(void) { @autoreleasepool {
    CSWeatherConditions *city=openGroup(@"杭州");
    for (int i=0;i<50;i++) assert(openGroup(@"杭州")==city);
    waitForRequest(1);
    assert(lookups==1);
    finish(@{@"temp":@20});
    for (int i=0;i<50;i++) assert([openGroup(@"杭州").forecast[@"temp"] isEqual:@20]);
    assert(weatherCalls==1 && lookups==1 && city.nextWeather.timeIntervalSinceNow>890);
    for (int i=0;i<100;i++) {
        active=NO;
        [conditionsCache removeAllObjects];
        [city refreshIfNeeded];
        active=YES;
        CSWeatherConditions *resume=[CSWeatherConditions conditionsForAccount:@"A" city:@"杭州" air:YES reusing:city];
        [resume refreshIfNeeded];
        assert(resume==city && [resume.forecast[@"temp"] isEqual:@20]);
    }
    assert(weatherCalls==1 && lookups==1);
    assert([CSWeatherConditions conditionsForAccount:@"B" city:@"杭州" air:YES]!=city);
    assert([CSWeatherConditions conditionsForAccount:@"A" city:@"杭州" air:NO]!=city);
    assert([CSWeatherConditions conditionsForAccount:@"A" city:@"上海" air:YES]!=city);
    city.nextWeather=NSDate.distantPast;
    [city refreshIfNeeded];
    waitForRequest(2);
    finish(nil);
    assert(openGroup(@"杭州").forecast && city.nextWeather.timeIntervalSinceNow>110 && weatherCalls==2);
    CSWeatherConditions *automatic=openGroup(@"");
    for (int i=0;i<50;i++) assert(openGroup(@"")==automatic);
    assert(locations==1);
    [automatic locationManager:automatic.locator didUpdateLocations:@[[CLLocation new]]];
    waitForRequest(3);
    finish(@{@"temp":@25});
    assert([openGroup(@"").place isEqual:@"测试城市"] && locations==1);
    auth=0;
    assert([CSWeatherConditions conditionsForAccount:@"A" city:@"" air:YES reusing:automatic]!=automatic);
    assert(!openGroup(@"").forecast && locations==1);
    active=NO;
    assert(!openGroup(@"上海").forecast && lookups==1);
    active=YES;
    CSWeatherConditions *previous=openGroup(@"上海");
    waitForRequest(4);
    ++epoch;
    assert([CSWeatherConditions conditionsForAccount:@"A" city:@"上海" air:YES reusing:previous]!=previous);
    finish(@{@"temp":@99});
    assert(!previous.forecast && !previous.current);
    CSWeatherConditions *next=openGroup(@"上海");
    waitForRequest(5);
    [CSWeatherConditions invalidate];
    finish(@{@"temp":@80});
    assert(!next.forecast && !next.current);
    assert(openGroup(@"上海")!=next);
    waitForRequest(6);
    finish(@{@"temp":@19});
    assert([openGroup(@"上海").forecast[@"temp"] isEqual:@19]);
    printf("PASS weather cache: 150 group reopens, 100 resumes after eviction, TTL, retries, permission, account and key changes.\n");
    return 0;
} }
