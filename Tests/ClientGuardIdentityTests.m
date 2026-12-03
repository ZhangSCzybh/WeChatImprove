#import <Foundation/Foundation.h>
#import <objc/message.h>
#import "CSClientGuard.h"
#import "CSClientGuardInterfaceRegistry.h"

static NSUInteger Assertions, Calls;
static id Source;
static BOOL ThrowOriginal;
#define CHECK(...) do { Assertions++; if (!(__VA_ARGS__)) { \
    fprintf(stderr,"ClientGuardIdentityTests FAIL %d: %s\n",__LINE__,#__VA_ARGS__); exit(1); \
} } while (0)

void CSClientGuardTestHookMessage(Class cls,SEL selector,IMP replacement,IMP *original) {
    Method method=class_getInstanceMethod(cls,selector);
    *original=method_getImplementation(method);
    if (!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method))) method_setImplementation(method,replacement);
}
static id Getter(__unused id object,__unused SEL selector) {
    Calls++;
    if (ThrowOriginal) [NSException raise:@"OriginalIdentityFailure" format:@"preserve"];
    return Source;
}
static long long WrongGetter(__unused id object,__unused SEL selector) { return 17; }
static Class Fixture(NSString *name) {
    Class cls=objc_allocateClassPair(NSObject.class,name.UTF8String,0);
    CHECK(cls != Nil); objc_registerClassPair(cls); return cls;
}
static void AddGetter(Class cls,NSString *name,BOOL classMethod) {
    CHECK(class_addMethod(classMethod?object_getClass(cls):cls,NSSelectorFromString(name),(IMP)Getter,"@@:"));
}
static id Read(id receiver,NSString *name) { return ((id(*)(id,SEL))objc_msgSend)(receiver,NSSelectorFromString(name)); }
static id ReadScoped(id receiver,NSString *name) {
    __block id value; CSClientGuardWithCheckScope(^{ value=Read(receiver,name); }); return value;
}
static void Configure(NSUserDefaults *defaults,NSArray *enabled) {
    [defaults setBool:YES forKey:CSClientGuardEnabledKey];
    [defaults setBool:YES forKey:CSClientGuardScopedKey];
    for (NSDictionary *row in CSClientGuardOptions())
        [defaults setBool:[enabled containsObject:row[@"identifier"]] forKey:CSClientGuardPreferenceKey(row[@"identifier"])];
    CSClientGuardRefresh();
}

int main(void) { @autoreleasepool {
    Class device=Fixture(@"DeviceInfo");
    AddGetter(device,@"idfaUUID",YES); AddGetter(device,@"adDeviceCommonInfoSummary",YES); AddGetter(device,@"deviceXml",YES);
    Class utility=Fixture(@"CUtility"); AddGetter(utility,@"GetDeviceUUID",YES); AddGetter(utility,@"GetUUIDNew",YES);
    Class environment=Fixture(@"TSEnvironment"); AddGetter(environment,@"vendorIdentifier",YES);
    Class privacy=Fixture(@"QFoundationPrivacy"); AddGetter(privacy,@"getIDFV",NO);
    // Same selector on the opposite method kind must never cause installation.
    AddGetter(privacy,@"getUUID",YES);
    Class info=Fixture(@"QBInfo");
    CHECK(class_addMethod(object_getClass(info),NSSelectorFromString(@"IDFV"),(IMP)WrongGetter,"q@:"));
    Class systemDevice=Fixture(@"UIDevice"); AddGetter(systemDevice,@"identifierForVendor",NO);
    id systemObject=[systemDevice new],privacyObject=[privacy new];
    NSString *suite=[@"ClientGuardIdentityTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    NSString *directory=[NSTemporaryDirectory() stringByAppendingPathComponent:suite];
    CHECK([NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:NULL]);
    NSString *vendor=@"10203040-5060-7080-90A0-B0C0D0E0F000";
    [defaults setObject:vendor forKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"];
    CSClientGuardUseTestDefaults(defaults,[directory stringByAppendingPathComponent:@"WeChat.app"],[NSURL fileURLWithPath:directory]);
    CSClientGuardStart();
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"] == nil);
    Source=@"12345678-1234-4567-89AB-123456789ABC";
    CHECK(ReadScoped(device,@"idfaUUID") == Source);

    Configure(defaults,@[@"extended_identity"]);
    NSUUID *advertising=CSClientGuardIdentityUUID(@"advertising"),*deviceUUID=CSClientGuardIdentityUUID(@"device");
    CHECK(advertising != nil && deviceUUID != nil);
    CHECK(![advertising isEqual:deviceUUID]);
    CHECK([CSClientGuardIdentityUUID(@"vendor").UUIDString isEqual:vendor]);
    CHECK(Read(device,@"idfaUUID") == Source);
    NSUInteger before=Calls;
    CHECK([ReadScoped(device,@"idfaUUID") isEqual:advertising.UUIDString]);
    CHECK(Calls == before+1);
    CHECK([ReadScoped(utility,@"GetDeviceUUID") isEqual:deviceUUID.UUIDString]);
    CHECK([ReadScoped(utility,@"GetUUIDNew") isEqual:deviceUUID.UUIDString]);
    CHECK([ReadScoped(environment,@"vendorIdentifier") isEqual:vendor]);
    CHECK([ReadScoped(privacyObject,@"getIDFV") isEqual:vendor]);
    CHECK(ReadScoped(systemObject,@"identifierForVendor") == Source);
    CHECK([[CSClientGuardStatuses() objectForKey:@"-[QFoundationPrivacy getUUID]"] length] > 0);
    CHECK([[CSClientGuardStatuses() objectForKey:@"+[QBInfo IDFV]"] containsString:@"签名"]);

    Source=@"12345678-1234-4567-89ab-123456789abc";
    CHECK([ReadScoped(device,@"idfaUUID") isEqual:advertising.UUIDString.lowercaseString]);
    for (NSString *opaque in @[@"123456781234456789ab123456789abc",@"{12345678-1234-4567-89ab-123456789abc}",
        @"urn:uuid:12345678-1234-4567-89ab-123456789abc"]) {
        Source=opaque; CHECK(ReadScoped(utility,@"GetDeviceUUID") == Source);
    }

    Source=[[NSUUID alloc] initWithUUIDString:@"12345678-1234-4567-89AB-123456789ABC"];
    CHECK([ReadScoped(device,@"idfaUUID") isKindOfClass:NSUUID.class]);
    CHECK([ReadScoped(device,@"idfaUUID") isEqual:advertising]);
    __block id bypass;
    CSClientGuardWithCheckScope(^{ CSClientGuardWithoutOverrides(^{ bypass=Read(device,@"idfaUUID"); }); });
    CHECK(bypass == Source);
    [defaults setBool:NO forKey:CSClientGuardScopedKey]; CSClientGuardRefresh();
    CHECK(Read(device,@"idfaUUID") == Source); // New identity capability always requires scope.
    CHECK([ReadScoped(device,@"idfaUUID") isEqual:advertising]);

    Source=@"00000000-0000-0000-0000-000000000000";
    CHECK(ReadScoped(device,@"idfaUUID") == Source);
    Source=[[NSUUID alloc] initWithUUIDString:Source]; CHECK(ReadScoped(device,@"idfaUUID") == Source);
    Source=nil; CHECK(ReadScoped(device,@"idfaUUID") == nil);
    Source=@"opaque-device-token"; CHECK(ReadScoped(utility,@"GetDeviceUUID") == Source);
    Source=[NSData data]; CHECK(ReadScoped(device,@"idfaUUID") == Source);
    ThrowOriginal=YES;
    @try { ReadScoped(device,@"idfaUUID"); CHECK(NO); }
    @catch (NSException *exception) { CHECK([exception.name isEqual:@"OriginalIdentityFailure"]); }
    ThrowOriginal=NO;
    CHECK(!CSClientGuardShouldApply(CSClientGuardExtendedIdentity,YES));
    CSClientGuardRefresh();
    CHECK([CSClientGuardIdentityUUID(@"advertising") isEqual:advertising]);
    CHECK([CSClientGuardIdentityUUID(@"device") isEqual:deviceUUID]);
    CHECK([[defaults objectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"] isEqual:vendor]);

    Configure(defaults,@[@"system_vendor_id"]);
    Source=[[NSUUID alloc] initWithUUIDString:@"12345678-1234-4567-89AB-123456789ABC"];
    CHECK(Read(systemObject,@"identifierForVendor") == Source);
    CHECK([ReadScoped(systemObject,@"identifierForVendor") isEqual:CSClientGuardIdentityUUID(@"vendor")]);
    CHECK(ReadScoped(device,@"idfaUUID") == Source);
    [defaults setBool:NO forKey:CSClientGuardScopedKey]; CSClientGuardRefresh();
    CHECK(Read(systemObject,@"identifierForVendor") == Source);
    CHECK([ReadScoped(systemObject,@"identifierForVendor") isEqual:CSClientGuardIdentityUUID(@"vendor")]);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"system_vendor_id"),NO);
    CHECK(ReadScoped(systemObject,@"identifierForVendor") == Source);

    Configure(defaults,@[@"device_summaries"]);
    Source=@{@"env_abnormal":@YES,@"jb_indicator":@1,@"keep":@"value"};
    NSDictionary *input=Source,*filtered=ReadScoped(device,@"adDeviceCommonInfoSummary");
    CHECK([filtered isEqual:@{@"keep":@"value"}]); CHECK(input[@"env_abnormal"] != nil);
    CHECK(![filtered isKindOfClass:NSMutableDictionary.class]);
    Source=[input mutableCopy]; filtered=ReadScoped(device,@"adDeviceCommonInfoSummary");
    CHECK([filtered isKindOfClass:NSMutableDictionary.class]); CHECK([Source objectForKey:@"jb_indicator"] != nil);
    Source=@"<device><id>original</id></device>"; CHECK(ReadScoped(device,@"deviceXml") == Source);
    Source=@{@"keep":@"value"}; CHECK(ReadScoped(device,@"adDeviceCommonInfoSummary") == Source);

    // Corrupt saved identity data must not be overwritten or used for substitution.
    [defaults setObject:@"invalid-saved-uuid" forKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"];
    Configure(defaults,@[@"extended_identity"]);
    CHECK(CSClientGuardIdentityUUID(@"advertising") == nil);
    Source=@"12345678-1234-4567-89AB-123456789ABC"; CHECK(ReadScoped(device,@"idfaUUID") == Source);
    CHECK([[defaults objectForKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"] isEqual:@"invalid-saved-uuid"]);
    CSClientGuardSetSetting(CSClientGuardEnabledKey,NO);
    CHECK(ReadScoped(environment,@"vendorIdentifier") == Source);

    [defaults removePersistentDomainForName:suite];
    CHECK([NSFileManager.defaultManager removeItemAtPath:directory error:NULL]);
    printf("ClientGuardIdentityTests: %lu assertions passed\n",(unsigned long)Assertions);
    return 0;
} }
