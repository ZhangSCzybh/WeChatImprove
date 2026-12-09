#import <Foundation/Foundation.h>
#import <objc/message.h>
#import "CSClientGuardInterfaceRegistry.h"
#include <stdbool.h>
#include <limits.h>

static NSUInteger Assertions,HookCount,ModuleOriginals,CollectionOriginals,JailOriginals;
static NSUInteger AppOriginals,FileOriginals,CrashOriginals,LagOriginals,CrashCompletions,LagCompletions;
static NSUInteger MonitorOriginals,PluginStarts;
static id ModuleReply,JSONReply,LastArgument,LastScene,LastFile;
static unsigned int LastOffset,LastSize,LastSequence;
static BOOL ThrowOriginal,ThrowCompletion,LastMonitorArgument;
static NSException *ExpectedException;
#define CHECK(...) do {Assertions++;if(!(__VA_ARGS__)){fprintf(stderr,"Security FAIL %d: %s\n",__LINE__,#__VA_ARGS__);exit(1);}}while(0)

void CSClientGuardTestHookMessage(Class cls,SEL selector,IMP replacement,IMP *original) {
    Method method=class_getInstanceMethod(cls,selector);*original=method_getImplementation(method);
    if(!class_addMethod(cls,selector,replacement,method_getTypeEncoding(method)))method_setImplementation(method,replacement);
    HookCount++;
}
static Class HostClass(NSString *name,Class parent) {
    Class cls=objc_allocateClassPair(parent?:NSObject.class,name.UTF8String,0);
    CHECK(cls!=Nil);objc_registerClassPair(cls);return cls;
}
static void Add(Class cls,NSString *selector,IMP method,const char *encoding,BOOL classMethod) {
    CHECK(class_addMethod(classMethod?object_getClass(cls):cls,NSSelectorFromString(selector),method,encoding));
}
static void RaiseOriginal(void) {if(ThrowOriginal)@throw ExpectedException;}
static id OriginalModules(id object,SEL selector) {
    (void)object;(void)selector;ModuleOriginals++;RaiseOriginal();return ModuleReply;
}
static int OriginalWrongModuleABI(id object,SEL selector) {(void)object;(void)selector;return 73;}
static id InstanceImages(id object,SEL selector) {(void)object;(void)selector;return @"instance untouched";}
static id OriginalCollection(id object,SEL selector,id scene) {
    (void)object;(void)selector;CollectionOriginals++;LastScene=scene;RaiseOriginal();return JSONReply;
}
static bool OriginalJail(id object,SEL selector,id argument) {
    (void)object;(void)selector;JailOriginals++;LastArgument=argument;RaiseOriginal();return true;
}
static bool OriginalDebug(id object,SEL selector) {(void)object;(void)selector;return true;}
static int OriginalRoot(id object,SEL selector) {(void)object;(void)selector;return 7;}
static void OriginalApp(id object,SEL selector,id argument) {
    (void)object;(void)selector;AppOriginals++;LastArgument=argument;RaiseOriginal();
}
static void OriginalFile(id object,SEL selector,id argument,id file,unsigned int offset,unsigned int size,unsigned int sequence) {
    (void)object;(void)selector;FileOriginals++;LastArgument=argument;LastFile=file;
    LastOffset=offset;LastSize=size;LastSequence=sequence;RaiseOriginal();
}
static void OriginalCrash(id object,SEL selector) {(void)object;(void)selector;CrashOriginals++;RaiseOriginal();}
static void OriginalLag(id object,SEL selector) {(void)object;(void)selector;LagOriginals++;RaiseOriginal();}
static void CrashFinished(id object,SEL selector) {
    (void)object;(void)selector;CrashCompletions++;if(ThrowCompletion)@throw ExpectedException;
}
static void LagFinished(id object,SEL selector) {
    (void)object;(void)selector;LagCompletions++;if(ThrowCompletion)@throw ExpectedException;
}
static bool WrongFinished(id object,SEL selector) {(void)object;(void)selector;CrashCompletions++;return true;}
static bool OriginalMonitorWithArgument(id object,SEL selector,bool argument) {
    (void)object;(void)selector;MonitorOriginals++;LastMonitorArgument=argument;RaiseOriginal();return true;
}
static bool OriginalMonitor(id object,SEL selector) {
    (void)object;(void)selector;MonitorOriginals++;RaiseOriginal();return true;
}
static void OriginalMonitorVoid(id object,SEL selector) {(void)object;(void)selector;MonitorOriginals++;RaiseOriginal();}
static bool OriginalPluginStart(id object,SEL selector) {(void)object;(void)selector;PluginStarts++;return true;}
static id ObjectCall(id object,NSString *selector) {return ((id(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(selector));}
static id CollectionCall(id object,id scene) {return ((id(*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(@"getSecInfo:"),scene);}
static bool BoolCall(id object,NSString *selector) {return ((bool(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(selector));}
static bool JailCall(id object,id argument) {return ((bool(*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(@"HasInstallJailbreakPlugin:"),argument);}
static void VoidCall(id object,NSString *selector) {((void(*)(id,SEL))objc_msgSend)(object,NSSelectorFromString(selector));}
static void AppCall(id object,id argument) {((void(*)(id,SEL,id))objc_msgSend)(object,NSSelectorFromString(@"reportAppList:"),argument);}
static void FileCall(id object,id argument,id file) {
    ((void(*)(id,SEL,id,id,unsigned int,unsigned int,unsigned int))objc_msgSend)
        (object,NSSelectorFromString(@"reportFileConsistency:fileName:offset:bufferSize:seq:"),argument,file,UINT_MAX,UINT_MAX-1,UINT_MAX-2);
}
static NSDictionary *State(CSClientGuardCapability capability) {
    for(NSDictionary *state in CSClientGuardCapabilityStates())
        if([state[@"capability"] unsignedLongLongValue]==capability)return state;
    return @{};
}
static uint64_t Metric(CSClientGuardCapability capability,NSString *key) {return [State(capability)[key] unsignedLongLongValue];}
static NSDictionary *Interface(CSClientGuardCapability capability,NSString *identity) {
    for(NSDictionary *record in State(capability)[@"interfaceStates"])
        if([record[@"identity"] isEqual:identity])return record;
    return @{};
}
static void Configure(NSUserDefaults *defaults) {
    [defaults setBool:YES forKey:CSClientGuardEnabledKey];
    uint64_t enabled=CSClientGuardImages|CSClientGuardDeviceChecks|CSClientGuardSecurityCollection|
        CSClientGuardClientReports|CSClientGuardCrashReports|CSClientGuardExtendedMonitoring;
    for(NSDictionary *row in CSClientGuardOptions())
        [defaults setBool:([row[@"capability"] unsignedLongLongValue]&enabled)!=0
            forKey:CSClientGuardPreferenceKey(row[@"identifier"])];
    CSClientGuardRefresh();
}

int main(int argc,const char **argv) {@autoreleasepool {
    NSString *acceptedVersion=@"8.0.81";
    for (int index=1;index<argc;index++)
        if (!strncmp(argv[index],"--host=",7)) acceptedVersion=[NSString stringWithUTF8String:argv[index]+7];
    Class jailClass=HostClass(@"JailBreakHelper",Nil);id jail=[jailClass new];
    Add(jailClass,@"HasInstallJailbreakPlugin:",(IMP)OriginalJail,"B@:@",NO);
    Class modules=HostClass(@"SecModuleManager",Nil);
    for(NSString *name in @[@"jailbreakModules",@"suspiciousModules",@"getJailbreakSuspiciousModules",@"getSuspiciousProcessModules"])
        Add(modules,name,(IMP)OriginalModules,"@@:",YES);
    Add(modules,@"getSuspiciousProcessModulesByDyld",(IMP)OriginalWrongModuleABI,"i@:",YES);
    Add(modules,@"getSecInfo:",(IMP)OriginalCollection,"@@:@",YES);
    Class environment=HostClass(@"TSEnvironment",Nil);id environmentInstance=[environment new];
    Add(environment,@"loadedImageNames",(IMP)OriginalModules,"@@:",YES);
    Add(environment,@"loadedImageNames",(IMP)InstanceImages,"@@:",NO);
    Add(environment,@"isBeingDebugged",(IMP)OriginalDebug,"B@:",YES);
    Add(environment,@"rootFlag",(IMP)OriginalRoot,"i@:",YES);
    Class clientClass=HostClass(@"ClientCheckMgr",Nil);id client=[clientClass new];
    Add(clientClass,@"reportAppList:",(IMP)OriginalApp,"v@:@",NO);
    Add(clientClass,@"reportFileConsistency:fileName:offset:bufferSize:seq:",(IMP)OriginalFile,"v@:@@III",NO);
    Class safeClass=HostClass(@"MMSafeModeMgr",Nil);id safe=[safeClass new];
    Add(safeClass,@"doCrashReport",(IMP)OriginalCrash,"v@:",NO);Add(safeClass,@"doLagReport",(IMP)OriginalLag,"v@:",NO);
    Add(safeClass,@"onCrashReportFinished",(IMP)CrashFinished,"v@:",NO);Add(safeClass,@"onLagReportFinished",(IMP)LagFinished,"v@:",NO);
    Class badClass=HostClass(@"GuardSecurityBadCompletion",safeClass);id bad=[badClass new];
    Add(badClass,@"onCrashReportFinished",(IMP)WrongFinished,"B@:",NO);
    Class monitorClass=HostClass(@"WCCrashBlockMonitor",Nil);id monitor=[monitorClass new];
    Add(monitorClass,@"installKSCrash:",(IMP)OriginalMonitorWithArgument,"B@:B",NO);
    for(NSString *name in @[@"enableBlockMonitor",@"startBlockMonitor",@"startTrackCPU"])
        Add(monitorClass,name,(IMP)OriginalMonitorVoid,"v@:",NO);
    Class memoryClass=HostClass(@"WCMemoryStatPlugin",Nil);id memory=[memoryClass new];
    for(NSString *name in @[@"startVMRegionsLogging",@"startMemoryLogging",@"enableAllocationsLogger",@"enableLeaksChecker"])
        Add(memoryClass,name,(IMP)OriginalMonitor,"B@:",NO);
    Add(memoryClass,@"start",(IMP)OriginalPluginStart,"B@:",NO);

    NSString *suite=[@"ClientGuardSecurity." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    NSURL *root=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:suite] isDirectory:YES];
    CSClientGuardUseTestDefaults(defaults,[root URLByAppendingPathComponent:@"Host.app"].path,root);
    CSClientGuardUseTestHostVersion(@"8.0.79",@"8.0.80.34");CSClientGuardStart();Configure(defaults);
    CHECK(HookCount==0);
    CHECK(![Interface(CSClientGuardSecurityCollection,@"+[SecModuleManager getSecInfo:]")[@"hostMatched"] boolValue]);
    for (NSString *version in @[@"8.0.79.999", @"8.0", @"8..81", @"8.0.81beta", @"8.0.81.", @""]) {
        CSClientGuardUseTestHostVersion(version,@"8.0.80.34");CSClientGuardRefresh();
        CHECK(HookCount==0);
        CHECK(![Interface(CSClientGuardSecurityCollection,@"+[SecModuleManager getSecInfo:]")[@"hostMatched"] boolValue]);
    }
    CSClientGuardUseTestHostVersion(acceptedVersion,@"8.0.81.99");CSClientGuardRefresh();
    CHECK(!CSClientGuardHostMatches(@"8.0.80",@"8.0.80.34"));
    CHECK([Interface(CSClientGuardSecurityCollection,@"+[SecModuleManager getSecInfo:]")[@"hostMatched"] boolValue]);
    CHECK(HookCount==19);NSUInteger installed=HookCount;CSClientGuardRefresh();CHECK(HookCount==installed);
    CHECK([Interface(CSClientGuardImages,@"+[SecModuleManager getSuspiciousProcessModulesByDyld]")[@"installationCode"] isEqual:@"signature-unsupported"]);
    CHECK(((int(*)(id,SEL))objc_msgSend)(modules,NSSelectorFromString(@"getSuspiciousProcessModulesByDyld"))==73);
    CHECK([ObjectCall(environmentInstance,@"loadedImageNames") isEqual:@"instance untouched"]);
    CHECK(BoolCall(environment,@"isBeingDebugged"));
    CHECK(((int(*)(id,SEL))objc_msgSend)(environment,NSSelectorFromString(@"rootFlag"))==7);
    CHECK([Interface(CSClientGuardDeviceChecks,@"+[TSEnvironment rootFlag]")[@"kind"] isEqual:@"diagnostic-only"]);
    NSString *hidden=CSClientGuardImageNames().anyObject;CHECK(hidden.length>0);
    NSString *hiddenPath=[@"/private/Frameworks" stringByAppendingPathComponent:hidden];
    ModuleReply=@[@"/System/Library/Foundation",hiddenPath];
    for(NSString *name in @[@"jailbreakModules",@"suspiciousModules",@"getJailbreakSuspiciousModules",@"getSuspiciousProcessModules"])
        CHECK([ObjectCall(modules,name) isEqual:@[@"/System/Library/Foundation"]]);
    CHECK([ObjectCall(environment,@"loadedImageNames") isEqual:@[@"/System/Library/Foundation"]]);CHECK(ModuleOriginals==5);
    ModuleReply=[@[@"/System/Library/Unmatched"] mutableCopy];CHECK(ObjectCall(modules,@"jailbreakModules")==ModuleReply);
    ModuleReply=@[hiddenPath,@42];CHECK(ObjectCall(modules,@"jailbreakModules")==ModuleReply);
    ModuleReply=@"not an array";CHECK(ObjectCall(modules,@"suspiciousModules")==ModuleReply);

    id marker=[NSObject new];CHECK(!JailCall(jail,marker));CHECK(JailOriginals==1 && LastArgument==marker);
    NSDictionary *json=@{@"deviceName":@"kept",@"extendInfo":@"scene kept",@"futureField":@[@42],
        @"jbModInPath":@{@"count":@2,@"mod":@[@"/System/Unmatched",hiddenPath],@"future":@7},
        @"spModInPrc":@{@"count":@1,@"mod":@[hiddenPath]}};
    JSONReply=[[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:json options:0 error:NULL] encoding:NSUTF8StringEncoding];
    NSString *filtered=CollectionCall(modules,marker);CHECK(CollectionOriginals==1 && LastScene==marker);
    NSDictionary *filteredJSON=[NSJSONSerialization JSONObjectWithData:[filtered dataUsingEncoding:NSUTF8StringEncoding] options:0 error:NULL];
    CHECK([filteredJSON[@"deviceName"] isEqual:@"kept"] && [filteredJSON[@"futureField"] isEqual:@[@42]]);
    CHECK([filteredJSON[@"jbModInPath"] isEqual:@{@"count":@1,@"mod":@[@"/System/Unmatched"],@"future":@7}]);
    CHECK([filteredJSON[@"spModInPrc"] isEqual:@{@"count":@0,@"mod":@[]}]);
    JSONReply=@" { \"jbModInPath\" : {\"count\":1,\"mod\":[\"safe\"]}, \"spModInPrc\":{\"count\":0,\"mod\":[]} } ";
    CHECK(CollectionCall(modules,nil)==JSONReply); // Exact formatting/object survives an unmatched query.
    JSONReply=@"{\"jbModInPath\":{\"count\":2,\"mod\":[\"safe\"]},\"spModInPrc\":{\"count\":0,\"mod\":[]}}";
    CHECK(CollectionCall(modules,marker)==JSONReply);
    JSONReply=@"not JSON";CHECK(CollectionCall(modules,marker)==JSONReply);
    JSONReply=@{@"not":@"string"};CHECK(CollectionCall(modules,marker)==JSONReply);

    AppCall(client,marker);FileCall(client,marker,@"file");CHECK(AppOriginals==0 && FileOriginals==0);
    VoidCall(safe,@"doCrashReport");VoidCall(safe,@"doLagReport");
    CHECK(CrashOriginals==0 && LagOriginals==0 && CrashCompletions==1 && LagCompletions==1);
    VoidCall(bad,@"doCrashReport");CHECK(CrashOriginals==1 && CrashCompletions==1);
    CHECK([State(CSClientGuardCrashReports)[@"outcomes"][@(CSClientGuardCallUnsupportedCallback)] unsignedLongLongValue]==1);
    CHECK(!((bool(*)(id,SEL,bool))objc_msgSend)(monitor,NSSelectorFromString(@"installKSCrash:"),true));
    for(NSString *name in @[@"enableBlockMonitor",@"startBlockMonitor",@"startTrackCPU"])VoidCall(monitor,name);
    for(NSString *name in @[@"startVMRegionsLogging",@"startMemoryLogging",@"enableAllocationsLogger",@"enableLeaksChecker"])
        CHECK(!BoolCall(memory,name));
    CHECK(MonitorOriginals==0);CHECK(BoolCall(memory,@"start") && PluginStarts==1);

    ModuleReply=@[hiddenPath];JSONReply=@"unchanged in bypass";
    CSClientGuardWithoutOverrides(^{
        CHECK(ObjectCall(modules,@"jailbreakModules")==ModuleReply);CHECK(CollectionCall(modules,marker)==JSONReply);
        CHECK(JailCall(jail,marker));AppCall(client,marker);FileCall(client,marker,@"file");
        VoidCall(safe,@"doCrashReport");CHECK(BoolCall(memory,@"startMemoryLogging"));
    });
    CHECK(CrashOriginals==2 && CrashCompletions==1 && AppOriginals==1 && FileOriginals==1);
    CHECK(LastOffset==UINT_MAX && LastSize==UINT_MAX-1 && LastSequence==UINT_MAX-2 && [LastFile isEqual:@"file"]);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"client_reports"),NO);
    AppCall(client,marker);FileCall(client,marker,@"off");CHECK(AppOriginals==2 && FileOriginals==2);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"crash_reports"),NO);
    VoidCall(safe,@"doCrashReport");VoidCall(safe,@"doLagReport");CHECK(CrashCompletions==1 && LagCompletions==1);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"images"),NO);CHECK(ObjectCall(modules,@"jailbreakModules")==ModuleReply);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"security_collection"),NO);CHECK(CollectionCall(modules,marker)==JSONReply);
    CSClientGuardSetSetting(CSClientGuardPreferenceKey(@"extended_monitoring"),NO);
    CHECK(((bool(*)(id,SEL,bool))objc_msgSend)(monitor,NSSelectorFromString(@"installKSCrash:"),true));CHECK(LastMonitorArgument);
    Configure(defaults);CHECK(HookCount==installed);
    ExpectedException=[NSException exceptionWithName:@"SecurityOriginal" reason:@"fixture" userInfo:nil];ThrowOriginal=YES;
    BOOL caught=NO;uint64_t applied=Metric(CSClientGuardImages,@"applied");
    @try {ObjectCall(modules,@"jailbreakModules");}@catch(NSException *exception){caught=exception==ExpectedException;}
    CHECK(caught && Metric(CSClientGuardImages,@"applied")==applied);
    caught=NO;@try {CollectionCall(modules,marker);}@catch(NSException *exception){caught=exception==ExpectedException;}CHECK(caught);
    caught=NO;@try {JailCall(jail,marker);}@catch(NSException *exception){caught=exception==ExpectedException;}CHECK(caught);
    caught=NO;@try {VoidCall(bad,@"doCrashReport");}@catch(NSException *exception){caught=exception==ExpectedException;}CHECK(caught);
    ThrowOriginal=NO;ThrowCompletion=YES;caught=NO;
    @try {VoidCall(safe,@"doCrashReport");}@catch(NSException *exception){caught=exception==ExpectedException;}CHECK(caught);
    ThrowCompletion=NO;CSClientGuardSetSetting(CSClientGuardEnabledKey,NO);
    NSUInteger completions=CrashCompletions;VoidCall(safe,@"doCrashReport");CHECK(CrashCompletions==completions);
    CHECK(JailCall(jail,marker));CHECK(ObjectCall(modules,@"jailbreakModules")==ModuleReply);
    for(NSNumber *capability in @[@(CSClientGuardImages),@(CSClientGuardDeviceChecks),@(CSClientGuardSecurityCollection),
        @(CSClientGuardClientReports),@(CSClientGuardCrashReports),@(CSClientGuardExtendedMonitoring)]) {
        uint64_t cap=capability.unsignedLongLongValue;CHECK(Metric(cap,@"observed")==Metric(cap,@"applied")+Metric(cap,@"fallback"));
    }
    for (NSString *version in @[@"8.0.80", @"8.0.81", @"8.0.100", @"9.0.0"]) {
        CSClientGuardUseTestHostVersion(version,nil);
        NSDictionary *record=Interface(CSClientGuardSecurityCollection,@"+[SecModuleManager getSecInfo:]");
        CHECK([record[@"hostMatched"] boolValue]);
        CHECK([record[@"minimumHostVersion"] isEqual:@"8.0.80"]);
        CHECK([record[@"verifiedHostVersion"] isEqual:@"8.0.80"] && [record[@"verifiedHostBuild"] isEqual:@"8.0.80.34"]);
        CHECK(record[@"supportedHostBuild"]==nil);
    }
    [defaults removePersistentDomainForName:suite];[NSFileManager.defaultManager removeItemAtURL:root error:NULL];
    printf("ClientGuard security host %s: %lu assertions passed\n",acceptedVersion.UTF8String,(unsigned long)Assertions);return 0;
}}
