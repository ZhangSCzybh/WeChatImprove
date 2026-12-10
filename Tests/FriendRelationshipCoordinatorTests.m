#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <objc/runtime.h>
#import "CSFriendRelationshipCoordinator.h"

NSString *const UIApplicationDidEnterBackgroundNotification = @"FixtureBackground";
NSString *const UIApplicationWillEnterForegroundNotification = @"FixtureForeground";
NSString *const UIApplicationDidBecomeActiveNotification = @"FixtureActive";
NSString *const CSBackgroundRunStateChangedNotification = @"FixtureBackgroundWork";
static NSString *const CSCloseFriendPolicyDidChangeNotification = @"FixturePrivacy";
static NSString *fixtureAccount = @"fixture-account";
static NSUInteger fixtureEpoch = 1, checks;
static BOOL fixtureReady = YES, fixtureSuspended, fixtureAuthorized = YES;
static BOOL fixtureAvailable = YES, fixtureBusy, fixtureSubmit = YES;
static BOOL fixtureBackgroundOpportunity = YES, fixtureBackgroundRequested;
static NSUInteger fixtureBackgroundStarts;
static NSUInteger submissionCount, invalidationCount;
static NSMutableSet<NSString *> *hiddenNames;
static NSMutableArray *callbacks;

typedef NS_ENUM(NSInteger, UIApplicationState) { UIApplicationStateActive, UIApplicationStateBackground };
@interface UIApplication : NSObject
+ (instancetype)sharedApplication;
@property(nonatomic) UIApplicationState applicationState;
@end
@implementation UIApplication
+ (instancetype)sharedApplication { static id app; static dispatch_once_t once; dispatch_once(&once, ^{ app=[self new]; }); return app; }
@end

@interface CSBackgroundRunManager : NSObject
+ (instancetype)sharedManager;
- (void)start;
- (void)setFriendRelationshipBackgroundRequested:(BOOL)requested;
@property(nonatomic, readonly) BOOL canAttemptFriendRelationshipWork;
@end
@implementation CSBackgroundRunManager
+ (instancetype)sharedManager { static id manager; static dispatch_once_t once; dispatch_once(&once, ^{ manager=[self new]; }); return manager; }
- (void)start { fixtureBackgroundStarts++; }
- (void)setFriendRelationshipBackgroundRequested:(BOOL)requested { fixtureBackgroundRequested=requested; }
- (BOOL)canAttemptFriendRelationshipWork { return fixtureBackgroundRequested && fixtureBackgroundOpportunity; }
@end

@interface CSAuthorizationManager : NSObject
+ (instancetype)sharedManager;
@property(nonatomic, readonly) BOOL isAuthorized;
@end
@implementation CSAuthorizationManager
+ (instancetype)sharedManager { static id manager; static dispatch_once_t once; dispatch_once(&once, ^{ manager=[self new]; }); return manager; }
- (BOOL)isAuthorized { return fixtureAuthorized; }
@end

typedef NS_ENUM(NSUInteger, CSCloseFriendSurface) { CSCloseFriendSurfaceContact };
typedef NS_ENUM(NSUInteger, CSGroupRowCategory) { CSGroupRowCategoryPrivate };
@interface CSCloseFriendSnapshot : NSObject
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) BOOL blocked;
@end
@implementation CSCloseFriendSnapshot @end
CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void) {
    CSCloseFriendSnapshot *snapshot=[CSCloseFriendSnapshot new]; snapshot.accountID=fixtureAccount; return snapshot;
}
BOOL CSCloseFriendShouldHideUserName(NSString *name, CSCloseFriendSurface surface) { return [hiddenNames containsObject:name]; }
CSGroupRowCategory CSGroupCategoryForContact(id contact) { return CSGroupRowCategoryPrivate; }
BOOL CSBackupIsReady(void) { return fixtureReady; }
BOOL CSBackupAccountIsSuspended(void) { return fixtureSuspended; }
NSUInteger CSBackupAccountEpoch(void) { return fixtureEpoch; }
BOOL CSBackupPerformAtAccountEpoch(NSUInteger epoch, void (^handoff)(void)) {
    if (epoch!=fixtureEpoch) return NO;
    handoff(); return YES;
}

@interface FixtureContact : NSObject
@property(nonatomic, copy) NSString *m_nsUsrName, *m_nsRemark, *m_nsNickName;
@end
@implementation FixtureContact @end
@interface FixtureContacts : NSObject
- (id)getContactByNameFromCache:(NSString *)name;
- (id)getContactList:(unsigned int)type contactType:(unsigned int)contactType;
@end
@implementation FixtureContacts
- (id)getContactByNameFromCache:(NSString *)name {
    if (![@[@"alice", @"bob", @"carol", @"dave"] containsObject:name]) return nil;
    FixtureContact *contact=[FixtureContact new]; contact.m_nsUsrName=name; contact.m_nsNickName=[name capitalizedString]; return contact;
}
- (id)getContactList:(unsigned int)type contactType:(unsigned int)contactType {
    return @[[self getContactByNameFromCache:@"alice"], [self getContactByNameFromCache:@"bob"],
             [self getContactByNameFromCache:@"carol"], [self getContactByNameFromCache:@"alice"]];
}
@end
@interface CSMessageNativeEnvironment : NSObject
- (NSString *)currentAccountID;
- (id)serviceNamed:(NSString *)name;
@end
@implementation CSMessageNativeEnvironment
- (NSString *)currentAccountID { return fixtureAccount; }
- (id)serviceNamed:(NSString *)name { return [name isEqual:@"CContactMgr"] ? [FixtureContacts new] : nil; }
@end
BOOL CSMessageNativeSupports(id object, NSString *selector, NSString *returnType, NSArray *arguments) {
    Method method=class_getInstanceMethod(object_getClass(object), NSSelectorFromString(selector));
    return method && method_getNumberOfArguments(method)==arguments.count+2;
}
id CSMessageNativeInvoke(id object, NSString *selector, NSArray *arguments) {
    SEL sel=NSSelectorFromString(selector);
    NSMethodSignature *signature=[object methodSignatureForSelector:sel];
    NSInvocation *invocation=[NSInvocation invocationWithMethodSignature:signature];
    invocation.target=object; invocation.selector=sel;
    for (NSUInteger i=0; i<arguments.count; i++) {
        id argument=arguments[i];
        if (*[signature getArgumentTypeAtIndex:i+2]=='I') {
            unsigned int value=[argument unsignedIntValue]; [invocation setArgument:&value atIndex:i+2];
        } else [invocation setArgument:&argument atIndex:i+2];
    }
    [invocation invoke]; __unsafe_unretained id result=nil; [invocation getReturnValue:&result]; return result;
}
id CSMessageActionNativeObject(id object, NSString *selector) {
    return [object respondsToSelector:NSSelectorFromString(selector)] ? CSMessageNativeInvoke(object, selector, @[]) : nil;
}
unsigned long long CSMessageNativeUnsigned(id object, NSString *selector) { return 0; }

BOOL CSFriendRelationshipNativeAvailable(void) { return fixtureAvailable; }
BOOL CSFriendRelationshipNativeBusy(void) { return fixtureBusy; }
BOOL CSFriendRelationshipNativeSubmit(NSString *name, void (^completion)(NSDictionary *, BOOL)) {
    if (!fixtureSubmit) return NO;
    submissionCount++; [callbacks addObject:[completion copy]]; return YES;
}
void CSFriendRelationshipNativeInvalidate(void) { invalidationCount++; }

#include "CSFriendRelationshipCoordinator-under-test.inc"

static void Check(BOOL condition, NSString *description) {
    checks++;
    if (!condition) { fprintf(stderr, "FAIL: %s\n", description.UTF8String); exit(1); }
}
static void Reset(void) {
    fixtureAccount=@"fixture-account"; fixtureEpoch++; fixtureReady=YES; fixtureSuspended=NO;
    fixtureAuthorized=YES; fixtureAvailable=YES; fixtureBusy=NO; fixtureSubmit=YES;
    fixtureBackgroundOpportunity=YES; fixtureBackgroundRequested=NO; fixtureBackgroundStarts=0;
    hiddenNames=[NSMutableSet set]; callbacks=[NSMutableArray array]; submissionCount=0; invalidationCount=0;
    UIApplication.sharedApplication.applicationState=UIApplicationStateActive;
}
static CSFriendRelationshipCoordinator *NewCoordinator(NSUserDefaults *defaults) {
    return [[CSFriendRelationshipCoordinator alloc] initWithDefaults:defaults];
}
static void SendNext(CSFriendRelationshipCoordinator *coordinator) {
    coordinator.nextSendTime=0; [coordinator tick];
}
static void Reply(NSUInteger index, NSDictionary *payload) {
    void (^completion)(NSDictionary *, BOOL)=callbacks[index]; completion(payload, NO);
}
static NSInteger Status(CSFriendRelationshipCoordinator *coordinator, NSString *name) {
    return [coordinator.results[name][@"status"] integerValue];
}
static NSString *StateKey(void) { return [@"com.wechat.enhance.friend_check.state." stringByAppendingString:fixtureAccount]; }

int main(void) { @autoreleasepool {
    NSString *suite=[@"com.wechat.improve.fixture.friend-check." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    Reset(); CSFriendRelationshipCoordinator *coordinator=NewCoordinator(defaults); NSError *error=nil;
    Check([[coordinator eligibleContactNames] isEqual:@[@"alice", @"bob", @"carol"]], @"eligible list deduplicated");
    Check([[coordinator displayNameForContact:@"alice"] isEqual:@"Alice"], @"native display name");
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"start two names");
    Check(fixtureBackgroundRequested && fixtureBackgroundStarts>0, @"running batch acquires background execution demand");
    SendNext(coordinator); Check(submissionCount==1, @"one request in flight");
    [coordinator tick]; Check(submissionCount==1, @"ticks cannot duplicate request");
    Reply(0, @{@"wx_error_type":@0, @"retcode":@0});
    NSDictionary *immutableSnapshot=coordinator.results;
    SendNext(coordinator); Reply(1, @{@"retcode":@268502017}); SendNext(coordinator);
    Check(!coordinator.running && coordinator.results.count==2, @"all results finish batch");
    Check(!fixtureBackgroundRequested, @"completed batch releases background execution demand");
    Check(Status(coordinator,@"alice")==CSFriendRelationshipStatusMutual && Status(coordinator,@"bob")==CSFriendRelationshipStatusRemovedOrBlocked, @"structured outcomes retained");
    Check(immutableSnapshot.count==1, @"result snapshots immutable");
    Check([coordinator recheck:&error], @"recheck nonmutual"); SendNext(coordinator);
    Check(submissionCount==3 && coordinator.results[@"alice"]!=nil && coordinator.results[@"bob"]==nil, @"recheck preserves confirmed mutual");
    [coordinator pause]; Reply(2, @{@"wx_error_type":@0, @"retcode":@0});
    Check(!coordinator.running && Status(coordinator,@"bob")==CSFriendRelationshipStatusUnknown, @"paused late completion ignored");
    Check(!fixtureBackgroundRequested, @"manual pause releases background execution demand");
    Check(![coordinator startNames:@[@"missing"] error:&error] && coordinator.results.count==2, @"invalid new start preserves previous results");
    fixtureAvailable=NO;
    Check(![coordinator startNames:@[@"carol"] error:&error] && coordinator.targets.count==2, @"missing capability preserves previous batch");
    fixtureAvailable=YES;
    Check([coordinator startNames:@[@"carol"] error:&error], @"new generation starts"); SendNext(coordinator);
    Reply(2, @{@"wx_error_type":@0, @"retcode":@0});
    Check(coordinator.results[@"carol"]==nil, @"old callback cannot borrow new generation");
    Reply(3, @{@"wx_error_type":@0, @"retcode":@0}); SendNext(coordinator);
    Check(Status(coordinator,@"carol")==CSFriendRelationshipStatusMutual, @"current generation accepts own callback");
    [coordinator clear]; Check(![defaults objectForKey:StateKey()] && coordinator.targets.count==0, @"clear removes account checkpoint");

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"privacy run starts");
    [hiddenNames addObject:@"alice"]; SendNext(coordinator);
    Check(submissionCount==0 && Status(coordinator,@"alice")==CSFriendRelationshipStatusSkipped, @"newly hidden target skipped before submission");
    Check([[coordinator displayNameForContact:@"alice"] isEqual:@"联系人不可用"], @"hidden target display protected");
    SendNext(coordinator); Reply(0, @{@"wx_error_type":@412});
    Check(!coordinator.running && coordinator.pauseReason.length>0, @"sender restriction pauses batch"); [coordinator clear];
    Check(!fixtureBackgroundRequested, @"sender restriction releases background execution demand");

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"epoch run starts"); SendNext(coordinator);
    fixtureEpoch++; [coordinator refreshAccount];
    Check(!coordinator.running && Status(coordinator,@"alice")==CSFriendRelationshipStatusUnknown, @"same account new epoch retires request");
    Check(!fixtureBackgroundRequested, @"account boundary releases background execution demand");
    Reply(0,@{@"wx_error_type":@0,@"retcode":@0});
    Check(Status(coordinator,@"alice")==CSFriendRelationshipStatusUnknown, @"old epoch completion ignored");
    fixtureAccount=@"second-account"; fixtureEpoch++; [coordinator refreshAccount];
    Check(coordinator.results.count==0 && coordinator.targets.count==0, @"account switch isolates results");
    fixtureAccount=@"fixture-account"; fixtureEpoch++; [coordinator refreshAccount];
    Check(coordinator.targets.count==2, @"return to original account reloads original checkpoint"); [coordinator clear];

    Reset();
    [defaults setObject:@{@"schema":@1,@"account":fixtureAccount,@"targets":@[@"alice",@"bob"],@"results":@{},@"inFlight":@"alice"} forKey:StateKey()];
    coordinator=NewCoordinator(defaults);
    Check(!coordinator.running && Status(coordinator,@"alice")==CSFriendRelationshipStatusUnknown, @"interrupted request loads as unknown");
    Check([coordinator resume:&error], @"interrupted batch can continue untouched items"); SendNext(coordinator);
    Check(submissionCount==1 && [coordinator.inFlight isEqual:@"bob"], @"resume skips interrupted request for explicit recheck");
    coordinator.deadline=0; [coordinator tick];
    Check(Status(coordinator,@"bob")==CSFriendRelationshipStatusUnknown, @"timeout becomes unknown");
    Reply(0,@{@"wx_error_type":@0,@"retcode":@0});
    Check(Status(coordinator,@"bob")==CSFriendRelationshipStatusUnknown, @"post-timeout reply ignored");
    SendNext(coordinator); Check(!coordinator.running, @"timed-out final batch completes"); [coordinator clear];

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice"] error:&error], @"busy run starts"); fixtureBusy=YES; SendNext(coordinator);
    Check(!coordinator.running && submissionCount==0, @"payment busy pauses before submit");
    fixtureBusy=NO; Check([coordinator resume:&error], @"paused pending request resumes");
    UIApplication.sharedApplication.applicationState=UIApplicationStateBackground; [coordinator tick];
    Check(coordinator.running && submissionCount==1, @"background continues pending request");
    Reply(0,@{@"retcode":@0}); SendNext(coordinator);
    Check(!coordinator.running && Status(coordinator,@"alice")==CSFriendRelationshipStatusMutual, @"background reply completes batch");
    Check(!fixtureBackgroundRequested, @"background completion releases execution demand"); [coordinator clear];

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"off-page batch starts without a view controller");
    SendNext(coordinator);
    UIApplication.sharedApplication.applicationState=UIApplicationStateBackground;
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    Check(coordinator.running && [coordinator.inFlight isEqual:@"alice"], @"background notification preserves current request");
    Reply(0,@{@"retcode":@0}); SendNext(coordinator);
    Check(submissionCount==2 && [coordinator.inFlight isEqual:@"bob"], @"background advances to remaining friend");
    fixtureBackgroundOpportunity=NO;
    Reply(1,@{@"retcode":@268502017}); SendNext(coordinator);
    Check(!coordinator.running && coordinator.results.count==2, @"final background reply finishes even after execution budget closes");
    Check(!fixtureBackgroundRequested, @"final reply releases exhausted background demand"); [coordinator clear];

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice"] error:&error], @"background wait batch starts");
    UIApplication.sharedApplication.applicationState=UIApplicationStateBackground;
    fixtureBackgroundOpportunity=NO; SendNext(coordinator);
    Check(coordinator.running && submissionCount==0 && fixtureBackgroundRequested, @"no execution opportunity waits without dropping task");
    fixtureBackgroundOpportunity=YES; SendNext(coordinator);
    Check(coordinator.running && submissionCount==1, @"background execution opportunity resumes automatically");
    Reply(0,@{@"retcode":@0}); SendNext(coordinator); [coordinator clear];

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice"] error:&error], @"foreground recovery batch starts"); SendNext(coordinator);
    UIApplication.sharedApplication.applicationState=UIApplicationStateBackground;
    fixtureBackgroundOpportunity=NO; coordinator.deadline=0; [coordinator tick];
    Check(coordinator.running && coordinator.results[@"alice"]==nil && [coordinator.inFlight isEqual:@"alice"], @"resource wait does not misclassify delayed in-flight request");
    UIApplication.sharedApplication.applicationState=UIApplicationStateActive; [coordinator tick];
    Check(coordinator.running && coordinator.results[@"alice"]==nil && submissionCount==1 && coordinator.deadline>NSProcessInfo.processInfo.systemUptime,
          @"foreground return grants in-flight response grace without duplicate submit");
    Reply(0,@{@"retcode":@0}); SendNext(coordinator);
    Check(!coordinator.running && Status(coordinator,@"alice")==CSFriendRelationshipStatusMutual, @"foreground recovery accepts own delayed reply"); [coordinator clear];
    [defaults removePersistentDomainForName:suite];
    fprintf(stdout, "Friend relationship coordinator: %lu checks passed; fake services only.\n", (unsigned long)checks);
    return 0;
} }
