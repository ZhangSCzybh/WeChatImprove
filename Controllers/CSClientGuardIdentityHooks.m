#import "CSClientGuard.h"
#import "CSClientGuardInterfaceRegistry.h"

// Private getters are declared in the retained class dump. Their object ABI
// does not establish a concrete value schema: inspect the predecessor's result
// before replacing it, including when a later host changes its representation.
static NSDictionary *IdentityInterface(NSString *identity, CSClientGuardCapability capability,
    NSString *kind, NSString *evidence) {
    return @{ @"identity":identity, @"capability":@(capability), @"encodings":@[@"@@:"],
        @"kind":kind, @"evidence":evidence, @"verification":@"header-and-runtime-value",
        @"contract":@"保留原调用；仅替换 NSUUID 或标准 UUID 字符串，空值、广告全零值及未知类型透传" };
}

NSArray<NSDictionary *> *CSClientGuardIdentityInterfaces(void) {
    static NSArray *rows; static dispatch_once_t once;
    dispatch_once(&once, ^{
        rows = @[
            IdentityInterface(@"+[DeviceInfo idfaUUID]",CSClientGuardExtendedIdentity,@"advertising",@"HeadersFile/DeviceInfo.h"),
            IdentityInterface(@"+[TSEnvironment IDFA]",CSClientGuardExtendedIdentity,@"advertising",@"HeadersFile/TSEnvironment.h"),
            IdentityInterface(@"+[TSEnvironment vendorIdentifier]",CSClientGuardExtendedIdentity,@"vendor",@"HeadersFile/TSEnvironment.h"),
            IdentityInterface(@"+[QBInfo IDFA]",CSClientGuardExtendedIdentity,@"advertising",@"HeadersFile/QBInfo.h"),
            IdentityInterface(@"+[QBInfo IDFV]",CSClientGuardExtendedIdentity,@"vendor",@"HeadersFile/QBInfo.h"),
            IdentityInterface(@"+[QBBeaconUtil getIDFA]",CSClientGuardExtendedIdentity,@"advertising",@"HeadersFile/QBBeaconUtil.h"),
            IdentityInterface(@"+[QBBeaconUtil getIDFV]",CSClientGuardExtendedIdentity,@"vendor",@"HeadersFile/QBBeaconUtil.h"),
            IdentityInterface(@"-[QFoundationPrivacy getIDFV]",CSClientGuardExtendedIdentity,@"vendor",@"HeadersFile/QFoundationPrivacy.h"),
            IdentityInterface(@"-[QFoundationPrivacy getUUID]",CSClientGuardExtendedIdentity,@"device",@"HeadersFile/QFoundationPrivacy.h"),
            IdentityInterface(@"+[CUtility GetDeviceUUID]",CSClientGuardExtendedIdentity,@"device",@"HeadersFile/CUtility.h"),
            IdentityInterface(@"+[CUtility GetUUIDNew]",CSClientGuardExtendedIdentity,@"device",@"HeadersFile/CUtility.h"),
            IdentityInterface(@"-[UIDevice identifierForVendor]",CSClientGuardSystemVendorID,@"vendor",@"UIKit UIDevice.identifierForVendor; independent scoped capability"),
            @{ @"identity":@"+[DeviceInfo adDeviceCommonInfoSummary]", @"capability":@(CSClientGuardDeviceSummaries),
                @"encodings":@[@"@@:"], @"kind":@"summary", @"evidence":@"HeadersFile/DeviceInfo.h",
                @"verification":@"header-and-runtime-value", @"contract":@"仅复制字典并移除已知环境字段；未知字符串或 XML 保留原结果" },
            @{ @"identity":@"+[DeviceInfo deviceXml]", @"capability":@(CSClientGuardDeviceSummaries),
                @"encodings":@[@"@@:"], @"kind":@"summary", @"evidence":@"HeadersFile/DeviceInfo.h",
                @"verification":@"header-and-runtime-value", @"contract":@"未核实 XML 字段结构；字符串或 XML 保留原结果，仅处理已知字典字段" }
        ];
    });
    return rows;
}

static id ReplacementIdentifier(id original, NSUUID *replacement, BOOL advertising) {
    NSUUID *source;
    BOOL stringValue = [original isKindOfClass:NSString.class];
    if ([original isKindOfClass:NSUUID.class]) source = original;
    else if (stringValue) {
        NSString *text = original;
        // Preserve opaque device tokens, hashes, compact IDs, and other formats.
        if (text.length != 36 || [text characterAtIndex:8] != '-' || [text characterAtIndex:13] != '-' ||
            [text characterAtIndex:18] != '-' || [text characterAtIndex:23] != '-') return nil;
        source = [[NSUUID alloc] initWithUUIDString:text];
    } else return nil;
    if (!source) return nil;
    if (advertising && [source.UUIDString isEqualToString:@"00000000-0000-0000-0000-000000000000"])
        return original; // A denied/absent advertising identifier must stay absent.
    if (!stringValue) return replacement;
    NSString *value = replacement.UUIDString;
    return [original isEqualToString:[original lowercaseString]] ? value.lowercaseString : value;
}

static id FilterSummary(id result, BOOL *valid) {
    *valid = NO;
    if (![result isKindOfClass:NSDictionary.class]) return result;
    NSArray *keys = @[@"jb_indicator",@"provisioning_type",@"cert_valid",@"env_abnormal"];
    BOOL matched = NO;
    for (NSString *key in keys) if ([result objectForKey:key]) { matched = YES; break; }
    *valid = YES;
    if (!matched) return result;
    NSMutableDictionary *filtered = [result mutableCopy];
    if (filtered == result || ![filtered isKindOfClass:NSMutableDictionary.class]) { *valid = NO; return result; }
    for (NSString *key in keys) [filtered removeObjectForKey:key];
    id output = [result isKindOfClass:NSMutableDictionary.class] ? filtered : [filtered copy];
    if (![output isKindOfClass:NSDictionary.class] ||
        [output isKindOfClass:NSMutableDictionary.class] != [result isKindOfClass:NSMutableDictionary.class]) {
        *valid = NO; return result;
    }
    return output;
}

static void InstallIdentityInterface(NSDictionary *row) {
    NSString *identity = row[@"identity"], *kind = row[@"kind"];
    NSRange separator = [identity rangeOfString:@" "];
    NSString *name = [identity substringWithRange:NSMakeRange(separator.location+1,identity.length-separator.location-2)];
    SEL selector = NSSelectorFromString(name);
    CSClientGuardCapability capability = [row[@"capability"] unsignedLongLongValue];
    __block IMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^id(id object) {
        id result;
        @try { result = ((id (*)(id,SEL))original)(object,selector); }
        @catch (NSException *exception) {
            if (CSClientGuardEvaluateCall(capability,YES))
                CSClientGuardRecordOutcome(capability,CSClientGuardCallOriginalException);
            @throw exception;
        }
        if (!CSClientGuardEvaluateCall(capability,YES)) return result;
        @try {
            if ([kind isEqualToString:@"summary"]) {
                BOOL valid = NO;
                id filtered = FilterSummary(result,&valid);
                CSClientGuardRecordOutcome(capability,!valid ? CSClientGuardCallUnexpectedValue :
                    filtered == result ? CSClientGuardCallUnmatchedQuery : CSClientGuardCallApplied);
                return filtered;
            }
            if (!result) {
                CSClientGuardRecordOutcome(capability,CSClientGuardCallUnmatchedQuery); return result;
            }
            NSUUID *uuid = CSClientGuardIdentityUUID(kind);
            if (!uuid) {
                CSClientGuardRecordOutcome(capability,CSClientGuardCallResourceUnavailable); return result;
            }
            id identifier = ReplacementIdentifier(result,uuid,[kind isEqualToString:@"advertising"]);
            if (!identifier) {
                CSClientGuardRecordOutcome(capability,CSClientGuardCallUnexpectedValue); return result;
            }
            if (identifier == result) {
                CSClientGuardRecordOutcome(capability,CSClientGuardCallUnmatchedQuery); return result;
            }
            CSClientGuardRecordOutcome(capability,CSClientGuardCallApplied);
            return identifier;
        } @catch (__unused NSException *exception) {
            CSClientGuardRecordOutcome(capability,CSClientGuardCallUnexpectedValue); return result;
        }
    });
    CSClientGuardInstallRegisteredHook(identity,replacement,&original);
}

void CSClientGuardInstallIdentityHooks(void) {
    for (NSDictionary *row in CSClientGuardIdentityInterfaces())
        if (CSClientGuardShouldApply([row[@"capability"] unsignedLongLongValue],NO)) InstallIdentityInterface(row);
}
