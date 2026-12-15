#import "CSTimeHistory.h"
#import "CSTimeHistoryIndex.h"
#import "CSTimeMachineSession.h"
#import "CSTimeRefreshPolicy.h"
#import "CSBackupBootstrap.h"
#import "CSCloseFriendBridge.h"
#import "CSMessageStatisticsNativeReader.h"

typedef void (^CSHistoryResult)(CSTimeHistoryIndex *,NSString *);
@interface CSHistorySubscription : NSObject
@property(nonatomic,weak) CSTimeMachineSession *session;
@property(nonatomic,copy) CSHistoryResult result;
@property(nonatomic,copy) void (^progress)(NSUInteger count);
@end
@implementation CSHistorySubscription
@end

@interface CSHistoryRead : NSObject
@property(nonatomic,strong) NSMutableArray<CSHistorySubscription *> *listeners;
@property(nonatomic,strong) CSTimeHistoryIndex *index;
@property(nonatomic,strong) CSMessageStatisticsNativeReader *reader;
@property(nonatomic,strong) CSCloseFriendSnapshot *privacy;
@property(nonatomic,strong) NSDate *finishedAt;
@property(nonatomic,copy) NSString *failure;
@property(nonatomic,copy) NSArray *key;
@property(nonatomic,copy) NSArray *heatScope;
@property(nonatomic) NSUInteger pages;
- (void)next;
@end

// Aggregates may survive a short app switch. Excerpts and search terms have
// their own smaller, foreground-only cache and never enter the aggregate store.
static NSCache<NSArray *,CSHistoryRead *> *completed;
static NSCache<NSArray *,CSHistoryRead *> *foreground;
// Cache only 28 numbers for a card. A longer detail query also covers
// this window, but must keep its own original range and 30-minute lifetime.
static NSCache<NSArray *,NSDictionary *> *heatWindows;
static NSMutableDictionary<NSArray *,CSHistoryRead *> *running;
static void ClearResults(void) {
    [completed removeAllObjects];
    [foreground removeAllObjects];
    [heatWindows removeAllObjects];
}
void CSTimeHistoryClearCache(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{CSTimeHistoryClearCache();}); return; }
    ClearResults();
    [running removeAllObjects];
    [NSNotificationCenter.defaultCenter postNotificationName:@"CSTimeHistoryCacheCleared" object:nil];
}
@implementation CSHistoryRead
+ (void)initialize {
    if (self!=CSHistoryRead.class) return;
    running=[NSMutableDictionary dictionary];
    completed=[NSCache new];
    completed.countLimit=32;
    completed.totalCostLimit=65536; // bound aggregate dictionary entries across large rooms
    foreground=[NSCache new];
    foreground.countLimit=32; // retain independent years of a side-by-side date comparison
    foreground.totalCostLimit=32768;
    heatWindows=[NSCache new];
    heatWindows.countLimit=32;
    for (NSString *name in @[@"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,
            NSCalendarDayChangedNotification,NSSystemTimeZoneDidChangeNotification,
            UIApplicationDidReceiveMemoryWarningNotification,@"CSPreferencesDidRestoreNotification",
            UIApplicationDidEnterBackgroundNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
            usingBlock:^(NSNotification *n){
                if ([n.name isEqual:UIApplicationDidReceiveMemoryWarningNotification]) ClearResults();
                else if ([n.name isEqual:UIApplicationDidEnterBackgroundNotification]) {
                    [running removeAllObjects];
                    [foreground removeAllObjects];
                    CSCloseFriendSnapshot *policy=CSCloseFriendCurrentSnapshot();
                    if (!policy || policy.blocked || policy.revealed) ClearResults();
                } else CSTimeHistoryClearCache();
            }];
    }
}
- (BOOL)active {
    if (running[_key]!=self) return NO;
    for (CSHistorySubscription *subscriber in _listeners) if (subscriber.session.current) return YES;
    [running removeObjectForKey:_key];
    return NO;
}
- (void)finishWithError:(NSString *)error {
    if (!self.active) return;
    [running removeObjectForKey:_key];
    NSArray *listeners=_listeners.copy;
    _listeners=nil;
    _index.unresolved=_reader.unresolvedRecordCount;
    _reader=nil; _privacy=nil;
    [_index finish];
    BOOL aggregate=_index.kind==CSTimeHistoryCounts;
    // Failed scans get a short cooldown, never a cached native error or partial result.
    if (error) {
        _index=nil;
        _failure=@"暂时无法读取这个会话的记录。";
    }
    _finishedAt=NSDate.date;
    NSUInteger cost=1+_index.days.count+_index.ownDays.count+_index.lateDays.count+
        _index.speakers.count+_index.openers.count;
    if (aggregate) {
        [completed setObject:self forKey:_key cost:cost];
        if (_heatScope && _index && !_index.limited) {
            NSArray *counts=[_index countsEnding:_heatScope.lastObject length:28];
            [heatWindows setObject:@{@"counts":counts,@"at":_finishedAt} forKey:_heatScope];
        }
    } else {
        cost+=_index.words.count+8*(_index.messages.count+_index.firsts.count);
        if (_index.kind==CSTimeHistoryBlind) cost+=1440;
        if (_index.kind==CSTimeHistoryReport) cost+=128+2*_index.speakers.count;
        if (cost<=foreground.totalCostLimit) {
            [foreground setObject:self forKey:_key cost:cost];
            // Do not keep search terms or excerpts alive just for expiry.
            __weak CSHistoryRead *weakResult=self;
            NSTimeInterval lifetime=(error || _index.limited) ? CSTimeRetryTTL : CSTimeHistoryTTL;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(lifetime*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
                CSHistoryRead *result=weakResult;
                if (result && [foreground objectForKey:result.key]==result) [foreground removeObjectForKey:result.key];
            });
        }
    }
    for (CSHistorySubscription *subscriber in listeners)
        if (subscriber.session.current) subscriber.result(error ? nil : _index,error);
}
- (void)next {
    // Read a bounded page on main, then work on the detached immutable records.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,10*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if (!self.active) return;
        NSError *error=nil;
        NSDictionary *bodies=nil;
        NSArray *records=self.index.kind==CSTimeHistoryCounts ? [self.reader readNextPageWithError:&error] :
            [self.reader readNextPageWithTextBodies:&bodies error:&error];
        if (!self.active) return;
        if (!records) { [self finishWithError:error.localizedDescription ?: @"暂时无法读取这个会话的记录。"]; return; }
        NSMutableArray *visible=[NSMutableArray array];
        for (CSMessageStatisticsRecord *record in records) {
            if ([self.privacy hidesUserName:record.senderID surface:CSCloseFriendSurfaceSession] ||
                [self.privacy hidesUserName:record.senderID surface:CSCloseFriendSurfaceMessageStatistics]) continue;
            [visible addObject:record];
        }
        self.pages++;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
            @autoreleasepool {
                for (CSMessageStatisticsRecord *record in visible)
                    [self.index addRecord:record body:bodies[@(record.localID)]];
            }
            dispatch_async(dispatch_get_main_queue(),^{
                if (!self.active) return;
                if (self.reader.finished || self.pages>=1024) {
                    self.index.limited=!self.reader.finished;
                    [self finishWithError:nil];
                } else {
                    if (self.pages%20==0)
                        for (CSHistorySubscription *sub in self.listeners.copy)
                            if (sub.progress && sub.session.current) sub.progress(self.index.total);
                    [self next];
                }
            });
        });
    });
}
@end

static NSArray *HistoryScope(CSTimeMachineSession *session,NSUInteger epoch,CSCloseFriendSnapshot *privacy) {
    return @[session.config[@"account"],session.config[@"conversation"],@(epoch),
        @(privacy.revision),session.timeline.calendar.timeZone.name,session.timeline.today];
}

static void Read(CSTimeMachineSession *session, NSDate *start, NSDate *end, NSTimeInterval lifetime, BOOL retry,
    CSTimeHistoryKind kind, NSString *keyword, void (^progress)(NSUInteger), CSHistoryResult completion) {
    if (!session.current || !session.config[@"conversation"] || !completion) return;
    NSDate *now=[NSDate dateWithTimeIntervalSince1970:floor(NSDate.date.timeIntervalSince1970)+1];
    BOOL live=!end || [end compare:now]!=NSOrderedAscending;
    if (live) end=now;
    if (!start || [start compare:end]!=NSOrderedAscending) {completion(nil,@"请选择今天或更早的日期。");return;}
    NSUInteger epoch=CSBackupAccountEpoch();
    CSCloseFriendSnapshot *privacy=CSCloseFriendCurrentSnapshot();
    NSCalendar *cal=session.timeline.calendar;
    if (kind!=CSTimeHistoryFirst && kind!=CSTimeHistoryMatch) keyword=nil;
    NSArray *scope=HistoryScope(session,epoch,privacy);
    NSArray *key=@[scope,start,live ? (id)@"now" : end,@(kind),keyword ?: @""];
    NSCache *cache=kind==CSTimeHistoryCounts ? completed : foreground;
    CSHistoryRead *hit=[cache objectForKey:key];
    if (hit) {
        NSTimeInterval ttl=(hit.failure || hit.index.limited) ? CSTimeRetryTTL : lifetime;
        if (CSTimeFresh(hit.finishedAt,ttl) && !(retry && (hit.failure || hit.index.limited))) {
            completion(hit.index,hit.failure);
            return;
        }
        [cache removeObjectForKey:key];
    }
    CSHistorySubscription *sub=[CSHistorySubscription new];
    sub.session=session; sub.progress=progress; sub.result=completion;
    CSHistoryRead *scan=running[key];
    if (scan) { [scan.listeners addObject:sub]; return; }
    scan=[CSHistoryRead new];
    scan.listeners=[NSMutableArray arrayWithObject:sub]; scan.privacy=privacy; scan.key=key;
    if (kind==CSTimeHistoryCounts && live &&
        [start compare:[cal dateByAddingUnit:NSCalendarUnitDay value:-27 toDate:session.timeline.today options:0]]!=NSOrderedDescending)
        scan.heatScope=scope;
    scan.index=[[CSTimeHistoryIndex alloc] initWithCalendar:cal account:session.config[@"account"]
        start:start end:end kind:kind keyword:keyword];
    scan.reader=[[CSMessageStatisticsNativeReader alloc] initWithConversationID:session.config[@"conversation"]
        accountID:session.config[@"account"] epoch:epoch startTimestamp:start.timeIntervalSince1970 endTimestamp:end.timeIntervalSince1970];
    running[key]=scan;
    [scan next];
}

void CSTimeHistoryRead(CSTimeMachineSession *session, NSDate *start, NSDate *end,
    CSTimeHistoryKind kind, NSString *keyword, void (^progress)(NSUInteger), CSHistoryResult completion) {
    Read(session,start,end,CSTimeHistoryTTL,NO,kind,keyword,progress,completion);
}
void CSTimeHistoryRetry(CSTimeMachineSession *session, NSDate *start, NSDate *end,
    CSTimeHistoryKind kind, NSString *keyword, void (^progress)(NSUInteger), CSHistoryResult completion) {
    Read(session,start,end,CSTimeHistoryTTL,YES,kind,keyword,progress,completion);
}
void CSTimeHistoryTotal(CSTimeMachineSession *session, void (^completion)(NSNumber *total)) {
    Read(session,[NSDate dateWithTimeIntervalSince1970:1],nil,CSTimeHistoryTTL,NO,CSTimeHistoryCounts,nil,nil,
        ^(CSTimeHistoryIndex *result,NSString *error){completion(result && !result.limited ? @(result.total) : nil);});
}
void CSTimeHistoryHeat28(CSTimeMachineSession *session, void (^completion)(NSArray<NSNumber *> *counts)) {
    if (!session.current || !session.config[@"conversation"] || !completion) return;
    NSArray *scope=HistoryScope(session,CSBackupAccountEpoch(),CSCloseFriendCurrentSnapshot());
    NSDictionary *window=[heatWindows objectForKey:scope];
    if (CSTimeFresh(window[@"at"],CSTimeSummaryTTL)) {
        completion(window[@"counts"]);
        return;
    }
    NSDate *today=session.timeline.today;
    NSDate *start=[session.timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:-27 toDate:today options:0];
    Read(session,start,nil,CSTimeSummaryTTL,NO,CSTimeHistoryCounts,nil,nil,^(CSTimeHistoryIndex *result,NSString *error){
        completion(result && !result.limited ? [result countsEnding:today length:28] : nil);
    });
}
