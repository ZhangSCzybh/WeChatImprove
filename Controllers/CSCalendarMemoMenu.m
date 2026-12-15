#import "CSCalendarMemoMenu.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarMemoListViewController.h"
#import "CSCalendarMemoRecognition.h"
#import "CSCalendarMemoSchema.h"
#import "CSCalendarMemoStore.h"
#import "CSBackupBootstrap.h"
#import "CSCloseFriendBridge.h"
#import "CSMessageNativeActionAdapter.h"

@interface CSCalendarMemoMenu ()
@property(nonatomic, strong) CSMessageActionContext *context;
@property(nonatomic) BOOL started;
@end

static NSString *MemoConversationName(NSString *session) {
    id contacts=[[CSMessageNativeEnvironment new] serviceNamed:@"CContactMgr"], contact=nil;
    @try {
        if (CSMessageNativeSupports(contacts,@"getContactByName:",@"@",@[@"@"]))
            contact=CSMessageNativeInvoke(contacts,@"getContactByName:",@[session]);
    } @catch (__unused NSException *exception) {}
    for (NSString *selector in @[@"getContactDisplayName",@"m_nsRemark",@"m_nsNickName"]) {
        NSString *name=CSMessageActionNativeObject(contact,selector);
        if (CSCalendarMemoValidSourceText(name)) return name;
    }
    return [session hasSuffix:@"@chatroom"] ? @"群聊" : @"微信聊天";
}

@implementation CSCalendarMemoMenu
+ (instancetype)targetForCell:(id)cell {
    if (!NSThread.isMainThread || ![NSUserDefaults.standardUserDefaults boolForKey:CSCalendarMessageMemoKey] ||
        !CSBackupIsReady() || CSBackupAccountIsSuspended() || CSCloseFriendPluginEntryHidden()) return nil;
    id model=CSMessageActionNativeObject(cell,@"viewModel");
    for (NSString *restriction in @[@"isRecordDetail",@"isChatRoomMessageUnsafe"]) {
        @try {
            if (CSMessageNativeSupports(model,restriction,@"B",@[]) &&
                [CSMessageNativeInvoke(model,restriction,@[]) boolValue]) return nil;
        } @catch (__unused NSException *exception) { return nil; }
    }
    CSMessageNativeEnvironment *environment=[CSMessageNativeEnvironment new];
    UIViewController *chat=[environment controllerForCell:cell];
    if (!chat.viewIfLoaded.window || chat.isBeingDismissed || chat.isMovingFromParentViewController ||
        (chat.navigationController && chat.navigationController.topViewController!=chat)) return nil;
    NSString *session=CSMessageActionNativeObject(chat,@"getCurrentChatName");
    if (!CSCalendarMemoValidSourceText(session) || CSCloseFriendShouldHideUserName(session,CSCloseFriendSurfaceSession)) return nil;
    CSMessageActionContext *context=[CSMessageActionContext contextWithCell:cell controller:chat
        accountID:environment.currentAccountID accountEpoch:CSBackupAccountEpoch() conversationID:session bindingGeneration:0];
    if (context.messageType!=1) return nil;
    NSString *content=CSMessageActionNativeObject(context.sourceWrap,@"m_nsContent");
    if (![content isKindOfClass:NSString.class] || !content.length) return nil;
    CSCalendarMemoMenu *target=[self new];
    target.context=context;
    return target;
}

- (BOOL)canPerformAction:(SEL)action withSender:(__unused id)sender {
    if (action!=@selector(cs_addToMemo:) || self.started) return NO;
    CSCalendarMemoMenu *current=[CSCalendarMemoMenu targetForCell:self.context.cell];
    return current && current.context.controller==self.context.controller &&
        current.context.sourceWrap==self.context.sourceWrap && [self.context matchesSourceContext:current.context];
}

- (void)cs_addToMemo:(id)sender {
    if (![self canPerformAction:_cmd withSender:sender]) return;
    UIViewController *chat=self.context.controller;
    if (!chat || chat.presentedViewController || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) return;
    self.started=YES;
    NSString *session=self.context.sourceConversationID;
    id wrap=self.context.sourceWrap;
    NSString *content=CSMessageActionNativeObject(wrap,@"m_nsContent");
    if (![content isKindOfClass:NSString.class]) return;
    if (!self.context.outgoing && [session hasSuffix:@"@chatroom"]) {
        NSString *senderID=CSMessageActionNativeObject(wrap,@"m_nsRealChatUsr");
        if (CSCalendarMemoValidSourceText(senderID)) {
            NSString *prefix=[senderID stringByAppendingString:@":\n"];
            if ([content hasPrefix:prefix]) content=[content substringFromIndex:prefix.length];
        }
    }
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    BOOL recognize=![defaults objectForKey:CSCalendarRecognizeTimeKey] || [defaults boolForKey:CSCalendarRecognizeTimeKey];
    unsigned long long sent=CSMessageNativeUnsigned(wrap,@"m_uiCreateTime");
    NSString *messageID=self.context.serverID ? [NSString stringWithFormat:@"s:%llu",self.context.serverID] :
        [NSString stringWithFormat:@"l:%llu:%llu",self.context.localID,sent];
    NSArray *suggestions=recognize && sent ? CSCalendarMemoSuggestions(content,[NSDate dateWithTimeIntervalSince1970:sent]) : @[];
    NSMutableDictionary *draft=[@{@"content":content,@"date":CSCalendarMemoDateKey(NSDate.date),
        @"sourceID":messageID,@"sourceSession":session,@"sourceName":MemoConversationName(session),@"sourceTimestamp":@(sent)} mutableCopy];
    if (suggestions.count) [draft addEntriesFromDictionary:suggestions.firstObject];
    if ([self.context isValidForAccountID:[CSMessageNativeEnvironment new].currentAccountID epoch:CSBackupAccountEpoch()])
        CSCalendarPresentMessageMemo(chat,draft,suggestions);
}
@end
