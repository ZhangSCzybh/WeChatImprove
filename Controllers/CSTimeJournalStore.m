#import "CSTimeJournalInternal.h"
#import "CSBackupMutation.h"
#import "CSCalendarProfile.h"
#import "CSCalendarImageStore.h"

NSNotificationName const CSTimeJournalDidChangeNotification=@"CSTimeJournalDidChangeNotification";
static NSUInteger JournalRevision;
NSUInteger CSTimeJournalRevision(void) { return JournalRevision; }

NSString *CSTimeJournalTitle(NSString *kind) {
    return @{@"saved":@"珍藏回忆",@"wish":@"愿望清单",@"after":@"后来呢",@"capsule":@"时间胶囊"}[kind];
}

static BOOL Hidden(CSCloseFriendSnapshot *privacy,NSString *user) {
    return [privacy hidesUserName:user surface:CSCloseFriendSurfaceSession] ||
           [privacy hidesUserName:user surface:CSCloseFriendSurfaceMessageStatistics];
}

BOOL CSTimeJournalVisible(NSString *account, NSUInteger epoch, NSString *chat, NSDictionary *source) {
    if (!NSThread.isMainThread || !CSTimeMachineActive() || !CSBackupIsReady() || CSBackupAccountIsSuspended() ||
        epoch!=CSBackupAccountEpoch() || ![account isEqual:CSGroupCurrentAccountID()] || !CSTimeJournalKey(account)) return NO;
    CSCloseFriendSnapshot *privacy=CSCloseFriendCurrentSnapshot();
    return [privacy.accountID isEqual:account] && !privacy.blocked && (!chat || (CSCalendarMemoValidSourceText(chat) && !Hidden(privacy,chat))) &&
        (!source || (CSTimeJournalSourceValid(source,account,chat) && !Hidden(privacy,source[@"senderID"])));
}

static NSDictionary *State(NSString *account) {
    NSString *key=CSTimeJournalKey(account);
    if (!key) return nil;
    id value=[NSUserDefaults.standardUserDefaults objectForKey:key] ?: @{};
    return CSTimeJournalValid(value,account) ? value : nil;
}

NSArray *CSTimeJournalRecords(NSString *account,NSString *chat,NSString *kind) {
    if (!CSTimeJournalVisible(account,CSBackupAccountEpoch(),chat,nil)) return @[];
    NSDictionary *state=State(account);
    if (!state) return nil;
    NSMutableArray *records=[NSMutableArray array];
    CSCloseFriendSnapshot *privacy=CSCloseFriendCurrentSnapshot();
    for (NSString *name in (chat ? @[chat] : state.allKeys)) {
        if (Hidden(privacy,name)) continue;
        for (NSDictionary *entry in state[name]) {
            if (entry[@"source"] && Hidden(privacy,entry[@"source"][@"senderID"])) continue;
            if (!kind || CSTimeJournalMatches(entry,kind)) [records addObject:@{@"chat":name,@"entry":entry}];
        }
    }
    NSString *today=CSCalendarMemoDateKey(NSDate.date);
    [records sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        NSDictionary *x=a[@"entry"],*y=b[@"entry"];
        if ([kind isEqual:@"capsule"]) {
            BOOL due=CSTimeJournalDue(x,today);
            if (due!=CSTimeJournalDue(y,today)) return due ? NSOrderedAscending : NSOrderedDescending;
            if (!!x[@"opened"]!=!!y[@"opened"]) return x[@"opened"] ? NSOrderedDescending : NSOrderedAscending;
            if (!x[@"opened"]) return [x[@"unlock"] compare:y[@"unlock"]];
        }
        return [(y[@"noteDate"] ?: y[@"date"]) compare:(x[@"noteDate"] ?: x[@"date"])];
    }];
    return records.copy;
}

// A saved label may contain personal text. Drop the projection on backgrounding.
static NSCache *SavedSourcesCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        cache=[NSCache new];
        cache.countLimit=8;
        cache.totalCostLimit=4096;
        for (NSString *name in @[UIApplicationDidEnterBackgroundNotification,UIApplicationDidReceiveMemoryWarningNotification,
                                 @"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,CSTimeJournalDidChangeNotification,
                                 @"CSPreferencesDidRestoreNotification",@"CSTimeHistoryCacheCleared"]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note){ [cache removeAllObjects]; }];
        }
    });
    return cache;
}

NSArray<NSDictionary *> *CSTimeJournalSavedSources(NSString *chat,NSDate *start,NSDate *end) {
    if (!NSThread.isMainThread || !chat.length || !start || (end && [end compare:start]!=NSOrderedDescending)) return @[];
    NSString *account=CSGroupCurrentAccountID();
    NSUInteger epoch=CSBackupAccountEpoch();
    if (!CSTimeJournalVisible(account,epoch,chat,nil)) return @[];
    CSCloseFriendSnapshot *privacy=CSCloseFriendCurrentSnapshot();
    NSArray *key=@[account,@(epoch),chat,@(privacy.revision),@(CSTimeJournalRevision())];
    NSArray *sources=[SavedSourcesCache() objectForKey:key];
    if (!sources) {
        NSMutableArray *items=[NSMutableArray array];
        NSMutableSet *servers=[NSMutableSet set], *locals=[NSMutableSet set];
        NSDictionary *kinds=@{@1:@"[文字消息]",@3:@"[图片]",@34:@"[语音]",@43:@"[视频]",@47:@"[表情]"};
        for (NSDictionary *record in CSTimeJournalRecords(account,chat,@"saved")) {
            NSDictionary *entry=record[@"entry"], *source=entry[@"source"];
            if (!source) continue;
            NSNumber *server=[source[@"serverID"] unsignedLongLongValue] ? source[@"serverID"] : nil;
            NSArray *local=[source[@"localID"] unsignedIntValue] ? @[source[@"localID"],source[@"sent"],source[@"senderID"]] : nil;
            if ((server && [servers containsObject:server]) || (local && [locals containsObject:local])) continue;
            if (server) [servers addObject:server];
            if (local) [locals addObject:local];
            NSMutableDictionary *item=CSTimeJournalOriginal(source).mutableCopy;
            item[@"body"]=kinds[source[@"messageType"]];
            item[@"text"]=@([source[@"messageType"] isEqual:@1]);
            NSString *title=[entry[@"text"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (title.length>80) title=[title substringWithRange:[title rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,80)]];
            item[@"title"]=title.length ? title : item[@"body"];
            [items addObject:item.copy];
        }
        sources=items.copy;
        [SavedSourcesCache() setObject:sources forKey:key cost:MAX(1,sources.count)];
    }
    NSMutableArray *visible=[NSMutableArray array];
    for (NSDictionary *item in sources) {
        NSDate *sent=item[@"date"];
        if ([sent compare:start]==NSOrderedAscending || (end && [sent compare:end]!=NSOrderedAscending)) continue;
        if (!Hidden(privacy,item[@"senderID"])) [visible addObject:item];
    }
    return epoch==CSBackupAccountEpoch() && privacy.revision==CSCloseFriendCurrentSnapshot().revision &&
        CSTimeJournalVisible(account,epoch,chat,nil) ? visible.copy : @[];
}

// Counts are for the local card. Keep them independent of message-history reads.
static NSCache *SummaryCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once,^{ cache=[NSCache new]; cache.countLimit=32; });
    return cache;
}
NSDictionary *CSTimeJournalCounts(NSString *chat) {
    NSString *account=CSGroupCurrentAccountID();
    NSUInteger epoch=CSBackupAccountEpoch();
    NSString *day=CSCalendarMemoDateKey(NSDate.date);
    if (!CSTimeJournalVisible(account,epoch,chat,nil)) return CSTimeJournalSummary(@[],day,0);
    NSArray *key=@[account,@(epoch),chat ?: @"",@(CSCloseFriendCurrentSnapshot().revision),day,@(CSTimeJournalRevision())];
    NSDictionary *cached=[SummaryCache() objectForKey:key];
    if (cached) return cached;
    NSArray *records=CSTimeJournalRecords(account,chat,nil);
    NSDictionary *summary=CSTimeJournalSummary([records valueForKey:@"entry"],day,0);
    if (records) [SummaryCache() setObject:summary forKey:key];
    return summary;
}
NSDictionary *CSTimeJournalYear(NSString *chat,NSInteger year) {
    NSArray *records=chat.length ? CSTimeJournalRecords(CSGroupCurrentAccountID(),chat,nil) : @[];
    return CSTimeJournalSummary([records valueForKey:@"entry"],CSCalendarMemoDateKey(NSDate.date),year);
}

// Optimistic compare-and-replace prevents a stale detail editor from resurrecting
// an entry removed on another page or overwriting newer updates.
NSString *CSTimeJournalSave(NSString *account, NSUInteger epoch, NSString *chat, NSDictionary *old, NSDictionary *entry) {
    if (!chat.length || !CSTimeJournalVisible(account,epoch,chat,(old ?: entry)[@"source"])) return @"当前账号或会话不可用。";
    NSMutableDictionary *state=State(account).mutableCopy;
    if (!state) return @"当前记录无法读取，已保留原有数据。";
    NSMutableArray *records=[state[chat] mutableCopy] ?: [NSMutableArray array];
    if (old) {
        NSUInteger index=[records indexOfObject:old];
        if (index==NSNotFound) return @"这条记录已经改变，请返回列表重新打开。";
        if (entry) {
            if (![old[@"id"] isEqual:entry[@"id"]] || ![old[@"kind"] isEqual:entry[@"kind"]] ||
                ![(old[@"source"] ?: @{}) isEqual:(entry[@"source"] ?: @{})]) return @"记录来源已变化。";
            if ([old[@"kind"] isEqual:@"capsule"]) {
                NSString *today=CSCalendarMemoDateKey(NSDate.date);
                NSMutableDictionary *opened=old.mutableCopy; opened[@"opened"]=today;
                if (!CSTimeJournalDue(old,today) || ![entry isEqual:opened]) return @"请在开启日当天或之后拆信。";
            }
            if ([old isEqual:entry]) return nil;
            records[index]=entry;
        } else [records removeObjectAtIndex:index];
    } else {
        if (!entry || entry[@"opened"]) return @"这条记录无法保存。";
        if ([entry[@"kind"] isEqual:@"capsule"] && [entry[@"unlock"] compare:CSCalendarMemoDateKey(NSDate.date)]!=NSOrderedDescending)
            return @"请选择今天以后的开启日期。";
        [records insertObject:entry atIndex:0];
    }
    state[chat]=records.count ? records.copy : nil;
    if (!CSTimeJournalValid(state,account)) return @"请检查内容和日期。每段文字最多 4096 字，每个账号最多保存 4096 条记录，文字合计不超过 2 MiB。";
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    NSString *key=CSTimeJournalKey(account);
    CSBackupResourceMutationScope();
    BOOL committed=CSBackupPerformAtAccountEpoch(epoch,^{
        if (state.count) [defaults setObject:state forKey:key];
        else [defaults removeObjectForKey:key];
    });
    if (!committed || ![([defaults dictionaryForKey:key] ?: @{}) isEqual:state]) return @"保存未完成，请重新打开时光机。";
    JournalRevision++;
    [SummaryCache() removeAllObjects];
    NSString *photo=old[@"photo"];
    if (photo.length && ![photo isEqual:entry[@"photo"]]) {
        CSCalendarProfile *profile=[[CSCalendarProfile alloc] initWithDefaults:defaults account:account tab:CSCalendarDefaultTab];
        if (![profile referencesImage:photo]) [CSCalendarImageStore removeImageAtPath:photo error:NULL];
    }
    [NSNotificationCenter.defaultCenter postNotificationName:CSTimeJournalDidChangeNotification object:nil];
    return nil;
}
