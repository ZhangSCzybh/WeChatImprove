#import "CSClientGuardInterfaceRegistry.h"
#import "CSCloseFriendSignatures.h"

static NSDictionary *InterfaceIdentity(NSString *name) {
    if(name.length<5 || (![name hasPrefix:@"-["] && ![name hasPrefix:@"+["]) || ![name hasSuffix:@"]"])return nil;
    NSRange space=[name rangeOfString:@" "];if(space.location==NSNotFound || space.location<3)return nil;
    return @{@"class":[name substringWithRange:NSMakeRange(2,space.location-2)],
        @"selector":[name substringWithRange:NSMakeRange(space.location+1,name.length-space.location-2)],
        @"classMethod":@([name hasPrefix:@"+["])};
}
static NSArray<NSString *> *LegacySignatures(NSString *identity) {
    NSString *selector=InterfaceIdentity(identity)[@"selector"];if(!selector)return @[];
    NSDictionary *fixed=@{@"environment":@[@"@@:"],@"contentsOfDirectoryAtPath:error:":@[@"@@:@^@"],
        @"pathForResource:ofType:":@[@"@@:@@"],@"stringWithContentsOfFile:encoding:error:":@[@"@@:@Q^@"],
        @"appStoreReceiptURL":@[@"@@:"],@"checkHook:":@[@"v@:@"],@"checkConsistency:":@[@"v@:@"],
        @"checkHookWithSeq:":@[@"v@:I"],@"registerAddImageCallBack":@[@"v@:"],
        @"setMonitoring:":@[@"v@:i",@"v@:B"],@"getStringExpt:":@[@"@@:@"],
        @"JailBroken":@[@"B@:"],@"IsJailBreak":@[@"B@:"],@"isHmdtEnable":@[@"B@:"],
        @"startTask:behaviorID:config:":@[@"v@:I@^{TaskConfig=I}"],@"setCcData:":@[@"v@:@"],@"startDetection":@[@"v@:"]};
    if(fixed[selector])return fixed[selector];
    if([@[@"getImageList",@"getBasicData",@"detectionResult"] containsObject:selector])return @[@"@@:"];
    if([@[@"start",@"install",@"shouldEnterSafeMode",@"isJailbrokenDevice"] containsObject:selector])return @[@"B@:",@"c@:"];
    if([selector isEqual:@"sendVerifyUserRequest:"])return @[@"B@:@",@"c@:@"];
    if([selector isEqual:@"runtimeEnvironmentType"])return @[@"i@:",@"I@:",@"q@:",@"Q@:"];
    if([selector isEqual:@"startVerifyContact:opcode:verifyMsg:"])return @[@"B@:@i@",@"B@:@I@",@"B@:@q@",@"B@:@Q@",@"c@:@i@",@"c@:@I@",@"c@:@q@",@"c@:@Q@"];
    return @[];
}

static NSArray<NSDictionary *> *LegacyInterfaces(void) {
    NSDictionary *interfaces=@{
        @"environment":@[@"-[NSProcessInfo environment]"],
        @"frameworks":@[@"-[NSFileManager contentsOfDirectoryAtPath:error:]"],
        @"provision_path":@[@"-[NSBundle pathForResource:ofType:]"],
        @"provision_read":@[@"+[NSString stringWithContentsOfFile:encoding:error:]"],
        @"receipt":@[@"-[NSBundle appStoreReceiptURL]"],
        @"checks":@[@"-[ClientCheckMgr checkHook:]",@"-[ClientCheckMgr checkConsistency:]",@"-[ClientCheckMgr checkHookWithSeq:]",@"-[ClientCheckMgr registerAddImageCallBack]"],
        @"images":@[@"-[ClientCheckMgr getImageList]"],
        @"crash_block":@[@"-[WCCrashBlockMonitorPlugin start]"],
        @"crash_monitor":@[@"-[KSCrash install]",@"-[KSCrash setMonitoring:]"],
        @"safe_mode":@[@"-[MMSafeModeMgr shouldEnterSafeMode]"],
        @"friend_scope":@[@"-[NormalContactVerifyLogic sendVerifyUserRequest:]",@"-[NormalContactVerifyLogic startVerifyContact:opcode:verifyMsg:]"],
        @"device_checks":@[@"-[MMDeviceInfoManager isJailbrokenDevice]",@"-[MMDeviceInfoManager runtimeEnvironmentType]",
            @"+[JailBreakHelper JailBroken]",@"-[JailBreakHelper IsJailBreak]"],
        @"basic_data":@[@"-[MMClientCacheManager getBasicData]"],
        @"cc_data":@[@"-[WCExtInfo setCcData:]"],
        @"detection_results":@[@"-[HMDTManager startDetection]",@"-[HMDTManager detectionResult]",
            @"-[WCSHmdtMgr isHmdtEnable]",@"-[WCSHmdtMgr startTask:behaviorID:config:]"],
        @"experiment_reports":@[@"-[ExptService getStringExpt:]"]
    };
    NSDictionary *capabilities=@{@"environment":@(CSClientGuardEnvironment),@"frameworks":@(CSClientGuardFrameworks),@"provision_path":@(CSClientGuardProvisionPath),@"provision_read":@(CSClientGuardProvisionRead),@"receipt":@(CSClientGuardReceipt),@"crash_block":@(CSClientGuardCrashBlock),@"crash_monitor":@(CSClientGuardCrashMonitor),@"checks":@(CSClientGuardChecks),@"images":@(CSClientGuardImages),@"safe_mode":@(CSClientGuardSafeMode),@"friend_scope":@(CSClientGuardFriendScope),@"device_checks":@(CSClientGuardDeviceChecks),@"basic_data":@(CSClientGuardBasicData),@"cc_data":@(CSClientGuardCCData),@"detection_results":@(CSClientGuardDetectionResults),@"experiment_reports":@(CSClientGuardExperimentReports)};
    NSMutableArray *rows=[NSMutableArray array];
    NSSet *versionedInterfaces=[NSSet setWithArray:@[@"+[JailBreakHelper JailBroken]",@"-[JailBreakHelper IsJailBreak]",
        @"-[WCSHmdtMgr isHmdtEnable]",@"-[WCSHmdtMgr startTask:behaviorID:config:]"]];
    // Preserve the existing capability and interface ordering in diagnostics.
    NSArray *order=@[@"environment",@"frameworks",@"provision_path",@"provision_read",@"receipt",@"crash_block",@"crash_monitor",@"checks",@"images",@"safe_mode",@"friend_scope",@"device_checks",@"basic_data",@"cc_data",@"detection_results",@"experiment_reports"];
    for(NSString *identifier in order)for(NSString *identity in interfaces[identifier]) {
        NSMutableDictionary *row=[@{@"identity":identity,@"capability":capabilities[identifier],
            @"encodings":LegacySignatures(identity)} mutableCopy];
        if([versionedInterfaces containsObject:identity]) {
            row[@"minimumHostVersion"]=@"8.0.80";
            row[@"hostVersion"]=@"8.0.80";row[@"hostBuild"]=@"8.0.80.34";
        }
        [rows addObject:[row copy]];
    }
    return [rows copy];
}
NSArray<NSDictionary *> *CSClientGuardAllInterfaces(void) {
    static NSArray *rows;static dispatch_once_t once;
    dispatch_once(&once,^{
        NSMutableArray<NSMutableDictionary *> *merged=[NSMutableArray array];
        NSMutableDictionary<NSString *,NSMutableDictionary *> *byIdentity=[NSMutableDictionary dictionary];
        NSArray *providers=@[LegacyInterfaces(),CSClientGuardFileInterfaces(),
            CSClientGuardSecurityInterfaces(),CSClientGuardIdentityInterfaces()];
        for(NSArray *provider in providers)for(NSDictionary *record in provider) {
            NSString *identity=record[@"identity"];
            if(![identity isKindOfClass:NSString.class] || !InterfaceIdentity(identity) ||
                ![record[@"capability"] isKindOfClass:NSNumber.class] ||
                ![record[@"encodings"] isKindOfClass:NSArray.class])continue;
            NSMutableDictionary *row=byIdentity[identity];
            if(!row){row=[NSMutableDictionary dictionary];byIdentity[identity]=row;[merged addObject:row];}
            uint64_t capabilities=[row[@"capability"] unsignedLongLongValue]|[record[@"capability"] unsignedLongLongValue];
            NSMutableOrderedSet *encodings=[NSMutableOrderedSet orderedSetWithArray:row[@"encodings"]?:@[]];
            for(id encoding in record[@"encodings"])
                if([encoding isKindOfClass:NSString.class] && [encoding length])[encodings addObject:encoding];
            [row addEntriesFromDictionary:record];
            row[@"identity"]=identity;row[@"capability"]=@(capabilities);row[@"encodings"]=encodings.array;
        }
        NSMutableArray *immutable=[NSMutableArray arrayWithCapacity:merged.count];
        for(NSDictionary *row in merged)[immutable addObject:[row copy]];
        rows=[immutable copy];
    });return rows;
}
NSArray<NSDictionary *> *CSClientGuardInterfacesForCapability(CSClientGuardCapability capability) {
    NSMutableArray *rows=[NSMutableArray array];
    for(NSDictionary *row in CSClientGuardAllInterfaces())
        if(([row[@"capability"] unsignedLongLongValue]&(uint64_t)capability)!=0)[rows addObject:row];
    return [rows copy];
}
NSDictionary *CSClientGuardInterfaceForIdentity(NSString *identity) {
    for(NSDictionary *row in CSClientGuardAllInterfaces())if([row[@"identity"] isEqual:identity])return row;
    return nil;
}
BOOL CSClientGuardInstallRegisteredHook(NSString *identity,IMP replacement,IMP *original) {
    NSDictionary *row=CSClientGuardInterfaceForIdentity(identity),*parts=InterfaceIdentity(identity);
    NSArray<NSString *> *encodings=row[@"encodings"];
    if([row[@"kind"] isEqual:@"diagnostic-only"]) {
        if(replacement)imp_removeBlock(replacement);
        CSClientGuardRecordStatus(identity,row[@"contract"]?:@"仅供诊断，保留原调用；未安装");return NO;
    }
    if(!row || !parts || !encodings.count) {
        if(replacement)imp_removeBlock(replacement);
        CSClientGuardRecordStatus(identity,@"接口未注册有效 ABI，未安装");return NO;
    }
    NSString *minimumVersion=row[@"minimumHostVersion"];
    NSString *version=row[@"hostVersion"],*build=row[@"hostBuild"];
    BOOL hostMatches=minimumVersion?CSClientGuardHostVersionIsAtLeast(minimumVersion):
        (!(version || build) || CSClientGuardHostMatches(version?:@"",build?:@""));
    if(!hostMatches) {
        if(replacement)imp_removeBlock(replacement);
        CSClientGuardRecordStatus(identity,minimumVersion?
            [NSString stringWithFormat:@"需要微信 %@ 及以上，当前版本未接入",minimumVersion]:
            @"宿主版本或构建不匹配，未安装");return NO;
    }
    Class cls=NSClassFromString(parts[@"class"]);BOOL classMethod=[parts[@"classMethod"] boolValue];
    if(cls && classMethod)cls=object_getClass(cls);
    Method method=cls?class_getInstanceMethod(cls,NSSelectorFromString(parts[@"selector"])):NULL;
    NSString *matched=encodings.firstObject;
    for(NSString *encoding in encodings)if(CSCloseFriendMethodMatches(method,encoding.UTF8String)){matched=encoding;break;}
    return CSClientGuardInstallHook(parts[@"class"],parts[@"selector"],classMethod,
        matched.UTF8String,replacement,original);
}
