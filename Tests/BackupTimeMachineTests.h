#import "CSTimeBook.h"
#import "CSTimeJournalSchema.h"

static void CheckTimeMachineRestore(CSBackupEngine *engine, NSUserDefaults *defaults, NSString *owner) {
    NSError *error=nil;
    NSString *foreign=@"time_other", *chat=@"friend", *book=CSTimeBookKey(owner), *records=CSTimeJournalKey(owner);
    NSString *otherBook=CSTimeBookKey(foreign), *otherRecords=CSTimeJournalKey(foreign);
    NSString *name=@"backup_63616c656e646172010203040506070809abcdef010203040506070809abcdef.png";
    NSData *png=[[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aWZcAAAAASUVORK5CYII=" options:0];
    NSURL *imageURL=[engine.resourceRoot URLByAppendingPathComponent:name];
    Check([png writeToURL:imageURL atomically:YES],@"temporary book and record image");
    NSDictionary *config=@{@"account":owner,@"conversation":chat,@"caption":@"纪念", @"style":@"memory"};
    NSDictionary *entry=@{@"config":config,@"milestones":@[@100,@365],@"photo":name,@"greeting":@"周年",@"heatColor":@"indigo"};
    NSDictionary *record=@{@"id":NSUUID.UUID.UUIDString,@"kind":@"saved",@"date":@"2026-12-15",@"text":@"手写记录",@"photo":name};
    NSDictionary *sealed=@{@"id":NSUUID.UUID.UUIDString,@"kind":@"capsule",@"date":@"2026-12-15",
                           @"text":@"未到期",@"unlock":@"2030-01-01",@"photo":name};
    NSDictionary *content=@{chat:@[record,sealed]}, *options=@{@"enabled":@YES,@"lock":@YES,@"style":@"memory"};
    [defaults setObject:options forKey:CSTimeOptionsKey];
    [defaults setObject:@{chat:entry} forKey:book];
    [defaults setObject:content forKey:records];
    [defaults setObject:@{chat:@{@"config":@{@"account":foreign,@"conversation":chat}}} forKey:otherBook];
    [defaults setObject:content forKey:otherRecords];
    NSString *memo=CSCalendarMemoOwnerKey(owner), *uid=NSUUID.UUID.UUIDString;
    [defaults setObject:@{@"account":owner,@"items":@{uid:@{@"id":uid,@"date":@"2026-12-15",@"content":@"memo",
        @"completed":@YES,@"createdAt":@1,@"updatedAt":@2,@"completedAt":@2}}} forKey:memo];
    NSDictionary *standard=[engine save:@"safe default" error:&error];
    Check(standard && !StandardField(standard,memo) && !StandardField(standard,records) &&
        !StandardField(standard,CSTimeOptionsKey)[@"value"][@"lock"],error.description ?: @"private records and lock omitted");
    NSString *photo=StandardField(standard,book)[@"value"][chat][@"photo"];
    Check([photo hasPrefix:@"csbackup:"] && !StandardField(standard,otherBook),@"only owner's album is portable");
    NSDictionary *memoOnly=[engine save:@"selected memo" includingMemos:YES error:&error];
    Check(StandardField(memoOnly,memo) && !StandardField(memoOnly,records),@"legacy memo opt-in excludes time journal");
    Check(![engine save:@"expired" includingMemos:NO includingTimeJournal:YES expectedEpoch:@999 error:NULL],@"journal consent bound to account epoch");
    Check(![engine save:@"expired album" includingMemos:NO includingTimeJournal:NO expectedEpoch:@999 error:NULL],@"album save also bound to account epoch");
    NSDictionary *manual=[engine save:@"selected records" includingMemos:NO includingTimeJournal:YES expectedEpoch:@1 error:&error];
    Check(manual && StandardField(manual,records) && !StandardField(manual,otherRecords) && !StandardField(manual,memo),
        error.description ?: @"explicitly selected only current user's records");
    Check([StandardField(manual,records)[@"value"][chat][1][@"photo"] isEqual:photo] &&
        [manual[@"assets"] count]==[standard[@"assets"] count],@"identical images deduplicated");
    NSDictionary *all=[engine save:@"selected both" includingMemos:YES includingTimeJournal:YES expectedEpoch:@1 error:&error];
    Check(StandardField(all,memo) && StandardField(all,records),@"both private modules opt-in");
    NSMutableDictionary *spoof=[manual mutableCopy],*source=[manual[@"source"] mutableCopy];
    source[@"account"]=foreign; spoof[@"source"]=source;
    Check(![CSBackupCodec encode:spoof error:NULL],@"owner mismatch rejected");
    NSDictionary *rule=[CSBackupRegistry entryForDomain:@"standard" key:records];
    NSMutableDictionary *invalid=[record mutableCopy];invalid[@"textFromMessage"]=@"private message body";
    Check(![CSBackupRegistry validateValue:@{chat:@[invalid]} entry:rule error:NULL],@"no raw message in private records");
    Check(![CSBackupRegistry validateValue:@{@"lock":@1} entry:[CSBackupRegistry entryForDomain:@"standard" key:CSTimeOptionsKey] error:NULL],
        @"non-boolean authentication setting rejected");
    Check(![CSBackupRegistry validateValue:@{chat:entry} entry:[CSBackupRegistry entryForDomain:@"standard" key:otherBook] error:NULL],
        @"nested conversation bound to account");
    NSSet *modules=[NSSet setWithObjects:@"time_machine",@"time_journal",nil], *selected=[NSSet setWithObject:owner];
    spoof=[manual mutableCopy];
    NSMutableArray *fields=[manual[@"fields"] mutableCopy];
    NSMutableDictionary *unsafe=[StandardField(manual,records) mutableCopy];
    unsafe[@"value"]=content;
    fields[[fields indexOfObject:StandardField(manual,records)]]=unsafe;spoof[@"fields"]=fields;
    Check(![engine preview:spoof modules:modules accounts:selected error:NULL],@"local path in imported journal rejected");
    [unsafe removeObjectForKey:@"value"];unsafe[@"present"]=@NO;
    Check(![CSBackupCodec encode:spoof error:NULL],@"absent private field rejected");
    NSDictionary *preview=[engine preview:manual modules:modules accounts:[NSSet set] error:&error];
    Check(preview && !StandardField(preview,book) && !StandardField(preview,records),@"deselected account keeps records");
    NSDictionary *(^original)(void)=engine.context;
    engine.context=^NSDictionary *{NSMutableDictionary *context=[original() mutableCopy];context[@"account"]=foreign;return context;};
    preview=[engine preview:manual modules:modules accounts:selected error:&error];
    Check(preview && !StandardField(preview,book) && !StandardField(preview,records),@"other login skips time books and records");
    engine.context=original;
    [defaults removeObjectForKey:records];
    [defaults removeObjectForKey:book];
    [defaults setObject:@{@"lock":@YES, @"enabled":@NO} forKey:CSTimeOptionsKey];
    preview=[engine preview:manual modules:modules accounts:selected error:&error];
    Check([preview[@"writes"] count]==3 && [engine prepare:preview error:&error] && [engine applyPending:&error],
        error.description ?: @"restore three separately managed images");
    NSDictionary *restored=[defaults dictionaryForKey:records];
    NSArray *paths=@[[defaults dictionaryForKey:book][chat][@"photo"],restored[chat][0][@"photo"],restored[chat][1][@"photo"]];
    Check([[[defaults dictionaryForKey:book][chat] objectForKey:@"heatColor"] isEqual:@"indigo"],@"heat palette survives restore");
    Check([NSSet setWithArray:paths].count==3 && [restored[chat][1][@"text"] isEqual:sealed[@"text"]],@"restore sealed text and three image owners");
    for (NSString *path in paths) Check(CSTimeJournalPhotoValid(path) && [[NSData dataWithContentsOfURL:[engine.resourceRoot URLByAppendingPathComponent:path]] isEqual:png],@"relative restored image in managed directory");
    Check([[defaults dictionaryForKey:CSTimeOptionsKey] isEqual:options] && [[defaults dictionaryForKey:otherRecords] isEqual:content],
        @"restore retains local authentication and foreign records");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish time machine restore");
    NSDictionary *reset=[engine resetSnapshot:&error];
    Check(reset && !StandardField(reset,records),@"time journal not a reset target");
    preview=[engine preview:reset modules:modules accounts:selected error:&error];
    Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error],error.description ?: @"apply reset");
    Check(![defaults objectForKey:book] && [[defaults dictionaryForKey:CSTimeOptionsKey] isEqual:@{@"lock":@YES}] &&
        [[defaults dictionaryForKey:records] isEqual:restored],@"reset keeps private records and local lock");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish time machine reset");

    // A prepared beta06 transaction hashes neither the new keys nor their assets.
    [defaults removeObjectForKey:memo];
    NSString *target=CSWeatherCountKey;
    id previous=[defaults objectForKey:target];
    [defaults setInteger:2 forKey:target];
    NSDictionary *old=[engine capture:@"older configuration" kind:@"manual" error:&error];
    [defaults setInteger:1 forKey:target];
    preview=[engine preview:old modules:[NSSet setWithObject:@"calendar_image"] accounts:selected error:&error];
    Check(preview && [engine prepare:preview error:&error],error.description ?: @"prepare prior release");
    NSMutableDictionary *journal=[[engine.store journal:&error] mutableCopy];
    [journal removeObjectForKey:@"timeRegistryRevision"];
    NSDictionary *current=[engine capture:@"beta06" kind:@"protection" error:&error];
    NSPredicate *prior=[NSPredicate predicateWithFormat:@"key != %@ AND key != %@",CSTimeOptionsKey,book];
    journal[@"revision"]=[CSBackupCodec digest:@[[current[@"fields"] filteredArrayUsingPredicate:prior],current[@"assets"]]];
    [defaults setObject:@{chat:entry} forKey:book];
    Check([engine.store writeJournal:journal error:&error] && [engine applyPending:&error] &&
        [defaults integerForKey:target]==2 && [[defaults dictionaryForKey:book][chat] isEqual:entry],
        error.description ?: @"pending beta06 restore does not overwrite newly configured album");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish beta06 restore");
    if (previous) [defaults setObject:previous forKey:target]; else [defaults removeObjectForKey:target];
    for (NSString *key in @[CSTimeOptionsKey,book,otherBook,records,otherRecords,memo]) [defaults removeObjectForKey:key];
}
