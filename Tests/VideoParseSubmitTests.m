#import <Foundation/Foundation.h>

static NSUInteger checks, failures;
static void Check(BOOL condition, NSString *message) {
    checks++;
    if (!condition) {
        failures++;
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
    }
}

@interface UIViewController : NSObject
@property(nonatomic, copy) NSString *conversation;
@property(nonatomic) BOOL visible;
@end
@implementation UIViewController @end

static NSString *currentAccount = @"origin-account";
static NSUInteger currentEpoch = 12;
static BOOL ready = YES, suspended, hidden;

typedef NS_ENUM(NSUInteger, CSCloseFriendSurface) { CSCloseFriendSurfaceSession };
static BOOL CSBackupIsReady(void) { return ready; }
static BOOL CSBackupAccountIsSuspended(void) { return suspended; }
static NSUInteger CSBackupAccountEpoch(void) { return currentEpoch; }
static NSString *CSGroupCurrentAccountID(void) { return currentAccount; }
static BOOL CSCloseFriendShouldHideUserName(NSString *conversation, CSCloseFriendSurface surface) {
    return hidden && [conversation isEqual:@"origin-room"] && surface == CSCloseFriendSurfaceSession;
}
static NSString *CSVideoParseConversation(UIViewController *controller) { return controller.conversation; }
static BOOL CSSettingsCanPresentFrom(UIViewController *controller) { return controller.visible; }

@interface CSVideoParseJob : NSObject
@property(nonatomic, copy) NSString *account, *conversation, *status;
@property(nonatomic) NSUInteger epoch, nextToSend;
@property(nonatomic, copy) NSArray<NSDictionary *> *items;
@property(nonatomic, copy) dispatch_block_t original;
@property(nonatomic, copy) dispatch_block_t cancelDownload;
@property(nonatomic) BOOL running, invalidated, submitting, sendUncertain;
@property(nonatomic, strong) NSObject *window;
- (BOOL)isCurrent;
@end
@implementation CSVideoParseJob
#include "isCurrentUnderTest.h"
@end

typedef NS_ENUM(NSUInteger, SendOutcome) {
    SendAccepted,
    SendRejected,
    SendUncertain
};

static NSMutableArray<NSNumber *> *outcomes;
static NSMutableArray<NSDictionary *> *calls;
static NSMutableArray<NSString *> *alerts;
static dispatch_block_t afterNativeSend;

static BOOL CSVideoParseNativeSend(UIViewController *chat, NSURL *file, BOOL video, NSUInteger expectedEpoch,
                                   BOOL *attempted, NSError **error) {
    [calls addObject:@{@"chat":chat, @"file":file, @"video":@(video), @"epoch":@(expectedEpoch)}];
    Check(outcomes.count > 0, @"native send should only be invoked for planned items");
    SendOutcome result = outcomes.firstObject.unsignedIntegerValue;
    if (outcomes.count) [outcomes removeObjectAtIndex:0];
    *attempted = result != SendRejected;
    if (result != SendAccepted)
        *error = [NSError errorWithDomain:@"VideoParseTest" code:1 userInfo:@{NSLocalizedDescriptionKey:@"native failure"}];
    if (afterNativeSend) afterNativeSend();
    return result == SendAccepted;
}
static void CSVideoAlert(UIViewController *page, NSString *title, NSString *message) {
    Check(page.visible && title.length > 0, @"failure uses the visible notification page and a title");
    [alerts addObject:message];
}

@interface CSVideoParseCoordinator : NSObject
@property(nonatomic, strong) NSMutableArray<CSVideoParseJob *> *jobs;
@property(nonatomic) NSUInteger refreshes;
- (void)submit:(CSVideoParseJob *)job inChat:(UIViewController *)chat notifyFrom:(UIViewController *)page;
- (void)remove:(CSVideoParseJob *)job;
- (void)refreshCard:(NSObject *)window;
@end
@implementation CSVideoParseCoordinator
- (void)refreshCard:(NSObject *)window { if (window) self.refreshes++; }
#include "submitUnderTest.h"
#include "removeUnderTest.h"
@end

static CSVideoParseCoordinator *Fixture(void) {
    currentAccount = @"origin-account";
    currentEpoch = 12;
    ready = YES;
    suspended = NO;
    hidden = NO;
    afterNativeSend = nil;
    outcomes = [NSMutableArray array];
    calls = [NSMutableArray array];
    alerts = [NSMutableArray array];
    CSVideoParseCoordinator *coordinator = [CSVideoParseCoordinator new];
    coordinator.jobs = [NSMutableArray array];
    return coordinator;
}
static UIViewController *Chat(void) {
    UIViewController *chat = [UIViewController new];
    chat.conversation = @"origin-room";
    chat.visible = YES;
    return chat;
}
static CSVideoParseJob *Job(CSVideoParseCoordinator *coordinator, NSArray<NSDictionary *> *items) {
    CSVideoParseJob *job = [CSVideoParseJob new];
    job.account = currentAccount;
    job.epoch = currentEpoch;
    job.conversation = @"origin-room";
    job.items = items;
    job.window = [NSObject new];
    job.original = ^{};
    [coordinator.jobs addObject:job];
    return job;
}
static NSDictionary *Image(NSString *filename) {
    return @{@"file":[NSURL fileURLWithPath:filename], @"video":@NO};
}

static void TestSubmissionBoundary(void) {
    CSVideoParseCoordinator *coordinator = Fixture();
    UIViewController *chat = Chat();
    CSVideoParseJob *job = Job(coordinator, @[Image(@"/first.jpg")]);
    currentAccount = @"different-account";
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0, @"switching accounts blocks submission");
    currentAccount = job.account;
    currentEpoch++;
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0, @"a restarted account session blocks stale work even with the same account");
    currentEpoch = job.epoch;
    chat.conversation = @"different-room";
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0, @"another conversation blocks submission");
    chat.conversation = job.conversation;
    chat.visible = NO;
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0, @"the original chat must be visible");
    chat.visible = YES;
    hidden = YES;
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0, @"a private conversation blocks submission when hidden");
    hidden = NO;
    suspended = YES;
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0 && job.nextToSend == 0 && !job.submitting && coordinator.jobs.count == 1,
          @"a suspended account leaves the job untouched");
}

static void TestPartialGalleryRetry(void) {
    CSVideoParseCoordinator *coordinator = Fixture();
    UIViewController *chat = Chat();
    CSVideoParseJob *job = Job(coordinator, @[Image(@"/first.jpg"), Image(@"/second.jpg"), Image(@"/third.jpg")]);
    [outcomes addObjectsFromArray:@[@(SendAccepted), @(SendRejected)]];
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 2 && job.nextToSend == 1 && !job.submitting && !job.sendUncertain && coordinator.jobs.count == 1,
          @"an ordinary rejection retains a partially sent gallery at the first unsent item");
    Check([alerts isEqual:@[@"native failure"]], @"the failed attempt reports the native error");
    [outcomes addObjectsFromArray:@[@(SendAccepted), @(SendAccepted)]];
    [coordinator submit:job inChat:chat notifyFrom:chat];
    NSArray *sequence = [[calls valueForKey:@"file"] valueForKey:@"lastPathComponent"];
    Check([sequence isEqual:@[@"first.jpg", @"second.jpg", @"second.jpg", @"third.jpg"]],
          @"retry submits only the failed item and remaining gallery items");
    Check(coordinator.jobs.count == 0 && job.invalidated && !job.original && job.nextToSend == 3,
          @"successful completion retires the gallery and its original-send action");
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 4, @"a retired job cannot send again");
}

static void TestUncertainSubmission(void) {
    CSVideoParseCoordinator *coordinator = Fixture();
    UIViewController *chat = Chat();
    CSVideoParseJob *job = Job(coordinator, @[Image(@"/first.jpg"), Image(@"/second.jpg")]);
    [outcomes addObject:@(SendUncertain)];
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(job.sendUncertain && !job.original && !job.submitting && job.nextToSend == 0 &&
          coordinator.refreshes == 1 && coordinator.jobs.count == 1 && job.status.length,
          @"an uncertain native send remains visible with sending and the original-send action disabled");
    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 1 && alerts.count == 1, @"reopening an uncertain task cannot send a duplicate");
}

static void TestCancelledDownloadCannotSubmit(void) {
    CSVideoParseCoordinator *coordinator = Fixture();
    UIViewController *chat = Chat();
    CSVideoParseJob *job = Job(coordinator, @[Image(@"/late.jpg")]);
    job.running = YES;
    __block NSUInteger cancellations = 0;
    __weak CSVideoParseJob *weakJob = job;
    job.cancelDownload = ^{
        cancellations++;
        Check(weakJob.invalidated && !weakJob.running && !weakJob.original && !weakJob.cancelDownload,
              @"remove clears running state and sender before cancelling transport");
        [coordinator submit:weakJob inChat:chat notifyFrom:chat];
    };
    [coordinator remove:job];
    [coordinator remove:job];
    Check(cancellations == 1 && coordinator.jobs.count == 0, @"repeated removals cancel the download once");
    Check(calls.count == 0 && job.nextToSend == 0, @"a synchronous cancellation callback cannot trigger sending");

    [coordinator submit:job inChat:chat notifyFrom:chat];
    Check(calls.count == 0 && alerts.count == 0, @"a successful result arriving after cancellation cannot send or alert");
}

static void TestLiveClipAndReentry(void) {
    CSVideoParseCoordinator *coordinator = Fixture();
    UIViewController *chat = Chat();
    NSURL *motion = [NSURL fileURLWithPath:@"/motion.mp4"];
    NSDictionary *live = @{@"file":[NSURL fileURLWithPath:@"/still.jpg"], @"liveVideo":motion, @"video":@NO};
    CSVideoParseJob *job = Job(coordinator, @[live]);
    [outcomes addObject:@(SendAccepted)];
    afterNativeSend = ^{ [coordinator submit:job inChat:chat notifyFrom:chat]; };
    [coordinator submit:job inChat:chat notifyFrom:chat];
    afterNativeSend = nil;
    NSDictionary *call = calls.firstObject;
    Check(calls.count == 1 && [call[@"file"] isEqual:motion] && [call[@"video"] boolValue] &&
          [call[@"epoch"] unsignedIntegerValue] == job.epoch && call[@"chat"] == chat,
          @"the live media sends only its motion file as native video with the captured account epoch");
}

int main(void) {
    @autoreleasepool {
        TestSubmissionBoundary();
        TestPartialGalleryRetry();
        TestUncertainSubmission();
        TestCancelledDownloadCannotSubmit();
        TestLiveClipAndReentry();
        printf("Video parse submission: %lu checks, %lu failures\n", (unsigned long)checks, (unsigned long)failures);
    }
    return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}
