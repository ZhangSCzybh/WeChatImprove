#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "CSMessageStatisticsCommand.h"

@interface UIViewController : NSObject
@end
@implementation UIViewController
@end

@interface BaseMsgContentViewController : UIViewController
@property(nonatomic, strong) id conversation;
@property(nonatomic, strong) NSArray *lastNativeArguments;
@property(nonatomic) NSUInteger nativeSends;
@property(nonatomic) BOOL failsConversationLookup;
- (void)AsyncSendMessage:(id)text replyingMsg:(id)reply referPartialInfo:(id)partialReply
               isPasted:(BOOL)pasted fromVoiceRecord:(BOOL)voice atSendReportSnapshot:(id)report;
@end

@implementation BaseMsgContentViewController
- (void)AsyncSendMessage:(id)text replyingMsg:(id)reply referPartialInfo:(id)partialReply
               isPasted:(BOOL)pasted fromVoiceRecord:(BOOL)voice atSendReportSnapshot:(id)report {
    self.nativeSends++;
    self.lastNativeArguments=@[text ?: NSNull.null,reply ?: NSNull.null,partialReply ?: NSNull.null,
                               @(pasted),@(voice),report ?: NSNull.null];
}
@end

static BOOL featureEnabled=YES;
static BOOL reenter;
static NSUInteger hookInstalls, commandCalls, aiCommandCalls;
static CSMessageStatisticsPreset lastPreset;
static NSUInteger lastCustomDays;
static NSUInteger lastAIDays;
static NSString *lastConversation;
static UIViewController *lastSource;
static NSUInteger accountEpoch=1;
static NSString *activeAccount=@"account";
static BOOL suspendedAccount;
static BOOL automaticVideoEnabled;
static dispatch_block_t deferredVideoOriginal;

static NSString *CSMessageCurrentAccount(void) { return activeAccount; }
static NSUInteger CSBackupAccountEpoch(void) { return accountEpoch; }
static BOOL CSBackupAccountIsSuspended(void) { return suspendedAccount; }
static BOOL CSVideoParseAutomaticEnabled(void) { return automaticVideoEnabled; }
static BOOL CSBackupPerformAtAccountEpoch(NSUInteger epoch, dispatch_block_t handoff) {
    if (epoch!=accountEpoch) return NO;
    handoff();
    return YES;
}
static NSString *CSVideoParseConversation(UIViewController *chat) {
    id conversation=((BaseMsgContentViewController *)chat).conversation;
    return [conversation isKindOfClass:NSString.class] ? conversation : nil;
}
static BOOL CSVideoParseConfirmOutgoing(__unused UIViewController *chat, NSString *text, dispatch_block_t sendOriginal) {
    if (![text hasPrefix:@"https://video.example/"]) return NO;
    deferredVideoOriginal=[sendOriginal copy];
    return YES;
}

static BOOL CSMessageStatisticsIsEnabled(void) {return featureEnabled;}
static id CSMessageNativeObject(id object, NSString *selector) {
    if (![selector isEqualToString:@"getCurrentChatName"]) abort();
    BaseMsgContentViewController *source=object;
    if (source.failsConversationLookup) [NSException raise:@"Fixture" format:@"Unavailable chat context"];
    return source.conversation;
}
static void CSMessageStatisticsRunCommand(NSString *conversation, CSMessageStatisticsPreset preset,
                                          NSUInteger customDays, UIViewController *source) {
    commandCalls++;
    lastPreset=preset;
    lastCustomDays=customDays;
    lastConversation=conversation;
    lastSource=source;
    if (reenter) {
        reenter=NO;
        [(BaseMsgContentViewController *)source AsyncSendMessage:@"/zybh xxtj d1" replyingMsg:nil referPartialInfo:nil
                                                       isPasted:NO fromVoiceRecord:NO atSendReportSnapshot:nil];
    }
}
static void CSMessageStatisticsRunAICommand(NSString *conversation, NSUInteger days, UIViewController *source) {
    aiCommandCalls++;
    lastAIDays=days;
    lastConversation=conversation;
    lastSource=source;
    if (reenter) {
        reenter=NO;
        [(BaseMsgContentViewController *)source AsyncSendMessage:@"/zybh aifx" replyingMsg:nil referPartialInfo:nil
                                                       isPasted:NO fromVoiceRecord:NO atSendReportSnapshot:nil];
    }
}
static void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP *original) {
    hookInstalls++;
    *original=method_setImplementation(class_getInstanceMethod(cls,selector),replacement);
}

#include "MessageStatisticsComposerHook.h"

static NSUInteger checks, failures;
static void Check(BOOL pass, NSString *message) {
    checks++;
    if (!pass) {
        failures++;
        fprintf(stderr,"FAIL: %s\n",message.UTF8String);
    }
}

static void Send(BaseMsgContentViewController *page,id text) {
    [page AsyncSendMessage:text replyingMsg:nil referPartialInfo:nil isPasted:NO fromVoiceRecord:NO atSendReportSnapshot:nil];
}

static void TestParser(void) {
    CSMessageStatisticsPreset preset=CSMessageStatisticsPresetLast30Days;
    NSUInteger customDays=99;
    NSString *beyondLimit=[NSString stringWithFormat:@"/zybh xxtj %llu",(unsigned long long)NSIntegerMax+1];
    for (id text in @[@"",@42,NSNull.null,@"/zybh xxtj d0",@"/zybh xxtj d5",@"/zybh xxtj d10",@"/ZYBH xxtj d1",
                      @" /zybh xxtj d1",@"/zybh  xxtj d1",@"/zybh xxtj d1 ",@"/zybh xxtj d1\n",@"文字 /zybh xxtj d1",
                      @"/zybh xxtj ",@"/zybh xxtj 0",@"/zybh xxtj 000",@"/zybh xxtj -3",@"/zybh xxtj +3",
                      @"/zybh xxtj 3.5",@"/zybh xxtj ٣",@"/zybh xxtj ３",@"/zybh xxtj 3天",@"/zybh xxtj 3 ",
                      beyondLimit,@"/zybh xxtj 999999999999999999999999999999999999"]) {
        Check(!CSMessageStatisticsParseCommand(text,&preset,&customDays) &&
              preset==CSMessageStatisticsPresetLast30Days && customDays==99,
              @"near matches leave caller state and original text untouched");
    }
    Check(!CSMessageStatisticsParseCommand(nil,NULL,NULL),@"nil is not a command");
    Check(CSMessageStatisticsParseCommand(@"/zybh xxtj d4",&preset,&customDays) &&
          preset==CSMessageStatisticsPresetLast30Days && customDays==0,@"d4 selects the thirty-day preset");
    Check(CSMessageStatisticsParseCommand(@"/zybh xxtj 1",&preset,&customDays) &&
          preset==CSMessageStatisticsPresetCustomDays && customDays==1,@"one is a positive custom day count");
    Check(CSMessageStatisticsParseCommand(@"/zybh xxtj 0014",&preset,&customDays) &&
          preset==CSMessageStatisticsPresetCustomDays && customDays==14,@"leading zeros leave the decimal count unchanged");
    NSString *limit=[NSString stringWithFormat:@"/zybh xxtj %llu",(unsigned long long)NSIntegerMax];
    Check(CSMessageStatisticsParseCommand(limit,&preset,&customDays) &&
          preset==CSMessageStatisticsPresetCustomDays && customDays==NSIntegerMax,@"the largest signed calendar day count parses without overflow");
    Check(CSMessageStatisticsParseCommand(@"/zybh xxtj 14",NULL,NULL),@"caller can test a custom command without requesting outputs");
    Check(CSMessageStatisticsParseCommand(@"/zybh xxtj d1",NULL,NULL),@"caller can test a preset command without requesting outputs");

    NSUInteger aiDays=99;
    NSString *aiOverflow=[NSString stringWithFormat:@"/zybh aifx %llu",(unsigned long long)NSIntegerMax+1];
    for (id value in @[@42, @"/zybh aifx 0", @"/zybh aifx 000", @"/zybh aifx -1", @"/zybh aifx +1",
                       @"/zybh aifx 3.5", @"/zybh aifx ３", @"/zybh aifx d3", @"/zybh aifx 3天",
                       @"/zybh aifx 3 ", @"/zybh aifx ", @"/zybh  aifx", @"/zybh aifx\n", @"/ZYBH aifx", aiOverflow]) {
        Check(!CSMessageStatisticsParseAICommand(value,&aiDays) && aiDays==99,@"invalid AI argument leaves outputs untouched");
    }
    Check(!CSMessageStatisticsParseAICommand(@"/pkc aifx",NULL) &&
          !CSMessageStatisticsParseAICommand(@"/pkc aifx 3",NULL),@"the v9 prefix no longer invokes AI");
    Check(!CSMessageStatisticsParseAICommand(nil,NULL),@"nil is not an AI command");
    Check(CSMessageStatisticsParseAICommand(@"/zybh aifx",&aiDays) && aiDays==1,@"bare AI command selects today");
    Check(CSMessageStatisticsParseAICommand(@"/zybh aifx 0014",&aiDays) && aiDays==14,@"ASCII day argument selects the requested natural days");
    NSString *aiLimit=[NSString stringWithFormat:@"/zybh aifx %llu",(unsigned long long)NSIntegerMax];
    Check(CSMessageStatisticsParseAICommand(aiLimit,&aiDays) && aiDays==NSIntegerMax,@"AI day argument honors the signed calendar boundary");
    Check(CSMessageStatisticsParseAICommand(@"/zybh aifx",NULL),@"caller can test an AI command without requesting days");
}

static void TestComposerHook(void) {
    CSMessageStatisticsInstallComposerHook();
    Check(hookInstalls==1,@"the checked composer ABI installs once");
    BaseMsgContentViewController *page=[BaseMsgContentViewController new];
    NSMutableString *first=[NSMutableString stringWithString:@"friend"];
    page.conversation=first;
    Send(page,@"/zybh xxtj d1");
    [first appendString:@"-changed"];
    Check(commandCalls==1 && lastPreset==CSMessageStatisticsPresetToday && page.nativeSends==0,
          @"today dispatches locally without submitting the literal");
    Check(lastSource==page && [lastConversation isEqualToString:@"friend"],@"route pins the active conversation and source controller");
    page.conversation=@"room@chatroom";
    Send(page,@"/zybh xxtj d2");
    Check(commandCalls==2 && lastPreset==CSMessageStatisticsPresetYesterday && [lastConversation isEqualToString:@"room@chatroom"],
          @"yesterday applies to the source group");
    [page AsyncSendMessage:@"/zybh xxtj d3" replyingMsg:nil referPartialInfo:nil isPasted:YES fromVoiceRecord:NO atSendReportSnapshot:nil];
    Check(commandCalls==3 && lastPreset==CSMessageStatisticsPresetLast7Days && page.nativeSends==0,@"pasted standalone command uses seven local calendar days");

    featureEnabled=NO;
    Send(page,@"/zybh xxtj d1");
    Check(commandCalls==3 && page.nativeSends==1,@"disabled statistics follows the native send route");
    featureEnabled=YES;
    NSObject *reply=[NSObject new],*partial=[NSObject new],*report=[NSObject new];
    [page AsyncSendMessage:@"/zybh xxtj d1" replyingMsg:reply referPartialInfo:partial isPasted:YES fromVoiceRecord:YES atSendReportSnapshot:report];
    Check(commandCalls==3 && page.nativeSends==2 &&
          [page.lastNativeArguments isEqualToArray:@[@"/zybh xxtj d1",reply,partial,@YES,@YES,report]],
          @"native quoted and voice sends keep every argument");
    Send(page,@"ordinary text");
    Check(commandCalls==3 && page.nativeSends==3 && [page.lastNativeArguments.firstObject isEqualToString:@"ordinary text"],
          @"ordinary text reaches the original send once");
    dispatch_semaphore_t completed=dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
        Send(page,@"/zybh xxtj d1");
        dispatch_semaphore_signal(completed);
    });
    Check(dispatch_semaphore_wait(completed,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0,
          @"off-main fixture completes");
    Check(commandCalls==3 && page.nativeSends==4,@"off-main callback follows the original send");

    reenter=YES;
    Send(page,@"/zybh xxtj d1");
    Check(commandCalls==4 && page.nativeSends==4,@"a synchronous duplicate command cannot recurse or leak to native send");
    page.failsConversationLookup=YES;
    Send(page,@"/zybh xxtj d1");
    Check(commandCalls==5 && lastSource==page && !lastConversation.length && page.nativeSends==4,
          @"unavailable chat context remains local and reaches coordinated feedback");
    page.failsConversationLookup=NO;
    Send(page,@"/zybh xxtj d4");
    Check(commandCalls==6 && lastPreset==CSMessageStatisticsPresetLast30Days && lastCustomDays==0 && page.nativeSends==4,
          @"d4 reaches the local coordinator as the thirty-day preset");
    Send(page,@"/zybh xxtj 14");
    Check(commandCalls==7 && lastPreset==CSMessageStatisticsPresetCustomDays && lastCustomDays==14 && page.nativeSends==4,
          @"positive custom day count reaches the local coordinator");
    Send(page,@"/zybh xxtj 0");
    Check(commandCalls==7 && page.nativeSends==5 && [page.lastNativeArguments.firstObject isEqualToString:@"/zybh xxtj 0"],
          @"zero falls outside command grammar and keeps native delivery");

    featureEnabled=NO;
    Send(page,@"/zybh aifx");
    Check(aiCommandCalls==1 && commandCalls==7 && lastAIDays==1 && lastSource==page && page.nativeSends==5 &&
          [lastConversation isEqualToString:@"room@chatroom"],@"the coordinator provides local guidance even while ordinary statistics is disabled");
    featureEnabled=YES;
    Send(page,@"/zybh aifx 14");
    Check(aiCommandCalls==2 && lastAIDays==14 && page.nativeSends==5,@"explicit AI days route without sending the literal command");
    Send(page,@"/zybh aifx 0");
    Check(aiCommandCalls==2 && page.nativeSends==6,@"invalid AI text follows the native send route");
    [page AsyncSendMessage:@"/zybh aifx" replyingMsg:reply referPartialInfo:partial isPasted:NO fromVoiceRecord:NO atSendReportSnapshot:report];
    Check(aiCommandCalls==2 && page.nativeSends==7,@"a quoted AI command stays a native reply");
    reenter=YES;
    Send(page,@"/zybh aifx");
    Check(aiCommandCalls==3 && page.nativeSends==7,@"synchronous AI command recursion consumes the duplicate locally");
    Send(page,@"/pkc aifx");
    Check(aiCommandCalls==3 && page.nativeSends==8 && [page.lastNativeArguments.firstObject isEqualToString:@"/pkc aifx"],
          @"the v9 prefix follows the normal send route");

    Send(page,@"https://video.example/disabled");
    Check(page.nativeSends==9 && !deferredVideoOriginal,@"automatic parsing off keeps the existing send route");
    automaticVideoEnabled=YES;
    NSMutableString *share=[NSMutableString stringWithString:@"https://video.example/video"];
    [page AsyncSendMessage:share replyingMsg:nil referPartialInfo:nil isPasted:YES fromVoiceRecord:NO atSendReportSnapshot:report];
    Check(page.nativeSends==9 && deferredVideoOriginal,@"a recognized share defers native sending while confirmation is pending");
    [share appendString:@"-changed"];
    deferredVideoOriginal();
    deferredVideoOriginal();
    Check(page.nativeSends==10 && [page.lastNativeArguments isEqualToArray:
        @[@"https://video.example/video",NSNull.null,NSNull.null,@YES,@NO,report]],
        @"send-original keeps the captured text and metadata and runs exactly once");

    Send(page,@"https://video.example/chat-change");
    page.conversation=@"different";
    deferredVideoOriginal();
    Check(page.nativeSends==10,@"a delayed original is never sent after changing conversations");
    Send(page,@"https://video.example/account-change");
    accountEpoch++;
    deferredVideoOriginal();
    Check(page.nativeSends==10,@"a delayed original is never sent across an account boundary");
    deferredVideoOriginal=nil;
}

int main(void) {
    @autoreleasepool {
        TestParser();
        TestComposerHook();
        printf("Message statistics command: %lu checks, %lu failures\n",(unsigned long)checks,(unsigned long)failures);
    }
    return failures ? 1 : 0;
}
