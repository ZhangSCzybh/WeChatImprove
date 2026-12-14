#import "CSWeatherAccess.h"
#import <Security/Security.h>
#import <EventKit/EventKit.h>
#import <CoreLocation/CoreLocation.h>

NSNotificationName const CSWeatherAccessChanged = @"CSWeatherAccessChanged";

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
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"天气事项" message:message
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
    if (status==errSecSuccess) NotifyAccessChange();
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
+ (void)requestEventsFrom:(UIViewController *)owner {
    if (self.canReadEvents) return;
    BOOL declared;
    if (@available(iOS 17.0,*)) declared=HostDeclares(@"NSCalendarsFullAccessUsageDescription");
    else declared=HostDeclares(@"NSCalendarsUsageDescription");
    if (!declared) {
        ExplainAccess(owner,@"当前微信版本未声明日历读取用途。请将事项来源切换为插件备忘录。");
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
