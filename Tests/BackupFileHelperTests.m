#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <sys/stat.h>
#import "CSBackupStore.h"
#import "CSBackupRegistry.h"
#import "CSTimeJournalSchema.h"
#import "CSBackupCodec.h"
#import "CSBackupAssets.h"
#import "CSBackupRestoreDiagnostics.h"
#import "CSBackupFileHelperMenu.h"
#import "CSMessageSendAdapter.h"

static NSUInteger checks,epoch=1,sends,imports;
static BOOL hidden,authorized=YES,suspended,switchDuringValidation;
static NSString *account=@"me";
static NSUInteger CSBackupAccountEpoch(void){return epoch;}
static BOOL CSBackupAccountIsSuspended(void){return suspended;}
static BOOL CSCloseFriendPluginEntryHidden(void){return hidden;}
#define CHECK(...) do {checks++;if(!(__VA_ARGS__)){fprintf(stderr,"FAIL %d: %s\n",__LINE__,#__VA_ARGS__);exit(1);}}while(0)
#import "BackupTestUIKit.h"

enum { UIApplicationStateActive=0, UIImageRenderingModeAlwaysOriginal=1 };
@interface UIApplication : NSObject @end
@implementation UIApplication
+ (instancetype)sharedApplication{return [self new];}
- (NSInteger)applicationState{return UIApplicationStateActive;}
@end
@interface UIImage : NSObject @end
@implementation UIImage
+ (id)systemImageNamed:(__unused NSString *)name{return [self new];}
- (id)imageWithTintColor:(__unused id)color{return self;}
- (id)imageWithRenderingMode:(__unused NSInteger)mode{return self;}
@end
@interface UIColor : NSObject @end
@implementation UIColor
+ (id)whiteColor{return [self new];}
@end
@interface CSAuthorizationManager : NSObject @end
@implementation CSAuthorizationManager
+ (instancetype)sharedManager{return [self new];}
- (BOOL)isAuthorized{return authorized;}
- (void)requestAuthorizationWithPresentingViewController:(__unused id)chat completion:(void (^)(BOOL,NSString *))completion{completion(NO,@"");}
@end

@interface CMessageWrap : NSObject
@property NSString *m_nsFromUsr,*m_nsToUsr,*m_nsTitle,*m_nsAppFileExt,*attachment;
@property unsigned int m_uiMessageType,m_uiAppMsgInnerType,m_uiMesLocalID,m_uiStatus,m_uiCreateTime,m_uiAppDataSize;
@property long long m_n64MesSvrID;
@end
@implementation CMessageWrap
+ (id)genFileAppMsgWithFileName:(NSString *)filename filePath:(NSString *)path fileData:(NSData *)data {
    CHECK(!path && data.length);
    CMessageWrap *w=[self new];w.m_uiMessageType=49;w.m_uiAppMsgInnerType=6;w.m_uiMesLocalID=1;
    w.m_nsTitle=filename;w.m_nsAppFileExt=filename.pathExtension;w.m_uiAppDataSize=(unsigned)data.length;return w;
}
- (BOOL)IsFileMsg{return self.m_uiAppMsgInnerType==6;}
- (id)GetAppAttachmentPath{return self.attachment;}
@end
static CMessageWrap *sent;
static NSData *payload;
@interface CMessageMgr : NSObject @end
@implementation CMessageMgr
- (void)AddAppMsg:(NSString *)chat MsgWrap:(CMessageWrap *)wrap Data:(NSData *)bytes Scene:(unsigned)scene {
    CHECK([chat isEqual:@"filehelper"] && [wrap.m_nsToUsr isEqual:chat] && [wrap.m_nsFromUsr isEqual:account]);
    CHECK(!wrap.m_uiMesLocalID && !wrap.m_n64MesSvrID && wrap.m_uiStatus==1 && wrap.m_uiCreateTime && scene==1);
    sends++;sent=wrap;payload=bytes;sent.m_uiMesLocalID=42;
}
@end
@interface CContactMgr : NSObject @end
@implementation CContactMgr
- (id)getSelfContact{return self;}
- (NSString *)m_nsUsrName{return account;}
@end
@interface MMContext : NSObject @end
@implementation MMContext
+ (id)currentContext{return [self new];}
- (id)getService:(Class)cls{return [cls new];}
@end
@interface BaseMsgContentViewController : UIViewController
@property NSString *getCurrentChatName;
@end
@implementation BaseMsgContentViewController @end
@interface AppFileMessageCellView : NSObject
@property BaseMsgContentViewController *getViewController;
@property CMessageWrap *getCurrentMessageWrap;
@property BOOL isRecordDetail,isChatRoomMessageUnsafe;
@end
@implementation AppFileMessageCellView
- (id)viewModel{return self;}
@end
@interface MMMenuItem : NSObject
@property(weak) CSBackupFileHelperMenu *target;
@property SEL action;
@property NSString *title;
@property long long menuType;
@end
@implementation MMMenuItem
- (instancetype)initWithTitle:(NSString *)title icon:(id)icon target:(id)target action:(SEL)action {
    CHECK(icon);if((self=[super init])){_title=title;_target=target;_action=action;}return self;
}
@end

// Only scheduling and the UIKit color decoder are replaced at the manager boundary.
typedef void (^CSBackupCompletion)(id,NSError *);
@interface CSBackupManager : NSObject
@property CSBackupStore *store;
@property NSString *status;
@property(copy) dispatch_block_t beforeCompletion;
@end
@implementation CSBackupManager
+ (instancetype)sharedManager{static CSBackupManager *manager;return manager?: (manager=[self new]);}
- (instancetype)engine{return self;}
- (NSDictionary *)currentContext{return @{@"account":account};}
- (NSURL *)resourceRoot{return self.store.root;}
- (BOOL)validateColors:(NSDictionary *)snapshot error:(__unused NSError **)error{
    if(switchDuringValidation)epoch++;
    return [snapshot[@"fields"][0][@"key"] isEqual:@"roundAvatar"];
}
- (void)perform:(id (^)(NSError **))work completion:(CSBackupCompletion)completion {
    NSError *error=nil;id result=work(&error);
    if(self.beforeCompletion){self.beforeCompletion();self.beforeCompletion=nil;}
    completion(result,error);
}
- (void)performRestore:(NSString *)stage work:(id (^)(NSError **))work completion:(CSBackupCompletion)completion {
    CHECK([stage isEqual:@"import"]);imports++;[self perform:work completion:completion];
}
#include "BackupIO.h"
@end
@interface CSBackupSettingsViewController : UIViewController
@property BOOL busy;
@property NSString *feedback;
@end
@implementation CSBackupSettingsViewController
- (void)setWorking:(BOOL)working{self.busy=working;}
- (void)message:(NSString *)title detail:(__unused NSString *)detail{self.feedback=title;}
#include "BackupSendUI.h"
@end
#include "BackupMenu.h"

static void SendAndCheck(NSDictionary *snapshot) {
    CSBackupSettingsViewController *page=[CSBackupSettingsViewController new];
    page.view.window=@YES;page.navigationController.topViewController=page;
    [page confirmSendSnapshot:snapshot name:@"方案/一.WCBAK"];
    UIAlertController *alert=page.presentedViewController;
    CHECK([alert.message containsString:@"未加密"] && [alert.message containsString:@"WeChatImprove-方案_一.wcbak"]);
    [Action(alert,@"取消") activate];CHECK(!sends && !page.busy);
    CSBackupManager.sharedManager.beforeCompletion=^{epoch++;};
    [Action(alert,@"发送") activate];CHECK(!sends && !page.busy && [page.feedback isEqual:@"未发送备份"]);
    [page confirmSendSnapshot:snapshot name:@"方案/一.WCBAK"];
    [Action(page.presentedViewController,@"发送") activate];
    CHECK(sends==1 && !page.busy && [page.feedback isEqual:@"已提交给微信"]);
    CHECK([sent.m_nsTitle isEqual:@"WeChatImprove-方案_一.wcbak"]);
    CHECK([[CSBackupCodec decode:payload error:NULL][@"id"] isEqual:snapshot[@"id"]]);
    NSString *longName=[@"🧰" stringByPaddingToLength:124 withString:@"🧰" startingAtIndex:0];
    CHECK([[page fileHelperFilename:longName] lengthOfBytesUsingEncoding:NSUTF8StringEncoding]<255);
}
static void CheckPrivateExports(NSDictionary *snapshot) {
    CSBackupManager *manager=CSBackupManager.sharedManager;
    NSMutableDictionary *private=snapshot.mutableCopy;
    private[@"fields"]=@[@{@"domain":@"standard",@"key":CSTimeJournalKey(account),@"present":@YES,
        @"value":@{@"chat":@[@{@"kind":@"saved",@"id":NSUUID.UUID.UUIDString,@"text":@"personal",@"date":@"2026-12-15"}]}}];
    NSData *data=[CSBackupCodec encode:private error:NULL];
    CHECK(data.length && [[CSBackupRegistry privateJournalOwner:private] isEqual:account]);
    NSString *filename=@"private.wcbak";
    NSDictionary *record=@{@"filename":filename};
    NSURL *url=[manager.store.root URLByAppendingPathComponent:filename];
    CHECK(CSBackupAtomicWrite(data,url,NULL));
    NSString *initial=account;
    __block NSUInteger blocked=0, allowed=0;
    CSBackupCompletion deny=^(id result,NSError *error){ CHECK(!result && [error.localizedDescription containsString:@"原账号"]); blocked++; };
    CSBackupCompletion permit=^(id result,NSError *error){
        CHECK(result && !error);
        if ([result isKindOfClass:NSURL.class]) {
            CHECK([[NSData dataWithContentsOfURL:result] isEqual:data]);
            CHECK([NSFileManager.defaultManager removeItemAtURL:result error:NULL]);
        } else CHECK([result isEqual:data]);
        allowed++;
    };
    account=@"foreign";
    CSBackupSettingsViewController *page=[CSBackupSettingsViewController new];
    [page confirmSendSnapshot:private name:@"private"];
    CHECK(!page.presentedViewController && [page.feedback isEqual:@"暂时无法发送"] && !sends);
    [manager encodeSnapshot:private completion:deny];
    [manager exportSnapshot:private completion:deny];
    [manager exportOriginal:record completion:deny];
    account=initial;
    suspended=YES;
    [manager encodeSnapshot:private completion:deny];
    suspended=NO;
    manager.beforeCompletion=^{epoch++;};
    [manager encodeSnapshot:private completion:deny];
    manager.beforeCompletion=^{account=@"foreign";};
    [manager exportSnapshot:private completion:deny];
    account=initial;
    manager.beforeCompletion=^{epoch++;};
    [manager exportOriginal:record completion:deny];
    CHECK(blocked==7 && !sends);
    NSString *folder=[NSTemporaryDirectory() stringByAppendingPathComponent:@"WeChatImproveBackupExports"];
    CHECK(![NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:NULL].count);
    [manager encodeSnapshot:private completion:permit];
    [manager exportSnapshot:private completion:permit];
    [manager exportOriginal:record completion:permit];
    CHECK(allowed==3);
    // Simulate a failed checksum and a truncated bplist in the original-file rescue menu.
    NSMutableDictionary *damaged=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:NULL error:NULL];
    damaged[@"name"]=@"damaged checksum";
    NSData *raw=[NSPropertyListSerialization dataWithPropertyList:damaged format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    CHECK(CSBackupAtomicWrite(raw,url,NULL) && ![CSBackupCodec decode:raw error:NULL]);
    account=@"foreign";
    [manager exportOriginal:record completion:deny];
    CHECK(CSBackupAtomicWrite([raw subdataWithRange:NSMakeRange(0,raw.length-32)],url,NULL));
    [manager exportOriginal:record completion:deny];
    account=initial;
    CHECK(blocked==9 && [NSFileManager.defaultManager removeItemAtURL:url error:NULL]);
}
static NSArray *nativeItems;
static CSBackupFileHelperMenu *Target(AppFileMessageCellView *cell) {
    NSArray *items=CSBackupRestoreMenuItems(cell,nativeItems);
    CHECK(items.count==2 && items.firstObject==nativeItems.firstObject);
    MMMenuItem *item=items.lastObject;
    CHECK([item.title isEqual:@"恢复备份"] && item.action==@selector(cs_restoreBackup:) && item.target);
    CHECK(item.menuType!=[nativeItems.firstObject menuType] && CSBackupRestoreMenuItems(cell,items)==items);
    return item.target;
}
static void CheckScope(AppFileMessageCellView *cell) {
    BaseMsgContentViewController *chat=cell.getViewController;
    CHECK(CSBackupRestoreMenuItems(cell,@[]).count==0);
    chat.getCurrentChatName=@"friend";CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);chat.getCurrentChatName=@"filehelper";
    sent.m_nsToUsr=@"room@chatroom";CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);sent.m_nsToUsr=@"filehelper";
    sent.m_nsTitle=@"name.wcbak.zip";CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);sent.m_nsTitle=@"name.WCBAK";
    sent.m_uiAppMsgInnerType=5;CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);sent.m_uiAppMsgInnerType=6;
    sent.m_uiMessageType=1;CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);sent.m_uiMessageType=49;
    hidden=YES;CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);hidden=NO;
    suspended=YES;CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);suspended=NO;
    cell.isRecordDetail=YES;CHECK(CSBackupRestoreMenuItems(cell,nativeItems)==nativeItems);cell.isRecordDetail=NO;
    CSBackupFileHelperMenu *stale=Target(cell);epoch++;[stale cs_restoreBackup:nil];CHECK(!chat.presentations && !imports);
    stale=Target(cell);cell.getCurrentMessageWrap=nil;[stale cs_restoreBackup:nil];CHECK(!chat.presentations && !imports);cell.getCurrentMessageWrap=sent;
    authorized=NO;[Target(cell) cs_restoreBackup:nil];CHECK(!chat.presentations && !imports);authorized=YES;
}
int main(int argc,char **argv){@autoreleasepool{
    CHECK(argc==2);
    NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];
    CSBackupStore *store=[[CSBackupStore alloc] initWithRoot:[root URLByAppendingPathComponent:@"BackupV2"]];
    CSBackupManager.sharedManager.store=store;
    NSDictionary *snapshot=@{@"magic":@"WeChatImproveBackup",@"formatVersion":@2,@"id":NSUUID.UUID.UUIDString,
        @"name":@"原始备份",@"createdAt":[NSDate dateWithTimeIntervalSince1970:150],@"kind":@"manual",
        @"source":@{@"account":account,@"installationID":@"test",@"pluginVersion":@"test"},
        @"fields":@[@{@"domain":@"legacy",@"key":@"roundAvatar",@"present":@NO}],@"assets":@{},@"warnings":@[]};
    CheckPrivateExports(snapshot);
    SendAndCheck(snapshot);
    BaseMsgContentViewController *chat=[BaseMsgContentViewController new];
    chat.view.window=@YES;chat.navigationController.topViewController=chat;chat.getCurrentChatName=@"filehelper";
    AppFileMessageCellView *cell=[AppFileMessageCellView new];cell.getViewController=chat;cell.getCurrentMessageWrap=sent;
    MMMenuItem *other=[MMMenuItem new];other.menuType=0x43535011;nativeItems=@[other];
    CheckScope(cell);
    sent.m_nsFromUsr=@"filehelper";sent.m_nsToUsr=account;
    sent.attachment=[root URLByAppendingPathComponent:@"opaque-native-attachment"].path;
    [Target(cell) cs_restoreBackup:nil];
    CHECK([[(UIAlertController *)chat.presentedViewController message] containsString:@"下载"] && !imports);
    chat.presentedViewController=nil;
    CHECK([payload writeToFile:sent.attachment atomically:YES]);
    sent.m_uiAppDataSize++;[Target(cell) cs_restoreBackup:nil];CHECK(!imports);sent.m_uiAppDataSize--;
    chat.presentedViewController=nil;
    NSMutableData *corrupt=[payload mutableCopy];((char *)corrupt.mutableBytes)[0]='x';
    CHECK([corrupt writeToFile:sent.attachment atomically:YES]);
    [Target(cell) cs_restoreBackup:nil];CHECK(imports==1 && chat.presentedViewController && ![store snapshots:NULL].count);
    chat.presentedViewController=nil;
    NSMutableDictionary *plan=[snapshot mutableCopy];plan[@"operation"]=@"reset";
    NSData *reset=[CSBackupCodec encode:plan error:NULL];CHECK([reset writeToFile:sent.attachment atomically:YES]);
    sent.m_uiAppDataSize=(unsigned)reset.length;
    [Target(cell) cs_restoreBackup:nil];CHECK(imports==2 && chat.presentedViewController && ![store snapshots:NULL].count);
    chat.presentedViewController=nil;
    CHECK([payload writeToFile:sent.attachment atomically:YES]);sent.m_uiAppDataSize=(unsigned)payload.length;
    switchDuringValidation=YES;[Target(cell) cs_restoreBackup:nil];switchDuringValidation=NO;
    CHECK(![store snapshots:NULL].count && !chat.navigationController.pushedController);
    CSBackupManager.sharedManager.beforeCompletion=^{epoch++;};
    [Target(cell) cs_restoreBackup:nil];CHECK(!chat.navigationController.pushedController);
    CSBackupFileHelperMenu *target=Target(cell);[target cs_restoreBackup:nil];[target cs_restoreBackup:nil];
    CSBackupPreviewViewController *preview=chat.navigationController.pushedController;
    CHECK(imports==5 && [preview.snapshot[@"id"] isEqual:snapshot[@"id"]]);
    CHECK([preview.snapshot[@"fields"] isEqual:snapshot[@"fields"]]);
    CHECK([preview.snapshot[@"name"] isEqual:snapshot[@"name"]] && [store snapshots:NULL].count==1);
    CHECK(![store journal:NULL] && [[NSData dataWithContentsOfFile:sent.attachment] isEqual:payload]);
    printf("Backup file helper: %lu checks passed (host round trip, temporary store, no real sends)\n",(unsigned long)checks);
}return 0;}
