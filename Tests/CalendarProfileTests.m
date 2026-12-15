#import "CSCalendarProfile.h"

static NSUInteger checks, failures;
static void Check(BOOL condition, NSString *reason) {
    ++checks;
    if (!condition) { ++failures; fprintf(stderr,"FAIL %s\n",reason.UTF8String); }
}

static BOOL Active(NSUserDefaults *base, NSString *owner, BOOL groups) {
    return CSCalendarHasActiveProfile([base dictionaryForKey:CSCalendarProfileKey(owner)], groups);
}

int main(void) { @autoreleasepool {
    NSString *suite=[@"CalendarProfileTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    CSCalendarProfile *(^make)(NSString *, NSString *)=^(NSString *owner, NSString *tab) {
        return [[CSCalendarProfile alloc] initWithDefaults:defaults account:owner tab:tab];
    };
    NSString *a=@"owner_A", *b=@"owner_B", *tab=@"custom_01";
    CSCalendarProfile *root=make(a,@""), *group=make(a,tab), *other=make(b,tab);
    Check([CSCalendarProfileOwner(CSCalendarProfileKey(a)) isEqual:a] && !CSCalendarProfileKey(@""),@"keys scope account");
    Check([root.tab isEqual:CSCalendarDefaultTab] && !root.following && group.following,@"default and initial inheritance");
    Check(!Active(defaults,a,YES),@"empty profile does not count");
    Check(CSWeatherDetailCount(root)==10 && CSWeatherDetailCount(group)==10,@"legacy settings default to ten detail rows");
    for (id bad in @[@0,@1,@2,@6,@11,@29,@31,@YES,@3.5,@"20"]) {
        [root setObject:bad forKey:CSWeatherDetailCountKey];
        Check(CSWeatherDetailCount(root)==10,@"invalid detail count falls back to ten");
    }
    [root setInteger:2 forKey:CSWeatherCountKey];
    for (NSNumber *choice in @[@3,@5,@10,@15,@20,@30]) {
        [root setObject:choice forKey:CSWeatherDetailCountKey];
        Check(CSWeatherCount(group)==2 && CSWeatherDetailCount(group)==choice.integerValue,@"detail count does not change inherited home limit");
    }
    [root setObject:@"shared.jpg" forKey:CSCalendarImagePathKey];
    CSCalendarSetSwitch(root,CSCalendarImageEnabledKey,YES);
    CSCalendarSetSwitch(root,CSCalendarEnabledKey,YES);
    [root setInteger:0x115599 forKey:CSCalendarTodayRGBKey];
    Check([defaults boolForKey:CSCalendarImageEnabledKey] && CSCalendarIsVisible(group) &&
          [[group stringForKey:CSCalendarImagePathKey] isEqual:@"shared.jpg"],@"legacy global settings inherited");
    [group setObject:@"ignored.jpg" forKey:CSCalendarImagePathKey];
    Check([[root stringForKey:CSCalendarImagePathKey] isEqual:@"shared.jpg"] && !Active(defaults,a,YES),@"follow is read only");
    group.following=NO;
    [root setInteger:5 forKey:CSWeatherDetailCountKey];
    Check(CSWeatherDetailCount(group)==30,@"detached group preserves detail limit");
    [group setInteger:15 forKey:CSWeatherDetailCountKey];
    Check(CSWeatherDetailCount(make(a,tab))==15 && CSWeatherCount(group)==2 && CSWeatherDetailCount(root)==5,
          @"independent group counts survive reload");
    Check(CSCalendarIsVisible(group) && CSCalendarTodayRGB(group)==0x115599 &&
          [[group stringForKey:CSCalendarImagePathKey] isEqual:@"shared.jpg"],@"first detach snapshots appearance");
    Check(Active(defaults,a,YES) && !Active(defaults,a,NO) && !Active(defaults,b,YES),@"nondefault counts only when groups enabled for owner");
    [root setObject:@"global2.jpg" forKey:CSCalendarImagePathKey];
    Check([root referencesImage:@"shared.jpg"] && [[group stringForKey:CSCalendarImagePathKey] isEqual:@"shared.jpg"],@"detached snapshot protects image");
    [group setObject:@"group.jpg" forKey:CSCalendarImagePathKey];
    [group setInteger:2 forKey:CSWeatherSourceKey];
    [group setInteger:17 forKey:CSCalendarTopGapKey];
    CSCalendarSetSwitch(group,CSWeatherEnabledKey,YES);
    Check([group boolForKey:CSWeatherEnabledKey] && !CSCalendarIsVisible(group) && ![group boolForKey:CSTimeMachineEnabledKey] &&
          CSWeatherSource(group)==2 && CSWeatherSource(root)==0 && CSCalendarIsVisible(root),@"weather excludes calendar only in this group");
    Check([group boolForKey:CSCalendarImageEnabledKey] && [root integerForKey:CSCalendarTopGapKey]==17,@"image independent and spacing global");
    Check(![root referencesImage:@"shared.jpg"] && [[other stringForKey:CSCalendarImagePathKey] isEqual:@"global2.jpg"],@"unused image released, other account follows global");
    group.following=YES;
    Check(!Active(defaults,a,YES) && CSCalendarIsVisible(group) && [root referencesImage:@"group.jpg"],@"return to default retains private settings without counting");
    group.following=NO;
    Check([group boolForKey:CSWeatherEnabledKey] && [[group stringForKey:CSCalendarImagePathKey] isEqual:@"group.jpg"],@"return to customization restores private appearance");
    CSCalendarSetSwitch(group,CSTimeMachineEnabledKey,YES);
    Check([group boolForKey:CSTimeMachineEnabledKey] && !CSCalendarIsVisible(group) && ![group boolForKey:CSWeatherEnabledKey] &&
          ![group stringForKey:CSCalendarImagePathKey],@"time machine has own empty photo slot");
    [group setObject:@"portrait.jpg" forKey:CSCalendarImagePathKey];
    [group setObject:@{@"account":a,@"conversation":@"team"} forKey:CSTimeMachineConfigKey];
    [group setObject:@{@"account":b,@"conversation":@"wrong"} forKey:CSTimeMachineConfigKey];
    Check([[[group dictionaryForKey:CSTimeMachineConfigKey] objectForKey:@"conversation"] isEqual:@"team"] &&
          ![other dictionaryForKey:CSTimeMachineConfigKey],@"reject foreign bindings");
    Check([[make(a,tab) stringForKey:CSCalendarImagePathKey] isEqual:@"portrait.jpg"] &&
          [other referencesImage:@"portrait.jpg"] && [other referencesImage:@"group.jpg"],@"both photos survive reload and cleanup");
    [group setObject:@{@"account":a,@"conversation":@"team",@"caption":@"一起旅行",@"start":@"2023-04-01",@"previewText":@YES} forKey:CSTimeMachineConfigKey];
    [group setObject:@{@"account":a,@"conversation":@"friend"} forKey:CSTimeMachineConfigKey];
    Check(![group stringForKey:CSCalendarImagePathKey] && [group referencesImage:@"portrait.jpg"] &&
        ![group dictionaryForKey:CSTimeMachineConfigKey][@"caption"],@"switched chat never inherits the previous photo and caption");
    [group setObject:@"friend.jpg" forKey:CSCalendarImagePathKey];
    [group setObject:@{@"account":a,@"conversation":@"team"} forKey:CSTimeMachineConfigKey];
    NSDictionary *config=[group dictionaryForKey:CSTimeMachineConfigKey];
    Check([[group stringForKey:CSCalendarImagePathKey] isEqual:@"portrait.jpg"] && [config[@"caption"] isEqual:@"一起旅行"] &&
        [config[@"start"] isEqual:@"2023-04-01"] && !config[@"previewText"],@"return to a chat restores its own photo, date and caption privately");
    CSCalendarSetSwitch(group,CSCalendarEnabledKey,YES);
    Check(![group boolForKey:CSTimeMachineEnabledKey] && CSCalendarIsVisible(group) &&
          [[group stringForKey:CSCalendarImagePathKey] isEqual:@"group.jpg"],@"calendar restores independent image");
    CSCalendarSetSwitch(group,CSCalendarEnabledKey,NO);
    CSCalendarSetSwitch(group,CSCalendarImageEnabledKey,NO);
    Check(!Active(defaults,a,YES),@"retained config alone does not count");
    CSCalendarSetSwitch(root,CSTimeMachineEnabledKey,YES);
    [root setObject:@"private.jpg" forKey:CSCalendarImagePathKey];
    Check(Active(defaults,a,NO) && !Active(defaults,b,NO) && [[make(a,@"preset_1") stringForKey:CSCalendarImagePathKey] isEqual:@"private.jpg"] &&
          [[make(b,@"preset_1") stringForKey:CSCalendarImagePathKey] isEqual:@"global2.jpg"],@"default time machine counted without groups, photo account scoped");
    [root removeObjectForKey:CSCalendarImagePathKey];
    Check(![root referencesImage:@"private.jpg"] && [root referencesImage:@"global2.jpg"],@"remove only active slot");
    [defaults removePersistentDomainForName:suite];
    printf("Calendar profile: %lu/%lu checks passed\n",(unsigned long)(checks-failures),(unsigned long)checks);
    return failures ? 1 : 0;
} }
