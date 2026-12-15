#import "CSTimeJournalInternal.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSSettingsPresentation.h"

// Authentication and the action sheet can span a trip to the background.
// Neither is necessarily hosted by a time-machine page.
@interface CSTimeJournalGrant : NSObject
@property(nonatomic,weak) UIAlertController *sheet;
@property(nonatomic) BOOL expired;
@end
@implementation CSTimeJournalGrant
- (instancetype)init {
    if ((self=[super init])) {
        for (NSString *name in @[UIApplicationDidEnterBackgroundNotification,@"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification])
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    }
    return self;
}
- (void)changed:(NSNotification *)note {
    if (!NSThread.isMainThread) {dispatch_async(dispatch_get_main_queue(),^{[self changed:note];});return;}
    if ([note.name isEqual:UIApplicationDidEnterBackgroundNotification] && !CSTimeOption(@"lock")) return;
    self.expired=YES;
    if (self.sheet.presentingViewController) [self.sheet dismissViewControllerAnimated:NO completion:nil];
}
@end

static void OfferJournal(UIViewController *host, NSString *account, NSUInteger epoch, NSString *chat, NSDictionary *source, CSTimeJournalGrant *grant) {
    if (grant.expired || !CSSettingsCanPresentFrom(host) || !CSTimeJournalVisible(account,epoch,chat,source) || !host.navigationController) return;
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:@"加入时光机"
        message:@"只保存消息位置。手写的文字和选取的照片仅自己可见，原消息删除后将无法回看。"
        preferredStyle:UIAlertControllerStyleActionSheet];
    grant.sheet=sheet;
    __weak UIViewController *weakHost=host;
    for (NSString *kind in @[@"saved",@"after",@"wish",@"capsule"]) {
        [sheet addAction:[UIAlertAction actionWithTitle:CSTimeJournalTitle(kind) style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            CSSettingsAfterDismissingSheet(grant.sheet, ^{
                if (!grant.expired && CSTimeJournalVisible(account,epoch,chat,source) && CSSettingsCanPresentFrom(weakHost))
                    CSTimeJournalEdit(weakHost,chat,kind,nil,source);
            });
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView=host.view;
    sheet.popoverPresentationController.sourceRect=CGRectMake(CGRectGetMidX(host.view.bounds),CGRectGetMidY(host.view.bounds),1,1);
    [host presentViewController:sheet animated:YES completion:nil];
}

void CSTimeJournalAddMemory(UIViewController *host, NSDictionary *configuration, NSDictionary *item) {
    if (![item[@"date"] isKindOfClass:NSDate.class] || !item[@"senderID"] || !configuration[@"conversation"]) return;
    NSDictionary *source=@{@"senderID":item[@"senderID"],@"localID":item[@"localID"] ?: @0,@"serverID":item[@"serverID"] ?: @0,
                           @"messageType":item[@"messageType"] ?: @1,@"sent":@((long long)[item[@"date"] timeIntervalSince1970])};
    OfferJournal(host,configuration[@"account"],CSBackupAccountEpoch(),configuration[@"conversation"],source,[CSTimeJournalGrant new]);
}

@interface CSTimeJournalMenu ()
@property(nonatomic,strong) CSMessageActionContext *context;
@property(nonatomic,copy) NSDictionary *source;
@property(nonatomic) BOOL started;
@end

@implementation CSTimeJournalMenu
+ (instancetype)targetForCell:(id)cell {
    if (!NSThread.isMainThread || !CSTimeMachineMessageEnabled() || CSCloseFriendPluginEntryHidden() ||
        !CSBackupIsReady() || CSBackupAccountIsSuspended()) return nil;
    id model=CSMessageActionNativeObject(cell,@"viewModel");
    for (NSString *restriction in @[@"isRecordDetail",@"isChatRoomMessageUnsafe"]) {
        @try {
            if (CSMessageNativeSupports(model,restriction,@"B",@[]) && [CSMessageNativeInvoke(model,restriction,@[]) boolValue]) return nil;
        } @catch (__unused NSException *e) { return nil; }
    }
    CSMessageNativeEnvironment *environment=[CSMessageNativeEnvironment new];
    UIViewController *host=[environment controllerForCell:cell];
    if (!host.viewIfLoaded.window || host.isBeingDismissed || host.isMovingFromParentViewController ||
        host.navigationController.topViewController!=host) return nil;
    NSString *chat=CSMessageActionNativeObject(host,@"getCurrentChatName");
    if (!CSCalendarMemoValidSourceText(chat)) return nil;
    CSMessageActionContext *c=[CSMessageActionContext contextWithCell:cell controller:host accountID:environment.currentAccountID
        accountEpoch:CSBackupAccountEpoch() conversationID:chat bindingGeneration:0];
    if (!c) return nil;
    NSString *sender=c.outgoing ? c.accountID : ([chat hasSuffix:@"@chatroom"] ? CSMessageActionNativeObject(c.sourceWrap,@"m_nsRealChatUsr") : chat);
    if (!CSCalendarMemoValidSourceText(sender)) return nil;
    NSDictionary *source=@{@"senderID":sender,@"localID":@(c.localID),@"serverID":@(c.serverID),@"messageType":@(c.messageType),
                           @"sent":@(CSMessageNativeUnsigned(c.sourceWrap,@"m_uiCreateTime"))};
    if (!CSTimeJournalVisible(c.accountID,c.accountEpoch,chat,source)) return nil;
    CSTimeJournalMenu *menu=[self new]; menu.context=c; menu.source=source;
    return menu;
}
- (BOOL)canPerformAction:(SEL)action withSender:(__unused id)sender {
    if (self.started || action!=@selector(cs_addToTimeJournal:)) return NO;
    CSTimeJournalMenu *current=[CSTimeJournalMenu targetForCell:self.context.cell];
    return current && current.context.controller==self.context.controller && current.context.sourceWrap==self.context.sourceWrap &&
        [self.context matchesSourceContext:current.context] && [self.source isEqual:current.source];
}
- (void)cs_addToTimeJournal:(id)sender {
    if (![self canPerformAction:_cmd withSender:sender]) return;
    UIViewController *host=self.context.controller;
    if (UIApplication.sharedApplication.applicationState!=UIApplicationStateActive || !CSSettingsCanPresentFrom(host)) return;
    self.started=YES;
    CSTimeJournalGrant *grant=[CSTimeJournalGrant new];
    CSTimeAuthenticate(host,^{
        CSMessageActionContext *c=self.context;
        if (CSTimeMachineMessageEnabled() && [c.sourceConversationID isEqual:CSMessageActionNativeObject(host,@"getCurrentChatName")])
            OfferJournal(host,c.accountID,c.accountEpoch,c.sourceConversationID,self.source,grant);
    });
}
@end
