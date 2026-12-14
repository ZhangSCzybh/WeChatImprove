#import "CSBackupFileHelperMenu.h"
#import "CSBackupBootstrap.h"
#import "CSBackupCodec.h"
#import "CSBackupManager.h"
#import "CSBackupPreviewViewController.h"
#import "CSAuthorizationManager.h"
#import "CSCloseFriendBridge.h"
#import "CSMessageNativeActionAdapter.h"
#include <sys/stat.h>

@interface CSBackupFileHelperMenu ()
@property(nonatomic,strong) CSMessageActionContext *context;
@property(nonatomic) BOOL started;
@end

static BOOL CSBackupIsFileMessage(id wrap) {
    if (CSMessageNativeUnsigned(wrap,@"m_uiMessageType")!=49) return NO;
    NSString *title=CSMessageActionNativeObject(wrap,@"m_nsTitle");
    NSString *ext=[title isKindOfClass:NSString.class]?title.pathExtension:nil;
    if (!ext.length) ext=CSMessageActionNativeObject(wrap,@"m_nsAppFileExt");
    if (![ext isKindOfClass:NSString.class] || ![ext.lowercaseString isEqual:@"wcbak"]) return NO;
    if (CSMessageNativeSupports(wrap,@"IsFileMsg",@"B",@[])) {
        @try { return [CSMessageNativeInvoke(wrap,@"IsFileMsg",@[]) boolValue]; }
        @catch (__unused NSException *exception) { return NO; }
    }
    return CSMessageNativeUnsigned(wrap,@"m_uiAppMsgInnerType")==6;
}

static BOOL CSBackupInFileHelper(UIViewController *chat) {
    return chat && chat.viewIfLoaded.window && chat.navigationController.topViewController==chat &&
        !chat.isBeingDismissed && !chat.isMovingFromParentViewController &&
        [CSMessageActionNativeObject(chat,@"getCurrentChatName") isEqual:@"filehelper"];
}

@implementation CSBackupFileHelperMenu
+ (instancetype)targetForCell:(id)cell {
    if (!NSThread.isMainThread || !CSBackupIsFileMessage(CSMessageActionResolveSourceWrap(cell)) ||
        CSBackupAccountIsSuspended() || CSCloseFriendPluginEntryHidden()) return nil;
    id model=CSMessageActionNativeObject(cell,@"viewModel");
    for (NSString *restriction in @[@"isRecordDetail",@"isChatRoomMessageUnsafe"]) {
        @try {
            if (CSMessageNativeSupports(model,restriction,@"B",@[]) &&
                [CSMessageNativeInvoke(model,restriction,@[]) boolValue]) return nil;
        } @catch (__unused NSException *exception) { return nil; }
    }
    CSMessageNativeEnvironment *environment=[CSMessageNativeEnvironment new];
    UIViewController *chat=[environment controllerForCell:cell];
    if (!CSBackupInFileHelper(chat)) return nil;
    CSMessageActionContext *context=[CSMessageActionContext contextWithCell:cell controller:chat
        accountID:environment.currentAccountID accountEpoch:CSBackupAccountEpoch()
        conversationID:@"filehelper" bindingGeneration:1];
    if (!context) return nil;
    CSBackupFileHelperMenu *target=[self new];
    target.context=context;
    return target;
}
- (BOOL)canPerformAction:(SEL)action withSender:(__unused id)sender {
    if (action!=@selector(cs_restoreBackup:) || self.started) return NO;
    CSBackupFileHelperMenu *current=[CSBackupFileHelperMenu targetForCell:self.context.cell];
    return current && current.context.controller==self.context.controller &&
        [self.context matchesSourceContext:current.context] && current.context.sourceWrap==self.context.sourceWrap;
}
- (BOOL)canPresent {
    UIViewController *chat=self.context.controller;
    return CSBackupInFileHelper(chat) && !chat.presentedViewController &&
        UIApplication.sharedApplication.applicationState==UIApplicationStateActive &&
        !CSBackupAccountIsSuspended() && !CSCloseFriendPluginEntryHidden() &&
        [self.context isValidForAccountID:[CSMessageNativeEnvironment new].currentAccountID epoch:CSBackupAccountEpoch()];
}
- (void)showError:(NSString *)message {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"无法恢复备份" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self.context.controller presentViewController:alert animated:YES completion:nil];
}
- (void)cs_restoreBackup:(id)sender {
    if (![self canPerformAction:_cmd withSender:sender] || ![self canPresent]) return;
    CSAuthorizationManager *authorization=CSAuthorizationManager.sharedManager;
    if (!authorization.isAuthorized) {
        [authorization requestAuthorizationWithPresentingViewController:self.context.controller completion:^(BOOL accepted, __unused NSString *message){
            if (accepted && authorization.isAuthorized) dispatch_async(dispatch_get_main_queue(),^{ [self cs_restoreBackup:nil]; });
        }];
        return;
    }
    self.started=YES;
    // Resolve only the selected message's native attachment, never a path assembled from its title.
    id wrap=self.context.sourceWrap;
    NSString *path=CSMessageActionNativeObject(wrap,@"GetAppAttachmentPath");
    if (![path isKindOfClass:NSString.class] || !path.isAbsolutePath) path=CSMessageNativeAppDataPath(self.context);
    unsigned long long size=CSMessageNativeUnsigned(wrap,@"m_uiAppDataSize");
    struct stat st;
    if (!path.isAbsolutePath || lstat(path.fileSystemRepresentation,&st) || !S_ISREG(st.st_mode) ||
        st.st_size<=0 || (size && size!=(unsigned long long)st.st_size)) {
        [self showError:@"请先点开该文件，下载完成后再长按选择「恢复备份」。若文件已过期，请重新发送。"];
        return;
    }
    if ((unsigned long long)st.st_size>CSBackupMaximumFileSize) {
        [self showError:@"备份超过 32 MiB，无法导入。"];return;
    }
    [CSBackupManager.sharedManager importURL:[NSURL fileURLWithPath:path] completion:^(NSDictionary *snapshot,NSError *error) {
        if (![self canPresent] || !authorization.isAuthorized) return;
        if (error || !snapshot) { [self showError:error.localizedDescription?:@"未能读取备份文件。"];return; }
        UIViewController *chat=self.context.controller;
        [chat.navigationController pushViewController:[[CSBackupPreviewViewController alloc] initWithSnapshot:snapshot] animated:YES];
    }];
}
@end
