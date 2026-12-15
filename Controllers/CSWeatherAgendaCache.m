#import "CSWeatherAgendaCache.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarMemoStore.h"
#import "CSWeatherAccess.h"
#import "CSWeatherAgenda.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"
#import <EventKit/EventKit.h>

NSNotificationName const CSWeatherAgendaCacheChanged=@"CSWeatherAgendaCacheChanged";

@interface CSWeatherAgendaCache ()
@property(nonatomic,copy) NSArray *scope, *items;
@property(nonatomic,copy,readwrite) NSString *empty;
@property(nonatomic) NSInteger source;
@property(nonatomic) BOOL loading,dirty;
@property(nonatomic,strong) NSDate *nextCheck;
@end

@implementation CSWeatherAgendaCache
// At most three entries. No event notes, message bodies or memo provenance are stored.
static NSMutableDictionary<NSNumber *,CSWeatherAgendaCache *> *agendas;

static NSArray *AgendaScope(NSInteger source) {
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) return nil;
    NSUInteger epoch=CSBackupAccountEpoch();
    NSString *account=CSGroupCurrentAccountID();
    if (!account.length || epoch!=CSBackupAccountEpoch()) return nil;
    return @[account,@(epoch),CSCalendarMemoDateKey(NSDate.date),NSTimeZone.localTimeZone.name,
             @(source!=0 && CSWeatherAccess.canReadEvents)];
}

+ (instancetype)agendaForAccount:(NSString *)account source:(NSInteger)source {
    NSArray *scope=AgendaScope(source);
    if (!scope || (account.length && ![account isEqual:scope.firstObject])) return nil;
    if (!agendas) agendas=[NSMutableDictionary dictionary];
    CSWeatherAgendaCache *entry=agendas[@(source)];
    if (![entry.scope isEqual:scope]) {
        entry=[self new];
        entry.source=source;
        entry.scope=scope;
        agendas[@(source)]=entry;
        // Keep observing while the weather card is offscreen, including during a group switch.
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSString *name in @[@"CSBackupAccountChanged", NSCalendarDayChangedNotification,
                                  NSSystemTimeZoneDidChangeNotification, UIApplicationSignificantTimeChangeNotification])
            [center addObserver:entry selector:@selector(invalidate:) name:name object:nil];
        if (source!=1) [center addObserver:entry selector:@selector(invalidate:) name:CSCalendarMemosDidChangeNotification object:nil];
        if (source!=0) [center addObserver:entry selector:@selector(invalidate:) name:EKEventStoreChangedNotification object:nil];
    }
    if (!entry.loading && (entry.dirty || entry.nextCheck.timeIntervalSinceNow<=0)) [entry load];
    return entry;
}

- (NSArray *)itemsWithLimit:(NSUInteger)limit {
    if (self.items.count>limit) return [self.items subarrayWithRange:NSMakeRange(0,limit)];
    return self.items;
}

- (void)invalidate:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self invalidate:note]; });
        return;
    }
    if (agendas[@(self.source)]!=self) return;
    if (note && [self.scope isEqual:AgendaScope(self.source)]) {
        // UIKit may replay time and account notifications on resume. The actual
        // owner, day, zone and permission form the boundary, not the notification.
        if (![note.name isEqual:CSCalendarMemosDidChangeNotification] &&
            ![note.name isEqual:EKEventStoreChangedNotification]) return;
        // Inactive cards defer the query until visible again. Keep the last
        // permitted rows throughout a same-owner update, including EventKit sync.
        if (self.dirty) return;
        self.dirty=YES;
        if (!self.loading)
            [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherAgendaCacheChanged object:self];
        return;
    }
    [agendas removeObjectForKey:@(self.source)];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    self.items=nil;
    self.empty=nil;
    [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherAgendaCacheChanged object:self];
}

- (void)load {
    self.dirty=NO;
    NSInteger source=self.source;
    BOOL readEvents=[self.scope.lastObject boolValue];
    NSDate *now=NSDate.date;
    if (source==1 && !readEvents) {
        self.items=@[];
        self.empty=@"未获得日历读取权限";
        self.nextCheck=NSDate.distantFuture;
        return;
    }
    self.loading=YES;
    CSCalendarMemoStore *store=source==1 ? nil : CSCalendarMemoStore.currentStore;
    NSArray *memos=[store memosForDate:nil] ?: @[];
    BOOL retryStore=source!=1 && !store;
    // Query once up to the largest supported detail count. Each card applies its own two limits.
    NSUInteger limit=CSWeatherDetailCountOptions().lastObject.unsignedIntegerValue;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        @autoreleasepool {
            NSArray *events=readEvents ? [CSWeatherAccess eventsFrom:now days:360 details:NO] : @[];
            NSDate *next=readEvents ? [now dateByAddingTimeInterval:900] : NSDate.distantFuture;
            if (retryStore) next=[now dateByAddingTimeInterval:60];
            for (NSDictionary *event in events) next=[next earlierDate:event[@"end"]];
            NSArray *items=source==1 ? CSWeatherEventItems(events,now,limit) :
                source==2 ? CSWeatherCombinedItems(memos,events,now,limit) : CSWeatherMemoItems(memos,now,limit);
            dispatch_async(dispatch_get_main_queue(), ^{
                if (agendas[@(source)]!=self) return;
                if (![self.scope isEqual:AgendaScope(source)]) { [self invalidate:nil]; return; }
                self.loading=NO;
                if (self.dirty) {
                    // An edit raced the query. Do not publish the superseded result.
                    [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherAgendaCacheChanged object:self];
                    return;
                }
                self.nextCheck=next;
                NSString *empty=retryStore && !items.count ? @"备忘录暂不可用" : nil;
                if ([self.items isEqual:items] && (self.empty==empty || [self.empty isEqual:empty])) return;
                self.items=items;
                self.empty=empty;
                [NSNotificationCenter.defaultCenter postNotificationName:CSWeatherAgendaCacheChanged object:self];
            });
        }
    });
}
@end
