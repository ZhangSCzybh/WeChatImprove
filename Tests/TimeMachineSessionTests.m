#import "CSTimeMachineSession.h"
#import "CSTimeRefreshPolicy.h"
#import "CSMessageStatisticsNativeReader.h"
#import "CSCloseFriendPolicy.h"

// Age the isolated result without sleeping for a production cache window.
@interface CSTimeMachineSession (Testing)
- (id)resultFor:(NSString *)kind;
@end
NSString *const UIApplicationDidEnterBackgroundNotification = @"UIApplicationDidEnterBackgroundNotification";
static BOOL failPages;
static NSUInteger epoch = 1, pages, bodyPages, nameReads;
static CSCloseFriendSnapshot *privacy;
static NSDate *oldDay, *recentMessage;
BOOL CSBackupIsReady(void) { return YES; }
BOOL CSBackupAccountIsSuspended(void) { return NO; }
NSUInteger CSBackupAccountEpoch(void) { return epoch; }
NSString *CSGroupCurrentAccountID(void) { return @"self"; }
CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void) { return privacy; }

// A synthetic native paging boundary, including an empty filtered page before the first valid row.
@implementation CSMessageStatisticsNativeReader {
    NSInteger _page;
    int64_t _start, _end;
}
- (instancetype)initWithConversationID:(NSString *)conversation accountID:(NSString *)account
    epoch:(NSUInteger)current startTimestamp:(int64_t)start endTimestamp:(int64_t)end {
    NSCAssert(current == epoch && [account isEqual:@"self"] && [conversation isEqual:@"team@chatroom"], @"bound to owner and chat");
    if ((self = [super init])) { _start = start; _end = end; }
    return self;
}
- (BOOL)isCurrent { return YES; }
- (BOOL)isFinished { return _page >= 3; }
- (NSUInteger)unresolvedRecordCount { return 0; }
- (NSString *)displayNameForUserID:(NSString *)userID prefersRemark:(BOOL)remark { return userID; }
- (NSString *)conversationDisplayNamePreferringRemark:(BOOL)remark { ++nameReads; return @"test"; }
- (NSDictionary *)currentRosterWithError:(NSError **)error { return @{}; }
- (NSArray *)readNextPageWithError:(NSError **)error { return [self readNextPageWithTextBodies:NULL error:error]; }
- (NSArray *)readNextPageWithTextBodies:(NSDictionary<NSNumber *, NSString *> **)text error:(NSError **)error {
    ++pages;
    if (text) ++bodyPages;
    if (failPages) return nil;
    if (++_page != 2) return @[];
    NSDate *date = _start == 1 || text ? oldDay : recentMessage;
    if (date.timeIntervalSince1970 < _start || (int64_t)date.timeIntervalSince1970 >= _end) return @[];
    NSMutableArray *result = [NSMutableArray array];
    for (NSString *sender in @[@"hidden",@"friend",@"friend"]) {
        NSUInteger index = result.count;
        [result addObject:[[CSMessageStatisticsRecord alloc] initWithSenderID:sender timestamp:(int64_t)date.timeIntervalSince1970
            localID:index+1 serverID:index ? 99 : 88 category:CSMessageStatisticsCategoryText]];
    }
    if (text) *text = @{@1:@"private", @2:@"visible", @3:@"duplicate"};
    return result;
}
@end

static void Await(BOOL (^ready)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:3];
    while (!ready() && limit.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    NSCAssert(ready(), @"asynchronous scanner completed");
}
int main(void) {
    @autoreleasepool {
        privacy = [[CSCloseFriendSnapshot alloc] initWithAccountID:@"self"
            profile:@{@"enabled":@YES, @"friends":@[@"hidden"], @"groups":@[], @"options":@{}}
            revealed:NO revision:1 blocked:NO];
        // Freeze the message before the scan captures its exclusive upper bound.
        // A later page callback can otherwise fall in the next wall-clock second.
        recentMessage = NSDate.date;
        NSDictionary *config = @{@"account":@"self", @"conversation":@"team@chatroom"};
        CSTimeMachineSession *session = [[CSTimeMachineSession alloc] initWithConfig:config];
        oldDay = session.timeline.anniversaries.firstObject;
        NSCAssert(session.current && oldDay, @"privacy initialized");
        // Rapidly rebind the same conversation before the first native page returns.
        NSMutableArray *detached = [NSMutableArray array];
        for (NSUInteger i=0; i<100; ++i) {
            NSMutableDictionary *other = config.mutableCopy;
            other[@"caption"] = [NSString stringWithFormat:@"封面 %lu",(unsigned long)i];
            CSTimeMachineSession *old = [[CSTimeMachineSession alloc] initWithConfig:other];
            NSCAssert([old.displayName isEqual:@"test"], @"warm display name");
            [old readSummary:^(NSDictionary *summary) { NSCAssert(NO, @"detached card received a callback"); }];
            old.cancelled = YES;
            [detached addObject:old];
        }
        NSCAssert(nameReads==1, @"one name lookup for one conversation");
        __block NSDictionary *stats;
        [session readSummary:^(NSDictionary *summary) { stats = summary; }];
        Await(^BOOL{ return stats != nil; });
        NSCAssert([stats[@"first"] isEqual:oldDay] && [stats[@"month"] integerValue] == 1 &&
                  [stats[@"streak"] integerValue] == 1 && bodyPages == 0, @"metadata only, deduplication and privacy");
        NSCAssert(pages == 5, @"100 switches share one two-page first-record scan and one three-page recent scan");
        NSUInteger before = pages;
        __block BOOL hit = NO;
        CSTimeMachineSession *second = [[CSTimeMachineSession alloc] initWithConfig:config];
        [second readSummary:^(NSDictionary *summary) { hit = [summary isEqual:stats]; }];
        NSCAssert(hit && pages == before, @"warm cache, no native reads");
        NSCAssert([second.recentSummary isEqual:stats], @"first frame can reuse previous results");
        [second readPreview:^(NSString *text) { NSCAssert(NO, @"no preview without opt-in"); }];
        NSCAssert(bodyPages == 0, @"default card never loads message bodies");
        NSMutableDictionary *enabled = config.mutableCopy;
        enabled[@"previewText"] = @YES;
        CSTimeMachineSession *preview = [[CSTimeMachineSession alloc] initWithConfig:enabled];
        __block NSString *line;
        [preview readPreview:^(NSString *text) { line = text; }];
        Await(^BOOL{ return line != nil; });
        NSCAssert([line isEqual:@"visible"] && bodyPages==2, @"preview stops at the first permitted text");
        NSUInteger reads=pages;
        for (NSUInteger i=0;i<100;i++) {
            CSTimeMachineSession *warm = [[CSTimeMachineSession alloc] initWithConfig:enabled];
            __block BOOL ready = NO;
            [warm readPreview:^(NSString *text) { ready = [text isEqual:line]; }];
            NSCAssert(ready && pages==reads, @"no repeated preview reads during rapid switches");
        }
        __block NSArray *memories;
        __block NSUInteger deliveries = 0;
        for (NSUInteger i=0;i<100;i++) {
            [session readMemories:^(NSArray *items) { memories = items; ++deliveries; }];
        }
        Await(^BOOL{ return memories != nil; });
        NSCAssert(deliveries==100 && pages==reads+3, @"100 simultaneous requests make one read of the available year");
        NSCAssert(memories.count == 1 && [memories.firstObject[@"body"] isEqual:@"visible"], @"only visible plain text");
        NSDictionary *original = memories.firstObject;
        NSCAssert([original[@"senderID"] isEqual:@"friend"] && [original[@"localID"] isEqual:@2] &&
            [original[@"serverID"] isEqual:@99] && [original[@"date"] isEqual:oldDay], @"original message identifiers preserved");
        before = pages;
        [[session resultFor:@"memories"] setValue:[NSDate dateWithTimeIntervalSinceNow:-1200] forKey:@"updated"];
        [[session resultFor:@"preview"] setValue:nil forKey:@"updated"];
        [session readMemories:^(NSArray *items) { NSCAssert([items isEqual:memories], @"reuse full memories"); ++deliveries; }];
        [preview readPreview:^(NSString *text) { NSCAssert([text isEqual:line],@"preview reused full result"); ++deliveries; }];
        NSCAssert(deliveries==102 && before==pages, @"20-minute results reused without another scan");
        [[session resultFor:@"summary"] setValue:[NSDate dateWithTimeIntervalSinceNow:-600] forKey:@"updated"];
        [[session resultFor:@"name"] setValue:[NSDate dateWithTimeIntervalSinceNow:-600] forKey:@"updated"];
        for (NSUInteger i=0; i<100; i++) {
            [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
            NSCAssert(!session.current, @"prior native session invalidated in background");
            session = [[CSTimeMachineSession alloc] initWithConfig:enabled];
            __block BOOL warmSummary=NO;
            [session readSummary:^(NSDictionary *row) { warmSummary=[row isEqual:stats]; }];
            NSCAssert(warmSummary && [session.displayName isEqual:@"test"] && pages==before && nameReads==1,
                @"revalidated foreground reuses metadata without renewing the original 15-minute window");
        }
        NSCAssert(![[session resultFor:@"memories"] valueForKey:@"value"] && ![[session resultFor:@"preview"] valueForKey:@"value"],
                  @"text cleared on actual backgrounding");
        __block BOOL newPreview=NO;
        [session readPreview:^(NSString *text) { newPreview=[text isEqual:line]; }];
        NSCAssert(!newPreview, @"no retained text on foreground return");
        Await(^BOOL{ return newPreview; });
        NSCAssert(pages==before+2, @"re-read only the first permitted text");
        id snapshot=[session resultFor:@"summary"];
        [snapshot setValue:[NSDate dateWithTimeIntervalSinceNow:-CSTimeSummaryTTL-1] forKey:@"updated"];
        [[session resultFor:@"name"] setValue:[NSDate dateWithTimeIntervalSinceNow:-CSTimeSummaryTTL-1] forKey:@"updated"];
        NSCAssert([session.displayName isEqual:@"test"] && nameReads==2, @"name refreshed once after expiry");
        failPages=YES;
        __block NSDictionary *failed;
        [session readSummary:^(NSDictionary *row) { failed=row; }];
        NSCAssert(!failed && [session.recentSummary isEqual:stats],@"retain prior frame during refresh");
        Await(^BOOL{ return failed!=nil; });
        NSCAssert([failed[@"unavailable"] boolValue] && [failed[@"month"] isEqual:stats[@"month"]] &&
            [failed[@"asOf"] isEqual:stats[@"asOf"]] && [failed[@"retryAt"] timeIntervalSinceNow]>115,
            @"failure keeps original snapshot with a separate retry deadline");
        before=pages;
        failPages=NO;
        [snapshot setValue:[NSDate dateWithTimeIntervalSinceNow:-60] forKey:@"failed"];
        [session readSummary:^(NSDictionary *row) { NSCAssert([row[@"month"] isEqual:@1], @"retry guard retains counts"); }];
        NSCAssert(pages==before,@"no immediate retries");
        [snapshot setValue:[NSDate dateWithTimeIntervalSinceNow:-CSTimeStaleTTL-1] forKey:@"updated"];
        NSCAssert(!session.recentSummary[@"month"],@"stale metadata expires even during retry window");
        [snapshot setValue:[NSDate dateWithTimeIntervalSinceNow:-CSTimeRetryTTL-1] forKey:@"failed"];
        __block NSDictionary *recovered;
        [session readSummary:^(NSDictionary *row) { recovered=row; }];
        Await(^BOOL{ return recovered!=nil; });
        NSCAssert(pages==before+5 && !recovered[@"unavailable"] && [recovered[@"month"] isEqual:@1],@"retry succeeds once after backoff");
        before=pages;
        [CSTimeMachineSession invalidateCache];
        CSTimeMachineSession *interrupted = [[CSTimeMachineSession alloc] initWithConfig:config];
        [interrupted readSummary:^(NSDictionary *row) { NSCAssert(NO, @"obsolete callback after background"); }];
        [CSTimeMachineSession pauseForBackground];
        session = [[CSTimeMachineSession alloc] initWithConfig:config];
        __block NSDictionary *resumed;
        [session readSummary:^(NSDictionary *row) { resumed=row; }];
        Await(^BOOL{ return resumed!=nil; });
        NSCAssert(pages==before+5 && [resumed[@"first"] isEqual:oldDay], @"interrupted scan resumes once without a stuck listener");
        before=pages;
        privacy = [[CSCloseFriendSnapshot alloc] initWithAccountID:@"self"
            profile:@{@"enabled":@YES, @"friends":@[@"hidden"], @"groups":@[@"team@chatroom"], @"options":@{}}
            revealed:NO revision:2 blocked:NO];
        NSCAssert(!session.current && !session.displayName, @"revoke an already visible session");
        for (NSString *name in @[@"hidden", @"team@chatroom"]) {
            CSTimeMachineSession *locked = [[CSTimeMachineSession alloc] initWithConfig:@{@"account":@"self", @"conversation":name}];
            NSCAssert(!locked.current && !locked.displayName, @"hidden in settings and home");
            [locked readSummary:^(NSDictionary *summary) { NSCAssert(NO, @"must not expose cached summary"); }];
            [locked readMemories:^(NSArray *items) { NSCAssert(NO, @"must not expose old memories"); }];
        }
        NSCAssert(pages == before, @"no native reads for hidden chat");
        privacy = [[CSCloseFriendSnapshot alloc] initWithAccountID:@"self"
            profile:@{@"enabled":@NO, @"friends":@[], @"groups":@[], @"options":@{}}
            revealed:NO revision:3 blocked:NO];
        second = [[CSTimeMachineSession alloc] initWithConfig:config];
        NSCAssert(second.current, @"new session permitted after privacy restored");
        ++epoch;
        NSCAssert(!second.current, @"account boundary invalidates session");
        CSTimeMachineSession *next = [[CSTimeMachineSession alloc] initWithConfig:config];
        [next readSummary:^(NSDictionary *summary) { NSCAssert(NO, @"no stale delivery"); }];
        ++epoch;
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.08]];
        NSCAssert(before == pages, @"queued work cancelled");
        [CSTimeMachineSession invalidateCache];
        NSCAssert(!preview.current && !session.current, @"background invalidates pending and cached sessions");
        puts("PASS time machine: 100 rebindings, 100 preview reopens, 100 concurrent memories, 100 background returns, metadata expiry, retry backoff, text clearing, privacy and account boundaries");
    }
    return 0;
}
