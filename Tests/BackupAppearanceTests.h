static void CheckAppearanceAndStatisticsRoundTrip(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSString *icon=@"com.wechat.enhance.home.icon_background", *arrow=@"com.wechat.enhance.home.disclosure_arrow";
    NSString *position=@"com.wechat.enhance.friend_check.progress_position";
    NSString *prefix=@"com.wechat.enhance.message_statistics.";
    NSString *enabled=[prefix stringByAppendingString:@"enabled"];
    NSString *prompt=[prefix stringByAppendingFormat:@"ai.prompt.%@",account];
    NSString *incoming=[prefix stringByAppendingFormat:@"incoming.%@",account];
    NSString *otherPrompt=[prefix stringByAppendingString:@"ai.prompt.bob"];
    NSDictionary *expected=@{
        icon:@YES, arrow:@NO, position:@{@"x":@.25,@"y":@.75}, enabled:@YES,
        [prefix stringByAppendingFormat:@"top10_remark.%@",account]:@YES,
        [prefix stringByAppendingFormat:@"ai.enabled.%@",account]:@YES,
        [prefix stringByAppendingFormat:@"ai.connection.%@",account]:@"model-one",
        prompt:@"按话题总结", incoming:@{@"group@chatroom":@{@"statistics":@YES,@"analyze":@YES,@"aiMembers":@[@"member"]}}
    };
    for (NSString *key in expected) [standard setObject:expected[key] forKey:key];
    [standard setObject:@"other account" forKey:otherPrompt];
    NSError *error=nil;
    NSDictionary *snapshot=[engine capture:@"appearance and statistics" kind:@"manual" error:&error];
    NSData *bytes=snapshot ? [CSBackupCodec encode:snapshot error:&error] : nil;
    NSDictionary *portable=bytes ? [CSBackupCodec decode:bytes error:&error] : nil;
    Check(portable && [engine.store importSnapshot:portable error:&error],error.description ?: @"import appearance and statistics");
    Check(!StandardField(portable,otherPrompt),@"capture excludes another account's preferences");
    for (NSString *key in expected) {
        Check([StandardField(portable,key)[@"value"] isEqual:expected[key]],@"portable fields retain exact values");
        [standard removeObjectForKey:key];
    }
    NSMutableDictionary *invalid=[portable mutableCopy], *source=[portable[@"source"] mutableCopy];
    source[@"account"]=@"bob";
    invalid[@"source"]=source;
    Check(![CSBackupCodec encode:invalid error:NULL],@"reject statistics records owned by another account");

    NSSet *accounts=[NSSet setWithObject:account], *stats=[NSSet setWithObject:@"message_statistics"];
    NSDictionary *preview=[engine preview:portable modules:stats accounts:[NSSet set] error:&error];
    Check([preview[@"fields"] count]==1 && StandardField(preview,enabled),@"unselected account leaves only global statistics");
    NSDictionary *(^originalContext)(void)=engine.context;
    NSMutableDictionary *context=[originalContext() mutableCopy];
    engine.context=^{return [context copy];};
    context[@"account"]=@"bob";
    preview=[engine preview:portable modules:stats accounts:accounts error:&error];
    Check([preview[@"fields"] count]==1 && StandardField(preview,enabled),@"different signed-in account cannot import account settings");
    context[@"account"]=account;
    context[@"installationID"]=@"second-install";
    preview=[engine preview:portable modules:stats accounts:accounts error:&error];
    Check([preview[@"fields"] count]==5 && StandardField(preview,prompt) && !StandardField(preview,incoming),
          @"another device can restore the owner's preferences without conversation permissions");
    engine.context=originalContext;

    NSSet *appearance=[NSSet setWithArray:@[@"home_theme",@"friend_check"]];
    for (NSSet *modules in @[appearance,stats]) {
        preview=[engine preview:portable modules:modules accounts:accounts error:&error];
        Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error],error.description ?: @"restore selected modules");
        if (modules==appearance)
            Check(![standard objectForKey:enabled] && ![standard objectForKey:incoming],@"appearance leaves statistics untouched");
        for (NSString *key in expected)
            if (modules==stats || ![key hasPrefix:prefix])
                Check([[standard objectForKey:key] isEqual:expected[key]],@"same device and owner restore selected settings");
        Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish selected restore");
    }
    NSDictionary *reset=[engine resetSnapshot:&error];
    preview=[engine preview:reset modules:[appearance setByAddingObjectsFromSet:stats] accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error],error.description ?: @"reset new settings");
    for (NSString *key in expected) Check(![standard objectForKey:key],@"reset removes each selected preference");
    Check([[standard objectForKey:otherPrompt] isEqual:@"other account"],@"restore and reset leave other accounts unchanged");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish reset");
    [standard removeObjectForKey:otherPrompt];
}
