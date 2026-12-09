#import "CSClientGuardInterfaceRegistry.h"
#import "CSCloseFriendSignatures.h"
#import <objc/message.h>
#include <stdbool.h>

// Evidence: static Objective-C metadata and bounded ARM64 disassembly from the
// supplied com.tencent.xin_8.0.80.ipa, CFBundleVersion 8.0.80.34. Compact ABI
// strings below omit offsets only; the shared installer validates every type.
// No sample replacement is treated as evidence of the host's contract.
// The sample identity is retained for diagnostics; installation uses the floor.
static NSDictionary *SecurityInterface(NSString *identity, CSClientGuardCapability capability,
    NSString *encoding, NSString *address, NSString *contract, BOOL diagnostic) {
    return @{@"identity":identity, @"capability":@(capability),
        @"encodings":encoding.length?@[encoding]:@[], @"minimumHostVersion":@"8.0.80", @"hostVersion":@"8.0.80",
        @"hostBuild":@"8.0.80.34", @"evidence":address,
        @"verification":@"8.0.80.34 ObjC 元数据及入口反汇编",
        @"contract":contract, @"kind":diagnostic?@"diagnostic-only":@"adapter"};
}

NSArray<NSDictionary *> *CSClientGuardSecurityInterfaces(void) {
    static NSArray *rows; static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *result=[NSMutableArray array];
#define ROW(ID, CAP, ABI, ADDRESS, CONTRACT) \
        [result addObject:SecurityInterface(ID,CAP,ABI,ADDRESS,CONTRACT,NO)]
#define NOTE(ID, CAP, ABI, ADDRESS, CONTRACT) \
        [result addObject:SecurityInterface(ID,CAP,ABI,ADDRESS,CONTRACT,YES)]
        ROW(@"-[JailBreakHelper HasInstallJailbreakPlugin:]",CSClientGuardDeviceChecks,@"B@:@",@"0x1021d23d4",@"保留原检查副作用，仅适配 BOOL 结果");
        NSArray *moduleQueries=@[
            @[@"+[SecModuleManager jailbreakModules]",@"0x105a3e798"],
            @[@"+[SecModuleManager suspiciousModules]",@"0x105a3e7b4"],
            @[@"+[SecModuleManager getJailbreakSuspiciousModules]",@"0x105a3ef7c"],
            @[@"+[SecModuleManager getSuspiciousProcessModulesByDyld]",@"0x105a3f564"],
            @[@"+[SecModuleManager getSuspiciousProcessModules]",@"0x105a3fa08"],
            @[@"+[TSEnvironment loadedImageNames]",@"0x10b4f4ae0"]];
        for(NSArray *query in moduleQueries)
            ROW(query[0],CSClientGuardImages,@"@@:",query[1],@"保留原 NSArray<NSString *> 查询与缓存，仅过滤已配置模块名");
        ROW(@"+[SecModuleManager getSecInfo:]",CSClientGuardSecurityCollection,@"@@:@",@"0x105a3fca0",@"保留采集与缓存状态，过滤 JSON 的 jbModInPath/spModInPrc.mod 并同步 count");
        ROW(@"-[ClientCheckMgr reportAppList:]",CSClientGuardClientReports,@"v@:@",@"0x10102af04",@"纯应用列表报告；构建 protobuf 后 InsertOplog，无调用方完成回调");
        ROW(@"-[ClientCheckMgr reportFileConsistency:fileName:offset:bufferSize:seq:]",CSClientGuardClientReports,@"v@:@@III",@"0x101029d34",@"纯文件一致性报告；三个 unsigned int 参数，无调用方完成回调");
        ROW(@"-[MMSafeModeMgr doCrashReport]",CSClientGuardCrashReports,@"v@:",@"0x10491408c; empty branch 0x104914150",@"复用原无文件分支 onCrashReportFinished；不注册上传扩展，不删除报告文件");
        ROW(@"-[MMSafeModeMgr doLagReport]",CSClientGuardCrashReports,@"v@:",@"0x1049141f0; empty branch 0x1049142c0",@"复用原无文件分支 onLagReportFinished；保留配置流程与报告文件");
        ROW(@"-[WCCrashBlockMonitor installKSCrash:]",CSClientGuardExtendedMonitoring,@"B@:B",@"0x11341fe28",@"跳过监控安装，BOOL false 表示未安装；关闭仅恢复未来调用");
        for(NSArray *entry in @[
            @[@"enableBlockMonitor",@"0x11342036c"],@[@"startBlockMonitor",@"0x11342054c"],
            @[@"startTrackCPU",@"0x1134208e8"]])
            ROW(([NSString stringWithFormat:@"-[WCCrashBlockMonitor %@]",entry[0]]),CSClientGuardExtendedMonitoring,@"v@:",entry[1],@"仅跳过叶子监控启动；不修改配置与 stop 状态");
        for(NSArray *entry in @[
            @[@"startVMRegionsLogging",@"0x113447ca4"],@[@"startMemoryLogging",@"0x113447dbc"],
            @[@"enableAllocationsLogger",@"0x113448358"],@[@"enableLeaksChecker",@"0x113448478"]])
            ROW(([NSString stringWithFormat:@"-[WCMemoryStatPlugin %@]",entry[0]]),CSClientGuardExtendedMonitoring,@"B@:",entry[1],@"叶子 logger 启动返回 BOOL false，保留插件 start 的 superclass/config 初始化");

        NOTE(@"+[SecModuleManager doGetSecInfo]",CSClientGuardSecurityCollection,@"v@:",@"0x105a3e7e8",@"保留透传：采集并写模块缓存及 isAlreadyGet；不可直接 no-op");
        NOTE(@"+[SecModuleManager setIsAlreadyGet:]",CSClientGuardSecurityCollection,@"v@:B",@"0x105a3e7dc",@"保留透传：内部状态 setter；不得伪造初始化完成");
        NOTE(@"+[SecModuleManager getSecExtendInfoWithScene:]",CSClientGuardSecurityCollection,@"@@:@",@"0x105a3fc84",@"保留透传：原实现按 scene 返回空字符串或 nil 字面字符串，无模块集合可过滤");
        NOTE(@"+[SecModuleManager getSupiciousModulesBySyscallWithProtection:maxCount:]",CSClientGuardImages,@"i@:^[256c]i",@"0x105a3f1d4",@"保留透传：int 返回及 char[256]* 输出缓冲；不是对象数组接口");
        NOTE(@"+[TSEnvironment isBeingDebugged]",CSClientGuardDeviceChecks,@"B@:",@"0x10b4f4a38",@"保留真实调试检查；附件此路径也进行真实检查");
        NOTE(@"+[TSEnvironment rootFlag]",CSClientGuardDeviceChecks,@"i@:",@"0x10b4f4c1c",@"保留真实 root 标志及 dispatch_once 缓存");
        NOTE(@"-[ClientCheckMgr onAuthOK]",CSClientGuardClientReports,@"v@:",@"0x1010295dc",@"保留认证生命周期，报告适配位于具体报告入口");
        NOTE(@"-[MMClientCacheManager reportExtInfo:]",CSClientGuardClientReports,@"v@:@",@"0x10102dd34",@"保留透传：报告上下文经内部 C++ 入口处理，副作用契约尚未完整核实");
        NOTE(@"-[MMClientCacheManager doDReport]",CSClientGuardClientReports,@"v@:",@"0x10102e004",@"保留透传：内部 C++ 报告入口尚未核实完成/缓存契约");
        NOTE(@"-[MMClientCacheManager doSSReport:isBasic:]",CSClientGuardClientReports,@"v@:IB",@"0x10102e030",@"保留透传：内部安全报告与业务流程关联未完整核实");
        NOTE(@"-[MMClientCacheManager doSSReportForPayCheckoutCounter]",CSClientGuardClientReports,@"v@:",@"0x10102e090",@"保留支付业务入口，不根据 selector 或样本替换推断可跳过");
        NOTE(@"-[KSCrash sendAllReportsWithCompletion:]",CSClientGuardCrashReports,@"v@:@?",@"0x11345e450",@"保留透传：独立完成块契约及回调调度未完整核实");
        NOTE(@"-[KSCrash sendReports:onCompletion:]",CSClientGuardCrashReports,@"v@:@@?",@"0x11345e930",@"保留透传：不丢弃回调、不伪造上传成功");
        NOTE(@"-[FlutterFoundationCrashPlugin reportKvParams:killSelf:error:stackTrace:wechatImage:]",CSClientGuardCrashReports,@"v@:@B@@@",@"0x101d7475c",@"保留透传：killSelf、状态及完成链有关联");
        NOTE(@"-[FlutterFoundationCrashPlugin reportStack:killSelf:error:stackTrace:wechatImage:]",CSClientGuardCrashReports,@"v@:@@@@@",@"0x101d74b24",@"保留透传：killSelf 参数为对象，与 reportKvParams: 的 BOOL 不同");
        NOTE(@"-[WCMemoryStatPlugin start]",CSClientGuardExtendedMonitoring,@"B@:",@"0x113447bc8",@"保留 superclass start、配置与 record 初始化，仅适配叶子 logger");
        NOTE(@"-[WCMemoryStatPlugin uploadRecord:withCustomInfo:]",CSClientGuardCrashReports,@"v@:@@",@"0x113447224",@"保留透传：带内部完成块及 record 状态处理，未确定可独立抑制");
#undef ROW
#undef NOTE
        rows=[result copy];
    }); return rows;
}

static NSString *SecuritySelector(NSString *identity) {
    NSRange separator=[identity rangeOfString:@" "];
    return [identity substringWithRange:NSMakeRange(separator.location+1,identity.length-separator.location-2)];
}

// Validate the complete array before changing anything. Preserve the exact
// original object when no configured module matches, including JSON formatting.
static NSArray *SecurityFilteredModules(id result, BOOL *valid, BOOL *changed) {
    *valid=NO; *changed=NO;
    if(![result isKindOfClass:NSArray.class])return nil;
    for(id item in result)if(![item isKindOfClass:NSString.class])return nil;
    NSSet *names=CSClientGuardImageNames();
    NSMutableArray *filtered=[NSMutableArray arrayWithCapacity:[result count]];
    for(NSString *path in result) {
        if([names containsObject:path.lastPathComponent])*changed=YES;
        else [filtered addObject:path];
    }
    *valid=YES; return *changed?[filtered copy]:result;
}

static void SecurityModules(NSString *identity) {
    SEL selector=NSSelectorFromString(SecuritySelector(identity)); __block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^id(id object) {
        id result;
        @try {result=((id(*)(id,SEL))original)(object,selector);}
        @catch(NSException *exception) {
            if(CSClientGuardEvaluateCall(CSClientGuardImages,NO))
                CSClientGuardRecordOutcome(CSClientGuardImages,CSClientGuardCallOriginalException);
            @throw exception;
        }
        if(!CSClientGuardEvaluateCall(CSClientGuardImages,NO))return result;
        @try {
            BOOL valid,changed;NSArray *filtered=SecurityFilteredModules(result,&valid,&changed);
            CSClientGuardRecordOutcome(CSClientGuardImages,!valid?CSClientGuardCallUnexpectedValue:
                changed?CSClientGuardCallApplied:CSClientGuardCallUnmatchedQuery);
            return valid?filtered:result;
        } @catch(__unused NSException *exception) {
            CSClientGuardRecordOutcome(CSClientGuardImages,CSClientGuardCallUnexpectedValue);return result;
        }
    });
    CSClientGuardInstallRegisteredHook(identity,replacement,&original);
}

static void SecurityJailbreakPlugin(void) {
    SEL selector=NSSelectorFromString(@"HasInstallJailbreakPlugin:"); __block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^bool(id object,id argument) {
        bool result;
        @try {result=((bool(*)(id,SEL,id))original)(object,selector,argument);}
        @catch(NSException *exception) {
            if(CSClientGuardEvaluateCall(CSClientGuardDeviceChecks,NO))
                CSClientGuardRecordOutcome(CSClientGuardDeviceChecks,CSClientGuardCallOriginalException);
            @throw exception;
        }
        if(!CSClientGuardEvaluateCall(CSClientGuardDeviceChecks,NO))return result;
        CSClientGuardRecordOutcome(CSClientGuardDeviceChecks,CSClientGuardCallApplied);return false;
    });
    CSClientGuardInstallRegisteredHook(@"-[JailBreakHelper HasInstallJailbreakPlugin:]",replacement,&original);
}

static id SecurityFilteredJSON(id result, CSClientGuardCallOutcome *outcome) {
    *outcome=CSClientGuardCallUnexpectedValue;
    if(![result isKindOfClass:NSString.class])return result;
    NSData *data=[result dataUsingEncoding:NSUTF8StringEncoding];
    if(!data)return result;
    id json=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if(![json isKindOfClass:NSDictionary.class])return result;
    NSMutableDictionary *filtered=[json mutableCopy]; BOOL anyChange=NO;
    for(NSString *key in @[@"jbModInPath",@"spModInPrc"]) {
        id entry=json[key];
        if(![entry isKindOfClass:NSDictionary.class] || ![entry[@"count"] isKindOfClass:NSNumber.class])return result;
        BOOL valid,changed;NSArray *modules=SecurityFilteredModules(entry[@"mod"],&valid,&changed);
        if(!valid || [entry[@"count"] doubleValue]!=(double)[entry[@"mod"] count])return result;
        if(changed) {
            NSMutableDictionary *updated=[entry mutableCopy];updated[@"mod"]=modules;updated[@"count"]=@(modules.count);
            filtered[key]=[updated copy];anyChange=YES;
        }
    }
    if(!anyChange){*outcome=CSClientGuardCallUnmatchedQuery;return result;}
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:filtered options:0 error:NULL];
    NSString *replacement=encoded?[[NSString alloc] initWithData:encoded encoding:NSUTF8StringEncoding]:nil;
    if(!replacement)return result;
    *outcome=CSClientGuardCallApplied;return replacement;
}

static void SecurityCollection(void) {
    SEL selector=NSSelectorFromString(@"getSecInfo:"); __block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^id(id object,id scene) {
        id result;
        @try {result=((id(*)(id,SEL,id))original)(object,selector,scene);}
        @catch(NSException *exception) {
            if(CSClientGuardEvaluateCall(CSClientGuardSecurityCollection,NO))
                CSClientGuardRecordOutcome(CSClientGuardSecurityCollection,CSClientGuardCallOriginalException);
            @throw exception;
        }
        if(!CSClientGuardEvaluateCall(CSClientGuardSecurityCollection,NO))return result;
        @try {
            CSClientGuardCallOutcome outcome;id filtered=SecurityFilteredJSON(result,&outcome);
            CSClientGuardRecordOutcome(CSClientGuardSecurityCollection,outcome);return filtered;
        } @catch(__unused NSException *exception) {
            CSClientGuardRecordOutcome(CSClientGuardSecurityCollection,CSClientGuardCallUnexpectedValue);return result;
        }
    });
    CSClientGuardInstallRegisteredHook(@"+[SecModuleManager getSecInfo:]",replacement,&original);
}

static void SecurityClientReports(void) {
    SEL appSelector=NSSelectorFromString(@"reportAppList:"); __block IMP appOriginal=NULL;
    IMP appReplacement=imp_implementationWithBlock(^(id object,id argument) {
        if(CSClientGuardEvaluateCall(CSClientGuardClientReports,NO)) {
            CSClientGuardRecordOutcome(CSClientGuardClientReports,CSClientGuardCallApplied);return;
        }
        ((void(*)(id,SEL,id))appOriginal)(object,appSelector,argument);
    });
    CSClientGuardInstallRegisteredHook(@"-[ClientCheckMgr reportAppList:]",appReplacement,&appOriginal);
    SEL fileSelector=NSSelectorFromString(@"reportFileConsistency:fileName:offset:bufferSize:seq:");
    __block IMP fileOriginal=NULL;
    IMP fileReplacement=imp_implementationWithBlock(^(id object,id first,id file,unsigned int offset,unsigned int size,unsigned int seq) {
        if(CSClientGuardEvaluateCall(CSClientGuardClientReports,NO)) {
            CSClientGuardRecordOutcome(CSClientGuardClientReports,CSClientGuardCallApplied);return;
        }
        ((void(*)(id,SEL,id,id,unsigned int,unsigned int,unsigned int))fileOriginal)
            (object,fileSelector,first,file,offset,size,seq);
    });
    CSClientGuardInstallRegisteredHook(@"-[ClientCheckMgr reportFileConsistency:fileName:offset:bufferSize:seq:]",fileReplacement,&fileOriginal);
}

static void SecurityCrashReport(NSString *name,NSString *completionName) {
    SEL selector=NSSelectorFromString(name),completion=NSSelectorFromString(completionName);
    NSString *identity=[NSString stringWithFormat:@"-[MMSafeModeMgr %@]",name];__block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^(id object) {
        if(CSClientGuardEvaluateCall(CSClientGuardCrashReports,NO)) {
            // In both verified host entries the no-file branch calls this exact
            // v@: receiver method. It skips the same extension registration as
            // this adapter and performs no state stores before the branch.
            Method method=class_getInstanceMethod(object_getClass(object),completion);
            if(CSCloseFriendMethodMatches(method,"v@:")) {
                @try {((void(*)(id,SEL))objc_msgSend)(object,completion);}
                @catch(NSException *exception) {
                    CSClientGuardRecordOutcome(CSClientGuardCrashReports,CSClientGuardCallOriginalException);@throw exception;
                }
                CSClientGuardRecordOutcome(CSClientGuardCrashReports,CSClientGuardCallApplied);return;
            }
            CSClientGuardRecordStatus(identity,@"完成方法 ABI 未核实，保留原报告流程");
            @try {((void(*)(id,SEL))original)(object,selector);}
            @catch(NSException *exception) {
                CSClientGuardRecordOutcome(CSClientGuardCrashReports,CSClientGuardCallOriginalException);@throw exception;
            }
            CSClientGuardRecordOutcome(CSClientGuardCrashReports,CSClientGuardCallUnsupportedCallback);return;
        }
        ((void(*)(id,SEL))original)(object,selector);
    });
    CSClientGuardInstallRegisteredHook(identity,replacement,&original);
}

static void SecurityMonitoringVoid(NSString *name) {
    SEL selector=NSSelectorFromString(name);__block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^(id object) {
        if(CSClientGuardEvaluateCall(CSClientGuardExtendedMonitoring,NO)) {
            CSClientGuardRecordOutcome(CSClientGuardExtendedMonitoring,CSClientGuardCallApplied);return;
        }
        ((void(*)(id,SEL))original)(object,selector);
    });
    CSClientGuardInstallRegisteredHook([NSString stringWithFormat:@"-[WCCrashBlockMonitor %@]",name],replacement,&original);
}

static void SecurityMonitoringBoolean(NSString *name,BOOL hasArgument) {
    SEL selector=NSSelectorFromString(name);__block IMP original=NULL;IMP replacement;
    if(hasArgument)replacement=imp_implementationWithBlock(^bool(id object,bool argument) {
        if(CSClientGuardEvaluateCall(CSClientGuardExtendedMonitoring,NO)) {
            CSClientGuardRecordOutcome(CSClientGuardExtendedMonitoring,CSClientGuardCallApplied);return false;
        }
        return ((bool(*)(id,SEL,bool))original)(object,selector,argument);
    });
    else replacement=imp_implementationWithBlock(^bool(id object) {
        if(CSClientGuardEvaluateCall(CSClientGuardExtendedMonitoring,NO)) {
            CSClientGuardRecordOutcome(CSClientGuardExtendedMonitoring,CSClientGuardCallApplied);return false;
        }
        return ((bool(*)(id,SEL))original)(object,selector);
    });
    CSClientGuardInstallRegisteredHook([NSString stringWithFormat:@"-[%@ %@]",
        hasArgument?@"WCCrashBlockMonitor":@"WCMemoryStatPlugin",name],replacement,&original);
}

void CSClientGuardInstallSecurityHooks(void) {
    for(NSDictionary *row in CSClientGuardSecurityInterfaces()) {
        CSClientGuardCapability capability=[row[@"capability"] unsignedLongLongValue];
        if(!CSClientGuardShouldApply(capability,NO))continue;
        NSString *identity=row[@"identity"];
        if([row[@"kind"] isEqual:@"diagnostic-only"])CSClientGuardRecordStatus(identity,row[@"contract"]);
        else if(capability==CSClientGuardImages)SecurityModules(identity);
    }
    if(CSClientGuardShouldApply(CSClientGuardDeviceChecks,NO))SecurityJailbreakPlugin();
    if(CSClientGuardShouldApply(CSClientGuardSecurityCollection,NO))SecurityCollection();
    if(CSClientGuardShouldApply(CSClientGuardClientReports,NO))SecurityClientReports();
    if(CSClientGuardShouldApply(CSClientGuardCrashReports,NO)) {
        SecurityCrashReport(@"doCrashReport",@"onCrashReportFinished");
        SecurityCrashReport(@"doLagReport",@"onLagReportFinished");
    }
    if(CSClientGuardShouldApply(CSClientGuardExtendedMonitoring,NO)) {
        SecurityMonitoringBoolean(@"installKSCrash:",YES);
        for(NSString *name in @[@"enableBlockMonitor",@"startBlockMonitor",@"startTrackCPU"])SecurityMonitoringVoid(name);
        for(NSString *name in @[@"startVMRegionsLogging",@"startMemoryLogging",@"enableAllocationsLogger",@"enableLeaksChecker"])
            SecurityMonitoringBoolean(name,NO);
    }
}
