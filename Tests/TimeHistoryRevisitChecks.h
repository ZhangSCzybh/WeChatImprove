// Shared Catalyst history fixtures use synthetic messages and isolated defaults.
static void RevisitChecks(NSDictionary *config) {
    CSTimeHistoryClearCache();
    CSHistoryPage *draw=(id)CSTimeHistoryPage(config,@"blind");
    [draw loadViewIfNeeded];[draw start];
    Wait(^BOOL{return draw.selectedDay!=nil;});
    draw.blindFilter=@"热闹";draw.selectedDay=nil;[draw drawDay];
    NSDate *chosen=draw.selectedDay;
    assert(chosen);
    CSHistoryPage *compare=(id)CSTimeHistoryPage(config,@"compare");
    [compare loadViewIfNeeded];
    NSCalendar *cal=draw.session.timeline.calendar;
    compare.selectedDay=[cal dateWithEra:1 year:2000 month:2 day:29 hour:0 minute:0 second:0 nanosecond:0];
    [compare start];
    Wait(^BOOL{return [compare.status hasPrefix:@"按当前"];});
    assert(compare.headers.count>1);
    NSUInteger before=pages;
    for (int i=0;i<100;i++) @autoreleasepool {
        CSHistoryPage *repeat=(id)CSTimeHistoryPage(config,@"blind");
        [repeat loadViewIfNeeded]; [repeat start];
        assert([repeat.selectedDay isEqual:chosen] && [repeat.blindFilter isEqual:@"热闹"]);
        CSHistoryPage *again=(id)CSTimeHistoryPage(config,@"compare");
        [again loadViewIfNeeded]; [again start];
        assert([again.selectedDay isEqual:compare.selectedDay] && [again.headers isEqual:compare.headers]);
        assert([again.status hasPrefix:@"按当前"] && pages==before);
    }
    NSArray *key=compare.revisitKey;
    assert([RevisitCache() objectForKey:key]);
    CSTimeHistoryClearCache();
    assert(![RevisitCache() objectForKey:key] && !draw.lastVisit);
    [compare rememberVisit:@{@"at":[NSDate dateWithTimeIntervalSinceNow:-1801]}];
    assert(!compare.lastVisit);
    [compare rememberVisit:@{@"at":NSDate.date}];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    assert(![RevisitCache() objectForKey:key] && !compare.selectedDay && !draw.selectedDay);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    puts("PASS 100 blind and comparison reopens, retained draw and leap day, zero new reads, TTL and background cleanup.");
}
