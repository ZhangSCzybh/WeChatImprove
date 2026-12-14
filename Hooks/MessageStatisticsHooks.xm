#import "../Controllers/CSBackupBootstrap.h"
#import "../Controllers/CSChatNativeBridge.h"
#import "../Controllers/CSMessageStatisticsCommand.h"
#import "../Controllers/CSMessageStatisticsCoordinator.h"
#import "../Controllers/CSMessageStatisticsSettings.h"
#import "../Controllers/CSVideoParseCoordinator.h"
#import "../Controllers/CSVideoParseCore.h"
#import "../Controllers/CSVideoParseNativeSend.h"
#import <objc/runtime.h>
#import <substrate.h>

static BOOL CSMessageStatisticsHandleComposerCommand(UIViewController *source, id text, id reply, id partialReply, BOOL voice) {
    if (!NSThread.isMainThread || reply || partialReply || voice) return NO;
    CSMessageStatisticsPreset preset=CSMessageStatisticsPresetToday;
    NSUInteger days=0;
    BOOL aiCommand=CSMessageStatisticsParseAICommand(text,&days);
    if (!aiCommand && (!CSMessageStatisticsParseCommand(text,&preset,&days) ||
        !CSMessageStatisticsIsEnabled())) return NO;

    static BOOL runningCommand;
    if (runningCommand) return YES;
    runningCommand=YES;
    @try {
        NSString *conversation=@"";
        @try {
            id name=CSMessageNativeObject(source,@"getCurrentChatName");
            if ([name isKindOfClass:NSString.class]) conversation=[name copy];
        } @catch (__unused NSException *exception) {}
        if (aiCommand) CSMessageStatisticsRunAICommand(conversation,days,source);
        else CSMessageStatisticsRunCommand(conversation,preset,days,source);
    } @finally {
        runningCommand=NO;
    }
    return YES;
}

static void CSMessageStatisticsInstallComposerHook(void) {
    Class cls=NSClassFromString(@"BaseMsgContentViewController");
    SEL selector=NSSelectorFromString(@"AsyncSendMessage:replyingMsg:referPartialInfo:isPasted:fromVoiceRecord:atSendReportSnapshot:");
    Method method=class_getInstanceMethod(cls,selector);
    if (!method) return;
    NSMethodSignature *signature=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature.numberOfArguments!=8 || signature.methodReturnType[0]!='v') return;
    for (NSUInteger index=2;index<8;index++) {
        const char *type=[signature getArgumentTypeAtIndex:index];
        BOOL isBoolean=index==5 || index==6;
        if (type[0]!=(isBoolean ? 'B' : '@') || (!isBoolean && type[1]=='?')) return;
    }

    // WeChat 8.0.81 resets the input field before scheduling this send.
    // Intercepting here keeps native editor handling ahead of the command.
    __block IMP original=NULL;
    IMP replacement=imp_implementationWithBlock(^(UIViewController *source,id text,id reply,id partialReply,
                                                   BOOL pasted,BOOL voice,id report) {
        if (CSMessageStatisticsHandleComposerCommand(source,text,reply,partialReply,voice)) return;
        if (NSThread.isMainThread && !reply && !partialReply && !voice && [text isKindOfClass:NSString.class] &&
            CSVideoParseAutomaticEnabled()) {
            NSString *account=[CSMessageCurrentAccount() copy];
            NSString *conversation=[CSVideoParseConversation(source) copy];
            if (account.length && conversation.length) {
                NSUInteger epoch=CSBackupAccountEpoch();
                NSString *originalText=[text copy];
                __weak UIViewController *weakSource=source;
                __block BOOL replayed=NO;
                if (CSVideoParseConfirmOutgoing(source,originalText,^{
                    UIViewController *chat=weakSource;
                    if (replayed || !chat || !NSThread.isMainThread) return;
                    CSBackupPerformAtAccountEpoch(epoch,^{
                        if (replayed || CSBackupAccountIsSuspended() || ![account isEqualToString:CSMessageCurrentAccount()] ||
                            ![conversation isEqualToString:CSVideoParseConversation(chat)]) return;
                        replayed=YES;
                        @try {
                            ((void(*)(id,SEL,id,id,id,BOOL,BOOL,id))original)(chat,selector,originalText,reply,partialReply,pasted,voice,report);
                        } @catch (__unused NSException *exception) {}
                    });
                })) return;
                if (replayed) return;
            }
        }
        ((void(*)(id,SEL,id,id,id,BOOL,BOOL,id))original)(source,selector,text,reply,partialReply,pasted,voice,report);
    });
    MSHookMessageEx(cls,selector,replacement,&original);
}

%ctor {
    CSBackupWhenReady(^{
        dispatch_async(dispatch_get_main_queue(),^{CSMessageStatisticsInstallComposerHook();});
    });
}
