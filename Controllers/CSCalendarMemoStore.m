#import "CSCalendarMemoStore.h"
#import "CSCalendarMemoSchema.h"
#import "CSGroupNativeBridge.h"
#import "CSBackupBootstrap.h"
#import "CSBackupMutation.h"

NSNotificationName const CSCalendarMemosDidChangeNotification=@"CSCalendarMemosDidChangeNotification";

static NSCalendar *MemoCalendar(void) {
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=NSTimeZone.localTimeZone;
    return calendar;
}
NSString *CSCalendarMemoDateKey(NSDate *date) {
    NSDateComponents *c=[MemoCalendar() components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:date];
    return [NSString stringWithFormat:@"%04ld-%02ld-%02ld",(long)c.year,(long)c.month,(long)c.day];
}
NSDate *CSCalendarMemoDateFromKey(NSString *key) {
    if (!CSCalendarMemoValidDay(key)) return nil;
    NSDateComponents *parts=[NSDateComponents new];
    parts.year=[key substringToIndex:4].integerValue;
    parts.month=[key substringWithRange:NSMakeRange(5,2)].integerValue;
    parts.day=[key substringFromIndex:8].integerValue;
    parts.hour=12;
    return [MemoCalendar() dateFromComponents:parts];
}

static BOOL MemoFailure(NSError **error, NSString *message) {
    if (error) *error=[NSError errorWithDomain:@"CSCalendarMemoStore" code:1 userInfo:@{NSLocalizedDescriptionKey:message}];
    return NO;
}
@interface CSCalendarMemoStore ()
@property(nonatomic,copy) NSString *owner,*key;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,strong) NSUserDefaults *defaults;
@property(nonatomic,copy) NSDictionary<NSString *,NSDictionary *> *items;
@property(nonatomic,copy) NSDictionary<NSString *,NSArray<NSDictionary *> *> *days;
@property(nonatomic,copy) NSDictionary<NSString *,NSNumber *> *markers;
@end

@implementation CSCalendarMemoStore
+ (NSUserDefaults *)storageDefaults { return NSUserDefaults.standardUserDefaults; }

+ (instancetype)currentStore {
    static CSCalendarMemoStore *store;
    if (!NSThread.isMainThread) return nil;
    if (store.isCurrent) return store;
    store=nil;
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) return nil;
    NSUInteger epoch=CSBackupAccountEpoch();
    NSString *owner=CSGroupCurrentAccountID();
    NSString *key=CSCalendarMemoOwnerKey(owner);
    if (!key.length) return nil;
    store=[[self alloc] initWithOwner:owner key:key epoch:epoch];
    return store.isCurrent ? store : nil;
}

- (instancetype)initWithOwner:(NSString *)owner key:(NSString *)key epoch:(NSUInteger)epoch {
    if ((self=[super init])) {
        _owner=[owner copy]; _key=[key copy]; _epoch=epoch;
        _defaults=[self.class storageDefaults];
        NSDictionary *state=[_defaults objectForKey:key];
        // Never silently overwrite unreadable data with an empty collection.
        if (state && !CSCalendarMemoValidState(state,owner)) return nil;
        [self updateIndex:state[@"items"] ?: @{}];
    }
    return self;
}

- (BOOL)isCurrent {
    return NSThread.isMainThread && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        self.epoch==CSBackupAccountEpoch() && [self.owner isEqual:CSGroupCurrentAccountID()];
}
- (void)updateIndex:(NSDictionary *)items {
    self.items=items;
    NSMutableDictionary *days=[NSMutableDictionary dictionary], *markers=[NSMutableDictionary dictionary];
    for (NSDictionary *item in items.allValues) {
        NSString *day=item[@"date"];
        if (!days[day]) days[day]=[NSMutableArray array];
        [days[day] addObject:item];
        if (!markers[day] || ![item[@"completed"] boolValue]) markers[day]=[item[@"completed"] boolValue] ? @2 : @1;
    }
    self.days=days;
    self.markers=markers;
}
- (NSUInteger)count { return self.isCurrent ? self.items.count : 0; }
- (NSInteger)markerForDate:(NSString *)dateKey {
    return self.isCurrent ? self.markers[dateKey].integerValue : 0;
}
- (NSArray<NSDictionary *> *)memosForDate:(NSString *)dateKey {
    if (!self.isCurrent) return @[];
    NSArray *list=dateKey ? self.days[dateKey] : self.items.allValues;
    return [list sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult byDay=[a[@"date"] compare:b[@"date"]];
        if (byDay!=NSOrderedSame) return byDay;
        NSComparisonResult byCompletion=[a[@"completed"] compare:b[@"completed"]];
        if (byCompletion!=NSOrderedSame) return byCompletion;
        NSComparisonResult byTime=[(a[@"time"] ?: @"") compare:(b[@"time"] ?: @"")];
        if (byTime!=NSOrderedSame) return byTime;
        return [a[@"createdAt"] compare:b[@"createdAt"]];
    }] ?: @[];
}

- (BOOL)commitItem:(NSDictionary *)item identifier:(NSString *)identifier error:(NSError **)error {
    if (!self.isCurrent) return MemoFailure(error,@"微信账号已变更，请重新打开备忘录。");
    NSMutableDictionary *updated=[self.items mutableCopy];
    if (item) updated[identifier]=[item copy];
    else [updated removeObjectForKey:identifier];
    NSDictionary *state=@{@"account":self.owner,@"items":updated};
    if (!CSCalendarMemoValidState(state,self.owner)) return MemoFailure(error,@"备忘录内容或数量超出限制，请缩短内容后重试。");
    __block BOOL saved=NO;
    CSBackupPerformAtAccountEpoch(self.epoch, ^{
        if (!self.isCurrent) return;
        CSBackupResourceMutationScope();
        if (updated.count) [self.defaults setObject:state forKey:self.key];
        else [self.defaults removeObjectForKey:self.key];
        [self updateIndex:updated];
        saved=YES;
    });
    if (!saved) return MemoFailure(error,@"微信账号已变更，请重新打开备忘录。");
    [NSNotificationCenter.defaultCenter postNotificationName:CSCalendarMemosDidChangeNotification object:self];
    return YES;
}
- (BOOL)saveMemoID:(NSString *)identifier date:(NSString *)dateKey content:(NSString *)content error:(NSError **)error {
    NSString *time=identifier ? self.items[identifier][@"time"] : nil;
    return [self saveMemoID:identifier date:dateKey content:content time:time source:nil error:error];
}
- (NSDictionary *)memoForSource:(NSDictionary *)source {
    if (!self.isCurrent || !source[@"sourceID"] || !source[@"sourceSession"]) return nil;
    NSDictionary *latest=nil;
    for (NSDictionary *item in self.items.allValues) {
        if ([source[@"sourceID"] isEqual:item[@"sourceID"]] && [source[@"sourceSession"] isEqual:item[@"sourceSession"]] &&
            (!latest || [item[@"updatedAt"] compare:latest[@"updatedAt"]]==NSOrderedDescending)) latest=item;
    }
    return latest;
}
- (BOOL)saveMemoID:(NSString *)identifier date:(NSString *)dateKey content:(NSString *)content
              time:(NSString *)time source:(NSDictionary *)source error:(NSError **)error {
    if (time && !CSCalendarMemoValidClock(time)) return MemoFailure(error,@"请选择有效的时间。");
    if (!CSCalendarMemoValidDay(dateKey)) return MemoFailure(error,@"请选择有效的日期。");
    NSString *text=[content stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length || text.length>4096) return MemoFailure(error,@"请填写备忘录内容，最长 4096 个字符。");
    NSNumber *now=@(NSDate.date.timeIntervalSince1970);
    NSMutableDictionary *item;
    if (identifier) {
        item=[self.items[identifier] mutableCopy];
        if (!item) return MemoFailure(error,@"这条备忘录已不存在。");
    } else {
        identifier=NSUUID.UUID.UUIDString;
        item=[@{@"id":identifier,@"createdAt":now,@"completed":@NO} mutableCopy];
        if (source) {
            for (NSString *key in @[@"sourceID",@"sourceName",@"sourceSession",@"sourceTimestamp"])
                item[key]=[source[key] copy];
        }
    }
    item[@"time"]=[time copy];
    item[@"date"]=[dateKey copy]; item[@"content"]=[text copy]; item[@"updatedAt"]=now;
    return [self commitItem:item identifier:identifier error:error];
}
- (BOOL)setCompleted:(BOOL)completed memoID:(NSString *)identifier error:(NSError **)error {
    NSMutableDictionary *item=[self.items[identifier] mutableCopy];
    if (!item) return MemoFailure(error,@"这条备忘录已不存在。");
    item[@"completed"]=@(completed);
    item[@"updatedAt"]=@(NSDate.date.timeIntervalSince1970);
    if (completed) item[@"completedAt"]=item[@"updatedAt"];
    else [item removeObjectForKey:@"completedAt"];
    return [self commitItem:item identifier:identifier error:error];
}
- (BOOL)deleteMemoID:(NSString *)identifier error:(NSError **)error {
    if (!self.items[identifier]) return MemoFailure(error,@"这条备忘录已不存在。");
    return [self commitItem:nil identifier:identifier error:error];
}
@end
