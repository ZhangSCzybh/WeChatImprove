#import <UIKit/UIKit.h>
#import "CSAutomationOwnership.h"
#import "CSBackupBootstrap.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSMessageStatisticsCoordinator.h"
#import "CSMessageStatisticsIncoming.h"
#import "CSMessageStatisticsSettings.h"

static NSUInteger checks, jobs, liveEpoch = 7;
static BOOL ready = YES, suspended, statisticsEnabled = YES, analysisEnabled = YES, coordinatorBusy;
static NSString *liveAccount = @"owner";
static NSArray *lastJob;

#define CHECK(...) do { checks++; if (!(__VA_ARGS__)) { fprintf(stderr,"FAIL %d: %s\n",__LINE__,#__VA_ARGS__); return 1; } } while (0)

@implementation UIApplication
+ (instancetype)sharedApplication {
    static UIApplication *app;
    if (!app) app = [self new];
    return app;
}
@end

@implementation CSMessageNativeEnvironment
- (NSString *)currentAccountID { return liveAccount; }
- (id)serviceNamed:(__unused NSString *)name { return nil; }
- (id)controllerForCell:(__unused id)cell { return nil; }
@end

NSUInteger CSBackupAccountEpoch(void) { return liveEpoch; }
BOOL CSBackupIsReady(void) { return ready; }
BOOL CSBackupAccountIsSuspended(void) { return suspended; }
BOOL CSMessageStatisticsIsEnabled(void) { return statisticsEnabled; }
BOOL CSMessageStatisticsAIIsEnabled(__unused NSString *account) { return analysisEnabled; }

BOOL CSMessageStatisticsIncomingAllows(NSString *account, NSString *conversation, NSString *sender, BOOL analyze) {
    if ([account isEqual:@"second-owner"]) return [conversation isEqual:@"friend-b"] && [sender isEqual:@"friend-b"];
    if (![account isEqual:@"owner"]) return NO;
    if ([conversation isEqual:@"group-a@chatroom"]) return !analyze || [sender isEqual:@"permitted-member"];
    return [conversation isEqual:@"friend-b"] && [sender isEqual:@"friend-b"];
}

BOOL CSMessageStatisticsRunIncomingCommand(NSString *account, NSString *conversation, NSString *sender,
    NSUInteger epoch, CSMessageStatisticsPreset preset, NSUInteger days, BOOL analyze) {
    jobs++;
    lastJob = @[account,conversation,sender,@(epoch),@(preset),@(days),@(analyze)];
    return !coordinatorBusy;
}

@interface CMessageWrap : NSObject
@property(nonatomic) unsigned int m_uiMessageType, m_uiCreateTime;
@property(nonatomic) long long m_n64MesSvrID;
@property(nonatomic,copy) NSString *m_nsFromUsr, *m_nsToUsr, *m_nsRealChatUsr, *m_nsContent, *m_nsSpecifiedChatName;
@end
@implementation CMessageWrap
@end

static CMessageWrap *Incoming(NSString *conversation, NSString *sender, NSString *text, long long identity) {
    CMessageWrap *wrap = [CMessageWrap new];
    wrap.m_uiCreateTime = (unsigned int)NSDate.date.timeIntervalSince1970;
    wrap.m_uiMessageType = 1;
    wrap.m_n64MesSvrID = identity;
    wrap.m_nsFromUsr = conversation;
    wrap.m_nsToUsr = liveAccount;
    wrap.m_nsRealChatUsr = sender;
    wrap.m_nsContent = text;
    return wrap;
}

int main(void) {
    @autoreleasepool {
        UIApplication *app = UIApplication.sharedApplication;
        app.applicationState = UIApplicationStateActive;
        app.protectedDataAvailable = YES;
        NSString *group = @"group-a@chatroom";
        NSString *private = @"friend-b";
        NSString *allowed = @"permitted-member";
        NSString *other = @"another-member";
        CMessageWrap *groupAI = Incoming(group, allowed, @"permitted-member:\n/zybh aifx 3", 101);
        CHECK(CSMessageStatisticsHandleIncomingMessage(@"", groupAI, liveEpoch));
        CHECK(jobs == 1 && [lastJob isEqual:@[@"owner",group,allowed,@7,@(CSMessageStatisticsPresetCustomDays),@3,@YES]]);
        CMessageWrap *groupAlias = Incoming(group, allowed, @"/zybh aifx 3", 101);
        CHECK(CSMessageStatisticsHandleIncomingMessage(group, groupAlias, liveEpoch) && jobs == 1);
        analysisEnabled = NO;
        CHECK(CSMessageStatisticsHandleIncomingMessage(group, groupAlias, liveEpoch) && jobs == 1);
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, allowed, @"/zybh aifx", 102), liveEpoch));
        analysisEnabled = YES;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, other, @"/zybh aifx", 103), liveEpoch));
        CHECK(CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, other, @"/zybh xxtj d1", 104), liveEpoch));
        CHECK(jobs == 2 && [lastJob isEqual:@[@"owner",group,other,@7,@(CSMessageStatisticsPresetToday),@0,@NO]]);
        statisticsEnabled = NO;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, other, @"/zybh xxtj d1", 105), liveEpoch));
        statisticsEnabled = YES;

        CMessageWrap *privateAI = Incoming(private, nil, @"/zybh aifx", 101);
        CHECK(CSMessageStatisticsHandleIncomingMessage(private, privateAI, liveEpoch));
        CHECK(jobs == 3 && [lastJob isEqual:@[@"owner",private,private,@7,@(CSMessageStatisticsPresetCustomDays),@1,@YES]]);
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(group, allowed, @"/zybh aifx", 106), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(@42, Incoming(group, allowed, @"/zybh aifx", 107), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(@"", Incoming(@"second-group@chatroom", allowed, @"/zybh aifx", 108), liveEpoch));
        CMessageWrap *contradictory = Incoming(group, allowed, @"/zybh aifx", 109);
        contradictory.m_nsSpecifiedChatName = @"second-group@chatroom";
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, contradictory, liveEpoch));
        contradictory.m_nsSpecifiedChatName = group;
        contradictory.m_nsToUsr = @"not-owner";
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, contradictory, liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, liveAccount, @"/zybh aifx", 110), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, nil, @"/zybh xxtj d1", 111), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(group, Incoming(group, allowed, @"somebody-else:\n/zybh aifx", 112), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/zybh aifx 3\n", 113), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"quoted /zybh aifx", 114), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/pkc aifx", 115), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/zybh xxtj 0", 116), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/zybh aifx", 0), liveEpoch));
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/zybh aifx", -5), liveEpoch));
        CMessageWrap *owned = Incoming(private, nil, @"/zybh aifx", 117);
        CSAutomationTagOwnedSend(owned);
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, owned, liveEpoch));
        CMessageWrap *quoted = Incoming(private, nil, @"/zybh aifx", 118);
        quoted.m_uiMessageType = 49;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, quoted, liveEpoch));

        CMessageWrap *stale = Incoming(private, nil, @"/zybh aifx", 119);
        stale.m_uiCreateTime -= 2;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, stale, liveEpoch));
        stale.m_uiCreateTime -= 40;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, stale, liveEpoch));
        CMessageWrap *future = Incoming(private, nil, @"/zybh aifx", 120);
        future.m_uiCreateTime += 10;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, future, liveEpoch));
        CMessageWrap *pending = Incoming(private, nil, @"/zybh xxtj 3", 121);
        ready = NO;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch));
        ready = YES;
        suspended = YES;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch));
        suspended = NO;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch - 1));
        app.applicationState = UIApplicationStateBackground;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch));
        app.applicationState = UIApplicationStateActive;
        app.protectedDataAvailable = NO;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch));
        app.protectedDataAvailable = YES;
        __block BOOL offMain = YES;
        dispatch_semaphore_t completed = dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
            offMain = CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch);
            dispatch_semaphore_signal(completed);
        });
        CHECK(dispatch_semaphore_wait(completed, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)) == 0 && !offMain && jobs == 3);

        coordinatorBusy = YES;
        CHECK(CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch) && jobs == 4);
        coordinatorBusy = NO;
        CHECK(CSMessageStatisticsHandleIncomingMessage(private, pending, liveEpoch) && jobs == 4);
        liveAccount = @"second-owner";
        liveEpoch++;
        CHECK(!CSMessageStatisticsHandleIncomingMessage(private, privateAI, liveEpoch));
        CHECK(CSMessageStatisticsHandleIncomingMessage(private, Incoming(private, nil, @"/zybh aifx", 101), liveEpoch));
        CHECK(jobs == 5 && [lastJob isEqual:@[@"second-owner",private,private,@8,@(CSMessageStatisticsPresetCustomDays),@1,@YES]]);
        printf("Message statistics inbound command: %lu checks passed\n",(unsigned long)checks);
    }
    return 0;
}
