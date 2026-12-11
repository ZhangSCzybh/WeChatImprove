#import "CSFriendRelationshipNativeAdapter.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

BOOL CSFriendRelationshipNativeCanDeleteContacts(id manager) {
    return NSThread.isMainThread &&
        CSMessageNativeSupports(manager, @"deleteContact:listType:sync:", @"B", @[@"@", @"I", @"B"]) &&
        CSMessageNativeSupports(manager, @"getContactByNameFromDB:", @"@", @[@"@"]);
}

BOOL CSFriendRelationshipNativeDeleteContact(id manager, id contact) {
    if (!CSFriendRelationshipNativeCanDeleteContacts(manager)) return NO;
    NSString *name = CSMessageActionNativeObject(contact, @"m_nsUsrName");
    if (![name isKindOfClass:NSString.class] || !name.length) return NO;
    // The native method mutates its argument. Use a fresh contact so an early failure does not alter the cached object.
    id storedContact = CSMessageNativeInvoke(manager, @"getContactByNameFromDB:", @[name]);
    if (![name isEqual:CSMessageActionNativeObject(storedContact, @"m_nsUsrName")] ||
        !CSMessageNativeUnsigned(storedContact, @"isMyContact")) return NO;
    // WeixinContactInfoAssist uses list type 1 for the ordinary address book.
    if (![CSMessageNativeInvoke(manager, @"deleteContact:listType:sync:", @[storedContact, @1, @YES]) boolValue]) return NO;
    id updatedContact = CSMessageNativeInvoke(manager, @"getContactByNameFromDB:", @[name]);
    return !updatedContact || ([name isEqual:CSMessageActionNativeObject(updatedContact, @"m_nsUsrName")] &&
        CSMessageNativeSupports(updatedContact, @"isMyContact", @"B", @[]) &&
        ![CSMessageNativeInvoke(updatedContact, @"isMyContact", @[]) boolValue]);
}

BOOL CSFriendRelationshipNativeOpenConversation(NSString *name, UINavigationController *navigationController) {
    if (!NSThread.isMainThread || ![name isKindOfClass:NSString.class] || !name.length ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    UIViewController *source = navigationController.topViewController;
    if (!source.viewIfLoaded.window || navigationController.transitionCoordinator || source.transitionCoordinator) return NO;

    @try {
        CSMessageNativeEnvironment *environment = [CSMessageNativeEnvironment new];
        id logic = [environment serviceNamed:@"MMMsgLogicManager"];
        NSString *push = @"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:";
        if (!CSMessageNativeSupports(logic, push, @"v", @[@"@", @"@", @"B", @"@"])) return NO;
        Class contactClass = NSClassFromString(@"CContact");
        if (!contactClass) return NO;
        id manager = [environment serviceNamed:@"CContactMgr"];
        id contact = nil;
        for (NSString *lookup in @[@"getContactByNameFromCache:", @"getContactByNameFromDB:", @"getContactByName:"]) {
            if (!CSMessageNativeSupports(manager, lookup, @"@", @[@"@"])) continue;
            contact = CSMessageNativeInvoke(manager, lookup, @[name]);
            if ([contact isKindOfClass:contactClass] && [name isEqual:CSMessageActionNativeObject(contact, @"m_nsUsrName")]) break;
            contact = nil;
        }
        if (!contact || CSGroupCategoryForContact(contact) != CSGroupRowCategoryPrivate ||
            navigationController.topViewController != source || !source.viewIfLoaded.window) return NO;
        CSMessageNativeInvoke(logic, push, @[contact, navigationController, @YES, NSNull.null]);
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

@interface CSFriendRelationshipProbe : NSObject
@property(nonatomic, copy) NSString *name;
@property(nonatomic, copy) NSString *nonce;
@property(nonatomic, copy, nullable) void (^completion)(NSDictionary *, BOOL);
@end
@implementation CSFriendRelationshipProbe
@end

static const void *CSFRProbeKey = &CSFRProbeKey;
static NSLock *CSFRLock;
static NSMutableDictionary<NSString *, CSFriendRelationshipProbe *> *CSFRProbes;
static NSMutableArray<NSString *> *CSFROrder;
static CSFriendRelationshipProbe *CSFRActive;
static BOOL CSFRHooksReady;
static unsigned long long CSFRLastNonce;

static void CSFRPrepare(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CSFRLock = [NSLock new];
        CSFRProbes = [NSMutableDictionary dictionary];
        CSFROrder = [NSMutableArray array];
    });
}

static id CSFRRead(id object, NSString *key) {
    if ([object isKindOfClass:NSDictionary.class]) return object[key];
    return CSMessageActionNativeObject(object, key);
}

static NSString *CSFRString(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSData *CSFRData(id value) {
    if (![value isKindOfClass:NSData.class]) value = CSFRRead(value, @"buffer");
    return [value isKindOfClass:NSData.class] && [value length] <= 256 * 1024 ? value : nil;
}

static NSDictionary *CSFRDecode(id value) {
    if ([value isKindOfClass:NSDictionary.class]) return value;
    NSData *data = CSFRData(value);
    if (!data.length) return nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([json isKindOfClass:NSDictionary.class]) return json;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSMutableDictionary *fields = [NSMutableDictionary dictionary];
    for (NSString *pair in [text componentsSeparatedByString:@"&"]) {
        NSRange separator = [pair rangeOfString:@"="];
        if (separator.location == NSNotFound) continue;
        NSString *(^decode)(NSString *) = ^NSString *(NSString *part) {
            return [[part stringByReplacingOccurrencesOfString:@"+" withString:@" "] stringByRemovingPercentEncoding];
        };
        NSString *key = decode([pair substringToIndex:separator.location]);
        NSString *field = decode([pair substringFromIndex:separator.location + 1]);
        // Duplicate values cannot establish a unique request identity.
        if (!key.length || !field || fields[key]) return nil;
        fields[key] = field;
    }
    return fields.count ? fields : nil;
}

static NSDictionary *CSFRIdentity(id request) {
    for (NSString *key in @[@"reqText", @"reqTextWx"]) {
        NSDictionary *fields = CSFRDecode(CSFRRead(request, key));
        NSString *name = CSFRString(fields[@"receiver_name"] ?: fields[@"m_nsReceiverUserName"]);
        NSString *nonce = CSFRString(fields[@"placeorder_reserves"] ?: fields[@"placeorderReserves"]);
        if (name && nonce) return @{@"name":name, @"nonce":nonce};
    }
    NSString *name = CSFRString(CSFRRead(request, @"m_nsReceiverUserName"));
    NSString *nonce = CSFRString(CSFRRead(request, @"placeorderReserves"));
    if ([request isKindOfClass:NSDictionary.class]) {
        name = name ?: CSFRString(request[@"receiver_name"]);
        nonce = nonce ?: CSFRString(request[@"placeorder_reserves"]);
    }
    return name && nonce ? @{@"name":name, @"nonce":nonce} : nil;
}

static BOOL CSFRCommandMatches(id request) {
    if (!CSMessageNativeSupports(request, @"cgiCmd", @"I", @[]))
        return !CSMessageNativeSupports(request, @"cgiCmd", @"i", @[]) ||
            [CSMessageNativeInvoke(request, @"cgiCmd", @[]) integerValue] == 83;
    return [CSMessageNativeInvoke(request, @"cgiCmd", @[]) unsignedIntValue] == 83;
}

static CSFriendRelationshipProbe *CSFRFindProbe(id request) {
    if (!request) return nil;
    CSFriendRelationshipProbe *probe = objc_getAssociatedObject(request, CSFRProbeKey);
    if (probe) return probe;
    if (!CSFRCommandMatches(request)) return nil;
    NSDictionary *identity = CSFRIdentity(request);
    if (!identity) return nil;
    [CSFRLock lock];
    probe = CSFRProbes[identity[@"nonce"]];
    if (![probe.name isEqual:identity[@"name"]]) probe = nil;
    [CSFRLock unlock];
    if (probe) objc_setAssociatedObject(request, CSFRProbeKey, probe, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return probe;
}

void CSFriendRelationshipNativeSetHooksReady(BOOL ready) {
    CSFRPrepare();
    [CSFRLock lock];
    CSFRHooksReady = ready;
    [CSFRLock unlock];
}

void CSFriendRelationshipNativeCapture(id request) {
    CSFRPrepare();
    @try { CSFRFindProbe(request); } @catch (__unused NSException *exception) {}
}

static NSDictionary *CSFRPayload(id response, BOOL failed, BOOL systemError, BOOL *transportFailed) {
    NSDictionary *decoded = [response isKindOfClass:NSDictionary.class] ? response : CSFRDecode(CSFRRead(response, @"retText"));
    NSMutableDictionary *payload = decoded ? [decoded mutableCopy] : [NSMutableDictionary dictionary];
    *transportFailed = systemError;
    if ([response isKindOfClass:NSError.class]) {
        NSError *error = response;
        payload[@"retcode"] = @(error.code);
        payload[@"retmsg"] = error.localizedDescription ?: @"检测请求失败";
        *transportFailed = YES;
    } else if ([response isKindOfClass:NSString.class]) {
        payload[@"retmsg"] = response;
        *transportFailed = YES;
    } else if (!decoded) {
        for (NSString *key in @[@"retcode", @"retmsg", @"wx_error_type", @"wx_error_msg", @"req_key"]) {
            id value = CSFRRead(response, key);
            if (value) payload[key] = value;
        }
        if (failed && !payload[@"retcode"]) *transportFailed = YES;
    }
    if (systemError) payload[@"retmsg"] = payload[@"retmsg"] ?: @"微信网络请求失败，请稍后复查";
    if (!payload.count) {
        payload[@"retmsg"] = @"微信未返回可识别的检测结果";
        *transportFailed = YES;
    }
    return [payload copy];
}

BOOL CSFriendRelationshipNativeConsume(id response, id request, BOOL failed, BOOL systemError) {
    CSFRPrepare();
    @try {
        CSFriendRelationshipProbe *probe = CSFRFindProbe(request);
        if (!probe) return NO;
        BOOL transportFailed = NO;
        NSDictionary *payload = CSFRPayload(response, failed, systemError, &transportFailed);
        dispatch_async(dispatch_get_main_queue(), ^{
            [CSFRLock lock];
            void (^completion)(NSDictionary *, BOOL) = probe.completion;
            probe.completion = nil;
            if (CSFRActive == probe) CSFRActive = nil;
            [CSFRLock unlock];
            if (completion) completion(payload, transportFailed);
        });
        return YES;
    } @catch (__unused NSException *exception) { return NO; }
}

BOOL CSFriendRelationshipNativeBusy(void) {
    if (!NSThread.isMainThread) return YES;
    @try {
        id manager = [[CSMessageNativeEnvironment new] serviceNamed:@"WCPayControlMgr"];
        if (!manager) return YES;
        BOOL hasCurrent = CSMessageNativeSupports(manager, @"getCurrentLogic", @"@", @[]);
        if (hasCurrent && CSMessageNativeInvoke(manager, @"getCurrentLogic", @[])) return YES;
        BOOL hasClassCheck = CSMessageNativeSupports(manager, @"IsDoingWCPayLogic:", @"B", @[@"#"]) ||
            CSMessageNativeSupports(manager, @"IsDoingWCPayLogic:", @"B", @[@"@"]);
        if (!hasCurrent && !hasClassCheck) return YES;
        if (hasClassCheck) {
            for (NSString *name in @[@"WCPayTransferMoneyControlLogic", @"WCPayReveiverControlTransferControlLogic", @"WCPayPayMoneyLogic"]) {
                Class logic = NSClassFromString(name);
                if (logic && [CSMessageNativeInvoke(manager, @"IsDoingWCPayLogic:", @[logic]) boolValue]) return YES;
            }
        }
        return NO;
    } @catch (__unused NSException *exception) { return YES; }
}

static BOOL CSFRRequestAvailable(id request) {
    return request &&
        CSMessageNativeSupports(request, @"setM_nsReceiverUserName:", @"v", @[@"@"]) &&
        CSMessageNativeSupports(request, @"setM_uiTotalFee:", @"v", @[@"Q"]) &&
        CSMessageNativeSupports(request, @"setM_uiFeeType:", @"v", @[@"I"]) &&
        CSMessageNativeSupports(request, @"setM_uiPayScene:", @"v", @[@"I"]) &&
        CSMessageNativeSupports(request, @"setM_transferScene:", @"v", @[@"i"]) &&
        CSMessageNativeSupports(request, @"setM_uiPayChannel:", @"v", @[@"I"]) &&
        CSMessageNativeSupports(request, @"setM_nsProducetDesc:", @"v", @[@"@"]) &&
        CSMessageNativeSupports(request, @"setPlaceorderReserves:", @"v", @[@"@"]);
}

BOOL CSFriendRelationshipNativeAvailable(void) {
    CSFRPrepare();
    if (!NSThread.isMainThread) return NO;
    [CSFRLock lock];
    BOOL ready = CSFRHooksReady;
    [CSFRLock unlock];
    if (!ready || !CSBackupIsReady() || CSBackupAccountIsSuspended()) return NO;
    @try {
        Class requestClass = NSClassFromString(@"WCPayTransferPrepayRequestStruct");
        if (!requestClass || ![requestClass isSubclassOfClass:NSObject.class]) return NO;
        id request = [requestClass new];
        id manager = [[CSMessageNativeEnvironment new] serviceNamed:@"WCPayLogicMgr"];
        return CSFRRequestAvailable(request) && CSMessageNativeSupports(manager, @"GetTransferPrepayRequest:", @"v", @[@"@"]);
    } @catch (__unused NSException *exception) { return NO; }
}

void CSFriendRelationshipNativeInvalidate(void) {
    if (!NSThread.isMainThread) return;
    CSFRPrepare();
    [CSFRLock lock];
    CSFRActive.completion = nil;
    CSFRActive = nil;
    [CSFRLock unlock];
}

BOOL CSFriendRelationshipNativeSubmit(NSString *name, void (^completion)(NSDictionary *, BOOL)) {
    if (!NSThread.isMainThread || !CSFRString(name) || !completion ||
        !CSFriendRelationshipNativeAvailable() || CSFriendRelationshipNativeBusy()) return NO;
    CSFRPrepare();
    [CSFRLock lock];
    BOOL active = CSFRActive != nil;
    [CSFRLock unlock];
    if (active) return NO;
    @try {
        id request = [NSClassFromString(@"WCPayTransferPrepayRequestStruct") new];
        id manager = [[CSMessageNativeEnvironment new] serviceNamed:@"WCPayLogicMgr"];
        if (!CSFRRequestAvailable(request)) return NO;
        CSFriendRelationshipProbe *probe = [CSFriendRelationshipProbe new];
        probe.name = name;
        probe.completion = completion;
        [CSFRLock lock];
        unsigned long long nonce = (unsigned long long)(NSDate.date.timeIntervalSince1970 * 1000);
        CSFRLastNonce = MAX(nonce, CSFRLastNonce + 1);
        probe.nonce = [NSString stringWithFormat:@"%llu", CSFRLastNonce];
        [CSFRLock unlock];
        CSMessageNativeInvoke(request, @"setM_nsReceiverUserName:", @[name]);
        CSMessageNativeInvoke(request, @"setM_uiTotalFee:", @[@1]);
        CSMessageNativeInvoke(request, @"setM_uiFeeType:", @[@1]);
        CSMessageNativeInvoke(request, @"setM_uiPayScene:", @[@31]);
        CSMessageNativeInvoke(request, @"setM_transferScene:", @[@2]);
        CSMessageNativeInvoke(request, @"setM_uiPayChannel:", @[@11]);
        CSMessageNativeInvoke(request, @"setM_nsProducetDesc:", @[@"转账"]);
        CSMessageNativeInvoke(request, @"setPlaceorderReserves:", @[probe.nonce]);
        objc_setAssociatedObject(request, CSFRProbeKey, probe, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [CSFRLock lock];
        CSFRActive = probe;
        CSFRProbes[probe.nonce] = probe;
        [CSFROrder addObject:probe.nonce];
        if (CSFROrder.count > 256) {
            [CSFRProbes removeObjectForKey:CSFROrder.firstObject];
            [CSFROrder removeObjectAtIndex:0];
        }
        [CSFRLock unlock];
        CSMessageNativeInvoke(manager, @"GetTransferPrepayRequest:", @[request]);
        return YES;
    } @catch (__unused NSException *exception) {
        CSFriendRelationshipNativeInvalidate();
        return NO;
    }
}
