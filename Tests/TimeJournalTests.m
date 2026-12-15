// Offscreen UIKit with isolated defaults. Only the current host and the external
// entry points are fakes. Storage, record validation and list editors are real.
#import "CSTimeJournal.m"
#import "MemoDates.h"
#import <objc/runtime.h>

static NSString *owner=@"fixture_owner", *other=@"peer", *room=@"sample@chatroom", *hidden;
static NSUInteger epoch=7, revision=8;
static NSUInteger journalReads,quoteReads;
static NSUserDefaults *defaults;
@interface JournalDefaults : NSUserDefaults @end
@implementation JournalDefaults
- (id)objectForKey:(NSString *)key {
    if ([key hasPrefix:CSTimeJournalPrefix]) journalReads++;
    return [super objectForKey:key];
}
@end
NSString *const CSCloseFriendPolicyDidChangeNotification=@"policy";
NSString *CSGroupCurrentAccountID(void){return owner;}
NSUInteger CSBackupAccountEpoch(void){return epoch;}
BOOL CSBackupIsReady(void){return YES;}
BOOL CSBackupAccountIsSuspended(void){return NO;}
BOOL CSBackupPerformAtAccountEpoch(NSUInteger e,void (^work)(void)){if(e!=epoch)return NO;work();return YES;}
BOOL CSTimeMachineActive(void){return YES;}
static BOOL menuEnabled=YES,entryHidden;
BOOL CSTimeMachineMessageEnabled(void){return menuEnabled;}
BOOL CSCloseFriendPluginEntryHidden(void){return entryHidden;}
void CSTimeAuthenticate(UIViewController *host,void (^allowed)(void)){allowed();}
static NSString *dropped;
static NSDictionary *memo;
void CSTimeMachineOpenOriginal(UIViewController *page,CSTimeMachineSession *session,NSDictionary *item){}
NSString *CSTimeMachineReadOriginalText(CSTimeMachineSession *session,NSDictionary *item){quoteReads++;return @"示例消息";}
void CSCalendarPresentMessageMemo(UIViewController *page,NSDictionary *draft,NSArray *suggestions){memo=draft;}
@interface Privacy : NSObject @end
@implementation Privacy
- (BOOL)hidesUserName:(NSString *)name surface:(CSCloseFriendSurface)surface{return [name isEqual:hidden];}
- (NSString *)accountID{return owner;}
- (BOOL)blocked{return NO;}
- (NSUInteger)revision{return revision;}
@end
CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void){return (id)[Privacy new];}
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation CSQuickPanelBackgroundImageStore @end
@implementation CSCalendarImageStore
+ (BOOL)removeImageAtPath:(NSString *)path error:(NSError **)error{dropped=path;return YES;}
@end
@implementation CSSettingsTableViewController @end
@implementation CSSettingTableViewCell
+ (void)registerToTableView:(UITableView *)table{}
- (void)configureWithItem:(CSSettingItem *)item{}
- (void)updateAppearance{}
@end
@implementation CSSettingItem @end
@implementation CSTimeMachineSession
- (instancetype)initWithConfig:(NSDictionary *)config {return [super init];}
- (BOOL)current{return YES;}
- (NSString *)displayName{return @"测试联系人";}
@end
#pragma clang diagnostic pop

@interface MMContext : NSObject @end
@implementation MMContext
+ (instancetype)currentContext{return [self new];}
- (id)getService:(Class)service{return [service new];}
@end
@interface CContactMgr : NSObject @end
@implementation CContactMgr
- (id)getSelfContact{return self;}
- (NSString *)m_nsUsrName{return owner;}
@end
@interface CMessageWrap : NSObject
@property NSString *m_nsFromUsr,*m_nsToUsr,*m_nsRealChatUsr;
@property unsigned int m_uiMessageType,m_uiMesLocalID,m_uiCreateTime;
@property long long m_n64MesSvrID;
@end
@implementation CMessageWrap @end
@interface JournalViewDouble : UIView @end
@implementation JournalViewDouble
- (UIWindow *)window{return (UIWindow *)(id)self;}
@end
@interface BaseMsgContentViewController : UIViewController
@property NSString *getCurrentChatName;
@property UIView *mockView;
@end
@implementation BaseMsgContentViewController
- (UIView *)viewIfLoaded{return self.mockView ?: super.viewIfLoaded;}
@end
@interface JournalCellDouble : NSObject
@property BaseMsgContentViewController *getViewController;
@property CMessageWrap *getCurrentMessageWrap;
@property BOOL isRecordDetail,isChatRoomMessageUnsafe;
@end
@implementation JournalCellDouble
- (id)viewModel{return self;}
@end
@interface CSTimeJournalMenu (TestActions)
- (BOOL)canPerformAction:(SEL)selector withSender:(id)sender;
@end
@interface CSTimeJournalGrant : NSObject
@property(nonatomic) BOOL expired;
@end
static void CheckJournalLock(void) {
    UIViewController *host=[UIViewController new];
    CSTimeJournalList *list=(id)CSTimeJournalPage(other,@"wish");
    CSTimeJournalEditor *editor=[[CSTimeJournalEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.kind=@"wish";editor.chat=other;
    [list loadViewIfNeeded];[editor loadViewIfNeeded];
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:host];
    [nav setViewControllers:@[host,list,editor] animated:NO];
    CSTimeJournalGrant *grant=[CSTimeJournalGrant new];
    NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
    editor.body.text=@"待保存的愿望";
    [center postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    assert(!grant.expired && list.current && editor.current && editor.view.hidden);
    assert([editor.body.text isEqual:@"待保存的愿望"]);
    [defaults setObject:@{@"lock":@YES} forKey:CSTimeOptionsKey];
    [center postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    assert(!grant.expired && editor.current);
    [center postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    assert(grant.expired && !list.current && !editor.current && editor.view.hidden);
    [center postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    assert(!list.current && !editor.current && editor.view.hidden);
    [editor closeIfExpired];
    assert(nav.topViewController==host);
    [defaults removeObjectForKey:CSTimeOptionsKey];
    CSTimeJournalGrant *stale=[CSTimeJournalGrant new];
    [center postNotificationName:CSCloseFriendPolicyDidChangeNotification object:nil];
    assert(stale.expired);
}
static void CheckJournalMenu(void) {
    BaseMsgContentViewController *chat=[BaseMsgContentViewController new];
    [chat loadViewIfNeeded];chat.getCurrentChatName=room;
    UINavigationController *navigation=[[UINavigationController alloc] initWithRootViewController:chat];
    chat.mockView=[JournalViewDouble new];
    JournalCellDouble *cell=[JournalCellDouble new];
    cell.getViewController=chat;
    CMessageWrap *wrap=[CMessageWrap new];
    wrap.m_nsFromUsr=room;wrap.m_nsToUsr=owner;wrap.m_nsRealChatUsr=other;
    wrap.m_uiCreateTime=1700000000;wrap.m_n64MesSvrID=42;
    cell.getCurrentMessageWrap=wrap;
    SEL action=@selector(cs_addToTimeJournal:);
    for (NSNumber *type in @[@1,@3,@34,@43,@47]) {
        wrap.m_uiMessageType=type.unsignedIntValue;
        CSTimeJournalMenu *target=[CSTimeJournalMenu targetForCell:cell];
        assert([target canPerformAction:action withSender:nil]);
        hidden=other;assert(![target canPerformAction:action withSender:nil]);hidden=nil;
        epoch++;assert(![target canPerformAction:action withSender:nil]);
    }
    wrap.m_uiMessageType=10000;assert(![CSTimeJournalMenu targetForCell:cell]);
    wrap.m_uiMessageType=1;
    menuEnabled=NO;assert(![CSTimeJournalMenu targetForCell:cell]);menuEnabled=YES;
    entryHidden=YES;assert(![CSTimeJournalMenu targetForCell:cell]);entryHidden=NO;
    cell.isRecordDetail=YES;assert(![CSTimeJournalMenu targetForCell:cell]);cell.isRecordDetail=NO;
    cell.isChatRoomMessageUnsafe=YES;assert(![CSTimeJournalMenu targetForCell:cell]);cell.isChatRoomMessageUnsafe=NO;
    CSTimeJournalMenu *target=[CSTimeJournalMenu targetForCell:cell];
    assert(target);
    chat.getCurrentChatName=other;assert(![target canPerformAction:action withSender:nil]);chat.getCurrentChatName=room;
    wrap.m_nsRealChatUsr=@"new";assert(![target canPerformAction:action withSender:nil]);wrap.m_nsRealChatUsr=other;
    cell.getCurrentMessageWrap=[CMessageWrap new];assert(![target canPerformAction:action withSender:nil]);
    wrap.m_nsFromUsr=owner;wrap.m_nsToUsr=other;chat.getCurrentChatName=other;cell.getCurrentMessageWrap=wrap;
    assert([CSTimeJournalMenu targetForCell:cell]);
    assert(navigation.topViewController==chat);
    chat.mockView=nil;
}

static NSMutableDictionary *Row(NSString *kind) {
    return [@{@"id":NSUUID.UUID.UUIDString,@"date":@"2026-01-01",@"kind":kind,@"text":@"想去看海"} mutableCopy];
}
static void CheckSavedSources(void) {
    NSMutableArray *fixture=[NSMutableArray arrayWithObject:Row(@"saved")];
    NSDate *start=[NSDate dateWithTimeIntervalSince1970:1700000000];
    for (NSNumber *type in @[@1,@3,@34,@43,@47]) {
        NSUInteger i=fixture.count;
        NSMutableDictionary *row=Row(@"saved");
        row[@"text"]=@"";
        row[@"source"]=@{@"senderID":@"sender",@"localID":@(i),@"serverID":@(i+100),
            @"sent":@(1700000000+i-1),@"messageType":type};
        [fixture addObject:row];
    }
    for (NSString *kind in @[@"wish",@"capsule",@"after"]) {
        NSMutableDictionary *excluded=Row(kind);
        excluded[@"source"]=@{@"senderID":owner,@"localID":@(fixture.count+200),@"serverID":@0,@"sent":@1700000000,@"messageType":@1};
        if ([kind isEqual:@"capsule"]) excluded[@"unlock"]=@"2027-01-01";
        [fixture addObject:excluded];
    }
    for (NSString *missing in @[@"localID",@"serverID"]) {
        NSMutableDictionary *dupe=Row(@"saved");
        NSMutableDictionary *source=[fixture[1][@"source"] mutableCopy];
        source[missing]=@0;
        dupe[@"source"]=source;
        [fixture addObject:dupe];
    }
    NSString *key=CSTimeJournalKey(owner);
    [defaults setObject:@{room:fixture} forKey:key];
    NSUInteger originals=quoteReads;
    NSArray *items=CSTimeJournalSavedSources(room,start,nil);
    assert(items.count==5 && !CSTimeJournalSavedSources(other,start,nil).count);
    NSUInteger reads=journalReads;
    for (NSUInteger i=0;i<100;i++) {
        NSArray *one=CSTimeJournalSavedSources(room,start,[start dateByAddingTimeInterval:1]);
        assert(one.count==1 && [one[0][@"date"] isEqual:start] && [one[0][@"text"] boolValue]);
    }
    assert(reads==journalReads && originals==quoteReads);
    assert(!CSTimeJournalSavedSources(room,start,start).count);
    assert(!CSTimeJournalSavedSources(room,[start dateByAddingTimeInterval:5],nil).count);
    for (NSDictionary *item in items) assert(item[@"body"] && item[@"title"] && item[@"messageType"] && !item[@"note"]);
    hidden=@"sender";revision++;
    assert(!CSTimeJournalSavedSources(room,start,nil).count);
    hidden=nil;revision++;
    assert(CSTimeJournalSavedSources(room,start,nil).count==5);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    reads=journalReads;
    assert(CSTimeJournalSavedSources(room,start,nil).count==5 && journalReads==reads+1);
    NSString *prior=owner;
    owner=@"alt_owner";epoch++;
    assert(!CSTimeJournalSavedSources(room,start,nil).count);
    owner=prior;epoch++;
    [defaults removeObjectForKey:key];
    assert(!CSTimeJournalSavedSources(room,start,nil).count);
    puts("PASS saved blind draw: original time, deduplication, five media types, exclusive range, visibility, cache and account changes");
}
static void CheckJournalRefresh(NSDictionary *source) {
    CSTimeJournalList *list=(id)CSTimeJournalPage(nil,@"saved");
    [list loadViewIfNeeded];[list activated];
    NSUInteger reads=journalReads;
    NSDictionary *names=list.names;
    assert(list.records.count==1 && reads);
    for (int i=0;i<100;i++) [list activated];
    assert(journalReads==reads && names==list.names);
    hidden=source[@"senderID"];revision++;
    [list activated];
    assert(!list.records.count && journalReads==reads+1);
    hidden=nil;revision++;
    [list activated];
    assert(list.records.count==1 && journalReads==reads+2);
    list.displayVersion=@[@(CSTimeJournalRevision()),@(revision),@"2000-01-01"];
    [list activated];[list activated];
    assert(journalReads==reads+3);
    CSTimeJournalEditor *editor=[[CSTimeJournalEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.kind=@"saved";editor.chat=room;editor.source=source;
    [editor loadViewIfNeeded];
    editor.body.text=@"编辑中的记录";editor.note.text=@"未保存的后记";
    NSUInteger originals=quoteReads;
    for (int i=0;i<100;i++) [editor activated];
    assert(quoteReads==originals+1);
    editor.quoteChecked=[NSDate dateWithTimeIntervalSinceNow:-CSTimeSummaryTTL-1];
    [editor activated];[editor activated];
    assert(quoteReads==originals+2);
    revision++;
    [editor activated];
    assert(quoteReads==originals+3 && [editor.note.text isEqual:@"未保存的后记"] && [editor.body.text isEqual:@"编辑中的记录"]);
    hidden=source[@"senderID"];revision++;
    [editor check:nil];
    assert(editor.expired && editor.view.hidden && quoteReads==originals+3);
    hidden=nil;revision++;
}
int main(void){@autoreleasepool{
    NSString *suite=[@"journal." stringByAppendingString:NSUUID.UUID.UUIDString];
    defaults=[[JournalDefaults alloc] initWithSuiteName:suite];
    Method method=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
    IMP original=method_setImplementation(method,imp_implementationWithBlock(^id(id cls){return defaults;}));
    CheckJournalMenu();
    CheckJournalLock();
    CheckSavedSources();
    NSString *key=CSTimeJournalKey(owner);
    assert(key && !CSTimeJournalKey(@"../bad"));
    NSMutableDictionary *wish=Row(@"wish");
    NSUInteger initial=CSTimeJournalRevision();
    assert(!CSTimeJournalSave(owner,epoch,other,nil,wish));
    assert(CSTimeJournalRevision()==initial+1);
    assert(!CSTimeJournalSave(owner,epoch,other,wish,wish.copy));
    assert(CSTimeJournalRevision()==initial+1);
    assert([CSTimeJournalCounts(other)[@"wish"] integerValue]==1);
    NSMutableDictionary *done=wish.mutableCopy;
    done[@"status"]=@"done";done[@"note"]=@"七月去了海边";done[@"noteDate"]=@"2026-07-02";
    assert(!CSTimeJournalSave(owner,epoch,other,wish,done));
    assert(CSTimeJournalSave(owner,epoch,other,wish,nil));
    assert(CSTimeJournalRevision()==initial+2);
    assert([CSTimeJournalCounts(other)[@"after"] integerValue]==1);
    assert([CSTimeJournalYear(other,2026)[@"notes"] containsObject:done[@"note"]]);
    assert([CSTimeJournalCounts(other)[@"done"] integerValue]==1);
    assert(![CSTimeJournalYear(other,2025)[@"done"] integerValue]);
    NSMutableDictionary *saved=Row(@"saved");
    NSDictionary *source=@{@"senderID":@"sender",@"localID":@42,@"serverID":@992,@"sent":@1700000000,@"messageType":@1};
    saved[@"source"]=source;saved[@"text"]=@"";
    assert(CSTimeJournalSave(owner,epoch,other,nil,saved));
    assert(!CSTimeJournalSave(owner,epoch,room,nil,saved));
    CheckJournalRefresh(source);
    assert([CSTimeJournalCounts(nil)[@"saved"] integerValue]==1);
    hidden=@"sender";revision++;
    assert(![CSTimeJournalCounts(nil)[@"saved"] integerValue]);
    assert(CSTimeJournalSave(owner,epoch,room,saved,nil));
    hidden=other;revision++;
    assert(![CSTimeJournalCounts(nil)[@"wish"] integerValue]);
    hidden=nil;revision++;
    assert(CSTimeJournalSave(owner,epoch-1,room,saved,nil));
    NSMutableDictionary *malformed=saved.mutableCopy;malformed[@"body"]=@"raw chat";
    assert(!CSTimeJournalValid(@{room:@[malformed]},owner));
    assert(!CSTimeJournalValid(@{room:@[saved,saved]},owner));
    for (NSString *item in @[@"../bad.png",@"backup_123.png",@"csbackup:123"]) {
        malformed=saved.mutableCopy;malformed[@"photo"]=item;
        assert(!CSTimeJournalValid(@{room:@[malformed]},owner));
    }
    NSString *photo=[NSString stringWithFormat:@"backup_63616c656e646172%@.png",[@"" stringByPaddingToLength:48 withString:@"f" startingAtIndex:0]];
    NSMutableDictionary *withPhoto=saved.mutableCopy;withPhoto[@"photo"]=photo;
    assert(!CSTimeJournalSave(owner,epoch,room,saved,withPhoto));
    NSMutableDictionary *sharing=done.mutableCopy;sharing[@"photo"]=photo;
    assert(!CSTimeJournalSave(owner,epoch,other,done,sharing));
    assert(!CSTimeJournalSave(owner,epoch,room,withPhoto,nil) && !dropped);
    assert(!CSTimeJournalSave(owner,epoch,other,sharing,done) && [dropped isEqual:photo]);
    NSMutableDictionary *capsule=Row(@"capsule");
    capsule[@"unlock"]=CSCalendarMemoDateKey(JournalYearDate(1));
    assert(!CSTimeJournalSave(owner,epoch,other,nil,capsule));
    NSMutableDictionary *opened=capsule.mutableCopy;opened[@"opened"]=Today();
    assert(CSTimeJournalSave(owner,epoch,other,capsule,opened));
    assert(![CSTimeJournalCounts(nil)[@"due"] integerValue]);
    CSTimeJournalList *list=(id)CSTimeJournalPage(other,@"capsule");
    [list loadViewIfNeeded];[list activated];
    UITableViewCell *cell=[list tableView:list.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    assert(![[(UIListContentConfiguration *)cell.contentConfiguration text] containsString:capsule[@"text"]]);
    NSMutableDictionary *elapsed=capsule.mutableCopy;
    elapsed[@"date"]=@"2000-01-01";elapsed[@"unlock"]=@"2001-01-01";
    [defaults setObject:@{other:@[elapsed,done]} forKey:key];
    revision++;
    assert([CSTimeJournalCounts(other)[@"due"] integerValue]==1);
    opened=elapsed.mutableCopy;opened[@"opened"]=Today();
    assert(!CSTimeJournalSave(owner,epoch,other,elapsed,opened));
    assert(![CSTimeJournalCounts(other)[@"due"] integerValue]);
    assert(CSTimeJournalSave(owner,epoch,other,opened,elapsed));
    CSTimeJournalEditor *editor=[[CSTimeJournalEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.entry=done;editor.kind=@"wish";editor.chat=other;
    [editor loadViewIfNeeded];[editor memo];
    assert([memo[@"content"] isEqual:done[@"text"]]);
    editor.body.text=@"新愿望";[editor save];
    assert([CSTimeJournalRecords(owner,other,@"wish").firstObject[@"entry"][@"text"] isEqual:@"新愿望"]);
    epoch++;assert(!editor.current);
    [defaults setObject:@"malformed" forKey:key]; assert(!CSTimeJournalRecords(owner,other,nil));
    assert(CSTimeJournalSave(owner,epoch,other,nil,Row(@"after")));
    assert([[defaults objectForKey:key] isEqual:@"malformed"]);
    method_setImplementation(method,original);
    [defaults removePersistentDomainForName:suite];
    puts("PASS journal: 100 stable list/editor activations, revisions, privacy, menu, photos, drafts, conflicts, sealed lists and dated opening");
}return 0;}
