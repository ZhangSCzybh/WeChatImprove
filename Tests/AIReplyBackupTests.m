#import <Foundation/Foundation.h>
#import "CSAIReplyStore.h"
#import "CSScheduledTaskStore.h"
#import "CSBackupEngine.h"
#import "CSBackupRegistry.h"
#import "CSBackupCodec.h"
#import "CSBackupManager.h"
#import "CSBackupRestoreDiagnostics.h"
static NSUInteger checks;
#define CHECK(c) do{checks++;if(!(c)){NSLog(@"FAIL %d %s",__LINE__,#c);exit(1);}}while(0)
static NSDictionary *AIField(NSDictionary *snapshot){for(NSDictionary *field in snapshot[@"fields"])if([field[@"domain"] isEqual:CSAIReplyBackupDomain])return field;return nil;}
// Execute the real facade boundaries on a background queue with the real Store and Engine.
@interface AIBackupBoundary : NSObject
@property(nonatomic) CSBackupEngine *engine;
@property(nonatomic) NSString *status;
- (void)performRestore:(NSString *)stage work:(id(^)(NSError **))work completion:(CSBackupCompletion)completion;
- (BOOL)validateColors:(NSDictionary *)snapshot error:(NSError **)error;
- (void)preview:(NSDictionary *)snapshot modules:(NSSet *)modules accounts:(NSSet *)accounts completion:(CSBackupCompletion)completion;
- (void)prepare:(NSDictionary *)preview completion:(CSBackupCompletion)completion;
@end
@implementation AIBackupBoundary
- (void)performRestore:(NSString *)stage work:(id(^)(NSError **))work completion:(CSBackupCompletion)completion {
    (void)stage;dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{CHECK(!NSThread.isMainThread);NSError *error=nil;id result=work(&error);dispatch_async(dispatch_get_main_queue(),^{completion(result,error);});});
}
- (BOOL)validateColors:(NSDictionary *)snapshot error:(NSError **)error {(void)snapshot;(void)error;return YES;}
#import "AIBackupManagerBoundary.h"
@end
static void Wait(BOOL(^done)(void)) {NSDate *limit=[NSDate dateWithTimeIntervalSinceNow:5];while(!done()&&limit.timeIntervalSinceNow>0)[NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.002]];CHECK(done());}
static void HistoryRestoreBoundary(NSURL *root) {
    NSString *suite=[@"ai.history.restore." stringByAppendingString:NSUUID.UUID.UUIDString];NSUserDefaults *defaults=[[NSUserDefaults alloc]initWithSuiteName:suite];
    CSBackupEngine *engine=[[CSBackupEngine alloc]initWithDefaults:@{@"standard":defaults} domains:@{@"standard":suite} store:[[CSBackupStore alloc]initWithRoot:[root URLByAppendingPathComponent:@"BackupV2"]] resources:root];
    engine.context=^{return @{@"account":@"alice",@"epoch":@1,@"installationID":@"isolated-history-test",@"pluginVersion":@"test"};};
    NSURL *url=CSAIReplyFileURL(root,@"alice");CSAIReplyStore *live=[[CSAIReplyStore alloc]initWithURL:url account:@"alice"];NSError *error=nil;
    CHECK([live load]);CHECK([live saveConfiguration:live.configuration error:&error]);NSDictionary *snapshot=[engine capture:@"before completed reply" kind:@"manual" error:&error];CHECK(snapshot!=nil);
    __block BOOL accepted=NO;[live appendHistory:@{@"date":NSDate.date,@"conversation":@"friend",@"preset":@"default",@"result":@"submitted",@"detail":@"已完成"} completion:^(BOOL ok,NSError *failure){CHECK(ok&&!failure);accepted=YES;}];Wait(^BOOL{return accepted;});
    CHECK(live.history.count==1);CHECK([[CSAIReplyStore readStateAtURL:url account:@"alice" error:NULL][@"history"] count]==0);
    AIBackupBoundary *boundary=[AIBackupBoundary new];boundary.engine=engine;__block NSDictionary *preview=nil;__block BOOL finished=NO;
    [boundary preview:snapshot modules:[NSSet setWithObject:@"ai_reply"] accounts:[NSSet setWithObject:@"alice"] completion:^(id result,NSError *failure){CHECK(result&&!failure);preview=result;finished=YES;}];Wait(^BOOL{return finished;});
    CHECK([[CSAIReplyStore readStateAtURL:url account:@"alice" error:NULL][@"history"] count]==1);
    finished=NO;[boundary prepare:preview completion:^(id result,NSError *failure){CHECK(result&&!failure);finished=YES;}];Wait(^BOOL{return finished;});
    // No new reply is admitted. The original one-second timer must not invalidate the plan.
    NSDate *afterTimer=[NSDate dateWithTimeIntervalSinceNow:1.1];while(afterTimer.timeIntervalSinceNow>0)[NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:.005]];
    CHECK([engine applyPending:&error]);CHECK([engine finishStartup:&error]);CHECK([engine confirmStartup:&error]);CHECK([engine cancelPending:&error]);
    [live invalidate];[defaults removePersistentDomainForName:suite];
}

static void MultiModelBackupRoundTrip(CSBackupEngine *engine, NSURL *url, NSString *account, NSDictionary *legacy) {
    NSError *error = nil;
    CSAIReplyStore *store = [[CSAIReplyStore alloc] initWithURL:url account:account];
    CHECK([store load]);
    NSMutableDictionary *first = [CSAIModelProfiles(legacy).firstObject mutableCopy];
    NSMutableDictionary *second = [first mutableCopy];
    second[@"id"] = @"backup-second";
    second[@"name"] = @"备用模型";
    second[@"model"] = @"second-model";
    second[@"endpoint"] = @"https://backup-second.example.invalid/chat";
    second[@"credentialRevision"] = @"second-model-key-slot";
    second[@"verifiedConnection"] = CSAIConnectionIdentifier(second);
    [second removeObjectForKey:@"legacySelection"];
    NSDictionary *configuration = CSAIConfigurationWithModels(legacy, @[first, second], second[@"id"]);
    CHECK([store saveConfiguration:configuration error:&error]);

    NSDictionary *snapshot = [engine capture:@"Multiple models" kind:@"manual" error:&error];
    CHECK(snapshot);
    NSDictionary *portable = AIField(snapshot)[@"value"];
    CHECK(CSAIReplyValidateState(portable, account, &error));
    NSArray *profiles = CSAIModelProfiles(portable[@"configuration"]);
    CHECK(profiles.count == 2 && [CSAISelectedModel(portable[@"configuration"])[@"id"] isEqual:second[@"id"]]);
    CHECK([profiles.firstObject[@"name"] isEqual:first[@"name"]] && [profiles.lastObject[@"name"] isEqual:second[@"name"]]);
    for (NSDictionary *model in profiles) {
        CHECK(!model[@"credentialRevision"] && !model[@"verifiedConnection"] && !model[@"verifiedAt"] && !model[@"legacySelection"]);
        CHECK([CSAIProvider(model) isEqual:@"bailian"] && [CSAISearchMode(model) isEqual:@"always"]);
    }
    NSData *encoded = [CSBackupCodec encode:snapshot error:&error];
    CHECK(encoded);
    NSString *raw = [[NSString alloc] initWithData:encoded encoding:NSISOLatin1StringEncoding];
    CHECK(![raw containsString:first[@"credentialRevision"]] && ![raw containsString:second[@"credentialRevision"]]);

    NSDictionary *preview = [engine preview:snapshot modules:[NSSet setWithObject:@"ai_reply"]
        accounts:[NSSet setWithObject:account] error:&error];
    CHECK(preview && [engine prepare:preview error:&error]);
    CHECK([engine applyPending:&error]);
    CHECK([engine finishStartup:&error]);
    CHECK([engine confirmStartup:&error]);
    CHECK([engine cancelPending:&error]);
    CHECK([store load]);
    NSDictionary *restored = store.configuration;
    CHECK(![restored[@"enabled"] boolValue] && ![restored[@"credentialRevision"] length] && ![restored[@"verifiedConnection"] length]);
    CHECK([CSAIModelProfiles(restored) isEqual:profiles]);
    CHECK([CSAISelectedModel(restored)[@"id"] isEqual:second[@"id"]] && !CSAIModelHasConnection(CSAISelectedModel(restored)));
    CHECK([restored[@"conversations"] isEqual:legacy[@"conversations"]]);
}

int main(int argc,const char **argv){@autoreleasepool{
    CHECK(argc==2);NSURL *root=[NSURL fileURLWithPath:@(argv[1]) isDirectory:YES];NSString *suite=[@"ai.backup.tests." stringByAppendingString:NSUUID.UUID.UUIDString];NSUserDefaults *defaults=[[NSUserDefaults alloc]initWithSuiteName:suite];
    CSBackupEngine *engine=[[CSBackupEngine alloc]initWithDefaults:@{@"standard":defaults} domains:@{@"standard":suite} store:[[CSBackupStore alloc]initWithRoot:[root URLByAppendingPathComponent:@"BackupV2"]] resources:root];
    __block NSString *account=@"alice";engine.context=^{return @{@"account":account,@"epoch":@1,@"installationID":@"isolated-test",@"pluginVersion":@"2.0-25-ai"};};NSError *error=nil;
    CHECK(!AIField([engine capture:@"before" kind:@"manual" error:&error]));
    NSURL *url=CSAIReplyFileURL(root,account);CSAIReplyStore *live=[[CSAIReplyStore alloc]initWithURL:url account:account];CHECK([live load]);NSMutableDictionary *config=[live.configuration mutableCopy];
    config[@"enabled"]=@YES;config[@"endpoint"]=@"https://example.invalid/v1/chat/completions";config[@"model"]=@"test-model";config[@"credentialRevision"]=@"local-key-slot";
    config[@"provider"]=@"bailian";config[@"imageEnabled"]=@YES;config[@"searchMode"]=@"always";config[@"thinkingEnabled"]=@YES;config[@"verifiedConnection"]=CSAIConnectionIdentifier(config);config[@"verifiedAt"]=NSDate.date;
    config[@"conversations"]=@{@"friend":@{@"enabled":@YES,@"presetID":@""},@"room@chatroom":@{@"enabled":@YES,@"presetID":@"",@"allowUnmentioned":@YES},@"legacy@chatroom":@{@"enabled":@YES,@"presetID":@""}};CHECK([live saveConfiguration:config error:&error]);CHECK([live claimMessageIDs:@[@"private-message-identity"] error:&error]);
    CHECK(([live appendHistory:@{@"date":NSDate.date,@"conversation":@"friend",@"preset":@"default",@"result":@"submitted",@"detail":@"已提交微信"} error:&error]));
    NSDictionary *snapshot=[engine capture:@"AI backup" kind:@"manual" error:&error];if(!snapshot)NSLog(@"capture failed: %@",error);CHECK(snapshot!=nil);NSDictionary *field=AIField(snapshot),*portable=field[@"value"],*portableConfig=portable[@"configuration"];
    CHECK([CSBackupRegistry.moduleTitles[@"ai_reply"] isEqual:@"AI 自动回复"]);CHECK([portableConfig[@"enabled"] boolValue]);CHECK(!portableConfig[@"credentialRevision"] && !portableConfig[@"verifiedConnection"] && !portableConfig[@"verifiedAt"]);CHECK(!portable[@"handled"] && !portable[@"history"]);
    CHECK([portableConfig[@"conversations"][@"room@chatroom"][@"allowUnmentioned"] boolValue]);CHECK(![portableConfig[@"conversations"][@"legacy@chatroom"][@"allowUnmentioned"] boolValue]);
    CHECK([CSAIProvider(portableConfig) isEqual:@"bailian"] && [CSAISearchMode(portableConfig) isEqual:@"always"]);CHECK([portableConfig[@"imageEnabled"] boolValue] && [portableConfig[@"thinkingEnabled"] boolValue]);CHECK(!portableConfig[@"apiKey"] && !portableConfig[@"imageData"]);
    NSData *encoded=[CSBackupCodec encode:snapshot error:&error];CHECK(encoded!=nil);NSString *raw=[[NSString alloc]initWithData:encoded encoding:NSISOLatin1StringEncoding];CHECK(![raw containsString:@"private-message-identity"]);CHECK(![raw containsString:@"local-key-slot"]);
    NSDictionary *manual=[engine save:@"before claim" error:&error];CHECK(manual!=nil);CHECK([live claimMessageIDs:@[@"another-identity"] error:&error]);NSDictionary *afterClaim=[engine save:@"after claim" error:&error];
    CHECK(afterClaim&&![manual[@"id"] isEqual:afterClaim[@"id"]]&&[afterClaim[@"kind"] isEqual:@"manual"]);CHECK([AIField(manual)[@"value"] isEqual:AIField(afterClaim)[@"value"]]);
    NSSet *modules=[NSSet setWithObject:@"ai_reply"],*accounts=[NSSet setWithObject:@"alice"];
    NSDictionary *preview=[engine preview:snapshot modules:modules accounts:accounts error:&error];CHECK(preview!=nil);CHECK([preview[@"changes"] count]==1);NSDictionary *restoredConfig=preview[@"fields"][0][@"value"][@"configuration"];CHECK(![restoredConfig[@"enabled"] boolValue]);CHECK(![restoredConfig[@"credentialRevision"] length]);CHECK(![restoredConfig[@"verifiedConnection"] length]);
    CHECK([CSAIProvider(restoredConfig) isEqual:@"bailian"] && [CSAISearchMode(restoredConfig) isEqual:@"always"]);CHECK([restoredConfig[@"imageEnabled"] boolValue] && [restoredConfig[@"thinkingEnabled"] boolValue]);
    // A new claim after preview invalidates the protected runtime before-image.
    CHECK([live claimMessageIDs:@[@"during-preview"] error:&error]);CHECK(![engine prepare:preview error:&error]);
    preview=[engine preview:snapshot modules:modules accounts:accounts error:&error];CHECK([engine prepare:preview error:&error]);NSDictionary *before=[CSAIReplyStore readStateAtURL:url account:@"alice" error:&error];CHECK([[engine.store journal:NULL][@"before"][0][@"value"] isEqual:before]);
    CHECK([engine applyPending:&error]);CHECK([engine cancelPending:&error]);
    CHECK([[CSAIReplyStore readStateAtURL:url account:@"alice" error:&error] isEqual:before]);
    preview=[engine preview:snapshot modules:modules accounts:accounts error:&error];CHECK([engine prepare:preview error:&error]);
    CHECK([engine applyPending:&error]);CHECK([engine finishStartup:&error]);CHECK([engine confirmStartup:&error]);CHECK([engine cancelPending:&error]);
    NSDictionary *restored=[CSAIReplyStore readStateAtURL:url account:@"alice" error:&error];CHECK(![restored[@"configuration"][@"enabled"] boolValue]);CHECK([restored[@"handled"] count]==0 && [restored[@"history"] count]==0);CHECK([restored[@"configuration"][@"conversations"] isEqual:config[@"conversations"]]);
    CSAIReplyStore *reloaded=[[CSAIReplyStore alloc]initWithURL:url account:@"alice"];CHECK([reloaded load]);CHECK([reloaded.configuration[@"conversations"][@"room@chatroom"][@"allowUnmentioned"] boolValue]);CHECK(![reloaded.configuration[@"conversations"][@"legacy@chatroom"][@"allowUnmentioned"] boolValue]);
    CHECK([CSAIProvider(reloaded.configuration) isEqual:@"bailian"] && [CSAISearchMode(reloaded.configuration) isEqual:@"always"]);CHECK([reloaded.configuration[@"imageEnabled"] boolValue] && [reloaded.configuration[@"thinkingEnabled"] boolValue]);CHECK(![reloaded.configuration[@"credentialRevision"] length] && ![reloaded.configuration[@"verifiedConnection"] length]);
    // A genuine older-format AI snapshot omits capability fields and restores with safe defaults.
    NSMutableDictionary *legacyConfig=[config mutableCopy];for(NSString *key in @[@"provider",@"imageEnabled",@"searchMode",@"thinkingEnabled"])[legacyConfig removeObjectForKey:key];
    legacyConfig[@"verifiedConnection"]=CSAIConnectionIdentifier(legacyConfig);CHECK([reloaded saveConfiguration:legacyConfig error:&error]);
    NSDictionary *legacySnapshot=[engine capture:@"Legacy AI capabilities" kind:@"manual" error:&error];CHECK(legacySnapshot!=nil);NSDictionary *legacyPortable=AIField(legacySnapshot)[@"value"][@"configuration"];
    CHECK(!legacyPortable[@"provider"] && !legacyPortable[@"imageEnabled"] && !legacyPortable[@"searchMode"] && !legacyPortable[@"thinkingEnabled"]);
    preview=[engine preview:legacySnapshot modules:modules accounts:accounts error:&error];CHECK(preview!=nil);restoredConfig=preview[@"fields"][0][@"value"][@"configuration"];
    CHECK([CSAIProvider(restoredConfig) isEqual:@"openai-compatible"] && [CSAISearchMode(restoredConfig) isEqual:@"off"]);CHECK(![restoredConfig[@"imageEnabled"] boolValue] && ![restoredConfig[@"thinkingEnabled"] boolValue]);
    CHECK([engine prepare:preview error:&error]);CHECK([engine applyPending:&error]);CHECK([engine finishStartup:&error]);CHECK([engine confirmStartup:&error]);CHECK([engine cancelPending:&error]);
    NSDictionary *legacyRestored=[CSAIReplyStore readStateAtURL:url account:@"alice" error:&error];CHECK(![legacyRestored[@"configuration"][@"enabled"] boolValue]);CHECK(![legacyRestored[@"configuration"][@"credentialRevision"] length] && ![legacyRestored[@"configuration"][@"verifiedConnection"] length]);CHECK([legacyRestored[@"handled"] count]==0 && [legacyRestored[@"history"] count]==0);
    CHECK([CSAIProvider(legacyRestored[@"configuration"]) isEqual:@"openai-compatible"] && [CSAISearchMode(legacyRestored[@"configuration"]) isEqual:@"off"]);CHECK(![legacyRestored[@"configuration"][@"imageEnabled"] boolValue] && ![legacyRestored[@"configuration"][@"thinkingEnabled"] boolValue]);
    // Restoration cannot cross accounts; the existing file remains byte-for-byte intact.
    NSData *saved=[NSData dataWithContentsOfURL:url];account=@"bob";CHECK(![engine preview:snapshot modules:modules accounts:accounts error:&error]);CHECK([[NSData dataWithContentsOfURL:url] isEqual:saved]);account=@"alice";
    // An older snapshot has no AI module and cannot reset AI as a side effect.
    NSMutableDictionary *old=[snapshot mutableCopy];NSMutableArray *fields=[snapshot[@"fields"] mutableCopy];[fields removeObject:field];old[@"fields"]=fields;[old removeObjectForKey:@"integrity"];
    CHECK([engine preview:old modules:[NSSet setWithObject:@"entry"] accounts:accounts error:&error]!=nil);CHECK([[NSData dataWithContentsOfURL:url] isEqual:saved]);
    MultiModelBackupRoundTrip(engine,url,account,config);
    // Reset is scoped to the present account, with a protection snapshot before applying.
    NSDictionary *reset=[engine resetSnapshot:&error];CHECK(reset!=nil);preview=[engine preview:reset modules:modules accounts:accounts error:&error];CHECK(preview!=nil);CHECK([engine prepare:preview error:&error]);CHECK([engine applyPending:&error]);CHECK([engine finishStartup:&error]);CHECK([engine confirmStartup:&error]);CHECK([engine cancelPending:&error]);CHECK(![NSFileManager.defaultManager fileExistsAtPath:url.path]);
    HistoryRestoreBoundary([root URLByAppendingPathComponent:@"completed-history-regression"]);
    [defaults removePersistentDomainForName:suite];printf("AI reply backup: %lu checks passed\n",(unsigned long)checks);return 0;
}}
