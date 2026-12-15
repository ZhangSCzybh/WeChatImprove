#import "CSTimeBook.h"
#import "CSCalendarProfile.h"
#import "CSBackupMutation.h"
#import "CSImageReference.h"

// Read-through migration. A legacy profile stays in its original tab. The
// default active binding wins over other active tabs, then archived photos.
NSDictionary *CSTimeBooks(NSUserDefaults *d,NSString *account) {
    NSString *key=CSTimeBookKey(account);
    if (!key) return @{};
    NSDictionary *saved=[d dictionaryForKey:key];
    if (saved && !CSTimeBookValid(saved,account)) return @{};
    NSMutableDictionary *book=saved.mutableCopy ?: [NSMutableDictionary dictionary];
    NSDictionary *profiles=[d dictionaryForKey:CSCalendarProfileKey(account)];
    NSMutableArray *tabs=[profiles.allKeys mutableCopy];
    [tabs removeObject:CSCalendarDefaultTab];
    [tabs sortUsingSelector:@selector(compare:)];
    [tabs insertObject:CSCalendarDefaultTab atIndex:0];
    for (NSUInteger pass=0;pass<2;pass++) for (NSString *tab in tabs) {
        NSDictionary *profile=profiles[tab];
        if (![profile isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *album=profile[CSCalendarAlbumKey],*config=profile[CSTimeMachineConfigKey];
        if (pass && ![album isKindOfClass:NSDictionary.class]) continue;
        if (!pass && (!CSTimeMachineConfigValid(config) || ![config[@"account"] isEqual:account] || !config[@"conversation"])) continue;
        for (NSString *chat in (pass ? album.allKeys : @[config[@"conversation"]])) {
            if (book[chat] || !CSCalendarMemoValidSourceText(chat)) continue;
            NSDictionary *entry=pass ? album[chat] : profile;
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSMutableDictionary *c=pass ? [@{@"account":account,@"conversation":chat} mutableCopy] : config.mutableCopy;
            if (pass) for (NSString *field in @[@"caption",@"start"]) c[field]=entry[field];
            [c removeObjectForKey:@"previewText"];
            NSMutableDictionary *record=[@{@"config":c} mutableCopy];
            record[@"photo"]=entry[CSCalendarPhotoKey];
            if (CSTimeBookValid(@{chat:record},account)) book[chat]=record;
        }
    }
    return book.copy;
}
NSDictionary *CSTimeEntry(NSUserDefaults *d,NSString *account,NSString *chat) {
    if (!CSTimeBookKey(account) || !CSCalendarMemoValidSourceText(chat)) return nil;
    return CSTimeBooks(d,account)[chat] ?: @{@"config":@{@"account":account,@"conversation":chat}};
}
static BOOL SameValue(id a,id b) {return a==b || [a isEqual:b];}
static BOOL SamePhoto(NSString *a,NSString *b) {
    if (SameValue(a,b)) return YES;
    NSURL *root=CSImageResourceRoot();
    return [CSImageReferenceName(a,CSCalendarImagePathKey,nil,root) isEqual:CSImageReferenceName(b,CSCalendarImagePathKey,nil,root)];
}
BOOL CSTimeSaveEntry(NSUserDefaults *d, NSDictionary *entry) {
    NSDictionary *config=entry[@"config"];
    if (!CSTimeMachineConfigValid(config)) return NO;
    NSString *owner=config[@"account"],*chat=config[@"conversation"],*key=CSTimeBookKey(owner);
    if (!chat || !key || !CSTimeBookValid(@{chat:entry},owner)) return NO;
    id stored=[d objectForKey:key];
    if (stored && !CSTimeBookValid(stored,owner)) return NO;
    NSMutableDictionary *book=[CSTimeBooks(d,owner) mutableCopy];
    NSDictionary *old=book[chat];
    book[chat]=entry;
    if (!CSTimeBookValid(book,owner)) return NO;
    CSBackupResourceMutationScope();
    [d setObject:book forKey:key];
    // Propagate the edited values only to groups which shared the previous
    // value. Deliberate per-group covers, text and display switches survive.
    NSString *pkey=CSCalendarProfileKey(owner);
    NSMutableDictionary *profiles=[[d dictionaryForKey:pkey] mutableCopy];
    BOOL changed=NO;
    for (NSString *tab in profiles.allKeys) {
        if (![profiles[tab] isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *profile=[profiles[tab] mutableCopy];
        NSDictionary *bound=profile[CSTimeMachineConfigKey];
        BOOL active=CSTimeMachineConfigValid(bound) && [bound[@"account"] isEqual:owner] && [bound[@"conversation"] isEqual:chat];
        NSMutableDictionary *album=[profile[CSCalendarAlbumKey] isKindOfClass:NSDictionary.class] ? [profile[CSCalendarAlbumKey] mutableCopy] : nil;
        if (!active && ![album[chat] isKindOfClass:NSDictionary.class]) continue;
        NSMutableDictionary *target=active ? bound.mutableCopy : [album[chat] mutableCopy];
        for (NSString *field in @[@"start",@"caption"]) {
            if (SameValue(target[field],old[@"config"][field])) target[field]=config[field];
        }
        if (active && SameValue(target[@"style"],old[@"config"][@"style"])) target[@"style"]=config[@"style"];
        NSMutableDictionary *photo=active ? profile : target;
        if (SamePhoto(photo[CSCalendarPhotoKey],old[@"photo"])) photo[CSCalendarPhotoKey]=entry[@"photo"];
        if (active) profile[CSTimeMachineConfigKey]=target;
        else {
            album[chat]=target.count ? target : nil;
            profile[CSCalendarAlbumKey]=album.count ? album : nil;
        }
        if (![profiles[tab] isEqual:profile]) {profiles[tab]=profile;changed=YES;}
    }
    if (changed) [d setObject:profiles forKey:pkey];
    return YES;
}
BOOL CSTimeBind(NSUserDefaults *d, NSDictionary *entry, NSString *tab) {
    NSDictionary *config=entry[@"config"];
    if (!tab.length || !CSTimeSaveEntry(d,entry)) return NO;
    CSBackupResourceMutationScope();
    NSString *owner=config[@"account"],*chat=config[@"conversation"];
    CSCalendarProfile *p=[[CSCalendarProfile alloc] initWithDefaults:d account:owner tab:tab];
    p.following=NO;
    NSDictionary *raw=[d dictionaryForKey:CSCalendarProfileKey(owner)][tab];
    BOOL same=[raw[CSTimeMachineConfigKey][@"conversation"] isEqual:chat];
    NSDictionary *archive=raw[CSCalendarAlbumKey][chat];
    CSCalendarSetSwitch(p,CSTimeMachineEnabledKey,YES);
    if (!same) {
        NSMutableDictionary *next=config.mutableCopy;
        [next removeObjectForKey:@"previewText"];
        [p setObject:next forKey:CSTimeMachineConfigKey];
        // Changing conversations may have loaded an old local album.
        if (!archive) {
            [p setObject:next forKey:CSTimeMachineConfigKey];
            [p setObject:entry[@"photo"] forKey:CSCalendarPhotoKey];
        }
    }
    return [[p dictionaryForKey:CSTimeMachineConfigKey][@"conversation"] isEqual:chat] && [p boolForKey:CSTimeMachineEnabledKey];
}
NSArray<NSDictionary *> *CSTimeMilestones(NSDate *start,NSDate *today,NSDictionary *entry) {
    if (!start || !today) return @[];
    NSCalendar *cal=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone=NSTimeZone.localTimeZone;
    start=[cal startOfDayForDate:start];today=[cal startOfDayForDate:today];
    NSMutableSet *days=[NSMutableSet setWithArray:@[@100,@365,@520,@1000,@1314,@2000,@3000,@5000,@10000]];
    [days addObjectsFromArray:entry[@"milestones"] ?: @[]];
    NSMutableArray *rows=[NSMutableArray array];
    void (^add)(NSDate *,NSString *)=^(NSDate *date,NSString *title){
        NSInteger delta=[cal components:NSCalendarUnitDay fromDate:today toDate:date options:0].day;
        [rows addObject:@{@"date":date,@"title":title,@"delta":@(delta)}];
    };
    for (NSNumber *n in days) add([cal dateByAddingUnit:NSCalendarUnitDay value:n.integerValue toDate:start options:0],
        [NSString stringWithFormat:@"第 %@ 天",n]);
    NSInteger years=MAX(1,[cal components:NSCalendarUnitYear fromDate:start toDate:today options:0].year);
    for(NSInteger n=years;n<=years+1;n++) add([cal dateByAddingUnit:NSCalendarUnitYear value:n toDate:start options:0],
        [NSString stringWithFormat:@"相伴 %ld 周年",(long)n]);
    [rows sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult order=[a[@"date"] compare:b[@"date"]];
        return order ?: [a[@"title"] compare:b[@"title"]];
    }];
    return rows;
}
