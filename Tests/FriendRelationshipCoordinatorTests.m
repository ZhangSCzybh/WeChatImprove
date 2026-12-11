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
static NSUInteger submissionCount, invalidationCount, contactLookupCount;
static NSMutableSet<NSString *> *hiddenNames;
static NSMutableArray *callbacks;
static BOOL fixtureDeleteAvailable;
static NSString *fixtureDeleteFailureName;
static NSMutableArray<NSString *> *deletionAttempts;
static NSMutableSet<NSString *> *deletedContactNames;
static void (^afterNativeContactDeletion)(void);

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
    contactLookupCount++;
    if ([deletedContactNames containsObject:name]) return nil;
    if (![@[@"alice", @"bob", @"carol", @"dave", @"ellen", fixtureAccount] containsObject:name]) return nil;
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
BOOL CSFriendRelationshipNativeCanDeleteContacts(id manager) {
    return fixtureDeleteAvailable && [manager isKindOfClass:FixtureContacts.class];
}
BOOL CSFriendRelationshipNativeDeleteContact(id manager, id contact) {
    if (!CSFriendRelationshipNativeCanDeleteContacts(manager) || ![contact isKindOfClass:FixtureContact.class]) return NO;
    NSString *name = [(FixtureContact *)contact m_nsUsrName];
    [deletionAttempts addObject:name];
    if ([name isEqual:fixtureDeleteFailureName]) return NO;
    [deletedContactNames addObject:name];
    if (afterNativeContactDeletion) afterNativeContactDeletion();
    return YES;
}

#include "CSFriendRelationshipCoordinator-under-test.inc"

static void Check(BOOL condition, NSString *description) {
    checks++;
    if (!condition) { fprintf(stderr, "FAIL: %s\n", description.UTF8String); exit(1); }
}
static void Reset(void) {
    fixtureAccount=@"fixture-account"; fixtureEpoch++; fixtureReady=YES; fixtureSuspended=NO;
    fixtureAuthorized=YES; fixtureAvailable=YES; fixtureBusy=NO; fixtureSubmit=YES;
    fixtureBackgroundOpportunity=YES; fixtureBackgroundRequested=NO; fixtureBackgroundStarts=0;
    hiddenNames=[NSMutableSet set]; callbacks=[NSMutableArray array]; submissionCount=0; invalidationCount=0; contactLookupCount=0;
    fixtureDeleteAvailable=YES; fixtureDeleteFailureName=nil; afterNativeContactDeletion=nil;
    deletionAttempts=[NSMutableArray array]; deletedContactNames=[NSMutableSet set];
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

static void WaitForBatchDeletion(BOOL (^isFinished)(void)) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:1];
    while (!isFinished() && deadline.timeIntervalSinceNow > 0) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    }
    Check(isFinished(), @"batch deletion completion arrives on main run loop");
}

static void CheckBatchDeletion(NSUserDefaults *defaults) {
    Reset();
    NSDictionary *removed = @{@"status":@(CSFriendRelationshipStatusRemovedOrBlocked), @"detail":@"removed"};
    NSDictionary *mutual = @{@"status":@(CSFriendRelationshipStatusMutual), @"detail":@"mutual"};
    [defaults setObject:@{@"schema":@1, @"account":fixtureAccount,
        @"targets":@[@"alice", @"bob", @"carol", @"dave", @"ellen", fixtureAccount],
        @"results":@{@"alice":removed, @"bob":removed, @"carol":removed, @"dave":removed,
                     @"ellen":mutual, fixtureAccount:removed}} forKey:StateKey()];
    CSFriendRelationshipCoordinator *coordinator = NewCoordinator(defaults);
    [hiddenNames addObject:@"carol"];
    CSFriendRelationshipProgressSnapshot *before = [coordinator progressSnapshot];
    fixtureDeleteAvailable = NO;
    __block BOOL unavailableReported = NO;
    [coordinator deleteContacts:@[@"alice"] category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 0 && remaining == 1 && failure != nil, @"missing native deletion reports an error");
            unavailableReported = YES;
        }];
    Check(unavailableReported && deletionAttempts.count == 0, @"missing native deletion makes no attempt");

    fixtureDeleteAvailable = YES;
    fixtureDeleteFailureName = @"bob";
    __block BOOL finished = NO;
    __block BOOL overlapReported = NO;
    [coordinator deleteContacts:@[@"alice", @"alice", @"bob", @"carol", @"ellen", fixtureAccount]
        category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 4 && failure == nil, @"batch counts success, failed and skipped unique names");
            finished = YES;
        }];
    [coordinator deleteContacts:@[@"dave"] category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 0 && remaining == 1 && failure != nil, @"overlapping batch is rejected");
            overlapReported = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished && overlapReported; });
    Check([deletionAttempts isEqual:@[@"alice", @"bob"]], @"only unique eligible names from confirmed page reach the native method");
    Check(![coordinator isEligibleContactName:@"alice"] && [coordinator isEligibleContactName:@"bob"],
          @"failed native deletion leaves the contact eligible");
    CSFriendRelationshipProgressSnapshot *after = [coordinator progressSnapshot];
    Check(before.totalCount == 4 && after.totalCount == 3 && [after.categoryCounts isEqual:@[@1, @2, @0, @0]],
          @"successful native deletion refreshes eligible contact counts");

    [deletionAttempts removeAllObjects];
    fixtureDeleteFailureName = nil;
    afterNativeContactDeletion = ^{ fixtureEpoch++; };
    finished = NO;
    [coordinator deleteContacts:@[@"bob", @"dave"] category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 1 && failure != nil, @"account epoch change reports the partial batch");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"bob"]], @"account epoch change blocks remaining native deletions");
    [coordinator clear];
}

static void CheckAccountAbnormalBatchDeletion(NSUserDefaults *defaults) {
    Reset();
    NSDictionary *abnormal = @{@"status":@(CSFriendRelationshipStatusAccountAbnormal), @"detail":@"abnormal"};
    [defaults setObject:@{@"schema":@1, @"account":fixtureAccount,
        @"targets":@[@"alice", @"bob", @"carol", @"dave", @"ellen"],
        @"results":@{@"alice":abnormal, @"ellen":abnormal,
                     @"bob":@{@"status":@(CSFriendRelationshipStatusRemovedOrBlocked), @"detail":@"removed"},
                     @"carol":@{@"status":@(CSFriendRelationshipStatusMutual), @"detail":@"mutual"},
                     @"dave":@{@"status":@(CSFriendRelationshipStatusUnknown), @"detail":@"unknown"}}} forKey:StateKey()];
    CSFriendRelationshipCoordinator *coordinator = NewCoordinator(defaults);
    __block BOOL finished = NO;
    [coordinator deleteContacts:@[@"alice", @"bob", @"carol", @"dave"]
        category:CSFriendRelationshipStatusAccountAbnormal account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 3 && failure == nil, @"account-abnormal batch reports only confirmed category matches as deleted");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"alice"]], @"native deletion excludes other categories and unconfirmed account-abnormal friends");
    Check([[coordinator progressSnapshot].categoryCounts isEqual:@[@1, @1, @1, @1]],
          @"account-abnormal deletion preserves result counts outside the confirmed category");

    __block BOOL invalidReported = NO;
    [coordinator deleteContacts:@[@"dave"] category:CSFriendRelationshipStatusUnknown
        account:fixtureAccount epoch:fixtureEpoch completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 0 && remaining == 1 && failure != nil, @"unsupported batch category reports an error");
            invalidReported = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return invalidReported; });
    Check([deletionAttempts isEqual:@[@"alice"]], @"unsupported category makes no native deletion attempt");
    [coordinator clear];
}

static void CheckSelectedContactDeletion(NSUserDefaults *defaults) {
    Reset();
    NSDictionary *result = @{@"status":@(CSFriendRelationshipStatusMutual), @"detail":@"mutual"};
    [defaults setObject:@{@"schema":@1, @"account":fixtureAccount, @"targets":@[@"dave"],
        @"results":@{@"dave":result}} forKey:StateKey()];
    CSFriendRelationshipCoordinator *coordinator = NewCoordinator(defaults);
    [hiddenNames addObject:@"carol"];
    NSArray *selected = @[@"alice", @"bob", @"alice", @"carol", fixtureAccount];

    __block BOOL finished = NO;
    [coordinator deleteSelectedContacts:@[@"alice"] account:fixtureAccount epoch:fixtureEpoch - 1
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 0 && remaining == 1 && failure != nil, @"selected deletion rejects a stale account epoch");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check(deletionAttempts.count == 0, @"stale selection makes no native deletion attempt");

    fixtureDeleteFailureName = @"bob";
    finished = NO;
    [coordinator deleteSelectedContacts:selected account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 3 && failure == nil, @"selected deletion reports partial success without detection records");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"alice", @"bob"]], @"selected deletion submits only unique eligible confirmed contacts");
    Check([coordinator isEligibleContactName:@"dave"] && [coordinator.results[@"dave"] isEqual:result] && submissionCount == 0,
          @"manual deletion preserves unselected contacts and their detection records");

    fixtureDeleteFailureName = nil;
    finished = NO;
    [coordinator deleteSelectedContacts:@[@"alice", @"bob"] account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 1 && failure == nil, @"retry removes the remaining eligible contact");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"alice", @"bob", @"bob"]], @"retry skips the contact already removed");
    [coordinator clear];
}

static void CheckRemovedResultExclusion(NSUserDefaults *defaults) {
    Reset();
    NSDictionary *removed = @{@"status":@(CSFriendRelationshipStatusRemovedOrBlocked), @"detail":@"removed"};
    NSDictionary *abnormal = @{@"status":@(CSFriendRelationshipStatusAccountAbnormal), @"detail":@"abnormal"};
    [defaults setObject:@{@"schema":@1, @"account":fixtureAccount,
        @"targets":@[@"alice", @"bob", @"carol", @"dave"],
        @"results":@{@"alice":removed, @"bob":removed, @"carol":abnormal, @"dave":abnormal}} forKey:StateKey()];
    CSFriendRelationshipCoordinator *coordinator = NewCoordinator(defaults);
    Check([[coordinator visibleResultForContact:@"alice"] isEqual:removed] &&
          [[coordinator visibleResultForContact:@"carol"] isEqual:abnormal], @"saved results start visible");
    Check(![coordinator removeResultForContact:@"alice" category:CSFriendRelationshipStatusAccountAbnormal
        account:fixtureAccount epoch:fixtureEpoch], @"remove rejects a category mismatch");
    Check(![coordinator removeResultForContact:@"alice" category:CSFriendRelationshipStatusRemovedOrBlocked
        account:@"other-account" epoch:fixtureEpoch] &&
          ![coordinator removeResultForContact:@"alice" category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch - 1], @"remove rejects a foreign account or stale epoch");
    Check([coordinator removeResultForContact:@"alice" category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch] &&
          [coordinator removeResultForContact:@"carol" category:CSFriendRelationshipStatusAccountAbnormal
        account:fixtureAccount epoch:fixtureEpoch], @"both result categories allow removal");
    CSFriendRelationshipProgressSnapshot *progress = [coordinator progressSnapshot];
    Check([progress.categoryCounts isEqual:@[@0, @1, @1, @0]] && progress.completedCount == 4 && progress.totalCount == 4,
          @"removing a row updates category counts while preserving detection progress");
    Check(deletionAttempts.count == 0 && [coordinator isEligibleContactName:@"alice"] && [coordinator isEligibleContactName:@"carol"],
          @"row removal leaves the contacts in the address book");

    coordinator = NewCoordinator(defaults);
    Check(![coordinator visibleResultForContact:@"alice"] && ![coordinator visibleResultForContact:@"carol"] &&
          [coordinator visibleResultForContact:@"bob"] && [coordinator visibleResultForContact:@"dave"],
          @"reload preserves removals and the remaining category rows");
    __block BOOL finished = NO;
    [coordinator deleteContacts:@[@"alice", @"bob", @"carol", @"dave"] category:CSFriendRelationshipStatusRemovedOrBlocked
        account:fixtureAccount epoch:fixtureEpoch completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 3 && failure == nil, @"result deletion skips removed and other-category rows");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"bob"]], @"only the remaining matching row reaches native deletion");

    finished = NO;
    [coordinator deleteSelectedContacts:@[@"alice"] account:fixtureAccount epoch:fixtureEpoch
        completion:^(NSUInteger count, NSUInteger remaining, NSError *failure) {
            Check(count == 1 && remaining == 0 && failure == nil, @"explicit picker selection can delete a removed result contact");
            finished = YES;
        }];
    WaitForBatchDeletion(^BOOL{ return finished; });
    Check([deletionAttempts isEqual:@[@"bob", @"alice"]], @"explicit native deletion targets the selected contact only");

    Check([coordinator removeResultForContact:@"dave" category:CSFriendRelationshipStatusAccountAbnormal
        account:fixtureAccount epoch:fixtureEpoch], @"the last visible abnormal result can be removed");
    progress = [coordinator progressSnapshot];
    Check([progress.categoryCounts isEqual:@[@0, @0, @0, @0]] && progress.hasRecheckableResults,
          @"recheck remains available after all abnormal results are removed from view");
    NSError *error = nil;
    Check([coordinator recheck:&error], @"recheck accepts removed results");
    SendNext(coordinator);
    Reply(0, @{@"retcode":@268502017});
    Check([coordinator visibleResultForContact:@"carol"] != nil, @"a new reply appears after explicit recheck");
    [coordinator clear];
}

int main(void) { @autoreleasepool {
    NSString *suite=[@"com.wechat.improve.fixture.friend-check." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    Reset(); CSFriendRelationshipCoordinator *coordinator=NewCoordinator(defaults); NSError *error=nil;
    Check([[coordinator eligibleContactNames] isEqual:@[@"alice", @"bob", @"carol"]], @"eligible list deduplicated");
    Check([[coordinator displayNameForContact:@"alice"] isEqual:@"Alice"], @"native display name");
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"start two names");
    Check(fixtureBackgroundRequested && fixtureBackgroundStarts>0, @"running batch acquires background execution demand");
    CSFriendRelationshipProgressSnapshot *initialProgress=[coordinator progressSnapshot];
    Check(initialProgress.running && initialProgress.totalCount==2 && initialProgress.completedCount==0, @"running progress uses current batch counts");
    Check([initialProgress.accountID isEqual:fixtureAccount] && initialProgress.accountEpoch==fixtureEpoch, @"progress binds account and epoch");
    NSUInteger lookupsAfterProgress=contactLookupCount;
    Check([coordinator progressSnapshot]==initialProgress && contactLookupCount==lookupsAfterProgress, @"unchanged progress reuses snapshot without contact lookups");
    SendNext(coordinator); Check(submissionCount==1, @"one request in flight");
    [coordinator tick]; Check(submissionCount==1, @"ticks cannot duplicate request");
    Reply(0, @{@"wx_error_type":@0, @"retcode":@0});
    CSFriendRelationshipProgressSnapshot *partialProgress=[coordinator progressSnapshot];
    Check(partialProgress.completedCount==1 && [partialProgress.categoryCounts isEqual:@[@1,@0,@0,@0]], @"reply invalidates cached counts and category summary");
    Check(initialProgress.completedCount==0 && initialProgress.running, @"published progress snapshot remains immutable");
    NSDictionary *immutableSnapshot=coordinator.results;
    SendNext(coordinator); Reply(1, @{@"retcode":@268502017}); SendNext(coordinator);
    Check(!coordinator.running && coordinator.results.count==2, @"all results finish batch");
    Check(!fixtureBackgroundRequested, @"completed batch releases background execution demand");
    Check(Status(coordinator,@"alice")==CSFriendRelationshipStatusMutual && Status(coordinator,@"bob")==CSFriendRelationshipStatusRemovedOrBlocked, @"structured outcomes retained");
    Check(immutableSnapshot.count==1, @"result snapshots immutable");
    CSFriendRelationshipProgressSnapshot *finishedProgress=[coordinator progressSnapshot];
    Check(!finishedProgress.running && finishedProgress.completedCount==2 && finishedProgress.totalCount==2, @"completed progress exposes terminal state");
    Check([finishedProgress.categoryCounts isEqual:@[@1,@1,@0,@0]], @"progress categories match native results");
    Check([coordinator recheck:&error], @"recheck nonmutual"); SendNext(coordinator);
    CSFriendRelationshipProgressSnapshot *recheckProgress=[coordinator progressSnapshot];
    Check(recheckProgress.running && recheckProgress.completedCount==1 && recheckProgress.totalCount==2, @"recheck refreshes progress while retaining mutual result");
    Check(recheckProgress.generation!=finishedProgress.generation, @"progress identifies restarted generation");
    Check(submissionCount==3 && coordinator.results[@"alice"]!=nil && coordinator.results[@"bob"]==nil, @"recheck preserves confirmed mutual");
    [coordinator pause]; Reply(2, @{@"wx_error_type":@0, @"retcode":@0});
    Check(!coordinator.running && Status(coordinator,@"bob")==CSFriendRelationshipStatusUnknown, @"paused late completion ignored");
    Check(!fixtureBackgroundRequested, @"manual pause releases background execution demand");
    CSFriendRelationshipProgressSnapshot *pausedProgress=[coordinator progressSnapshot];
    Check(!pausedProgress.running && pausedProgress.pauseReason.length>0 && pausedProgress.completedCount==2, @"paused progress publishes reason and interrupted result");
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
    CSFriendRelationshipProgressSnapshot *clearedProgress=[coordinator progressSnapshot];
    Check(!clearedProgress.running && clearedProgress.totalCount==0 && clearedProgress.completedCount==0 && clearedProgress.pauseReason.length==0, @"clear invalidates progress and reason");
    Check([clearedProgress.categoryCounts isEqual:@[@0,@0,@0,@0]], @"clear resets all progress categories");

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"privacy run starts");
    [hiddenNames addObject:@"alice"]; SendNext(coordinator);
    Check(submissionCount==0 && Status(coordinator,@"alice")==CSFriendRelationshipStatusSkipped, @"newly hidden target skipped before submission");
    Check([[coordinator displayNameForContact:@"alice"] isEqual:@"联系人不可用"], @"hidden target display protected");
    CSFriendRelationshipProgressSnapshot *privateProgress=[coordinator progressSnapshot];
    Check(privateProgress.totalCount==1 && privateProgress.completedCount==0, @"progress excludes newly hidden contacts with same page eligibility");
    fixtureReady=NO;
    CSFriendRelationshipProgressSnapshot *unavailableProgress=[coordinator progressSnapshot];
    Check(!unavailableProgress.running && unavailableProgress.totalCount==0 && unavailableProgress.completedCount==0, @"unavailable account suppresses cached progress counts");
    fixtureReady=YES;
    SendNext(coordinator); Reply(0, @{@"wx_error_type":@412});
    Check(!coordinator.running && coordinator.pauseReason.length>0, @"sender restriction pauses batch"); [coordinator clear];
    Check(!fixtureBackgroundRequested, @"sender restriction releases background execution demand");

    Reset(); coordinator=NewCoordinator(defaults);
    Check([coordinator startNames:@[@"alice", @"bob"] error:&error], @"epoch run starts"); SendNext(coordinator);
    fixtureEpoch++; [coordinator refreshAccount];
    Check(!coordinator.running && Status(coordinator,@"alice")==CSFriendRelationshipStatusUnknown, @"same account new epoch retires request");
    Check(!fixtureBackgroundRequested, @"account boundary releases background execution demand");
    CSFriendRelationshipProgressSnapshot *epochProgress=[coordinator progressSnapshot];
    Check(epochProgress.accountEpoch==fixtureEpoch && !epochProgress.running, @"progress refreshes same-account epoch and stopped state");
    Reply(0,@{@"wx_error_type":@0,@"retcode":@0});
    Check(Status(coordinator,@"alice")==CSFriendRelationshipStatusUnknown, @"old epoch completion ignored");
    fixtureAccount=@"second-account"; fixtureEpoch++; [coordinator refreshAccount];
    Check(coordinator.results.count==0 && coordinator.targets.count==0, @"account switch isolates results");
    CSFriendRelationshipProgressSnapshot *secondAccountProgress=[coordinator progressSnapshot];
    Check([secondAccountProgress.accountID isEqual:@"second-account"] && secondAccountProgress.totalCount==0, @"account switch replaces progress owner and counts");
    Check([epochProgress.accountID isEqual:@"fixture-account"] && epochProgress.totalCount==2, @"previous account progress remains an independent immutable snapshot");
    fixtureAccount=@"fixture-account"; fixtureEpoch++; [coordinator refreshAccount];
    Check(coordinator.targets.count==2, @"return to original account reloads original checkpoint"); [coordinator clear];

    Reset();
    [defaults setObject:@{@"schema":@1,@"account":fixtureAccount,@"targets":@[@"alice",@"bob",@"carol",@"dave"],
        @"results":@{@"alice":@{@"status":@(CSFriendRelationshipStatusMutual),@"detail":@"mutual"},
                     @"bob":@{@"status":@(CSFriendRelationshipStatusRemovedOrBlocked),@"detail":@"removed"},
                     @"carol":@{@"status":@(CSFriendRelationshipStatusAccountAbnormal),@"detail":@"abnormal"},
                     @"dave":@{@"status":@(CSFriendRelationshipStatusSkipped),@"detail":@"skipped"}}} forKey:StateKey()];
    coordinator=NewCoordinator(defaults);
    CSFriendRelationshipProgressSnapshot *loadedProgress=[coordinator progressSnapshot];
    Check(loadedProgress.completedCount==4 && loadedProgress.totalCount==4, @"stored batch builds lightweight progress on first read");
    Check([loadedProgress.categoryCounts isEqual:@[@1,@1,@1,@1]], @"stored skipped result joins review category");
    [hiddenNames addObject:@"alice"]; [coordinator invalidateProgressSnapshot];
    CSFriendRelationshipProgressSnapshot *returnedProgress=[coordinator progressSnapshot];
    Check(!returnedProgress.running && returnedProgress.totalCount==3 && returnedProgress.completedCount==3 &&
          loadedProgress.totalCount==4 && [loadedProgress.categoryCounts isEqual:@[@1,@1,@1,@1]],
          @"explicit page-entry invalidation refreshes stopped-batch eligibility while retaining old snapshot");
    [hiddenNames addObject:@"bob"]; [coordinator notify];
    CSFriendRelationshipProgressSnapshot *privacyChangedProgress=[coordinator progressSnapshot];
    Check(privacyChangedProgress.totalCount==2 && privacyChangedProgress.completedCount==2 && [privacyChangedProgress.categoryCounts isEqual:@[@0,@0,@1,@1]], @"progress notification invalidates cached eligibility summary");
    [coordinator clear];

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
    CheckBatchDeletion(defaults);
    CheckAccountAbnormalBatchDeletion(defaults);
    CheckSelectedContactDeletion(defaults);
    CheckRemovedResultExclusion(defaults);
    [defaults removePersistentDomainForName:suite];
    fprintf(stdout, "Friend relationship coordinator: %lu checks passed; fake services only.\n", (unsigned long)checks);
    return 0;
} }
