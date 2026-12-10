#import "../Controllers/CSBackupBootstrap.h"
#import "CSFriendRelationshipNativeAdapter.h"
#import <objc/runtime.h>
#include <string.h>

@interface WCPayLogicMgr : NSObject @end
@interface WCPayNetworkHelper : NSObject @end

static BOOL CSFRHookMethod(Class cls, NSString *name, NSArray<NSString *> *arguments) {
    Method method = class_getInstanceMethod(cls, NSSelectorFromString(name));
    if (!method) return NO;
    NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (strcmp(signature.methodReturnType, "v") || signature.numberOfArguments != arguments.count + 2) return NO;
    for (NSUInteger index = 0; index < arguments.count; index++)
        if (strcmp([signature getArgumentTypeAtIndex:index + 2], arguments[index].UTF8String)) return NO;
    return YES;
}

%group CSFriendRelationshipCallbacks
%hook WCPayLogicMgr
- (void)insideCallBackGetTransferPrepayResponse:(id)response OnRequest:(id)request {
    if (!CSFriendRelationshipNativeConsume(response, request, NO, NO)) { %orig; }
}
- (void)OnWCToTenpayCommonErrorResponse:(id)response Request:(id)request {
    if (!CSFriendRelationshipNativeConsume(response, request, YES, NO)) { %orig; }
}
- (void)OnWCToTenpayCommonSystemErrorResponse:(id)response Request:(id)request {
    if (!CSFriendRelationshipNativeConsume(response, request, YES, YES)) { %orig; }
}
%end
%end

%group CSFriendRelationshipRequests
%hook WCPayNetworkHelper
- (void)WCToTenpayCommonRequest:(id)request RetryCount:(unsigned int)retryCount routeInfo:(unsigned char)routeInfo {
    CSFriendRelationshipNativeCapture(request);
    %orig;
}
%end
%end

%ctor {
    CSBackupWhenReady(^{
        Class manager = NSClassFromString(@"WCPayLogicMgr");
        Class network = NSClassFromString(@"WCPayNetworkHelper");
        BOOL supported = CSFRHookMethod(manager, @"insideCallBackGetTransferPrepayResponse:OnRequest:", @[@"@", @"@"]) &&
            CSFRHookMethod(manager, @"OnWCToTenpayCommonErrorResponse:Request:", @[@"@", @"@"]) &&
            CSFRHookMethod(manager, @"OnWCToTenpayCommonSystemErrorResponse:Request:", @[@"@", @"@"]) &&
            CSFRHookMethod(network, @"WCToTenpayCommonRequest:RetryCount:routeInfo:", @[@"@", @"I", @"C"]);
        if (!supported) return;
        %init(CSFriendRelationshipCallbacks);
        %init(CSFriendRelationshipRequests);
        CSFriendRelationshipNativeSetHooksReady(YES);
    });
}
