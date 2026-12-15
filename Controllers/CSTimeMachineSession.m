#import "CSTimeMachineSession.h"
#import "CSTimeRefreshPolicy.h"
#import "CSBackupBootstrap.h"
#import "CSCloseFriendBridge.h"
#import "CSGroupNativeBridge.h"
#import "CSMessageStatisticsNativeReader.h"

static BOOL CSTimeHidden(CSCloseFriendSnapshot *privacy, NSString *user) {
    return [privacy hidesUserName:user surface:CSCloseFriendSurfaceSession] ||
        [privacy hidesUserName:user surface:CSCloseFriendSurfaceMessageStatistics];
}

// A card can disappear halfway through a native scan. Keep its work independent
// of that card and deliver only to subscribers whose account/policy is still valid.
typedef void (^CSTimeDelivery)(id result);
@interface CSTimeResult : NSObject
@property(nonatomic,strong) NSDate *updated;
@property(nonatomic,strong) NSDate *failed;
@property(nonatomic,strong) id value;
@property(nonatomic,strong) NSDictionary *failureSummary;
@property(nonatomic,strong) NSMutableArray<CSTimeDelivery> *listeners;
- (NSDictionary *)summary;
@end
@implementation CSTimeResult
- (NSDictionary *)summary {
    NSDictionary *previous = CSTimeFresh(self.updated,CSTimeStaleTTL) ? self.value : nil;
    if (!CSTimeFresh(self.failed,CSTimeRetryTTL)) return previous;
    NSMutableDictionary *result = [(previous ?: self.failureSummary) mutableCopy];
    result[@"unavailable"] = @YES;
    result[@"retryAt"] = [self.failed dateByAddingTimeInterval:CSTimeRetryTTL];
    return result.copy;
}
@end

static NSUInteger CSTimeGeneration;
static NSHashTable<CSTimeResult *> *CSTimePending;
static NSCache<NSArray *,CSTimeResult *> *CSTimeStats, *CSTimeNames, *CSTimeText;

typedef BOOL (^CSTimeAccept)(CSMessageStatisticsRecord *, NSString *);
@implementation CSTimeMachineSession {
    NSUInteger _epoch, _summaryPages, _generation;
    CSCloseFriendSnapshot *_privacy;
    NSDate *_now, *_first;
}
+ (void)initialize {
    if (self != CSTimeMachineSession.class) return;
    CSTimeStats = [NSCache new]; CSTimeStats.countLimit = 36;
    CSTimeNames = [NSCache new]; CSTimeNames.countLimit = 128;
    CSTimeText = [NSCache new]; CSTimeText.countLimit = 16;
    CSTimePending = [NSHashTable weakObjectsHashTable];
    // Direct detail and message menu entries can run before any home card exists.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
            CSCloseFriendSnapshot *policy = CSCloseFriendCurrentSnapshot();
            if (!policy || policy.blocked || policy.revealed) [CSTimeMachineSession invalidateCache];
            else [CSTimeMachineSession pauseForBackground];
        }];
}
- (instancetype)initWithConfig:(NSDictionary *)config {
    if (!CSTimeMachineConfigValid(config)) return nil;
    if ((self = [super init])) {
        _config = [config copy];
        _epoch = CSBackupAccountEpoch();
        _generation = CSTimeGeneration;
        _privacy = CSCloseFriendCurrentSnapshot();
        _now = NSDate.date;
        _timeline = [[CSTimeMachineTimeline alloc] initWithDate:_now zone:NSTimeZone.localTimeZone];
    }
    return self;
}
- (BOOL)current {
    return !_cancelled && _generation == CSTimeGeneration && CSBackupIsReady() && !CSBackupAccountIsSuspended() && CSBackupAccountEpoch() == _epoch &&
        !_privacy.blocked && [_privacy.accountID isEqual:_config[@"account"]] &&
        [_privacy.accountID isEqual:CSGroupCurrentAccountID()] && CSCloseFriendCurrentSnapshot().revision == _privacy.revision &&
        !CSTimeHidden(_privacy, _config[@"conversation"]) && [_timeline.calendar isDateInToday:_now];
}
- (CSMessageStatisticsNativeReader *)readerFrom:(int64_t)start to:(int64_t)end {
    return [[CSMessageStatisticsNativeReader alloc] initWithConversationID:_config[@"conversation"]
        accountID:_config[@"account"] epoch:_epoch startTimestamp:start endTimestamp:end];
}
+ (void)pauseForBackground {
    // Existing callbacks fail the generation check. Detach listeners now so a
    // foreground subscriber never waits for a worker that has already stopped.
    ++CSTimeGeneration;
    [CSTimeText removeAllObjects];
    for (CSTimeResult *entry in CSTimePending) entry.listeners = nil;
    [CSTimePending removeAllObjects];
}
+ (void)invalidateCache {
    [self pauseForBackground];
    [CSTimeStats removeAllObjects];
    [CSTimeNames removeAllObjects];
}

- (CSTimeResult *)resultFor:(NSString *)kind {
    // Name, photo caption, and theme do not alter the source history.
    BOOL summary = [kind isEqual:@"summary"];
    BOOL first = summary && (CSTimeMachineShows(_config,@"first") || (!_config[@"start"] && CSTimeMachineShows(_config,@"days")));
    BOOL streak = summary && CSTimeMachineShows(_config,@"streak");
    BOOL month = summary && (streak || CSTimeMachineShows(_config,@"month"));
    NSArray *key = @[kind, _config[@"account"], _config[@"conversation"], @(_epoch), @(_privacy.revision),
                     _timeline.today, _timeline.calendar.timeZone.name, @(first), @(month), @(streak)];
    NSCache *cache = summary ? CSTimeStats : [kind isEqual:@"name"] ? CSTimeNames : CSTimeText;
    CSTimeResult *entry = [cache objectForKey:key];
    if (!entry) {
        entry = [CSTimeResult new];
        [cache setObject:entry forKey:key];
    }
    return entry;
}

- (NSString *)displayName {
    if (!self.current || !_config[@"conversation"]) return nil;
    CSTimeResult *entry = [self resultFor:@"name"];
    if (!CSTimeFresh(entry.updated,CSTimeSummaryTTL) && !CSTimeFresh(entry.failed,CSTimeRetryTTL)) {
        NSString *name = [[self readerFrom:1 to:(int64_t)_now.timeIntervalSince1970+1] conversationDisplayNamePreferringRemark:YES];
        if (!self.current) return nil;
        if (name.length) {
            entry.value = name;
            entry.updated = NSDate.date;
            entry.failed = nil;
        } else entry.failed = NSDate.date;
    }
    if (CSTimeFresh(entry.updated,CSTimeStaleTTL)) return entry.value;
    return [_config[@"conversation"] hasSuffix:@"@chatroom"] ? @"群聊" : @"微信好友";
}

- (NSDictionary *)recentSummary {
    if (!self.current || !_config[@"conversation"]) return nil;
    return [self resultFor:@"summary"].summary;
}

- (void)load:(NSString *)kind completion:(CSTimeDelivery)completion {
    if (!self.current || !_config[@"conversation"]) return;
    CSTimeResult *entry = [self resultFor:kind];
    BOOL summary = [kind isEqual:@"summary"];
    if (CSTimeFresh(entry.updated,summary ? CSTimeSummaryTTL : CSTimeHistoryTTL) || CSTimeFresh(entry.failed,CSTimeRetryTTL)) {
        completion(summary ? entry.summary : entry.value);
        return;
    }
    BOOL pending = entry.listeners != nil;
    if (!pending) entry.listeners = [NSMutableArray array];
    __weak typeof(self) subscriber = self;
    [entry.listeners addObject:^(id value) {
        if (subscriber.current) completion(value);
    }];
    if (pending) return;
    [CSTimePending addObject:entry];
    CSTimeMachineSession *worker = [[CSTimeMachineSession alloc] initWithConfig:_config];
    if (!summary) worker->_first = _first ?: self.recentSummary[@"first"];
    CSTimeDelivery finish = ^(id value) {
        if (!worker.current) return;
        [CSTimePending removeObject:entry];
        if (!value || (summary && [value[@"unavailable"] boolValue])) {
            entry.failed = NSDate.date;
            if (summary) entry.failureSummary = value;
            else entry.value = nil;
        } else {
            entry.updated = summary ? value[@"asOf"] : NSDate.date;
            entry.value = value;
            entry.failed = nil;
            entry.failureSummary = nil;
        }
        id delivered = summary ? entry.summary : entry.value;
        NSArray<CSTimeDelivery> *listeners = entry.listeners;
        entry.listeners = nil;
        for (CSTimeDelivery listener in listeners) listener(delivered);
    };
    if (summary) {
        [worker scanSummary:finish];
    } else {
        BOOL preview = [kind isEqual:@"preview"];
        [worker memoryDays:worker.timeline.anniversaries.objectEnumerator items:[NSMutableArray array] preview:preview
                    finish:^(NSArray *items) { finish(preview && items ? items.firstObject[@"body"] ?: @"" : items); }];
    }
}

- (void)readPreview:(void (^)(NSString *))completion {
    if (!self.current || !_config[@"conversation"] || !CSTimeMachineShows(_config,@"memory") || !CSTimeMachineShows(_config,@"previewText")) return;
    // A prior explicit visit can supply the preview. Never start a full read for a card.
    CSTimeResult *full = [self resultFor:@"memories"];
    if (full.listeners || CSTimeFresh(full.updated,CSTimeHistoryTTL)) {
        [self load:@"memories" completion:^(NSArray *items) { completion(items ? items.firstObject[@"body"] ?: @"" : nil); }];
        return;
    }
    [self load:@"preview" completion:completion];
}

// Native calls are main-thread only. Yield between pages and keep no message wrappers after a page.
- (void)read:(CSMessageStatisticsNativeReader *)reader budget:(NSUInteger)budget bodies:(BOOL)bodies
      accept:(CSTimeAccept)accept finish:(void (^)(BOOL))finish {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (!self.current) return;
        if (!bodies && ++self->_summaryPages > 512) { finish(NO); return; }
        NSDictionary *text = nil;
        NSArray *page = bodies ? [reader readNextPageWithTextBodies:&text error:nil] : [reader readNextPageWithError:nil];
        if (!self.current) return;
        if (!page) { finish(NO); return; }
        for (CSMessageStatisticsRecord *record in page) {
            if (CSTimeHidden(self->_privacy, record.senderID)) continue;
            if (accept(record, text[@(record.localID)])) { finish(YES); return; }
        }
        if (reader.finished || budget <= 1) { finish(reader.finished); return; }
        [self read:reader budget:budget-1 bodies:bodies accept:accept finish:finish];
    });
}
- (void)readSummary:(void (^)(NSDictionary *))completion {
    __weak typeof(self) weakSelf = self;
    [self load:@"summary" completion:^(NSDictionary *summary) {
        CSTimeMachineSession *receiver = weakSelf;
        if (!receiver.current) return;
        receiver->_first = summary[@"first"];
        completion(summary);
    }];
}
- (void)scanSummary:(void (^)(NSDictionary *))completion {
    NSMutableDictionary *summary = [@{@"asOf":_now} mutableCopy];
    void (^finish)(void) = ^{
        if (!self.current) return;
        completion(summary.copy);
    };
    void (^recent)(BOOL) = ^(BOOL success) {
        if (!success) { summary[@"unavailable"] = @YES; finish(); return; }
        if (self->_first) summary[@"first"] = self->_first;
        if (!CSTimeMachineShows(self.config, @"month") && !CSTimeMachineShows(self.config, @"streak")) {
            finish();
            return;
        }
        [self recentFrom:self.timeline.monthStart until:(int64_t)self->_now.timeIntervalSince1970+1
                  result:summary done:finish];
    };
    if (!CSTimeMachineShows(_config, @"first") && (_config[@"start"] || !CSTimeMachineShows(_config, @"days"))) {
        recent(YES);
        return;
    }
    // GetMsgByCreateTime is ascending. Stop after the very first visible ordinary message.
    [self read:[self readerFrom:1 to:(int64_t)_now.timeIntervalSince1970+1] budget:32 bodies:NO
         accept:^BOOL(CSMessageStatisticsRecord *r, NSString *text) {
             self->_first = [NSDate dateWithTimeIntervalSince1970:r.timestamp];
             return YES;
         } finish:recent];
}
- (void)recentFrom:(NSDate *)start until:(int64_t)end result:(NSMutableDictionary *)summary done:(void (^)(void))finish {
    CSMessageStatisticsNativeReader *reader = [self readerFrom:(int64_t)start.timeIntervalSince1970 to:end];
    [self read:reader budget:512 bodies:NO accept:^BOOL(CSMessageStatisticsRecord *record, NSString *text) {
        [self.timeline addRecord:record];
        return NO;
    } finish:^(BOOL success) {
        if (!success) { summary[@"unavailable"] = @YES; finish(); return; }
        summary[@"month"] = @(self.timeline.monthCount);
        if (CSTimeMachineShows(self.config, @"streak") && [self.timeline needsEarlierDaysThan:start] &&
            (!self->_first || [self->_first compare:start] == NSOrderedAscending)) {
            NSDate *previous = [self.timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:-28 toDate:start options:0];
            [self recentFrom:previous until:(int64_t)start.timeIntervalSince1970 result:summary done:finish];
            return;
        }
        summary[@"streak"] = @(self.timeline.streak);
        summary[@"streakThroughYesterday"] = @(self.timeline.streakThroughYesterday);
        finish();
    }];
}
- (void)readMemories:(void (^)(NSArray<NSDictionary *> *))completion {
    if (!self.current || !_config[@"conversation"] || !CSTimeMachineShows(_config, @"memory")) return;
    [self load:@"memories" completion:completion];
}
- (void)memoryDays:(NSEnumerator *)days items:(NSMutableArray *)items preview:(BOOL)preview finish:(void (^)(NSArray *))finish {
    NSDate *day = days.nextObject;
    if (!day) { finish(items.copy); return; }
    NSDate *end = [_timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:day options:0];
    if (_first && [_first compare:end] != NSOrderedAscending) { finish(items.copy); return; }
    CSMessageStatisticsNativeReader *reader = [self readerFrom:(int64_t)day.timeIntervalSince1970 to:(int64_t)end.timeIntervalSince1970];
    NSUInteger initial = items.count;
    NSMutableSet *seen = [NSMutableSet new];
    [self read:reader budget:16 bodies:YES accept:^BOOL(CSMessageStatisticsRecord *record, NSString *text) {
        if (record.category != CSMessageStatisticsCategoryText || !text.length) return NO;
        NSString *body = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!body.length || (record.serverID && [seen containsObject:@(record.serverID)])) return NO;
        if (record.serverID) [seen addObject:@(record.serverID)];
        if (body.length > 500) body = [[body substringWithRange:[body rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,500)]] stringByAppendingString:@"…"];
        if (preview) {
            [items addObject:@{@"body":body}];
            return YES;
        }
        NSString *sender = [record.senderID isEqual:self.config[@"account"]] ? @"我" :
            ([reader displayNameForUserID:record.senderID prefersRemark:YES] ?: @"对方");
        [items addObject:@{@"body":body, @"date":[NSDate dateWithTimeIntervalSince1970:record.timestamp], @"sender":sender,
                           @"localID":@(record.localID), @"serverID":@(record.serverID), @"senderID":record.senderID ?: @""}];
        return items.count-initial == 3;
    } finish:^(BOOL success) {
        if (!self.current) return;
        if (preview && items.count) finish(items.copy);
        else if (success) [self memoryDays:days items:items preview:preview finish:finish];
        else finish(items.count ? items.copy : nil);
    }];
}
@end
