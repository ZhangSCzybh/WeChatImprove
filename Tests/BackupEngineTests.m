#import <Foundation/Foundation.h>
#import "CSBackupEngine.h"
#import "CSBackupCodec.h"
#import "CSBackupRegistry.h"
static NSUInteger checks;
static void Check(BOOL ok,NSString *message){checks++;if(!ok){fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1);}}
static NSDictionary *StandardField(NSDictionary *snapshot,NSString *key){
 for(NSDictionary *field in snapshot[@"fields"])if([field[@"domain"] isEqual:@"standard"]&&[field[@"key"] isEqual:key])return field;
 return nil;
}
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
 CheckRetiredGuardCompatibility(engine,standard,key);
 for(NSString *alias in defaults)[defaults[alias] removePersistentDomainForName:domains[alias]];
 [NSFileManager.defaultManager removeItemAtURL:root error:NULL];printf("Backup engine: %lu checks passed\n",(unsigned long)checks);
}return 0;}
