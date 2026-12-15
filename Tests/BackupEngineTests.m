#import <Foundation/Foundation.h>
#import "CSBackupEngine.h"
#import "CSBackupCodec.h"
#import "CSBackupRegistry.h"
#import "CSCalendarProfile.h"
#import "CSUICleanPreferences.h"
static NSUInteger checks;
static void Check(BOOL ok,NSString *message){checks++;if(!ok){fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1);}}
static NSDictionary *StandardField(NSDictionary *snapshot,NSString *key){
 for(NSDictionary *field in snapshot[@"fields"])if([field[@"domain"] isEqual:@"standard"]&&[field[@"key"] isEqual:key])return field;
 return nil;
}
#import "BackupAppearanceTests.h"
#import "BackupCalendarMemoTests.h"
#import "BackupTimeMachineTests.h"
static NSArray *RetiredGuardKeys(void){
 NSMutableArray *keys=[NSMutableArray array];
 for(NSString *identifier in @[@"bundle_info",@"vendor_id",@"device_report",@"fingerprint_data",@"risk_results",@"policy_completion",@"device_reports",@"safety_reports",@"behavior_reports",@"detection_reports",@"tls_trust",@"tls_pinning"])
  [keys addObject:[@"com.wechat.enhance.client_guard." stringByAppendingString:identifier]];
 return keys;
}
static NSArray *HistoricalGuardFields(BOOL present){
 NSMutableArray *fields=[NSMutableArray array];
 for(NSString *key in RetiredGuardKeys()){
  NSMutableDictionary *field=[@{@"domain":@"standard",@"key":key,@"present":present?@YES:@NO} mutableCopy];
  if(present)field[@"value"]=@NO;[fields addObject:field];
 }
 return fields;
}
static void GuardValuesPreserved(NSUserDefaults *defaults,NSDictionary *values){
 for(NSString *key in values)Check([[defaults objectForKey:key] isEqual:values[key]],@"retired local value is never overwritten or deleted");
}
static void CheckRetiredGuardCompatibility(CSBackupEngine *engine,NSUserDefaults *standard,NSString *textKey){
 NSError *error=nil;NSSet *accounts=[NSSet setWithObject:@"alice"];
 NSSet *modules=[NSSet setWithArray:@[@"navigation",@"client_guard"]];
 NSMutableDictionary *localRetired=[NSMutableDictionary dictionary];
 for(NSString *key in RetiredGuardKeys()){localRetired[key]=@YES;[standard setObject:localRetired[key] forKey:key];}
 // A local retired value need not satisfy an obsolete type contract: capture
 // and reset no longer inspect it, and recovery must preserve its exact value.
 localRetired[RetiredGuardKeys()[0]]=@"preserve obsolete local data";
 [standard setObject:localRetired[RetiredGuardKeys()[0]] forKey:RetiredGuardKeys()[0]];
 NSString *active=@"com.wechat.enhance.client_guard.environment";
 [standard setBool:YES forKey:active];[standard setObject:@"historical-wanted" forKey:textKey];
 NSDictionary *current=[engine capture:@"beta02 guard capture" kind:@"manual" error:&error];
 Check(current!=nil,error.description?:@"capture current guard schema");
 NSUInteger guardCount=0;
 for(NSDictionary *field in current[@"fields"]){
  Check(![RetiredGuardKeys() containsObject:field[@"key"]],@"new capture never exports retired identities");
  if([field[@"key"] hasPrefix:@"com.wechat.enhance.client_guard."])guardCount++;
 }
 Check(guardCount==27,@"capture contains twenty-five choices plus master and scope");
 GuardValuesPreserved(standard,localRetired);
 NSMutableDictionary *historical=[current mutableCopy];historical[@"id"]=NSUUID.UUID.UUIDString;
 historical[@"fields"]=[current[@"fields"] arrayByAddingObjectsFromArray:HistoricalGuardFields(YES)];
 NSMutableDictionary *source=[current[@"source"] mutableCopy];source[@"pluginVersion"]=@"3.0-4-beta01";historical[@"source"]=source;
 NSData *bytes=[CSBackupCodec encode:historical error:&error];NSDictionary *decoded=bytes?[CSBackupCodec decode:bytes error:&error]:nil;
 Check(decoded!=nil&&[engine.store importSnapshot:decoded error:&error],error.description?:@"old beta01 snapshot remains importable");
 NSDictionary *newBackup=[engine save:@"new backup alongside historical data" error:&error];
 Check(newBackup!=nil,error.description?:@"manual backup saved alongside historical data");
 NSArray *records=[engine.store records:&error];
 NSDictionary *oldRecord=nil,*newRecord=nil;
 for(NSDictionary *record in records){
  if([record[@"id"] isEqual:decoded[@"id"]])oldRecord=record;
  if([record[@"id"] isEqual:newBackup[@"id"]])newRecord=record;
 }
 Check(error==nil&&oldRecord!=nil&&newRecord!=nil,@"listing succeeds with both historical and new backups");
 Check([[NSSet setWithArray:oldRecord[@"modules"]] isEqual:[NSSet setWithArray:newRecord[@"modules"]]],
   @"historical fields do not change the reported active modules");
 Check([oldRecord[@"fieldCount"] isEqual:@([decoded[@"fields"] count])],@"historical fields remain in the backup manifest");
 Check([[engine.store snapshot:decoded[@"id"] error:&error] isEqual:decoded],@"listing preserves the sealed historical snapshot");
 [standard setBool:NO forKey:active];[standard setObject:@"before-compatible-restore" forKey:textKey];
 NSDictionary *preview=[engine preview:decoded modules:modules accounts:accounts error:&error];
 Check(preview!=nil&&[[preview[@"warnings"] componentsJoinedByString:@" "] containsString:@"已跳过 12 项已撤销"],@"preview explicitly explains retired choices were skipped");
 for(NSDictionary *field in preview[@"fields"])Check(![RetiredGuardKeys() containsObject:field[@"key"]],@"no retired field becomes a new restore target");
 Check([engine prepare:preview error:&error]&&[engine applyPending:&error],error.description?:@"apply active portion of historical snapshot");
 Check([standard boolForKey:active]&&[[standard objectForKey:textKey] isEqual:@"historical-wanted"],@"old snapshot still restores selected active settings");
 GuardValuesPreserved(standard,localRetired);
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error]&&[engine applyPending:&error],@"historical import completes durable handoff");
 NSDictionary *reset=[engine resetSnapshot:&error];
 for(NSDictionary *field in reset[@"fields"])Check(![RetiredGuardKeys() containsObject:field[@"key"]],@"new reset never covers retired identities");
 preview=[engine preview:reset modules:[NSSet setWithObject:@"client_guard"] accounts:accounts error:&error];
 Check([engine prepare:preview error:&error]&&[engine applyPending:&error],@"reset active guard settings");
 Check([standard objectForKey:active]==nil,@"active guard reset still removes its explicit covered preference");
 GuardValuesPreserved(standard,localRetired);
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error]&&[engine applyPending:&error],@"guard reset completes handoff");
 // Old global revisions included all twelve fields even for a navigation-only
 // plan. Reproduce that hash without adding retired fields to its write lists.
 [standard setObject:@"prepared-before" forKey:textKey];
 preview=[engine preview:decoded modules:[NSSet setWithObject:@"navigation"] accounts:accounts error:&error];
 Check([engine prepare:preview error:&error],@"prepare old global revision fixture");
 NSMutableDictionary *journal=[[engine.store journal:NULL] mutableCopy];
 [journal removeObjectForKey:@"guardRegistryRevision"];
 NSDictionary *revisionCapture=[engine capture:@"old revision fixture" kind:@"protection" error:&error];
 NSMutableArray *legacyRevisionFields=[revisionCapture[@"fields"] mutableCopy];
 // Historical revision data was bool-shaped; its changed current obsolete
 // values are irrelevant because this unstarted plan will never authorize writes.
 [legacyRevisionFields addObjectsFromArray:HistoricalGuardFields(YES)];
 [legacyRevisionFields sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [[NSString stringWithFormat:@"%@/%@",a[@"domain"],a[@"key"]] compare:[NSString stringWithFormat:@"%@/%@",b[@"domain"],b[@"key"]]];}];
 journal[@"revision"]=[CSBackupCodec digest:@[legacyRevisionFields,revisionCapture[@"assets"]]];
 Check([engine.store writeJournal:journal error:&error]&&[engine applyPending:&error],@"legacy registry revision retires safely instead of authorizing stale writes");
 Check([engine.store journal:NULL]==nil&&[engine.recoveryNotice.localizedDescription containsString:@"重新打开恢复预览"],@"legacy prepared plan is archived with a re-preview notice");
 Check([[standard objectForKey:textKey] isEqual:@"prepared-before"]&&[engine.store snapshot:decoded[@"id"] error:NULL]!=nil,@"retiring a prepared plan preserves live state and original backup");
 GuardValuesPreserved(standard,localRetired);
 preview=[engine preview:decoded modules:[NSSet setWithObject:@"navigation"] accounts:accounts error:&error];
 Check([engine prepare:preview error:&error],@"retired legacy plan does not block preparing a fresh plan");
 journal=[[engine.store journal:NULL] mutableCopy];
 Check([journal[@"guardRegistryRevision"] isEqual:@1],@"new plans explicitly identify the reduced registry");
 [standard setObject:@"new user edit" forKey:textKey];
 Check(![engine applyPending:&error]&&[[engine.store journal:NULL][@"state"] isEqual:@"prepared"],@"a new plan keeps the normal revision conflict check");
 Check([[standard objectForKey:textKey] isEqual:@"new user edit"]&&[engine cancelPending:&error],@"new revision conflict never overwrites the later edit");
 // Interrupted old journals roll back active before-images, while retired
 // present and absent records are both inert even when local values differ.
 for(NSString *state in @[@"prepared",@"applying",@"rollingBack",@"committed"]){
  [standard setObject:@"journal-before" forKey:textKey];
  preview=[engine preview:decoded modules:[NSSet setWithObject:@"navigation"] accounts:accounts error:&error];
  Check([engine prepare:preview error:&error],@"prepare historical state fixture");
  journal=[[engine.store journal:NULL] mutableCopy];[journal removeObjectForKey:@"guardRegistryRevision"];
  journal[@"before"]=[journal[@"before"] arrayByAddingObjectsFromArray:HistoricalGuardFields(NO)];
  journal[@"after"]=[journal[@"after"] arrayByAddingObjectsFromArray:HistoricalGuardFields(YES)];
  journal[@"state"]=state;
  if([state isEqual:@"committed"])[standard setObject:@"historical-wanted" forKey:textKey];
  else if(![state isEqual:@"prepared"])[standard setObject:@"partially-applied" forKey:textKey];
  Check([engine.store writeJournal:journal error:&error]&&[engine applyPending:&error],error.description?:@"recover historical journal");
  GuardValuesPreserved(standard,localRetired);
  if([state isEqual:@"committed"]){
   Check([[standard objectForKey:textKey] isEqual:@"historical-wanted"],@"unhanded committed old journal verifies only active covered fields");
   Check([engine finishStartup:&error]&&[engine confirmStartup:&error]&&[engine applyPending:&error],@"historical committed plan can finish handoff");
  }else{
   Check([[standard objectForKey:textKey] isEqual:@"journal-before"],@"prepared retirement or interrupted rollback preserves the active before-image");
   Check([engine applyPending:&error]&&[engine.store journal:NULL]==nil,@"historical recovery releases the journal");
  }
 }
 // The compatibility allowlist does not bless arbitrary journal fields or
 // asset fallbacks; validation must reject them before any live mutation.
 for(NSDictionary *mutation in @[@{@"value":@2},@{@"fallbackAsset":@"csbackup:fake"},@{@"present":@NO},@{@"domain":@"legacy"},@{@"key":@"host.account"}]){
  [standard setObject:@"validation-before" forKey:textKey];
  preview=[engine preview:decoded modules:[NSSet setWithObject:@"navigation"] accounts:accounts error:&error];
  Check([engine prepare:preview error:&error],@"prepare rejected journal fixture");
  journal=[[engine.store journal:NULL] mutableCopy];journal[@"state"]=@"applying";
  NSMutableDictionary *invalid=[HistoricalGuardFields(YES)[0] mutableCopy];[invalid addEntriesFromDictionary:mutation];
  journal[@"after"]=[journal[@"after"] arrayByAddingObject:invalid];
  Check([engine.store writeJournal:journal error:&error]&&![engine applyPending:&error],@"malformed retired or unknown journal record is still rejected");
  Check([[standard objectForKey:textKey] isEqual:@"validation-before"],@"rejected journal performs no active writes");
  GuardValuesPreserved(standard,localRetired);
  Check([engine.store archiveJournal:&error],@"archive test-only rejected journal");
 }
}
// Exercise the existing list schema through the portable codec and the real restore engine.
// Use the same isolated NSUserDefaults suites as the other backup fixtures.
static void CheckListRoundTrip(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
 NSMutableArray<NSString *> *suffixes=[@[@"enabled",@"radius",@"left_margin",@"right_margin",@"top_session_top_margin",@"normal_session_top_margin"] mutableCopy];
 for(NSString *group in @[@"light_bg_color",@"dark_bg_color",@"top_session_top_margin_light_bg_color",@"top_session_top_margin_dark_bg_color",@"normal_session_top_margin_light_bg_color",@"normal_session_top_margin_dark_bg_color"])
  for(NSString *component in @[@"red",@"green",@"blue",@"alpha"]) [suffixes addObject:[NSString stringWithFormat:@"%@.%@",group,component]];
 NSString *prefix=@"com.wechat.enhance.list_corner_radius.";
 NSMutableDictionary *expected=[NSMutableDictionary dictionary];
 for(NSString *suffix in suffixes){
  NSString *key=[prefix stringByAppendingString:suffix];
  if([suffix isEqual:@"normal_session_top_margin_dark_bg_color.blue"]){[standard removeObjectForKey:key];continue;}
  NSDictionary *explicitValues=@{@"enabled":@YES,@"radius":@13,@"left_margin":@1,@"right_margin":@30,@"top_session_top_margin":@0,@"normal_session_top_margin":@0};
  NSNumber *value=explicitValues[suffix] ?: ([suffix hasSuffix:@".alpha"] ? @0 : @0.375);
  // Preserve explicit transparent black in all four channels.
  if ([suffix hasPrefix:@"light_bg_color."]) value=@0;
  expected[key]=value;[standard setObject:value forKey:key];
 }
 NSError *error=nil;
 NSDictionary *snapshot=[engine capture:@"list round trip" kind:@"manual" error:&error];
 NSData *data=[CSBackupCodec encode:snapshot error:&error]; NSDictionary *portable=data?[CSBackupCodec decode:data error:&error]:nil;
 Check(portable!=nil,error.description?:@"list portable archive");
 NSUInteger count=0; for(NSDictionary *field in portable[@"fields"])if([field[@"domain"] isEqual:@"standard"] && [field[@"key"] hasPrefix:prefix])count++;
 Check(count==30,@"all 30 list fields have a portable presence record");
 for(NSString *suffix in suffixes){NSString *key=[prefix stringByAppendingString:suffix]; NSDictionary *field=StandardField(portable,key); id value=expected[key];
  Check(field && [field[@"present"] boolValue]==(value!=nil) && (!value || [field[@"value"] isEqual:value]),@"field retains absence, zero or explicit value");
  if ([suffix isEqual:@"enabled"]) [standard setBool:NO forKey:key]; else [standard setObject:@0.875 forKey:key];}
 NSDictionary *preview=[engine preview:portable modules:[NSSet setWithObject:@"list"] accounts:[NSSet setWithObject:account] error:&error];
 Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error],error.description?:@"apply the list module only");
 for(NSString *suffix in suffixes){NSString *key=[prefix stringByAppendingString:suffix];id value=expected[key], got=[standard objectForKey:key];Check(value?[got isEqual:value]:!got,@"restore through the list module is lossless");}
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error]&&[engine applyPending:&error],@"finish list restore");
}

static NSArray *FieldsThroughBeta22(NSDictionary *snapshot) {
    NSMutableArray *fields=[NSMutableArray array];
    for (NSDictionary *field in snapshot[@"fields"])
        if (![field[@"key"] hasPrefix:@"com.wechat.enhance.calendar_image."]) [fields addObject:field];
    return fields;
}
static void CheckCalendarImageUpgrade(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSError *error=nil;
    NSSet *accounts=[NSSet setWithObject:account];
    NSString *theme=@"com.wechat.enhance.home_theme.index";
    [standard setInteger:2 forKey:theme];
    NSMutableDictionary *source=[[engine capture:@"beta22" kind:@"manual" error:&error] mutableCopy];
    source[@"fields"]=FieldsThroughBeta22(source);
    [standard setInteger:1 forKey:theme];
    NSDictionary *preview=[engine preview:source modules:[NSSet setWithObject:@"home_theme"] accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error],@"prepare beta22 restoration");
    NSMutableDictionary *journal=[[engine.store journal:&error] mutableCopy];
    Check([journal[@"calendarImageRegistryRevision"] isEqual:@1],@"new plans record calendar registry revision");
    Check([journal[@"weatherRegistryRevision"] isEqual:@2],@"new plans record independent weather detail count");
    [journal removeObjectForKey:@"coverRegistryRevision"];
    [journal removeObjectForKey:@"weatherRegistryRevision"];
    [journal removeObjectForKey:@"calendarMemoRegistryRevision"];
    [journal removeObjectForKey:@"calendarImageRegistryRevision"];
    NSDictionary *current=[engine capture:@"before upgrade" kind:@"protection" error:&error];
    journal[@"revision"]=[CSBackupCodec digest:@[FieldsThroughBeta22(current),current[@"assets"]]];
    [standard setBool:YES forKey:CSCalendarEnabledKey];
    Check([engine.store writeJournal:journal error:&error] && [engine applyPending:&error] &&
          [standard integerForKey:theme]==2 && [standard boolForKey:CSCalendarEnabledKey],
          error.description ?: @"beta22 plan applies without changing newly added calendar settings");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish beta22 restore");
    [standard removeObjectForKey:theme];

    // A beta02 transaction hashed the homepage count, but not the newly introduced detail count.
    NSPredicate *previousFields=[NSPredicate predicateWithFormat:@"key != %@",CSWeatherDetailCountKey];
    [standard setInteger:2 forKey:CSWeatherCountKey];
    source=[[engine capture:@"beta02" kind:@"manual" error:&error] mutableCopy];
    source[@"fields"]=[source[@"fields"] filteredArrayUsingPredicate:previousFields];
    [standard setInteger:1 forKey:CSWeatherCountKey];
    preview=[engine preview:source modules:[NSSet setWithObject:@"calendar_image"] accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error],@"prepare legacy weather restore");
    journal=[[engine.store journal:&error] mutableCopy];
    journal[@"weatherRegistryRevision"]=@1;
    current=[engine capture:@"beta02 revision" kind:@"protection" error:&error];
    journal[@"revision"]=[CSBackupCodec digest:@[[current[@"fields"] filteredArrayUsingPredicate:previousFields],current[@"assets"]]];
    [standard setInteger:20 forKey:CSWeatherDetailCountKey];
    Check([engine.store writeJournal:journal error:&error] && [engine applyPending:&error] &&
          CSWeatherCount(standard)==2 && CSWeatherDetailCount(standard)==20,@"beta02 restore keeps the new detail count");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish beta02 restore");

    NSData *png=[[NSData alloc] initWithBase64EncodedString:@"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aWZcAAAAASUVORK5CYII=" options:0];
    NSURL *path=[engine.resourceRoot URLByAppendingPathComponent:@"banner.png"];
    Check([NSFileManager.defaultManager createDirectoryAtURL:engine.resourceRoot withIntermediateDirectories:YES attributes:nil error:&error],@"create banner fixture directory");
    Check([png writeToURL:path atomically:YES],@"create test banner");
    [standard setObject:path.path forKey:CSCalendarImagePathKey];
    [standard setBool:YES forKey:CSCalendarImageEnabledKey];
    [standard setBool:NO forKey:CSCalendarAboveKey];
    [standard setInteger:0 forKey:CSCalendarTopGapKey];
    [standard setInteger:26 forKey:CSCalendarBottomGapKey];
    [standard setInteger:0x3366aa forKey:CSCalendarTodayRGBKey];
    NSDictionary *weather=@{CSWeatherStyleKey:@2,CSWeatherSourceKey:@1,CSWeatherCityKey:@"杭州",
                            CSWeatherCountKey:@1,CSWeatherDetailCountKey:@15,CSWeatherAirKey:@NO,CSWeatherRemindKey:@NO,CSWeatherEnabledKey:@NO};
    [standard setValuesForKeysWithDictionary:weather];
    NSDictionary *snapshot=[engine capture:@"calendar image" kind:@"manual" error:&error];
    Check([StandardField(snapshot,CSCalendarImagePathKey)[@"value"] hasPrefix:@"csbackup:"],@"snapshot embeds banner");
    NSArray *keys=[@[CSCalendarShowEventsKey,CSCalendarMessageMemoKey,CSCalendarRecognizeTimeKey,CSCalendarProfileKey(account),CSCalendarImagePathKey,CSCalendarImageEnabledKey,CSCalendarEnabledKey,CSCalendarAboveKey,CSCalendarTopGapKey,CSCalendarBottomGapKey,CSCalendarTodayRGBKey] arrayByAddingObjectsFromArray:weather.allKeys];
    for (NSString *key in keys) [standard removeObjectForKey:key];
    [NSFileManager.defaultManager removeItemAtURL:path error:NULL];
    preview=[engine preview:snapshot modules:[NSSet setWithObject:@"calendar_image"] accounts:accounts error:&error];
    Check(preview && [preview[@"fields"] count]==keys.count && [engine prepare:preview error:&error] && [engine applyPending:&error],
          error.description ?: @"apply calendar-only restore");
    Check(CSCalendarTopGap(standard,YES)==0 && CSCalendarBottomGap(standard)==26 && CSCalendarTodayRGB(standard)==0x3366aa,@"calendar appearance restored");
    Check([standard boolForKey:CSCalendarEnabledKey] && [standard boolForKey:CSCalendarImageEnabledKey] && !CSCalendarImageAbove(standard),
          @"restore both switches and explicit lower placement");
    Check(![[standard stringForKey:CSCalendarImagePathKey] isAbsolutePath] &&
          [[NSData dataWithContentsOfURL:[engine.resourceRoot URLByAppendingPathComponent:[standard stringForKey:CSCalendarImagePathKey]]] isEqual:png],@"recover original banner bytes");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish calendar restore");
    Check([CSWeatherCity(standard) isEqual:@"杭州"] && CSWeatherStyle(standard)==2 && CSWeatherUsesEvents(standard) &&
          CSWeatherCount(standard)==1 && CSWeatherDetailCount(standard)==15 &&
          !CSWeatherShowAir(standard) && !CSWeatherRemind(standard),@"weather appearance and independent counts restored");
    [standard setBool:YES forKey:CSWeatherEnabledKey];
    snapshot=[engine capture:@"conflicting switches" kind:@"manual" error:&error];
    [standard setBool:NO forKey:CSWeatherEnabledKey];
    preview=[engine preview:snapshot modules:[NSSet setWithObject:@"calendar_image"] accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error] &&
          [standard boolForKey:CSWeatherEnabledKey] && ![standard boolForKey:CSCalendarEnabledKey], @"weather wins conflicting switches");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish weather restore");
    for (NSString *key in keys) [standard removeObjectForKey:key];
}
static NSArray *FieldsThroughBeta19(NSDictionary *snapshot) {
    NSMutableArray *fields=[FieldsThroughBeta22(snapshot) mutableCopy];
    for (NSDictionary *field in snapshot[@"fields"]) {
        NSString *key=field[@"key"];
        if ([key hasPrefix:@"com.wechat.enhance.message_statistics."] ||
            [key isEqual:@"com.wechat.enhance.friend_check.progress_position"] ||
            [key isEqual:@"com.wechat.enhance.home.disclosure_arrow"] ||
            [key isEqual:@"com.wechat.enhance.home.icon_background"]) [fields removeObject:field];
    }
    return fields;
}
static void CheckBeta19AppearanceUpgrade(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSString *theme=@"com.wechat.enhance.home_theme.index", *arrow=@"com.wechat.enhance.home.disclosure_arrow";
    NSError *error=nil;
    [standard setInteger:2 forKey:theme];
    NSMutableDictionary *snapshot=[[engine capture:@"beta19 theme" kind:@"manual" error:&error] mutableCopy];
    snapshot[@"fields"]=FieldsThroughBeta19(snapshot);
    [standard setInteger:1 forKey:theme];
    NSDictionary *preview=[engine preview:snapshot modules:[NSSet setWithObject:@"home_theme"]
                                accounts:[NSSet setWithObject:account] error:&error];
    Check(preview && !StandardField(preview,arrow) && [engine prepare:preview error:&error],@"beta19 theme excludes new switches");
    NSMutableDictionary *journal=[[engine.store journal:&error] mutableCopy];
    NSDictionary *current=[engine capture:@"before beta19 upgrade" kind:@"protection" error:&error];
    [journal removeObjectForKey:@"coverRegistryRevision"];
    [journal removeObjectForKey:@"weatherRegistryRevision"];
    [journal removeObjectForKey:@"calendarMemoRegistryRevision"];
    [journal removeObjectForKey:@"calendarImageRegistryRevision"];
    [journal removeObjectForKey:@"appearanceRegistryRevision"];
    journal[@"revision"]=[CSBackupCodec digest:@[FieldsThroughBeta19(current),current[@"assets"]]];
    [standard setBool:YES forKey:arrow];
    Check([engine.store writeJournal:journal error:&error] && [engine applyPending:&error],
          error.description ?: @"prepared beta19 plan accepts later edits to newly registered fields");
    Check([standard integerForKey:theme]==2 && [standard boolForKey:arrow],@"old theme restore preserves the new switch");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],@"finish beta19 handoff");
    [standard removeObjectForKey:theme];
    [standard removeObjectForKey:arrow];
}
static void CheckDesktopLoginBackup(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSString *desktopKey = CSHideDesktopLoginEnabledKey;
    NSString *contactsKey = CSHideContactsSearchBarEnabledKey;
    NSSet *modules = [NSSet setWithObject:@"ui"];
    NSSet *accounts = [NSSet setWithObject:account];
    NSError *error = nil;
    [standard setBool:YES forKey:desktopKey];
    [standard setBool:YES forKey:contactsKey];
    NSDictionary *snapshot = [engine capture:@"desktop login" kind:@"manual" error:&error];
    NSData *exported = [CSBackupCodec encode:snapshot error:&error];
    NSDictionary *portable = exported ? [CSBackupCodec decode:exported error:&error] : nil;
    Check([StandardField(portable, desktopKey)[@"value"] isEqual:@YES], error.description ?: @"export desktop login flag");

    [standard setBool:NO forKey:desktopKey];
    NSDictionary *preview = [engine preview:portable modules:modules accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error] &&
          [standard boolForKey:desktopKey], error.description ?: @"restore desktop login flag from the UI module");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"finish desktop login restore");

    NSMutableDictionary *historical = [snapshot mutableCopy];
    NSMutableArray *fields = [snapshot[@"fields"] mutableCopy];
    [fields removeObject:StandardField(snapshot, desktopKey)];
    historical[@"fields"] = fields;
    [standard setBool:NO forKey:contactsKey];
    preview = [engine preview:historical modules:modules accounts:accounts error:&error];
    Check(preview && !StandardField(preview, desktopKey) && [engine prepare:preview error:&error],
          error.description ?: @"an older UI archive does not target the new preference");
    NSMutableDictionary *journal = [[engine.store journal:&error] mutableCopy];
    Check([journal[@"desktopLoginRegistryRevision"] isEqual:@1], @"new restore plans record the desktop login registry revision");
    [journal removeObjectForKey:@"desktopLoginRegistryRevision"];
    NSDictionary *current = [engine capture:@"before beta31 restart" kind:@"protection" error:&error];
    NSMutableArray *beta31Fields = [current[@"fields"] mutableCopy];
    [beta31Fields removeObject:StandardField(current, desktopKey)];
    journal[@"revision"] = [CSBackupCodec digest:@[beta31Fields, current[@"assets"]]];
    [standard setBool:NO forKey:desktopKey];
    Check([engine.store writeJournal:journal error:&error] && [engine applyPending:&error] &&
          [standard boolForKey:contactsKey] && [[standard objectForKey:desktopKey] isEqual:@NO],
          error.description ?: @"a beta31 prepared restore applies its UI settings and preserves the desktop login edit");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"finish beta31 restore");
    [standard removeObjectForKey:desktopKey];
    [standard removeObjectForKey:contactsKey];
}

static void CheckVideoParseRoundTrip(CSBackupEngine *engine, NSUserDefaults *standard, NSString *account) {
    NSString *videoKey = @"com.wechat.enhance.video_parse.settings";
    NSString *navigationKey = @"com.wechat.tweak.navigation.separator.text";
    NSDictionary *first = @{@"id": @"parse-one", @"name": @"视频接口一",
        @"endpoint": @"https://one.example.net/?mode=video&url=", @"domains": @[@"one.example.com"],
        @"quality": @"standard"};
    NSDictionary *second = @{@"id": @"parse-two", @"name": @"视频接口二",
        @"endpoint": @"https://two.example.net/api?url=", @"domains": @[@"two.example.com", @"three.example.com"],
        @"quality": @"origin"};
    NSDictionary *settings = @{@"automatic": @NO, @"menu": @YES, @"profiles": @[first, second],
        @"activeID": @"parse-two", @"defaultQuality": @"1080"};
    [standard setObject:settings forKey:videoKey];
    [standard setObject:@"original navigation" forKey:navigationKey];

    NSError *error = nil;
    NSDictionary *snapshot = [engine capture:@"video parse round trip" kind:@"manual" error:&error];
    Check(snapshot != nil, error.description ?: @"capture video parse preferences");
    NSData *exported = [CSBackupCodec encode:snapshot error:&error];
    NSDictionary *portable = exported ? [CSBackupCodec decode:exported error:&error] : nil;
    Check(portable && [engine.store importSnapshot:portable error:&error], error.description ?: @"import exported video parse backup");
    NSDictionary *videoField = StandardField(portable, videoKey);
    Check([videoField[@"present"] boolValue] && [videoField[@"value"] isEqual:settings],
          @"export preserves both switches, both API profiles, current profile and quality");

    NSDictionary *changed = @{@"automatic": @YES, @"menu": @NO, @"profiles": @[],
        @"activeID": @"default", @"defaultQuality": @"origin"};
    [standard setObject:changed forKey:videoKey];
    [standard setObject:@"changed navigation" forKey:navigationKey];
    NSSet *accounts = [NSSet setWithObject:account];
    NSSet *videoModules = [NSSet setWithObject:@"video_parse"];
    NSDictionary *preview = [engine preview:portable modules:videoModules accounts:accounts error:&error];
    Check([preview[@"fields"] count] == 1 && StandardField(preview, videoKey) != nil,
          error.description ?: @"the selected video parse module contains its exact preferences");
    Check([engine prepare:preview error:&error] && [engine applyPending:&error],
          error.description ?: @"apply the video parse restore");
    Check([[standard objectForKey:videoKey] isEqual:settings], @"restore reproduces the exact video parse configuration");
    Check([[standard objectForKey:navigationKey] isEqual:@"changed navigation"], @"selected restore preserves other modules");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"complete the video parse restore handoff");

    NSMutableDictionary *historical = [snapshot mutableCopy];
    NSMutableArray *historicalFields = [snapshot[@"fields"] mutableCopy];
    [historicalFields removeObject:StandardField(snapshot, videoKey)];
    historical[@"id"] = NSUUID.UUID.UUIDString;
    historical[@"fields"] = historicalFields;
    NSMutableDictionary *historicalSource = [snapshot[@"source"] mutableCopy];
    historicalSource[@"pluginVersion"] = @"3.1-4-beta12";
    historical[@"source"] = historicalSource;
    NSData *oldExport = [CSBackupCodec encode:historical error:&error];
    NSDictionary *oldPortable = oldExport ? [CSBackupCodec decode:oldExport error:&error] : nil;
    Check(oldPortable && [engine.store importSnapshot:oldPortable error:&error],
          error.description ?: @"import an older backup without video parse preferences");
    NSSet *modules = [NSSet setWithArray:@[@"navigation", @"video_parse"]];
    preview = [engine preview:oldPortable modules:modules accounts:accounts error:&error];
    Check(preview && StandardField(preview, videoKey) == nil, error.description ?: @"old backup omits the video parse restore target");
    Check([engine prepare:preview error:&error] && [engine applyPending:&error],
          error.description ?: @"apply the old backup");
    Check([[standard objectForKey:videoKey] isEqual:settings] &&
          [[standard objectForKey:navigationKey] isEqual:@"original navigation"],
          @"old backup restores navigation and retains local video parse preferences");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"complete the old backup restore handoff");

    [standard setObject:@"beta12 pending navigation" forKey:navigationKey];
    preview = [engine preview:oldPortable modules:modules accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error], error.description ?: @"prepare the cross-version restore fixture");
    NSMutableDictionary *journal = [[engine.store journal:&error] mutableCopy];
    Check([journal[@"guardRegistryRevision"] isEqual:@1] && [journal[@"videoParseRegistryRevision"] isEqual:@1],
          @"prepared fixture uses the current registry markers");
    NSDictionary *current = [engine capture:@"before beta12 restart" kind:@"protection" error:&error];
    NSMutableArray *beta12Fields = [FieldsThroughBeta19(current) mutableCopy];
    [beta12Fields removeObject:StandardField(current, @"com.wechat.enhance.tabbar_style.center_crystal_enabled")];
    [beta12Fields removeObject:StandardField(current, videoKey)];
    [journal removeObjectForKey:@"coverRegistryRevision"];
    [journal removeObjectForKey:@"weatherRegistryRevision"];
    [journal removeObjectForKey:@"calendarMemoRegistryRevision"];
    [journal removeObjectForKey:@"calendarImageRegistryRevision"];
    [journal removeObjectForKey:@"appearanceRegistryRevision"];
    [journal removeObjectForKey:@"videoParseRegistryRevision"];
    journal[@"revision"] = [CSBackupCodec digest:@[beta12Fields, current[@"assets"]]];
    Check([engine.store writeJournal:journal error:&error], error.description ?: @"write a prepared beta12 journal");
    [standard setObject:changed forKey:videoKey];
    [standard setObject:@"conflicting navigation edit" forKey:navigationKey];
    Check(![engine applyPending:&error] && [[engine.store journal:NULL][@"state"] isEqual:@"prepared"] &&
          [[standard objectForKey:navigationKey] isEqual:@"conflicting navigation edit"],
          @"an older plan still rejects edits to settings tracked by its registry");
    [standard setObject:@"beta12 pending navigation" forKey:navigationKey];
    error = nil;
    Check([engine applyPending:&error], error.description ?: @"apply the beta12 plan after upgrading");
    Check([[standard objectForKey:videoKey] isEqual:changed] &&
          [[standard objectForKey:navigationKey] isEqual:@"original navigation"],
          @"upgrading applies the prepared legacy targets and retains later video parse edits");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"complete the prepared beta12 restore handoff");

    NSDictionary *reset = [engine resetSnapshot:&error];
    NSDictionary *resetField = StandardField(reset, videoKey);
    Check(resetField && ![resetField[@"present"] boolValue], error.description ?: @"reset includes video parse preferences");
    preview = [engine preview:reset modules:videoModules accounts:accounts error:&error];
    Check(preview && [engine prepare:preview error:&error] && [engine applyPending:&error],
          error.description ?: @"reset the selected video parse module");
    Check([standard objectForKey:videoKey] == nil &&
          [[standard objectForKey:navigationKey] isEqual:@"original navigation"],
          @"reset removes the video parse overrides and preserves other modules");
    Check([engine finishStartup:&error] && [engine confirmStartup:&error] && [engine applyPending:&error],
          @"complete the video parse reset handoff");
}

int main(void){@autoreleasepool{
 NSURL *root=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
 NSMutableDictionary *defaults=[NSMutableDictionary dictionary],*domains=[NSMutableDictionary dictionary];
 for(NSString *alias in @[@"standard",@"legacy",@"layout"]){NSString *name=[@"backup.test." stringByAppendingString:NSUUID.UUID.UUIDString];domains[alias]=name;defaults[alias]=[[NSUserDefaults alloc]initWithSuiteName:name];}
 NSUserDefaults *standard=defaults[@"standard"],*legacy=defaults[@"legacy"],*layout=defaults[@"layout"];
 CSBackupStore *store=[[CSBackupStore alloc]initWithRoot:[root URLByAppendingPathComponent:@"snapshots"]];
 CSBackupEngine *engine=[[CSBackupEngine alloc]initWithDefaults:defaults domains:domains store:store resources:[root URLByAppendingPathComponent:@"resources"]];
 __block NSString *account=@"alice";engine.context=^{return @{@"account":account,@"epoch":@1,@"installationID":@"test-install",@"pluginVersion":@"test"};};
 NSString *key=@"com.wechat.tweak.navigation.separator.text";
 [standard setObject:@"host-secret" forKey:@"host.account"];[standard setInteger:99 forKey:@"kReceiveTransferTotalCountKey"];
 [standard setObject:@"original" forKey:key];[legacy setBool:YES forKey:@"BackgroundRunEnabled"];[layout setDouble:1.2 forKey:@"global.scale"];
 NSError *error=nil;NSDictionary *snapshot=[engine save:@"original" error:&error];Check(snapshot!=nil,error.description?:@"capture");
 Check([store snapshots:NULL].count==1,@"snapshot listed without an index");
 NSMutableDictionary<NSString *,id> *appearanceValues=[@{
  @"com.wechat.enhance.tabbar_style.swipe_switch":@NO,
  @"com.wechat.enhance.tabbar_style.material":@1,
  @"com.wechat.enhance.tabbar_style.structure":@2,
  @"com.wechat.enhance.tabbar_style.content_width":@300,
  @"com.wechat.enhance.tabbar_style.content_height":@65,
  @"com.wechat.enhance.tabbar_style.function_border_width":@2.5,
  @"com.wechat.enhance.tabbar_style.function_action":@"scan",
  @"com.wechat.enhance.chat_group.show_search_button":@NO,
  @"com.wechat.enhance.chat_group.hide_search_icon":@YES,
  @"com.wechat.enhance.chat_group.region_corner_percent":@0,
  @"com.wechat.enhance.chat_group.region_background_color":[@"light archive" dataUsingEncoding:NSUTF8StringEncoding],
  @"com.wechat.enhance.chat_group.region_background_color_dark":[@"dark archive" dataUsingEncoding:NSUTF8StringEncoding],
 } mutableCopy];
 NSArray *components=@[@"red",@"green",@"blue",@"alpha"],*colorValues=@[@0.12,@0.34,@0.56,@0];
 for(NSString *color in @[@"function_background_color",@"function_icon_color",@"indicator_color"])
  for(NSUInteger i=0;i<components.count;i++)
   appearanceValues[[NSString stringWithFormat:@"com.wechat.enhance.tabbar_style.%@.%@",color,components[i]]]=colorValues[i];
 for(NSString *appearanceKey in appearanceValues){
  NSDictionary *field=StandardField(snapshot,appearanceKey);
  Check(field!=nil&&![field[@"present"] boolValue]&&field[@"value"]==nil,@"unset appearance preference exports as absence");
  Check([standard objectForKey:appearanceKey]==nil,@"capturing defaults leaves the appearance preference unset");
  [standard setObject:appearanceValues[appearanceKey] forKey:appearanceKey];
 }
 NSString *icon=@"com.wechat.enhance.tabbar_style.icon.chat",*stale=[engine.resourceRoot URLByAppendingPathComponent:@"old-icon.png"].path;
 [standard setObject:stale forKey:icon];error=nil;
 NSDictionary *withoutIcon=[engine save:@"native tab icons" error:&error];
 Check(withoutIcon!=nil&&error==nil&&[withoutIcon[@"assets"] count]==0,@"complete backup succeeds with a stale optional tab icon path");
 Check([[withoutIcon[@"warnings"] componentsJoinedByString:@" "] containsString:@"图片文件缺失"],@"missing optional images are explicitly reported to the user");
 Check([[standard objectForKey:icon] isEqual:stale],@"successful backup leaves current preferences unchanged");
 NSData *exported=[CSBackupCodec encode:withoutIcon error:&error];
 Check(exported.length>0,@"backup without custom tab images remains exportable");
 NSDictionary *portableColors=[CSBackupCodec decode:exported error:&error];
 Check(portableColors!=nil,error.description?:@"function colors decode after export");
 for(NSString *appearanceKey in appearanceValues){
  NSDictionary *field=StandardField(portableColors,appearanceKey);
  Check([field[@"present"] boolValue]&&[field[@"value"] isEqual:appearanceValues[appearanceKey]],@"export preserves configured appearance, including false and zero alpha");
  Check([[standard objectForKey:appearanceKey] isEqual:appearanceValues[appearanceKey]],@"export leaves configured appearance unchanged");
 }
 [legacy setBool:NO forKey:@"BackgroundRunEnabled"];[standard setObject:@"changed" forKey:key];[layout setDouble:1.5 forKey:@"global.scale"];
 NSSet *modules=[NSSet setWithArray:[CSBackupRegistry moduleTitles].allKeys];
 NSDictionary *preview=[engine preview:snapshot modules:modules accounts:[NSSet setWithObject:account] error:&error];Check(preview!=nil,error.description?:@"preview");
 Check([engine prepare:preview error:&error],error.description?:@"prepare");
 Check([[standard objectForKey:key]isEqual:@"changed"],@"prepare must not touch active preferences");
 Check([engine applyPending:&error],error.description?:@"apply");
 for(NSString *appearanceKey in appearanceValues)Check([standard objectForKey:appearanceKey]==nil,@"restoring explicit absence removes the current appearance override");
 Check([[standard objectForKey:key]isEqual:@"original"],@"restore registered field");
 Check([layout doubleForKey:@"global.scale"]==1.2,@"restore original suite");Check([legacy boolForKey:@"BackgroundRunEnabled"],@"restore legacy suite");
 Check([[standard objectForKey:@"host.account"]isEqual:@"host-secret"],@"host account preserved");
 Check([standard integerForKey:@"kReceiveTransferTotalCountKey"]==99,@"payment counter preserved");
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error],@"durable handoff before consumers");Check([engine applyPending:&error],@"committed recovery idempotent");
 [standard setObject:@"newer" forKey:key];preview=[engine preview:snapshot modules:modules accounts:[NSSet setWithObject:account] error:&error];
 [standard setObject:@"newest" forKey:key];Check(![engine prepare:preview error:&error],@"stale preview rejected");
 preview=[engine preview:snapshot modules:modules accounts:[NSSet setWithObject:account] error:&error];Check([engine prepare:preview error:&error],@"prepare new preview");
 account=@"bob";Check(![engine applyPending:&error],@"account change blocks restore");Check([[standard objectForKey:key]isEqual:@"newest"],@"account failure leaves active data");
 Check([engine cancelPending:&error],@"cancel prepared plan");account=@"alice";
 NSDictionary *reset=[engine resetSnapshot:&error];preview=[engine preview:reset modules:[NSSet setWithObject:@"navigation"] accounts:[NSSet setWithObject:account] error:&error];
 Check([engine prepare:preview error:&error],@"prepare module reset");Check([engine applyPending:&error],@"apply module reset");Check([standard objectForKey:key]==nil,@"explicit absence deletes only covered field");Check([layout doubleForKey:@"global.scale"]==1.2,@"unselected module preserved");
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error],@"finish navigation reset before the function color restore");
 NSSet *appearanceModules=[NSSet setWithArray:@[@"tabbar",@"groups"]];
 preview=[engine preview:portableColors modules:appearanceModules accounts:[NSSet setWithObject:account] error:&error];
 Check(preview!=nil,error.description?:@"preview exported function colors");
 Check([engine prepare:preview error:&error],error.description?:@"prepare exported function colors");
 for(NSString *appearanceKey in appearanceValues)Check([standard objectForKey:appearanceKey]==nil,@"preparing appearance restore leaves current defaults untouched");
 Check([engine applyPending:&error],error.description?:@"restore exported function colors");
 for(NSString *appearanceKey in appearanceValues)Check([[standard objectForKey:appearanceKey] isEqual:appearanceValues[appearanceKey]],@"restore reapplies each saved tabbar and group appearance value");
 Check([standard objectForKey:key]==nil&&[layout doubleForKey:@"global.scale"]==1.2,@"function color restore preserves unselected modules");
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error],@"finish function color restore before reset");
 reset=[engine resetSnapshot:&error];
 for(NSString *appearanceKey in appearanceValues){NSDictionary *field=StandardField(reset,appearanceKey);Check(field!=nil&&![field[@"present"] boolValue],@"module reset includes each appearance setting as absence");}
 preview=[engine preview:reset modules:appearanceModules accounts:[NSSet setWithObject:account] error:&error];
 Check(preview!=nil,error.description?:@"preview function color reset");
 Check([engine prepare:preview error:&error],error.description?:@"prepare function color reset");
 Check([engine applyPending:&error],error.description?:@"apply function color reset");
 for(NSString *appearanceKey in appearanceValues)Check([standard objectForKey:appearanceKey]==nil,@"module reset removes the appearance override");
 Check([[standard objectForKey:@"host.account"] isEqual:@"host-secret"]&&[standard integerForKey:@"kReceiveTransferTotalCountKey"]==99,@"function color reset preserves host identity and payment history");
 Check([engine finishStartup:&error]&&[engine confirmStartup:&error]&&[engine applyPending:&error],@"finish color reset before retired guard compatibility cases");
 CheckListRoundTrip(engine,standard,account);
 CheckVideoParseRoundTrip(engine,standard,account);
 CheckDesktopLoginBackup(engine,standard,account);
 CheckBeta19AppearanceUpgrade(engine,standard,account);
 CheckCalendarImageUpgrade(engine,standard,account);
 CheckCalendarMemoRestore(engine,standard,account);
 CheckTimeMachineRestore(engine,standard,account);
 CheckAppearanceAndStatisticsRoundTrip(engine,standard,account);
 CheckRetiredGuardCompatibility(engine,standard,key);
 for(NSString *alias in defaults)[defaults[alias] removePersistentDomainForName:domains[alias]];
 [NSFileManager.defaultManager removeItemAtURL:root error:NULL];printf("Backup engine: %lu checks passed\n",(unsigned long)checks);
}return 0;}
