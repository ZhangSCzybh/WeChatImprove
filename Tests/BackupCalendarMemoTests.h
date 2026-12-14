#import "CSCalendarMemoSchema.h"
static void CheckCalendarMemoRestore(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSString *uid=NSUUID.UUID.UUIDString, *memoKey=CSCalendarMemoOwnerKey(account);
    NSString *other=@"other_owner", *otherKey=CSCalendarMemoOwnerKey(other);
    NSDictionary *item=@{@"id":uid,@"date":@"2028-02-29",@"content":@"private item",@"completed":@YES,
        @"createdAt":@1,@"updatedAt":@2,@"completedAt":@2};
    NSDictionary *state=@{@"account":account,@"items":@{uid:item}};
    NSDictionary *otherState=@{@"account":other,@"items":@{uid:item}};
    NSSet *modules=[NSSet setWithObject:@"calendar_memos"],*accounts=[NSSet setWithObject:account];
    NSError *error=nil;
    [standard setObject:state forKey:memoKey];
    [standard setObject:otherState forKey:otherKey];
    NSDictionary *normal=[engine save:@"safe by default" error:&error];
    Check(normal && !StandardField(normal,memoKey) && !StandardField(normal,otherKey),@"default save does not include memos");
    NSDictionary *reset=[engine resetSnapshot:&error];
    Check(reset && !StandardField(reset,memoKey),@"resetting preferences does not erase notes");
    Check(![engine save:@"stale confirmation" includingMemos:YES expectedEpoch:@(NSUIntegerMax) error:NULL],
          @"a queued backup cannot carry consent into a later login");
    NSDictionary *manual=[engine save:@"owner notes" includingMemos:YES error:&error];
    Check([StandardField(manual,memoKey)[@"value"] isEqual:state] && !StandardField(manual,otherKey),error.description ?: @"only active account exported");
    NSMutableDictionary *spoof=[manual mutableCopy],*source=[manual[@"source"] mutableCopy];
    source[@"account"]=other; spoof[@"source"]=source;
    Check(![CSBackupCodec encode:spoof error:NULL],@"reject mismatched source owner");
    NSDictionary *entry=[CSBackupRegistry entryForDomain:@"standard" key:memoKey];
    Check(![CSBackupRegistry validateValue:otherState entry:entry error:NULL],@"reject mismatched embedded owner");
    NSMutableDictionary *invalid=[item mutableCopy];invalid[@"date"]=@"2027-02-29";
    Check(![CSBackupRegistry validateValue:@{@"account":account,@"items":@{uid:invalid}} entry:entry error:NULL],@"reject malformed memo date");
    [standard removeObjectForKey:memoKey];
    NSDictionary *(^prior)(void)=engine.context;
    engine.context=^NSDictionary *{NSMutableDictionary *changed=[prior() mutableCopy]; changed[@"account"]=other;return changed;};
    NSDictionary *preview=[engine preview:manual modules:modules accounts:accounts error:&error];
    Check(![preview[@"fields"] count] && ![standard objectForKey:memoKey],@"cannot restore notes into another account");
    __block NSUInteger calls=0;
    engine.context=^NSDictionary *{
        NSMutableDictionary *changed=[prior() mutableCopy];
        if (++calls>1) { changed[@"account"]=other; changed[@"epoch"]=@2; }
        return changed;
    };
    Check(![engine save:@"switched during capture" includingMemos:YES error:NULL],@"backup opt-in expires across account boundaries");
    engine.context=prior;
    error=nil;
    preview=[engine preview:manual modules:modules accounts:[NSSet set] error:&error];
    Check(![preview[@"fields"] count],@"unselected owner is skipped");
    error=nil;
    preview=[engine preview:manual modules:modules accounts:accounts error:&error];
    Check([preview[@"fields"] count]==1 && [engine prepare:preview error:&error] && [engine applyPending:&error],
          error.description ?: @"restore a chosen memo module");
    Check([[standard objectForKey:memoKey] isEqual:state] && [[standard objectForKey:otherKey] isEqual:otherState],@"owner-only memo restore");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"confirm memo restoration");
    [standard removeObjectForKey:memoKey]; [standard removeObjectForKey:otherKey];
    for (NSString *key in @[CSCalendarTopGapKey,CSCalendarBottomGapKey,CSCalendarTodayRGBKey]) {
        NSDictionary *rule=[CSBackupRegistry entryForDomain:@"standard" key:key];
        NSNumber *max=[key isEqual:CSCalendarTodayRGBKey]?@0xffffff:@60;
        Check([CSBackupRegistry validateValue:@0 entry:rule error:NULL] && [CSBackupRegistry validateValue:max entry:rule error:NULL],@"calendar override boundaries");
        for (NSNumber *value in @[@YES,@(-1),@2.5,@(max.integerValue+1)])
            Check(![CSBackupRegistry validateValue:value entry:rule error:NULL],@"reject unsafe calendar override");
    }
}
