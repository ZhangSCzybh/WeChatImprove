#import "CSCalendarImagePreferences.h"
#import "CSCalendarMemoStore.h"
#import "CSCalendarMemoSchema.h"
#import "CSCalendarMemoMenu.h"
#import "CSCalendarMemoRecognition.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSCloseFriendPolicy.h"

static BOOL blocked;
static NSUInteger checks, epoch=1, presented;
static NSString *account=@"me";
static NSDictionary *draft;
static NSArray *options;
static NSUserDefaults *defaults;
static BOOL CSBackupIsReady(void) { return YES; }
static BOOL CSBackupAccountIsSuspended(void) { return NO; }
static NSUInteger CSBackupAccountEpoch(void) { return epoch; }
static BOOL CSCloseFriendPluginEntryHidden(void) { return NO; }
static BOOL CSCloseFriendShouldHideUserName(__unused NSString *name, __unused CSCloseFriendSurface surface) { return blocked; }
#define CHECK(...) do {checks++;if(!(__VA_ARGS__)){fprintf(stderr,"FAIL %d: %s\n",__LINE__,#__VA_ARGS__);exit(1);}}while(0)

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunused-function"
#import "BackupTestUIKit.h"
#pragma clang diagnostic pop
enum { UIApplicationStateActive=0 };
@interface UIApplication : NSObject @end
@implementation UIApplication
+ (instancetype)sharedApplication { return [self new]; }
- (NSInteger)applicationState { return UIApplicationStateActive; }
@end

@interface CContactMgr : NSObject @end
@implementation CContactMgr
- (id)getSelfContact { return self; }
- (NSString *)m_nsUsrName { return account; }
- (id)getContactByName:(__unused NSString *)name { return self; }
- (NSString *)getContactDisplayName { return @"设计组"; }
@end
@interface MMContext : NSObject @end
@implementation MMContext
+ (id)currentContext { return [self new]; }
- (id)getService:(Class)cls { return [cls new]; }
@end
@interface CMessageWrap : NSObject
@property NSString *m_nsFromUsr,*m_nsToUsr,*m_nsContent,*m_nsRealChatUsr;
@property unsigned int m_uiMessageType,m_uiMesLocalID,m_uiCreateTime;
@property long long m_n64MesSvrID;
@end
@implementation CMessageWrap @end
@interface BaseMsgContentViewController : UIViewController
@property NSString *getCurrentChatName;
@end
@implementation BaseMsgContentViewController @end
@interface TextMessageCellView : NSObject
@property BaseMsgContentViewController *getViewController;
@property CMessageWrap *getCurrentMessageWrap;
@property BOOL isRecordDetail,isChatRoomMessageUnsafe;
@end
@implementation TextMessageCellView
- (id)viewModel { return self; }
@end
static void CSCalendarPresentMessageMemo(__unused UIViewController *chat, NSDictionary *item, NSArray *choices) {
    ++presented; draft=item; options=choices;
}
#import "MemoDates.h"
#import "MemoMenu.h"

int main(void) { @autoreleasepool {
    NSString *suite=[@"CalendarMemoMenuTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    BaseMsgContentViewController *chat=[BaseMsgContentViewController new];
    chat.getCurrentChatName=@"team@chatroom"; chat.view.window=[NSObject new]; chat.navigationController.topViewController=chat;
    TextMessageCellView *cell=[TextMessageCellView new];
    cell.getViewController=chat;
    CMessageWrap *wrap=[CMessageWrap new];
    wrap.m_nsFromUsr=chat.getCurrentChatName; wrap.m_nsToUsr=account;
    wrap.m_nsContent=@"abc:\n明天下午三点见"; wrap.m_nsRealChatUsr=@"abc";
    wrap.m_uiMessageType=1; wrap.m_n64MesSvrID=42; wrap.m_uiCreateTime=(unsigned)CSCalendarMemoDateFromKey(@"2026-12-21").timeIntervalSince1970;
    cell.getCurrentMessageWrap=wrap;
    CHECK(![CSCalendarMemoMenu targetForCell:cell]);
    [defaults setBool:YES forKey:CSCalendarMessageMemoKey];
    CSCalendarMemoMenu *target=[CSCalendarMemoMenu targetForCell:cell];
    CHECK(target);
    [target cs_addToMemo:nil]; [target cs_addToMemo:nil];
    CHECK(presented==1 && [draft[@"content"] isEqual:@"明天下午三点见"] && [wrap.m_nsContent isEqual:@"abc:\n明天下午三点见"]);
    CHECK([draft[@"time"] isEqual:@"15:00"] && [draft[@"date"] isEqual:@"2026-12-22"] && options.count==1);
    CHECK([draft[@"sourceName"] isEqual:@"设计组"] && [draft[@"sourceID"] isEqual:@"s:42"] && [draft[@"sourceSession"] isEqual:chat.getCurrentChatName]);
    target=[CSCalendarMemoMenu targetForCell:cell]; epoch++;
    [target cs_addToMemo:nil]; CHECK(presented==1);
    target=[CSCalendarMemoMenu targetForCell:cell]; cell.getCurrentMessageWrap=[CMessageWrap new];
    [target cs_addToMemo:nil]; CHECK(presented==1);
    cell.getCurrentMessageWrap=wrap; target=[CSCalendarMemoMenu targetForCell:cell];
    chat.getCurrentChatName=@"new"; [target cs_addToMemo:nil]; CHECK(presented==1);
    chat.getCurrentChatName=wrap.m_nsFromUsr;
    blocked=YES; CHECK(![CSCalendarMemoMenu targetForCell:cell]); blocked=NO;
    cell.isRecordDetail=YES; CHECK(![CSCalendarMemoMenu targetForCell:cell]); cell.isRecordDetail=NO;
    wrap.m_uiMessageType=3; CHECK(![CSCalendarMemoMenu targetForCell:cell]); wrap.m_uiMessageType=1;
    [defaults setBool:NO forKey:CSCalendarRecognizeTimeKey];
    wrap.m_nsFromUsr=account; wrap.m_nsToUsr=chat.getCurrentChatName; wrap.m_nsContent=@"后天下午三点";
    [[CSCalendarMemoMenu targetForCell:cell] cs_addToMemo:nil];
    CHECK(presented==2 && !options.count && !draft[@"time"] && [draft[@"content"] isEqual:wrap.m_nsContent]);
    [defaults removePersistentDomainForName:suite];
    printf("Calendar message menu: %lu checks passed (host doubles)\n",(unsigned long)checks);
} return 0; }
