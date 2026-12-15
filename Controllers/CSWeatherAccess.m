#import "CSWeatherConditions.h"
#import "CSWeatherAccess.h"
#import "CSCalendarImagePreferences.h"
#import "CSWeatherAgenda.h"
#import "CSBackupBootstrap.h"
#import "CSTimeRefreshPolicy.h"
#import <Security/Security.h>
#import <EventKit/EventKit.h>
#import <CoreLocation/CoreLocation.h>

NSNotificationName const CSWeatherAccessChanged = @"CSWeatherAccessChanged";

// The 14-day grid needs two flags per date. Never keep event snapshots,
// titles, identifiers, notes or locations in the shared result.
static NSDictionary *FortnightMarkers(NSDictionary *entries) {
    NSMutableDictionary *markers=[NSMutableDictionary dictionary];
    for (NSString *day in entries) {
        BOOL holiday=NO,event=NO;
        for (NSDictionary *entry in entries[day]) {
            if ([entry[@"holiday"] boolValue]) holiday=YES;
            else event=YES;
        }
        if (holiday || event) markers[day]=holiday && event ? @[@{@"holiday":@YES},@{}] :
            holiday ? @[@{@"holiday":@YES}] : @[@{}];
    }
    return markers.copy;
}

typedef void (^CSFortnightReply)(NSDictionary *);
// All state is main-queue owned. One grid is shared across all chat groups.
@interface CSFortnightRequest : NSObject
@property(nonatomic,copy) NSArray *key;
@property(nonatomic,copy) NSDictionary *markers;
@property(nonatomic,strong) NSDate *updated;
@property(nonatomic,strong) NSMutableArray<CSFortnightReply> *listeners;
@end
@implementation CSFortnightRequest
@end
static CSFortnightRequest *FortnightRequest;
static void ObserveFortnightEvents(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        [NSNotificationCenter.defaultCenter addObserverForName:EKEventStoreChangedNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                FortnightRequest=nil;
                // Invalidate once before any visible grid tries to fetch.
                [NSNotificationCenter.defaultCenter postNotificationName:@"CSCalendarFortnightChanged" object:nil];
            }];
    });
}

static NSDictionary *WeatherKeychainQuery(void) {
    return @{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService:@"com.wechat.improve.weather",
             (__bridge id)kSecAttrAccount:@"caiyun"};
}
static BOOL HostDeclares(NSString *key) {
    id value=[NSBundle.mainBundle objectForInfoDictionaryKey:key];
    return [value isKindOfClass:NSString.class] && [value length]>0;
}
static void ExplainAccess(UIViewController *owner, NSString *message) {
    // The source picker is an action sheet. Wait for its dismissal before presenting an explanation.
    UIViewController *sheet=owner.presentedViewController;
    if ([sheet isKindOfClass:UIAlertController.class] && sheet.isBeingDismissed && sheet.transitionCoordinator) {
        BOOL queued=[sheet.transitionCoordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            if (!context.isCancelled) dispatch_async(dispatch_get_main_queue(), ^{ ExplainAccess(owner,message); });
        }];
        if (queued) return;
    }
    if (!owner.viewIfLoaded.window || owner.presentedViewController) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"日历图片" message:message
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [owner presentViewController:alert animated:YES completion:nil];
}
static void NotifyAccessChange(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherAccessChanged object:nil];
    });
}
@implementation CSWeatherAccess
+ (NSString *)token {
    NSMutableDictionary *query=[WeatherKeychainQuery() mutableCopy];
    query[(__bridge id)kSecReturnData]=@YES;
    CFTypeRef result=NULL;
    OSStatus status=SecItemCopyMatching((__bridge CFDictionaryRef)query,&result);
    NSData *value=CFBridgingRelease(result);
    return status==errSecSuccess ? [[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding] : nil;
}
+ (BOOL)hasToken { return self.token.length>0; }
+ (BOOL)saveToken:(NSString *)token {
    NSString *value=[token stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSDictionary *query=WeatherKeychainQuery();
    OSStatus status;
    if (!value.length) {
        status=SecItemDelete((__bridge CFDictionaryRef)query);
        if (status==errSecItemNotFound) status=errSecSuccess;
    } else {
        if (value.length>128 || [value rangeOfCharacterFromSet:
                [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"].invertedSet].location!=NSNotFound) return NO;
        NSDictionary *attrs=@{(__bridge id)kSecValueData:[value dataUsingEncoding:NSUTF8StringEncoding],
                              (__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
        status=SecItemUpdate((__bridge CFDictionaryRef)query,(__bridge CFDictionaryRef)attrs);
        if (status==errSecItemNotFound) {
            NSMutableDictionary *item=[query mutableCopy];
            [item addEntriesFromDictionary:attrs];
            status=SecItemAdd((__bridge CFDictionaryRef)item,NULL);
        }
    }
    if (status==errSecSuccess) {
        [CSWeatherConditions invalidate];
        NotifyAccessChange();
    }
    return status==errSecSuccess;
}
+ (void)requestLocationFrom:(UIViewController *)owner {
    static CLLocationManager *permissionsManager;
    if (!permissionsManager) permissionsManager=[CLLocationManager new];
    switch (permissionsManager.authorizationStatus) {
        case kCLAuthorizationStatusNotDetermined:
            if (HostDeclares(@"NSLocationWhenInUseUsageDescription")) [permissionsManager requestWhenInUseAuthorization];
            else ExplainAccess(owner,@"当前微信版本未声明定位用途，请在天气位置中手动填写城市。");
            break;
        case kCLAuthorizationStatusRestricted:
        case kCLAuthorizationStatusDenied:
            ExplainAccess(owner,@"未获得微信定位权限。可以手动填写城市，或在系统设置中允许微信使用定位。");
            break;
        default: break;
    }
}
+ (BOOL)canReadEvents {
    EKAuthorizationStatus status=[EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent];
    if (@available(iOS 17.0,*)) return status==EKAuthorizationStatusFullAccess;
    return status==EKAuthorizationStatusAuthorized;
}
+ (BOOL)showCalendarEvents {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    return ![d objectForKey:CSCalendarShowEventsKey] || [d boolForKey:CSCalendarShowEventsKey];
}
+ (void)loadCalendarFrom:(NSDate *)date days:(NSUInteger)days completion:(void (^)(NSDictionary *entries))completion {
    if (days==14) {
        if (!NSThread.isMainThread) {
            dispatch_async(dispatch_get_main_queue(),^{ [self loadCalendarFrom:date days:days completion:completion]; });
            return;
        }
        ObserveFortnightEvents();
        if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) { FortnightRequest=nil; completion(@{}); return; }
        NSUInteger epoch=CSBackupAccountEpoch();
        NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
        NSDate *first=[calendar startOfDayForDate:date];
        BOOL show=self.showCalendarEvents,read=show && self.canReadEvents;
        NSArray *key=@[@(epoch),first,calendar.timeZone.name,@(show),@(read)];
        if ([FortnightRequest.key isEqual:key]) {
            if (CSTimeFresh(FortnightRequest.updated,CSTimeSummaryTTL)) { completion(FortnightRequest.markers); return; }
            if (FortnightRequest.listeners) { [FortnightRequest.listeners addObject:[completion copy]]; return; }
        }
        CSFortnightRequest *job=[CSFortnightRequest new];
        job.key=key;
        job.listeners=[NSMutableArray arrayWithObject:[completion copy]];
        FortnightRequest=job;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
            @autoreleasepool {
                NSArray *events=read ? [self eventsFrom:first days:14 details:NO] : @[];
                NSDictionary *markers=FortnightMarkers(CSCalendarDayEntries(first,14,events));
                dispatch_async(dispatch_get_main_queue(), ^{
                    NSArray<CSFortnightReply> *listeners=job.listeners;
                    job.listeners=nil;
                    BOOL valid=FortnightRequest==job && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
                        CSBackupAccountEpoch()==epoch && [calendar.timeZone.name isEqual:NSTimeZone.defaultTimeZone.name] &&
                        self.showCalendarEvents==show && read==(show && self.canReadEvents);
                    if (valid) {
                        job.markers=markers;
                        job.updated=NSDate.date;
                    } else if (FortnightRequest==job) FortnightRequest=nil;
                    for (CSFortnightReply reply in listeners) reply(valid ? markers : @{});
                });
            }
        });
        return;
    }
    BOOL read=self.showCalendarEvents && self.canReadEvents;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        @autoreleasepool {
            NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
            NSDate *first=[calendar startOfDayForDate:date];
            NSArray *events=read ? [self eventsFrom:first days:days details:days==1] : @[];
            NSDictionary *entries=CSCalendarDayEntries(first,days,events);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (read && (!self.showCalendarEvents || !self.canReadEvents)) {
                    [self loadCalendarFrom:date days:days completion:completion];
                    return;
                }
                completion(entries);
            });
        }
    });
}
+ (NSArray<NSDictionary *> *)eventsFrom:(NSDate *)start days:(NSUInteger)days details:(BOOL)details {
    if (!start || !days || !self.canReadEvents) return @[];
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSDate *end=[calendar dateByAddingUnit:NSCalendarUnitDay value:days toDate:start options:0];
    EKEventStore *store=[EKEventStore new];
    NSPredicate *predicate=[store predicateForEventsWithStartDate:start endDate:end calendars:nil];
    NSMutableArray *entries=[NSMutableArray array];
    for (EKEvent *event in [store eventsMatchingPredicate:predicate]) {
        if (event.status==EKEventStatusCanceled || !event.startDate || !event.endDate ||
            [event.endDate compare:start]!=NSOrderedDescending || [event.title hasPrefix:@"Canceled:"]) continue;
        NSMutableDictionary *entry=[@{@"start":event.startDate,@"end":event.endDate,@"allDay":@(event.allDay),
                                       @"title":event.title ?: @"",@"id":event.eventIdentifier ?: @""} mutableCopy];
        if (details) {
            entry[@"calendar"]=event.calendar.title;
            entry[@"location"]=event.location;
            entry[@"notes"]=event.notes;
        }
        [entries addObject:entry.copy];
    }
    return self.canReadEvents ? entries.copy : @[];
}
+ (void)requestEventsFrom:(UIViewController *)owner {
    if (self.canReadEvents) return;
    BOOL declared;
    if (@available(iOS 17.0,*)) declared=HostDeclares(@"NSCalendarsFullAccessUsageDescription");
    else declared=HostDeclares(@"NSCalendarsUsageDescription");
    if (!declared) {
        ExplainAccess(owner,@"当前微信版本未声明日历读取用途。仍可使用备忘录和本地节日。");
        return;
    }
    EKAuthorizationStatus status=[EKEventStore authorizationStatusForEntityType:EKEntityTypeEvent];
    if (status==EKAuthorizationStatusDenied || status==EKAuthorizationStatusRestricted) {
        ExplainAccess(owner,@"请在系统设置中允许微信读取日历，或使用插件备忘录。");
        return;
    }
    EKEventStore *store=[EKEventStore new];
    void (^result)(BOOL,NSError *)=^(BOOL granted,NSError *error) {
        (void)store;
        NotifyAccessChange();
    };
    if (@available(iOS 17.0,*)) [store requestFullAccessToEventsWithCompletion:result];
    else [store requestAccessToEntityType:EKEntityTypeEvent completion:result];
}
@end
