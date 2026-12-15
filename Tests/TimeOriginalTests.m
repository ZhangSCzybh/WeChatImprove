#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "CSChatNativeBridge.h"
#import "Native.inc"

@interface Message : NSObject
@property(nonatomic,copy) NSString *m_nsFromUsr,*m_nsToUsr,*m_nsRealChatUsr,*m_nsSpecifiedChatName;
@property(nonatomic) unsigned int m_uiMesLocalID,m_uiCreateTime,m_uiMessageType;
@property(nonatomic) long long m_n64MesSvrID;
@end
@implementation Message
@end
@interface Manager : NSObject
@property(nonatomic,strong) Message *message;
@property(nonatomic) BOOL serverOnly;
@end
@implementation Manager
- (id)GetMsg:(NSString *)chat LocalID:(unsigned int)local { return self.serverOnly ? nil : self.message; }
- (id)GetMsg:(NSString *)chat n64SvrID:(long long)server { return self.message; }
@end
// Exercise the public entry point with a visible source and a synthetic native navigation stack.
@interface UINavigationController : NSObject
@property(nonatomic,strong) NSArray<UIViewController *> *viewControllers;
@property(nonatomic,strong) id transitionCoordinator;
@end
@implementation UINavigationController
- (UIViewController *)topViewController { return self.viewControllers.lastObject; }
@end
static UINavigationController *navigation;
@implementation UIViewController (TimeNavigation)
- (UINavigationController *)navigationController { return navigation; }
@end
@interface CSTimeMachineSession : NSObject
@property(nonatomic,copy) NSDictionary *config;
@property(nonatomic) BOOL current;
@end
@implementation CSTimeMachineSession @end
@interface CContact : NSObject
@property(nonatomic,copy) NSString *m_nsUsrName;
@end
@implementation CContact
- (id)getContactByNameFromCache:(NSString *)chat { return self; }
@end
static Manager *messages;
static CContact *contact;
static id logic;
@interface CSMessageNativeEnvironment : NSObject @end
@implementation CSMessageNativeEnvironment
- (id)serviceNamed:(NSString *)name {
    if ([name isEqual:@"CMessageMgr"]) return messages;
    if ([name isEqual:@"CContactMgr"]) return contact;
    return [name isEqual:@"MMMsgLogicManager"] ? logic : nil;
}
@end
static NSInteger jumps,scrolls,searches,pushes;
@interface BaseMsgContentViewController : UIViewController
@property(nonatomic,strong) UITableView *getTableView;
@property(nonatomic,copy) NSString *getCurrentChatName;
@property(nonatomic,strong) CContact *GetContact;
@end
@implementation BaseMsgContentViewController @end
@interface FullChat : BaseMsgContentViewController @end
@implementation FullChat
- (void)scrollToMessage:(id)message highlight:(BOOL)highlight marginTop:(double)margin animated:(BOOL)animated {
    assert(message && highlight && !animated && margin>0);
    ++scrolls;
}
@end
@interface CompactChat : BaseMsgContentViewController @end
@implementation CompactChat
- (void)scrollToMessage:(id)message highlight:(BOOL)highlight marginTop:(double)margin {
    assert(message==messages.message && highlight && margin>0); ++scrolls;
}
@end
@interface SearchOnly : NSObject @end
@implementation SearchOnly
- (void)PushSearchLogicControllerWithToolBarByContact:(id)c navigationController:(id)nav ForMessageWrap:(id)wrap
    ForKeywordList:(NSArray *)keywords highlighted:(BOOL)highlight animated:(BOOL)animated {
    assert(c==contact && nav==navigation && wrap==messages.message && !keywords.count && highlight && animated);
    ++searches;
}
@end
@interface LegacyPush : NSObject
@property(nonatomic,strong) UIViewController *destination;
@end
@implementation LegacyPush
- (void)PushLogicControllerByContact:(id)c navigationController:(id)nav animated:(BOOL)animated jumpToLocationNode:(id)node {
    assert(c==contact && nav==navigation && animated);
    ++pushes;
    navigation.viewControllers=[navigation.viewControllers arrayByAddingObject:self.destination];
}
@end
@interface NewMainFrameViewController : UIViewController
@property(nonatomic,strong) UIViewController *destination;
@end
@implementation NewMainFrameViewController
- (void)newMessageByContact:(id)c msgWrapToAdd:(id)wrap {
    assert(c==contact && !wrap);
    ++pushes;
    navigation.viewControllers=[navigation.viewControllers arrayByAddingObject:self.destination];
}
@end
@interface LocateChat : BaseMsgContentViewController @end
@implementation LocateChat
- (void)locateToMsg:(id)wrap { assert(wrap==messages.message); ++scrolls; }
@end
static BOOL CSMessageNavigateToRevoke(id page,id manager,NSString *chat,long long server) {
    assert([chat isEqual:@"peer"] && server==123456789012345);
    ++jumps;
    return YES;
}
#import "Original.inc"

int main(void) { @autoreleasepool {
    Manager *manager=messages=[Manager new];
    Message *message=manager.message=[Message new];
    message.m_uiMesLocalID=99;
    message.m_n64MesSvrID=123456789012345;
    message.m_uiCreateTime=1700000000;
    message.m_uiMessageType=1;
    message.m_nsFromUsr=@"peer"; message.m_nsToUsr=@"me";
    NSMutableDictionary *config=[@{@"account":@"me",@"conversation":@"peer"} mutableCopy];
    NSMutableDictionary *item=[@{@"senderID":@"peer",@"date":[NSDate dateWithTimeIntervalSince1970:1700000000],
        @"localID":@99,@"serverID":@(message.m_n64MesSvrID)} mutableCopy];
    assert(CSOriginalMessage(manager,config,item)==message);
    manager.serverOnly=YES;
    assert(CSOriginalMessage(manager,config,item)==message);
    manager.serverOnly=NO;
    UIWindow *window=[UIWindow new];
    FullChat *page=[FullChat new]; page.getTableView=[UITableView new];
    page.getTableView.bounds=CGRectMake(0,0,390,740); page.getTableView.window=window;
    page.view=page.getTableView; page.getCurrentChatName=@"peer";
    assert(CSOriginalLocate(page,manager,message,@"peer") && jumps==1 && !scrolls);
    message.m_uiCreateTime++;
    assert(!CSOriginalMessage(manager,config,item));
    message.m_uiCreateTime--;
    for (NSNumber *type in @[@3,@34,@43,@47]) {
        message.m_uiMessageType=type.unsignedIntValue;
        assert(!CSOriginalMessage(manager,config,item));
        item[@"messageType"]=type;
        assert(CSOriginalMessage(manager,config,item)==message);
        [item removeObjectForKey:@"messageType"];
    }
    message.m_uiMessageType=10000;
    assert(!CSOriginalMessage(manager,config,item));
    item[@"messageType"]=@10000;
    assert(!CSOriginalMessage(manager,config,item));
    [item removeObjectForKey:@"messageType"];
    message.m_uiMessageType=1;
    message.m_uiMesLocalID++;
    assert(!CSOriginalMessage(manager,config,item));
    message.m_uiMesLocalID--;
    message.m_n64MesSvrID=0;
    assert(!CSOriginalMessage(manager,config,item));
    item[@"serverID"]=@0;
    assert(CSOriginalMessage(manager,config,item)==message);
    assert(CSOriginalLocate(page,manager,message,@"peer") && jumps==1 && scrolls==1);
    navigation=[UINavigationController new];
    UIViewController *source=[UIViewController new];
    source.view=[UIView new];source.view.window=window;
    navigation.viewControllers=@[source];
    CSTimeMachineSession *session=[CSTimeMachineSession new];
    session.current=YES;session.config=config;
    contact=[CContact new];contact.m_nsUsrName=@"peer";
    logic=[SearchOnly new];
    CSTimeMachineOpenOriginal(source,session,item);
    if (searches!=1 || source.presentedViewController) {
        fprintf(stderr,"FAIL: a valid local message with native search available did not open (alert=%d)\n",source.presentedViewController!=nil);
        return 1;
    }
    message.m_n64MesSvrID=123456789012345;
    item[@"serverID"]=@(message.m_n64MesSvrID);
    CSTimeMachineOpenOriginal(source,session,item);
    assert(searches==2 && !source.presentedViewController);
    message.m_uiCreateTime++;
    CSTimeMachineOpenOriginal(source,session,item);
    assert(searches==2 && source.presentedViewController);
    source.presentedViewController=nil;message.m_uiCreateTime--;
    session.current=NO;
    CSTimeMachineOpenOriginal(source,session,item);
    assert(searches==2 && !source.presentedViewController);
    session.current=YES;
    CompactChat *compact=[CompactChat new];compact.view=page.view;compact.GetContact=contact;
    LegacyPush *legacy=[LegacyPush new];logic=legacy;legacy.destination=compact;
    CSTimeMachineOpenOriginal(source,session,item);
    assert(pushes==1 && scrolls==2 && jumps==1 && !compact.presentedViewController);
    navigation.viewControllers=@[source];compact.getCurrentChatName=@"other";
    CSTimeMachineOpenOriginal(source,session,item);
    assert(pushes==2 && scrolls==2 && jumps==1);
    navigation.viewControllers=@[source];legacy.destination=page;
    CSTimeMachineOpenOriginal(source,session,item);
    assert(pushes==3 && jumps==2 && !page.presentedViewController);
    // A deferred scroll must revalidate the actual message and the account,
    // including when the user changes sessions during the push animation.
    navigation.transitionCoordinator=@YES;
    CSOriginalAwaitChat(source,session,item,2);
    assert(jumps==2 && !page.presentedViewController);
    navigation.transitionCoordinator=nil;
    messages.message=nil;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.12]];
    assert(jumps==2 && page.presentedViewController);
    page.presentedViewController=nil;
    messages.message=message;
    navigation.transitionCoordinator=@YES;
    CSOriginalAwaitChat(source,session,item,2);
    session.current=NO;
    navigation.transitionCoordinator=nil;
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.12]];
    assert(jumps==2 && !page.presentedViewController);
    session.current=YES;
    // Hosts without a logic service may open an existing chat through the
    // main frame. Never insert a second copy of the message there.
    logic=nil;
    NewMainFrameViewController *mainFrame=[NewMainFrameViewController new];
    LocateChat *locate=[LocateChat new];locate.getCurrentChatName=@"peer";locate.view=page.view;
    mainFrame.destination=locate;
    navigation.viewControllers=@[mainFrame,source];
    CSTimeMachineOpenOriginal(source,session,item);
    assert(pushes==4 && scrolls==3 && !locate.presentedViewController);
    navigation.viewControllers=@[source];
    config[@"account"]=@"other";
    assert(!CSOriginalMessage(manager,config,item));
    config[@"account"]=@"me";
    config[@"conversation"]=@"team@chatroom";
    assert(!CSOriginalMessage(manager,config,item));
    message.m_nsFromUsr=@"team@chatroom";
    message.m_nsRealChatUsr=@"peer";
    assert(CSOriginalMessage(manager,config,item)==message);
    session.config=config;contact.m_nsUsrName=@"team@chatroom";logic=[SearchOnly new];
    CSTimeMachineOpenOriginal(source,session,item);
    assert(searches==3 && !source.presentedViewController);
    message.m_nsRealChatUsr=@"other";
    assert(!CSOriginalMessage(manager,config,item));
    message.m_nsFromUsr=@"me"; message.m_nsToUsr=@"team@chatroom";
    item[@"senderID"]=@"me";
    assert(CSOriginalMessage(manager,config,item)==message);
    message.m_nsSpecifiedChatName=@"other@chatroom";
    assert(!CSOriginalMessage(manager,config,item));
    manager.message=nil;
    assert(!CSOriginalMessage(manager,config,item));
    puts("PASS original lookup: direct/group, deletion and account switch during transition, local and server IDs, native search, legacy scroll, locate and main frame");
} }
