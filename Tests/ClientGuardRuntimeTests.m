#import <Foundation/Foundation.h>
#import <objc/message.h>
#import "CSClientGuard.h"
#import "CSClientGuardInterfaceRegistry.h"
#include <stdbool.h>

static NSUInteger Assertions,HookCount,BlockCalls,InstallCalls,MonitoringCalls,SafeCalls,VendorCalls,DiagnosticCalls;
static int LastMonitoring;
#define CHECK(c) do { Assertions++;if(!(c)){NSLog(@"ClientGuard FAIL %d: %s",__LINE__,#c);exit(1);} } while(0)
@interface CSGuardBlockFixture : NSObject
- (bool)start;
@end
@implementation CSGuardBlockFixture
- (bool)start {BlockCalls++;return false;}
@end
@interface CSGuardCrashFixture : NSObject
- (bool)install;
- (void)setMonitoring:(int)value;
@end
@implementation CSGuardCrashFixture
- (bool)install {InstallCalls++;return false;}
- (void)setMonitoring:(int)value {MonitoringCalls++;LastMonitoring=value;}
@end
@interface CSGuardSafeFixture : NSObject
- (bool)shouldEnterSafeMode;
@end
@implementation CSGuardSafeFixture
- (bool)shouldEnterSafeMode {SafeCalls++;return true;}
@end
@interface CSGuardDeviceFixture : NSObject
- (id)identifierForVendor;
@end
@implementation CSGuardDeviceFixture
- (id)identifierForVendor {VendorCalls++;return [[NSUUID alloc]initWithUUIDString:@"11111111-1111-1111-1111-111111111111"];}
@end
@interface CSGuardInvalidFixture : NSObject
- (double)unexpected;
@end
@implementation CSGuardInvalidFixture
- (double)unexpected {return 1.5;}
@end

void CSClientGuardTestHookMessage(Class cls,SEL selector,IMP replacement,IMP *original) {
    Method method=class_getInstanceMethod(cls,selector);
    *original=method_getImplementation(method);
    if(!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method)))method_setImplementation(method,replacement);
    HookCount++;
}
static signed char CharStart(id object,SEL selector){(void)object;(void)selector;BlockCalls++;return 0;}
static signed char CharInstall(id object,SEL selector){(void)object;(void)selector;InstallCalls++;return 0;}
static signed char CharSafe(id object,SEL selector){(void)object;(void)selector;SafeCalls++;return 1;}
static void BoolMonitoring(id object,SEL selector,bool value){(void)object;(void)selector;MonitoringCalls++;LastMonitoring=value?1:0;}
static bool ClassOnlyEnvironmentCheck(id object,SEL selector){(void)object;(void)selector;return true;}
static double IncompatibleBasicData(id object,SEL selector){(void)object;(void)selector;return 1.5;}
static void DiagnosticOriginal(__unused id object,__unused SEL selector){DiagnosticCalls++;}
static id DiagnosticCollection(__unused id object,__unused SEL selector,__unused id scene){return @"{}";}

static BOOL BooleanCall(id object,SEL selector,BOOL charMode) {
    return charMode?((signed char(*)(id,SEL))objc_msgSend)(object,selector)!=0:((bool(*)(id,SEL))objc_msgSend)(object,selector);
}
static void SetMonitoring(id object,BOOL charMode,int value) {
    SEL selector=@selector(setMonitoring:);
    if(charMode)((void(*)(id,SEL,bool))objc_msgSend)(object,selector,value!=0);
    else ((void(*)(id,SEL,int))objc_msgSend)(object,selector,value);
}
static void Configure(NSUserDefaults *defaults,NSArray<NSString *> *identifiers,BOOL scoped) {
    [defaults setBool:YES forKey:CSClientGuardEnabledKey];[defaults setBool:scoped forKey:CSClientGuardScopedKey];
    for(NSDictionary *row in CSClientGuardOptions())[defaults setBool:[identifiers containsObject:row[@"identifier"]] forKey:CSClientGuardPreferenceKey(row[@"identifier"])];
    CSClientGuardRefresh();
}
extern void CSClientGuardRunQueryTests(void);
static NSDictionary *State(NSString *identifier) {
    for(NSDictionary *state in CSClientGuardCapabilityStates())if([state[@"identifier"] isEqual:identifier])return state;
    return nil;
}
static NSDictionary *InterfaceState(NSString *identifier,NSString *identity) {
    for(NSDictionary *record in State(identifier)[@"interfaceStates"])
        if([record[@"identity"] isEqual:identity])return record;
    return nil;
}
static void DrainRefreshQueue(void) {
    __block BOOL done=NO;dispatch_async(dispatch_get_main_queue(),^{done=YES;});
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:2];
    while(!done && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    CHECK(done);
}

static id ScopedIdentifier(id device) {
    __block id value;CSClientGuardWithCheckScope(^{value=[device identifierForVendor];});return value;
}
int main(int argc,const char **argv) { @autoreleasepool {
    BOOL charMode=argc>1 && strcmp(argv[1],"--char")==0;
    Class blockHost=objc_allocateClassPair(CSGuardBlockFixture.class,"WCCrashBlockMonitorPlugin",0);
    Class crashHost=objc_allocateClassPair(CSGuardCrashFixture.class,"KSCrash",0);
    Class safeHost=objc_allocateClassPair(CSGuardSafeFixture.class,"MMSafeModeMgr",0);
    Class systemHost=objc_allocateClassPair(CSGuardDeviceFixture.class,"UIDevice",0);
    CHECK(blockHost && crashHost && safeHost && systemHost);
    CHECK(class_addMethod(blockHost,@selector(start),charMode?(IMP)CharStart:
        method_getImplementation(class_getInstanceMethod(CSGuardBlockFixture.class,@selector(start))),charMode?"c@:":"B@:"));
    CHECK(class_addMethod(crashHost,@selector(install),charMode?(IMP)CharInstall:
        method_getImplementation(class_getInstanceMethod(CSGuardCrashFixture.class,@selector(install))),charMode?"c@:":"B@:"));
    CHECK(class_addMethod(safeHost,@selector(shouldEnterSafeMode),charMode?(IMP)CharSafe:
        method_getImplementation(class_getInstanceMethod(CSGuardSafeFixture.class,@selector(shouldEnterSafeMode))),charMode?"c@:":"B@:"));
    CHECK(class_addMethod(crashHost,@selector(setMonitoring:),charMode?(IMP)BoolMonitoring:
        method_getImplementation(class_getInstanceMethod(CSGuardCrashFixture.class,@selector(setMonitoring:))),charMode?"v@:B":"v@:i"));
    objc_registerClassPair(blockHost);objc_registerClassPair(crashHost);objc_registerClassPair(safeHost);objc_registerClassPair(systemHost);
    CHECK(strcmp(method_getTypeEncoding(class_getInstanceMethod(blockHost,@selector(start))),charMode?"c@:":"B@:")==0);
    CHECK(strcmp(method_getTypeEncoding(class_getInstanceMethod(crashHost,@selector(install))),charMode?"c@:":"B@:")==0);
    CHECK(strcmp(method_getTypeEncoding(class_getInstanceMethod(safeHost,@selector(shouldEnterSafeMode))),charMode?"c@:":"B@:")==0);
    CHECK(strcmp(method_getTypeEncoding(class_getInstanceMethod(crashHost,@selector(setMonitoring:))),charMode?"v@:B":"v@:i")==0);
    NSString *suite=[@"ClientGuardTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc]initWithSuiteName:suite];[defaults removePersistentDomainForName:suite];
    NSURL *root=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:suite] isDirectory:YES];
    CHECK([NSFileManager.defaultManager createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:NULL]);
    NSString *hostPath=[root URLByAppendingPathComponent:@"Host.app"].path;
    CSClientGuardUseTestDefaults(defaults,hostPath,root);
    CHECK(CSClientGuardSetting(CSClientGuardScopedKey));CHECK(!CSClientGuardSetting(CSClientGuardEnabledKey));
    CHECK(CSClientGuardOptions().count==CSClientGuardActiveCapabilityCount && CSClientGuardActiveCapabilityCount==25);
    CHECK(CSClientGuardCapabilitySlotCount==37 && CSClientGuardSystemVendorID==(1ULL<<36));
    NSDictionary *retired=@{@"bundle_info":@(1ULL<<4),@"vendor_id":@(1ULL<<8),@"device_report":@(1ULL<<14),
        @"fingerprint_data":@(1ULL<<15),@"risk_results":@(1ULL<<17),@"policy_completion":@(1ULL<<18),
        @"device_reports":@(1ULL<<20),@"safety_reports":@(1ULL<<21),@"behavior_reports":@(1ULL<<22),
        @"detection_reports":@(1ULL<<24),@"tls_trust":@(1ULL<<26),@"tls_pinning":@(1ULL<<27)};
    uint64_t retiredMask=0,activeMask=0;
    for(NSNumber *number in retired.allValues)retiredMask|=number.unsignedLongLongValue;
    NSMutableSet *registeredIdentities=[NSMutableSet set];
    for(NSDictionary *entry in CSClientGuardAllInterfaces()) {
        CHECK([entry[@"identity"] length]>0 && [entry[@"encodings"] count]>0 && [entry[@"capability"] unsignedLongLongValue]>0);
        CHECK(([entry[@"capability"] unsignedLongLongValue]&retiredMask)==0);
        CHECK(![registeredIdentities containsObject:entry[@"identity"]]);[registeredIdentities addObject:entry[@"identity"]];
    }
    for(NSDictionary *option in CSClientGuardOptions()) {
        uint64_t capability=[option[@"capability"] unsignedLongLongValue];
        CHECK((capability&retiredMask)==0 && !(activeMask&capability));activeMask|=capability;
        CHECK(retired[option[@"identifier"]]==nil);
        CHECK(!CSClientGuardSetting(CSClientGuardPreferenceKey(option[@"identifier"])));
        NSArray *entries=CSClientGuardInterfacesForCapability(capability);
        CHECK(entries.count==[option[@"interfaces"] count] && entries.count>0);
        for(NSDictionary *entry in entries)CHECK([option[@"interfaces"] containsObject:entry[@"identity"]]);
        NSDictionary *state=State(option[@"identifier"]);
        CHECK([state[@"installableInterfaces"] unsignedIntegerValue]+[state[@"diagnosticInterfaces"] unsignedIntegerValue]==[state[@"totalInterfaces"] unsignedIntegerValue]);
        for(NSDictionary *record in state[@"interfaceStates"])if([record[@"diagnosticOnly"] boolValue]) {
            CHECK([record[@"installationCode"] isEqual:@"diagnostic-only"] && ![record[@"installed"] boolValue]);
            CHECK([record[@"status"] isEqual:record[@"contract"]]);
        }
    }
    CHECK(__builtin_popcountll(activeMask)==CSClientGuardActiveCapabilityCount);
    for(NSString *identity in @[@"-[QIDevice identifierForVendor]",@"-[MMDeviceInfoManager deviceEnvironmentReport]",
        @"-[MMFPManager generateFingerprint]",@"-[MMAccountSafeManager checkAccountRiskLevel:]",@"-[MMAccountSafeManager currentRiskLevel]",
        @"-[MMAccountSafeManager syncSafetyPolicy:completion:]",@"-[MMFPManager reportDeviceToken:]",@"-[MMFPManager uploadFingerprintData:channel:]",
        @"-[MMAccountSafeManager uploadSafetyLog:]",@"-[MMBehaviorAnalytics reportAbnormalBehavior:]",@"-[MMBehaviorAnalytics flushSecurityEvents]",
        @"-[HMDTManager reportDetectionData:channel:]",@"-[MMSecureTransport evaluateServerTrust:forDomain:]",
        @"-[MMSecureTransport pinnedCertificates]",@"-[MMSecureTransport shouldPinRemoteCert:]"])
        CHECK(CSClientGuardInterfaceForIdentity(identity)==nil);
    CHECK(!CSClientGuardEvaluateCall((CSClientGuardCapability)(1ULL<<62),NO));
    CHECK(!CSClientGuardEvaluateCall((CSClientGuardCapability)(1ULL<<63),NO));
    CSClientGuardStart();CHECK(HookCount==0);
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"]==nil);
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"]==nil);
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_device_uuid"]==nil);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"配置总开关：关闭"]);
    // Historical settings are deliberately retained, but cannot publish a bit,
    // install an interface, produce a state row, or count as configured choices.
    for(NSString *identifier in retired)[defaults setBool:YES forKey:CSClientGuardPreferenceKey(identifier)];
    Configure(defaults,@[],NO);CHECK(HookCount==0);
    for(NSString *identifier in retired) {
        CSClientGuardCapability capability=[retired[identifier] unsignedLongLongValue];
        CHECK(State(identifier)==nil && CSClientGuardInterfacesForCapability(capability).count==0);
        CHECK(!CSClientGuardShouldApply(capability,NO) && !CSClientGuardEvaluateCall(capability,NO));
        CSClientGuardWithCheckScope(^{CHECK(!CSClientGuardShouldApply(capability,YES) && !CSClientGuardEvaluateCall(capability,YES));});
        CSClientGuardSetSetting(CSClientGuardPreferenceKey(identifier),NO);
        CHECK([[defaults objectForKey:CSClientGuardPreferenceKey(identifier)] isEqual:@YES]);
    }
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"目录 25 项，配置开启 0 项，策略发布 0 项"]);
    CHECK([CSClientGuardDiagnosticSummary() rangeOfString:@"siri.plist"].location==NSNotFound);
    CSClientGuardSetSetting(@"not-a-guard-setting",YES);CHECK(![defaults objectForKey:@"not-a-guard-setting"]);
    [defaults setObject:@"YES" forKey:CSClientGuardEnabledKey];CSClientGuardRefresh();CHECK(HookCount==0);
    [defaults setObject:@2 forKey:CSClientGuardEnabledKey];CSClientGuardRefresh();CHECK(HookCount==0);
    [defaults setObject:@"invalid" forKey:CSClientGuardScopedKey];CHECK(CSClientGuardSetting(CSClientGuardScopedKey));
    [defaults setBool:YES forKey:CSClientGuardEnabledKey];[defaults setBool:YES forKey:CSClientGuardPreferenceKey(@"environment")];
    __block NSUInteger preparationCalls=0;
    CSClientGuardBeforeRefreshResourcesForTesting(^{
        preparationCalls++;dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{CSClientGuardSetSetting(CSClientGuardEnabledKey,NO);});
    });
    CSClientGuardRefresh();CHECK(preparationCalls==1 && !CSClientGuardSetting(CSClientGuardEnabledKey));
    CHECK(!CSClientGuardShouldApply(CSClientGuardEnvironment,NO) && HookCount==0);
    CSClientGuardRunQueryTests();
    CSClientGuardUseTestDefaults(defaults,hostPath,root);
    Configure(defaults,@[@"crash_block",@"crash_monitor",@"safe_mode",@"system_vendor_id"],NO);
    NSUInteger installed=HookCount;CSClientGuardRefresh();CHECK(HookCount==installed);
    id block=[blockHost new],crash=[crashHost new],safe=[safeHost new],device=[systemHost new];
    CHECK(BooleanCall(block,@selector(start),charMode) && BlockCalls==0);
    CHECK(BooleanCall(crash,@selector(install),charMode) && InstallCalls==0);
    SetMonitoring(crash,charMode,7);CHECK(MonitoringCalls==0);
    CHECK(!BooleanCall(safe,@selector(shouldEnterSafeMode),charMode) && SafeCalls==0);
    CHECK([[[device identifierForVendor] UUIDString] isEqual:@"11111111-1111-1111-1111-111111111111"]);
    NSUInteger vendorBefore=VendorCalls;
    NSUUID *identifier=ScopedIdentifier(device);
    CHECK([identifier isKindOfClass:NSUUID.class] && VendorCalls==vendorBefore+1);
    CHECK(![identifier.UUIDString isEqual:@"11111111-1111-1111-1111-111111111111"]);
    CHECK([ScopedIdentifier(device) isEqual:identifier]);CSClientGuardRefresh();CHECK([ScopedIdentifier(device) isEqual:identifier]);
    CHECK([defaults objectForKey:@"RG_FAKE_IDFV"]==nil && [defaults objectForKey:@"com.wechat.enhance.backup.installationID"]==nil);
    CHECK([CSClientGuardStatuses()[@"-[UIDevice identifierForVendor]"] hasPrefix:@"已安装"]);
    CSClientGuardSetSetting(CSClientGuardEnabledKey,NO);
    CHECK(!BooleanCall(block,@selector(start),charMode) && BlockCalls==1);
    CHECK(!BooleanCall(crash,@selector(install),charMode) && InstallCalls==1);
    SetMonitoring(crash,charMode,7);CHECK(MonitoringCalls==1 && LastMonitoring==(charMode?1:7));
    CHECK(BooleanCall(safe,@selector(shouldEnterSafeMode),charMode) && SafeCalls==1);
    CHECK([[ScopedIdentifier(device) UUIDString] isEqual:@"11111111-1111-1111-1111-111111111111"]);
    Configure(defaults,@[@"system_vendor_id"],NO);
    CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO) && !CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));
    CSClientGuardWithCheckScope(^{
        CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));
        CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"system_vendor_id"),NO);
        CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));
        CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"system_vendor_id"),YES);
        CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));
    });
    CSClientGuardRefresh();CHECK([ScopedIdentifier(device) isEqual:identifier]);
    Configure(defaults,@[@"environment"],YES);
    CSClientGuardWithCheckScope(^{
        CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"system_vendor_id"),YES);CSClientGuardRefresh();
        CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));
    });
    CSClientGuardWithCheckScope(^{CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,YES));});
    CSClientGuardWithoutOverrides(^{CHECK([[ScopedIdentifier(device) UUIDString] isEqual:@"11111111-1111-1111-1111-111111111111"]);});
    [defaults setObject:@"invalid" forKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"];CSClientGuardRefresh();
    CHECK([[ScopedIdentifier(device) UUIDString] isEqual:@"11111111-1111-1111-1111-111111111111"]);
    CHECK([[defaults objectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"] isEqual:@"invalid"]);
    [defaults setObject:identifier.UUIDString forKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"];
    Configure(defaults,@[@"jailbreak_paths",@"url_schemes",@"extended_identity",@"device_summaries",@"system_vendor_id"],NO);
    for(NSNumber *number in @[@(CSClientGuardJailbreakPaths),@(CSClientGuardURLSchemes),@(CSClientGuardExtendedIdentity),@(CSClientGuardDeviceSummaries),@(CSClientGuardSystemVendorID)]) {
        CSClientGuardCapability capability=number.unsignedLongLongValue;
        CHECK(CSClientGuardShouldApply(capability,NO) && !CSClientGuardShouldApply(capability,YES));
        CSClientGuardWithCheckScope(^{CHECK(CSClientGuardShouldApply(capability,YES));});
    }
    NSUUID *advertising=CSClientGuardIdentityUUID(@"advertising"),*deviceUUID=CSClientGuardIdentityUUID(@"device");
    CHECK(advertising && deviceUUID && [State(@"extended_identity")[@"resourceReady"] boolValue]);
    CHECK([CSClientGuardIdentityUUID(@"vendor") isEqual:identifier] && CSClientGuardIdentityUUID(@"unknown")==nil);
    CSClientGuardRefresh();CHECK([advertising isEqual:CSClientGuardIdentityUUID(@"advertising")] && [deviceUUID isEqual:CSClientGuardIdentityUUID(@"device")]);
    Configure(defaults,@[@"extended_identity"],NO);CHECK([CSClientGuardIdentityUUID(@"vendor") isEqual:identifier]);
    [defaults setObject:@"invalid" forKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"];CSClientGuardRefresh();
    CHECK(CSClientGuardIdentityUUID(@"advertising")==nil && ![State(@"extended_identity")[@"resourceReady"] boolValue]);
    CHECK([[defaults objectForKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"] isEqual:@"invalid"]);
    [defaults setObject:advertising.UUIDString forKey:@"com.wechat.enhance.client_guard.local_advertising_uuid"];CSClientGuardRefresh();
    CHECK([advertising isEqual:CSClientGuardIdentityUUID(@"advertising")]);
    CSClientGuardRecordStatus(@"-[CSGuardInvalidFixture unexpected]",@"接口签名不兼容，未安装");
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"-[CSGuardInvalidFixture unexpected]：目标接口存在，ABI 签名尚未核实，未安装"]);
    IMP prior=NULL;NSUInteger before=HookCount;
    CHECK(!CSClientGuardInstallHook(@"CSGuardInvalidFixture",@"unexpected",NO,"B@:",imp_implementationWithBlock(^bool(__unused id object){return true;}),&prior));
    CHECK(HookCount==before && [[CSGuardInvalidFixture new] unexpected]==1.5);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"-[CSGuardInvalidFixture unexpected]：目标接口存在，签名不兼容，未安装"]);
    CHECK(!CSClientGuardInstallHook(@"CSGuardAbsentClass",@"nothing",NO,"v@:",imp_implementationWithBlock(^(__unused id object){}),&prior));
    CHECK(HookCount==before);
    // Emergency/context failures prevent even lazy local identity creation.
    [defaults removeObjectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"];
    NSURL *marker=[root URLByAppendingPathComponent:@"Preferences/WeChatImprove/ClientGuard/disabled"];
    CHECK([NSFileManager.defaultManager createDirectoryAtURL:marker.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]);
    CHECK([NSData.data writeToURL:marker atomically:YES]);
    NSUInteger markerHooks=HookCount;Configure(defaults,@[@"system_vendor_id"],NO);
    CHECK(HookCount==markerHooks && !CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO));
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"]==nil && CSClientGuardIdentityUUID(@"vendor")==nil);
    CHECK([NSFileManager.defaultManager removeItemAtURL:marker error:NULL]);
    CSClientGuardRefresh();CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO));
    [defaults removeObjectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"];
    CSClientGuardUseTestDefaults(defaults,hostPath,[NSURL URLWithString:@"https://invalid.example/Library"]);
    Configure(defaults,@[@"system_vendor_id"],NO);
    CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO));
    CHECK([defaults objectForKey:@"com.wechat.enhance.client_guard.local_vendor_uuid"]==nil);
    CHECK([CSClientGuardStatuses()[@"本机停用标记"] containsString:@"无法确认"]);
    CSClientGuardUseTestDefaults(defaults,@"",root);Configure(defaults,@[@"system_vendor_id"],NO);
    CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO) && CSClientGuardIdentityUUID(@"vendor")==nil);
    CSClientGuardUseTestDefaults(defaults,hostPath,root);CSClientGuardRefresh();
    CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO));
    for(NSDictionary *option in CSClientGuardOptions()) {
        NSDictionary *state=State(option[@"identifier"]);
        CHECK([option[@"section"] length]>0 && option[@"sectionOrder"] && option[@"order"] &&
            option[@"scopedQuery"] && option[@"strictScope"] && option[@"restartRequired"] && option[@"dependencies"] &&
            [option[@"resource"] length]>0 && [option[@"interfaces"] count]>0 && state[@"observed"] && state[@"interfaceStates"]);
    }
    NSDictionary *vendorInterface=InterfaceState(@"system_vendor_id",@"-[UIDevice identifierForVendor]");
    CHECK([vendorInterface[@"actualEncoding"] containsString:@"@"] && [vendorInterface[@"attemptedEncoding"] isEqual:@"@@:"]);
    CHECK([vendorInterface[@"availabilityCode"] isEqual:@"available"] && [vendorInterface[@"installationCode"] isEqual:@"installed"]);
    CHECK([State(@"system_vendor_id")[@"fullyInstalled"] boolValue]);
    Configure(defaults,@[@"crash_block"],NO);CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"crash_block"),NO);
    CHECK([State(@"crash_block")[@"restartPending"] boolValue]);
    Configure(defaults,@[@"environment"],NO);DrainRefreshQueue();
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"environment"),NO);CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"environment"),YES);
    CHECK(!CSClientGuardShouldApply(CSClientGuardEnvironment,NO));DrainRefreshQueue();CHECK(CSClientGuardShouldApply(CSClientGuardEnvironment,NO));
    // The retained CCData slot has no live fixture, so counters are deterministic.
    Configure(defaults,@[@"cc_data"],YES);
    CHECK([State(@"cc_data")[@"observed"] unsignedLongLongValue]==0);
    CHECK(CSClientGuardEvaluateCall(CSClientGuardCCData,NO));
    CHECK([State(@"cc_data")[@"lastOutcome"] isEqual:@"尚无完成记录"]);
    CSClientGuardRecordOutcome(CSClientGuardCCData,CSClientGuardCallApplied);
    NSDictionary *counterBefore=State(@"cc_data");
    dispatch_apply(1000,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^(__unused size_t index){
        if(CSClientGuardEvaluateCall(CSClientGuardCCData,NO))CSClientGuardRecordOutcome(CSClientGuardCCData,CSClientGuardCallApplied);
    });
    NSDictionary *counterAfter=State(@"cc_data");
    CHECK([counterAfter[@"observed"] unsignedLongLongValue]-[counterBefore[@"observed"] unsignedLongLongValue]==1000);
    CHECK([counterAfter[@"applied"] unsignedLongLongValue]-[counterBefore[@"applied"] unsignedLongLongValue]==1000);
    CHECK([counterAfter[@"fallback"] isEqual:counterBefore[@"fallback"]]);
    CHECK(!CSClientGuardEvaluateCall(CSClientGuardCCData,YES));
    CSClientGuardWithoutOverrides(^{CHECK(!CSClientGuardEvaluateCall(CSClientGuardCCData,NO));});
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"cc_data"),NO);CHECK(!CSClientGuardEvaluateCall(CSClientGuardCCData,NO));
    NSDictionary *rejected=State(@"cc_data");
    CHECK([rejected[@"outcomes"][@(CSClientGuardCallOutOfScope)] unsignedLongLongValue]>0);
    CHECK([rejected[@"outcomes"][@(CSClientGuardCallBypassed)] unsignedLongLongValue]>0);
    CHECK([rejected[@"outcomes"][@(CSClientGuardCallDisabled)] unsignedLongLongValue]>0);
    CSClientGuardDiagnosticSummary();CSClientGuardSessionSnapshot();CHECK([State(@"cc_data")[@"observed"] isEqual:rejected[@"observed"]]);
    CHECK(!CSClientGuardEvaluateCall((CSClientGuardCapability)(CSClientGuardCCData|CSClientGuardSystemVendorID),NO));
    // Unrelated preferences do not prepare resources or poll the emergency file;
    // explicit and foreground refreshes still recheck it without setting changes.
    Configure(defaults,@[@"system_vendor_id"],NO);DrainRefreshQueue();
    NSDictionary *sessionBefore=CSClientGuardSessionSnapshot();NSUInteger installedBefore=HookCount;
    CHECK([NSData.data writeToURL:marker atomically:YES]);[defaults setObject:@"unrelated" forKey:@"test.other.module"];
    [NSNotificationCenter.defaultCenter postNotificationName:NSUserDefaultsDidChangeNotification object:defaults];DrainRefreshQueue();
    CHECK([CSClientGuardSessionSnapshot()[@"resourcePreparations"] isEqual:sessionBefore[@"resourcePreparations"]]);
    CHECK([CSClientGuardSessionSnapshot()[@"refreshes"] isEqual:sessionBefore[@"refreshes"]] && HookCount==installedBefore);
    CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO));
    CSClientGuardRefresh();CHECK(!CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO) && ![State(@"system_vendor_id")[@"resourceReady"] boolValue]);
    CHECK([NSFileManager.defaultManager removeItemAtURL:marker error:NULL]);
    [NSNotificationCenter.defaultCenter postNotificationName:@"UIApplicationDidBecomeActiveNotification" object:nil];DrainRefreshQueue();
    CHECK(CSClientGuardShouldApply(CSClientGuardSystemVendorID,NO) && [State(@"system_vendor_id")[@"resourceReady"] boolValue]);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"friend_scope"),YES);DrainRefreshQueue();CHECK([State(@"friend_scope")[@"dependencyReady"] boolValue]);
    // Inspect real runtime metadata without inventing an implementation when
    // only a class method exists. Presence, ABI support and Hook installation
    // are separate states, including when methods appear after an attempt.
    NSDictionary *unattempted=[State(@"basic_data")[@"interfaceStates"] firstObject];
    CHECK(![unattempted[@"classFound"] boolValue] && ![unattempted[@"methodFound"] boolValue]);
    CHECK([unattempted[@"availabilityCode"] isEqual:@"class-missing"] && [unattempted[@"installationCode"] isEqual:@"not-attempted"]);
    Configure(defaults,@[@"basic_data"],NO);
    NSDictionary *absent=[State(@"basic_data")[@"interfaceStates"] firstObject];
    CHECK([absent[@"installationCode"] isEqual:@"class-missing"] && ![absent[@"oppositeMethodAvailable"] boolValue]);
    CHECK([State(@"basic_data")[@"installation"] containsString:@"未找到目标类"]);
    Class deviceInfo=objc_allocateClassPair(NSObject.class,"MMDeviceInfoManager",0);
    CHECK(deviceInfo!=Nil);
    CHECK(class_addMethod(object_getClass(deviceInfo),NSSelectorFromString(@"isJailbrokenDevice"),(IMP)ClassOnlyEnvironmentCheck,"B@:"));
    objc_registerClassPair(deviceInfo);
    NSUInteger beforeOpposite=HookCount;
    Configure(defaults,@[@"device_checks"],NO);
    CHECK(HookCount==beforeOpposite);
    NSArray *deviceRecords=State(@"device_checks")[@"interfaceStates"];
    NSDictionary *opposite=deviceRecords[0],*missing=deviceRecords[1];
    CHECK([opposite[@"classFound"] boolValue] && ![opposite[@"methodFound"] boolValue] && [opposite[@"oppositeMethodAvailable"] boolValue]);
    CHECK([opposite[@"availabilityCode"] isEqual:@"opposite-method-only"] && [opposite[@"oppositeEncoding"] isEqual:@"B@:"]);
    CHECK([opposite[@"installationCode"] isEqual:@"opposite-method-only"] && ![opposite[@"installed"] boolValue]);
    CHECK([missing[@"classFound"] boolValue] && ![missing[@"methodFound"] boolValue] && ![missing[@"oppositeMethodAvailable"] boolValue]);
    CHECK([missing[@"availabilityCode"] isEqual:@"method-missing"] && [missing[@"installationCode"] isEqual:@"method-missing"]);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"同名类方法编码：B@:；仅供核对，不自动接入"]);
    CHECK(class_addMethod(deviceInfo,NSSelectorFromString(@"isJailbrokenDevice"),(IMP)ClassOnlyEnvironmentCheck,"B@:"));
    NSDictionary *nowAvailable=[State(@"device_checks")[@"interfaceStates"] firstObject];
    CHECK([nowAvailable[@"availabilityCode"] isEqual:@"available"] && [nowAvailable[@"installationCode"] isEqual:@"available-not-installed"]);
    CHECK([nowAvailable[@"status"] containsString:@"请刷新重检"] && HookCount==beforeOpposite);
    CSClientGuardRefresh();
    CHECK(HookCount==beforeOpposite+1 && [State(@"device_checks")[@"installationCode"] isEqual:@"partial"]);
    CHECK([State(@"device_checks")[@"installedInterfaces"] unsignedIntegerValue]==1 && ![State(@"device_checks")[@"fullyInstalled"] boolValue]);
    Class cache=objc_allocateClassPair(NSObject.class,"MMClientCacheManager",0);
    CHECK(cache!=Nil);
    CHECK(class_addMethod(cache,NSSelectorFromString(@"getBasicData"),(IMP)IncompatibleBasicData,"d@:"));
    objc_registerClassPair(cache);
    Configure(defaults,@[@"basic_data"],NO);
    NSDictionary *incompatible=[State(@"basic_data")[@"interfaceStates"] firstObject];
    CHECK([incompatible[@"classFound"] boolValue] && [incompatible[@"methodFound"] boolValue]);
    CHECK([incompatible[@"availabilityCode"] isEqual:@"signature-unsupported"] && [incompatible[@"installationCode"] isEqual:@"signature-unsupported"]);
    CHECK([incompatible[@"actualEncoding"] isEqual:@"d@:"] && ![incompatible[@"installed"] boolValue]);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"配置开启 1 项，策略发布 1 项"]);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"至少一个接口已安装"]);
    CHECK(![State(@"environment")[@"configured"] boolValue] && [State(@"environment")[@"installedInterfaces"] unsignedIntegerValue]>0);
    // Keep exact identity checks for evidence, while adapter admission and
    // diagnostics use the minimum marketing version and ignore build numbers.
    CSClientGuardUseTestHostVersion(@"8.0.80",@"8.0.80.34");
    CHECK(CSClientGuardHostMatches(@"8.0.80",@"8.0.80.34"));
    CHECK(!CSClientGuardHostMatches(@"8.0.79",@"8.0.80.34") && !CSClientGuardHostMatches(@"8.0.80",@"8.0.80.35"));
    CHECK(CSClientGuardHostVersionIsAtLeast(@"8.0.80"));
    CHECK([CSClientGuardSessionSnapshot()[@"version"] isEqual:@"8.0.80"] && [CSClientGuardSessionSnapshot()[@"build"] isEqual:@"8.0.80.34"]);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"宿主：8.0.80 (8.0.80.34)"]);
    NSArray *verifiedDevice=State(@"device_checks")[@"interfaceStates"];
    CHECK([verifiedDevice[2][@"identity"] isEqual:@"+[JailBreakHelper JailBroken]"] && [verifiedDevice[3][@"identity"] isEqual:@"-[JailBreakHelper IsJailBreak]"]);
    CHECK([verifiedDevice[2][@"verifiedHostBuild"] isEqual:@"8.0.80.34"] && [verifiedDevice[2][@"hostMatched"] boolValue]);
    CHECK([verifiedDevice[2][@"minimumHostVersion"] isEqual:@"8.0.80"] && verifiedDevice[2][@"supportedHostBuild"]==nil);
    CHECK([verifiedDevice[2][@"expectedEncodings"] containsObject:@"B@:"]);
    NSArray *verifiedDetection=State(@"detection_results")[@"interfaceStates"];
    CHECK([verifiedDetection[2][@"identity"] isEqual:@"-[WCSHmdtMgr isHmdtEnable]"] && [verifiedDetection[3][@"identity"] isEqual:@"-[WCSHmdtMgr startTask:behaviorID:config:]"]);
    CHECK([verifiedDetection[3][@"verifiedHostBuild"] isEqual:@"8.0.80.34"] && [verifiedDetection[3][@"hostMatched"] boolValue]);
    CHECK([verifiedDetection[3][@"expectedEncodings"] containsObject:@"v@:I@^{TaskConfig=I}"]);
    // Intentional passthrough entries stay in the catalog and contract output,
    // while only the single supported adapter contributes to installation.
    Class security=objc_allocateClassPair(NSObject.class,"SecModuleManager",0);CHECK(security!=Nil);
    CHECK(class_addMethod(object_getClass(security),NSSelectorFromString(@"getSecInfo:"),(IMP)DiagnosticCollection,"@@:@"));
    CHECK(class_addMethod(object_getClass(security),NSSelectorFromString(@"doGetSecInfo"),(IMP)DiagnosticOriginal,"v@:"));
    objc_registerClassPair(security);
    Configure(defaults,@[@"security_collection"],NO);
    NSDictionary *collectionState=State(@"security_collection");
    // Include the verified extension getter: it returns empty/nil-literal text
    // rather than the module JSON adapted by getSecInfo:, so it stays a NOTE.
    NSArray *collectionNotes=@[@"+[SecModuleManager doGetSecInfo]",@"+[SecModuleManager setIsAlreadyGet:]",
        @"+[SecModuleManager getSecExtendInfoWithScene:]"];
    NSMutableSet *expectedCollectionIdentities=[NSMutableSet setWithArray:collectionNotes];
    [expectedCollectionIdentities addObject:@"+[SecModuleManager getSecInfo:]"];
    NSMutableSet *actualCollectionIdentities=[NSMutableSet set];
    for(NSDictionary *record in collectionState[@"interfaceStates"])[actualCollectionIdentities addObject:record[@"identity"]];
    CHECK([actualCollectionIdentities isEqual:expectedCollectionIdentities]);
    CHECK([collectionState[@"totalInterfaces"] unsignedIntegerValue]==expectedCollectionIdentities.count);
    CHECK([collectionState[@"installableInterfaces"] unsignedIntegerValue]==1 && [collectionState[@"diagnosticInterfaces"] unsignedIntegerValue]==collectionNotes.count);
    for(NSString *identity in collectionNotes) {
        NSDictionary *record=InterfaceState(@"security_collection",identity);
        CHECK([record[@"diagnosticOnly"] boolValue] && [record[@"installationCode"] isEqual:@"diagnostic-only"]);
        CHECK([record[@"status"] isEqual:record[@"contract"]]);
    }
    CHECK([collectionState[@"installedInterfaces"] unsignedIntegerValue]==1 && [collectionState[@"fullyInstalled"] boolValue]);
    CHECK([collectionState[@"installationCode"] isEqual:@"installed"]);
    NSString *collectionProgress=[NSString stringWithFormat:@"已安装 1/1 个接口；保留透传 %lu 个接口",(unsigned long)collectionNotes.count];
    CHECK([collectionState[@"installation"] containsString:collectionProgress]);
    CHECK(![collectionState[@"installation"] containsString:@"刷新重检"]);
    NSString *diagnosticIdentity=@"+[SecModuleManager doGetSecInfo]";
    NSDictionary *note=InterfaceState(@"security_collection",diagnosticIdentity);
    CHECK([note[@"availabilityCode"] isEqual:@"available"] && [note[@"diagnosticOnly"] boolValue]);
    CHECK([note[@"installationCode"] isEqual:@"diagnostic-only"] && ![note[@"installed"] boolValue]);
    Method diagnosticMethod=class_getClassMethod(security,NSSelectorFromString(@"doGetSecInfo"));
    IMP diagnosticPredecessor=method_getImplementation(diagnosticMethod),rejectedOriginal=NULL;
    NSUInteger beforeRejectedHook=HookCount;
    CHECK(!CSClientGuardInstallRegisteredHook(diagnosticIdentity,
        imp_implementationWithBlock(^(__unused id object){CHECK(NO);}),&rejectedOriginal));
    CHECK(rejectedOriginal==NULL && HookCount==beforeRejectedHook && method_getImplementation(diagnosticMethod)==diagnosticPredecessor);
    CHECK([CSClientGuardStatuses()[diagnosticIdentity] isEqual:note[@"contract"]]);
    ((void(*)(id,SEL))objc_msgSend)(security,NSSelectorFromString(@"doGetSecInfo"));CHECK(DiagnosticCalls==1);
    NSString *contractSummary=CSClientGuardDiagnosticSummary();
    CHECK([contractSummary containsString:collectionProgress]);
    CHECK([contractSummary containsString:[@"接口契约：" stringByAppendingString:note[@"contract"]]]);
    CHECK([contractSummary containsString:@"接口契约：未核实 XML 字段结构"]);
    CSClientGuardUseTestHostVersion(@"8.0.80",@"8.0.80.35");
    CHECK(!CSClientGuardHostMatches(@"8.0.80",@"8.0.80.34"));
    CHECK([State(@"device_checks")[@"interfaceStates"][2][@"hostMatched"] boolValue]);
    CHECK([CSClientGuardDiagnosticSummary() containsString:@"此目标支持宿主：微信 8.0.80 及以上"]);
    CSClientGuardUseTestHostVersion(@"8.0.80",nil);
    CHECK(!CSClientGuardHostMatches(@"8.0.80",@"8.0.80.34"));
    CHECK(CSClientGuardHostVersionIsAtLeast(@"8.0.80"));
    for (NSString *version in @[@"8.0.80", @"8.0.81", @"8.0.100", @"9.0.0"]) {
        CSClientGuardUseTestHostVersion(version,@"any-build");
        CHECK(CSClientGuardHostVersionIsAtLeast(@"8.0.80"));
        CHECK([State(@"device_checks")[@"interfaceStates"][2][@"hostMatched"] boolValue]);
    }
    for (NSString *version in @[@"8.0.79", @"8.0.79.999", @"8.0", @"8..80", @"8.0.80beta", @"8.0.80.", @""]) {
        CSClientGuardUseTestHostVersion(version,@"8.0.80.34");
        CHECK(!CSClientGuardHostVersionIsAtLeast(@"8.0.80"));
        CHECK(![State(@"device_checks")[@"interfaceStates"][2][@"hostMatched"] boolValue]);
    }
    CSClientGuardUseTestHostVersion(nil,nil);
    [defaults removePersistentDomainForName:suite];[NSFileManager.defaultManager removeItemAtURL:root error:NULL];
    NSLog(@"ClientGuard runtime: %lu assertions, %@ ABI passed",(unsigned long)Assertions,charMode?@"char/bool-setter":@"bool/int-setter");
}return 0;}
