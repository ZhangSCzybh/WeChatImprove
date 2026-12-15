#import "CSBackupEngine.h"
#import "CSBackupRegistry.h"
#import "CSVideoParsePreferences.h"
#import "CSCalendarProfile.h"
#import "CSCalendarMemoSchema.h"
#import "CSTimeBook.h"
#import "CSTimeJournalSchema.h"
#import "CSUICleanPreferences.h"
#import "CSBackupCodec.h"
#import "CSBackupAssets.h"
#import "CSBackupMutation.h"
#import "CSManagedImageFile.h"
#import "CSBackupRestoreDiagnostics.h"
#import "CSScheduledTaskStore.h"
#import "CSAIReplyStore.h"
#import "CSGroupChatStore.h"
#import "CSAutomationStore.h"
#import <sys/stat.h>

#if TARGET_OS_IPHONE
#define CSBackupCheckpoint(engine, point) ((void)0)
#else
#define CSBackupCheckpoint(engine, point) do { \
    void (^callback)(NSString *) = (engine).checkpoint; \
    if (callback) callback(point); \
} while (0)
#endif

static NSString *const Profiles=@"com.wechat.enhance.chat_group.account_profiles";
static NSString *const Selection=@"com.wechat.enhance.chat_group.selection.";
static BOOL EngineFail(NSError **error,NSString *message){if(error)*error=CSBackupFailure(message);return NO;}
static BOOL HasRuntimeFields(NSArray *fields) {for(NSDictionary *field in fields)if([field[@"domain"] isEqual:CSScheduledTaskBackupDomain] || [field[@"domain"] isEqual:CSAIReplyBackupDomain])return YES;return NO;}
static NSString *Revision(NSDictionary *snapshot, BOOL runtime) {
    if(runtime&&(snapshot[@"scheduledTaskRevision"] || snapshot[@"aiReplyRevision"]))return [CSBackupCodec digest:@[snapshot[@"fields"],snapshot[@"assets"],snapshot[@"scheduledTaskRevision"]?:@"",snapshot[@"aiReplyRevision"]?:@"",snapshot[@"resetRawRevision"]?:@"",snapshot[@"missingAssets"]?:@[]]];
    if(snapshot[@"resetRawRevision"])return [CSBackupCodec digest:@[snapshot[@"fields"],snapshot[@"assets"],snapshot[@"resetRawRevision"],snapshot[@"missingAssets"]?:@[]]];
    return [CSBackupCodec digest:@[snapshot[@"fields"],snapshot[@"assets"]]];
}
static BOOL IsReset(NSDictionary *snapshot) {return [snapshot[@"operation"] isEqual:@"reset"];}
static NSString *Identity(NSDictionary *f){return [NSString stringWithFormat:@"%@/%@",f[@"domain"],f[@"key"]];}
static BOOL RetiredGuardField(NSDictionary *field){return [CSBackupRegistry isRetiredClientGuardDomain:field[@"domain"] key:field[@"key"]];}
static BOOL HasRetiredGuardFields(NSArray *fields){for(NSDictionary *field in fields)if(RetiredGuardField(field))return YES;return NO;}
static BOOL JournalIncludesKeys(NSDictionary *journal, NSSet *keys) {
    for (NSString *part in @[@"before", @"after"])
        for (NSDictionary *field in journal[part])
            if ([field[@"domain"] isEqual:@"standard"] && [keys containsObject:field[@"key"]]) return YES;
    return NO;
}
// Recreate the field set hashed by earlier prepared transactions. Never omit
// a key that the transaction itself reads or writes.
static NSMutableSet *EarlierRegistryExclusions(NSDictionary *journal) {
    NSMutableSet *excluded=[NSMutableSet set];
    if (!journal[@"guardRegistryRevision"]) return excluded;
    NSSet *video=[NSSet setWithObject:CSVideoParseSettingsPreferenceKey];
    if (!journal[@"videoParseRegistryRevision"] && !JournalIncludesKeys(journal,video)) [excluded unionSet:video];
    if (!journal[@"appearanceRegistryRevision"]) {
        NSMutableSet *added=[NSMutableSet setWithArray:@[@"com.wechat.enhance.home.icon_background",
            @"com.wechat.enhance.home.disclosure_arrow",@"com.wechat.enhance.friend_check.progress_position",
            @"com.wechat.enhance.message_statistics.enabled"]];
        [added addObjectsFromArray:[CSBackupRegistry statisticsKeysForAccount:journal[@"account"]]];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (!journal[@"calendarImageRegistryRevision"]) {
        NSSet *added=[NSSet setWithArray:@[CSCalendarImageEnabledKey,CSCalendarEnabledKey,CSCalendarAboveKey,CSCalendarImagePathKey]];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (!journal[@"calendarMemoRegistryRevision"]) {
        NSMutableSet *added=[NSMutableSet setWithArray:@[CSCalendarTopGapKey,CSCalendarBottomGapKey,CSCalendarTodayRGBKey]];
        NSString *memoKey=CSCalendarMemoOwnerKey(journal[@"account"]);
        if (memoKey) [added addObject:memoKey];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (!journal[@"weatherRegistryRevision"]) {
        NSSet *added=[NSSet setWithArray:@[CSWeatherEnabledKey, CSWeatherStyleKey, CSWeatherSourceKey, CSWeatherCityKey,
                                         CSWeatherCountKey, CSWeatherAirKey, CSWeatherRemindKey]];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (![journal[@"weatherRegistryRevision"] isEqual:@2]) {
        NSSet *added=[NSSet setWithObject:CSWeatherDetailCountKey];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (!journal[@"coverRegistryRevision"]) {
        NSMutableSet *added=[NSMutableSet setWithArray:@[CSCalendarShowEventsKey, CSCalendarMessageMemoKey, CSCalendarRecognizeTimeKey]];
        NSString *key=CSCalendarProfileKey(journal[@"account"]);
        if (key) [added addObject:key];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    if (!journal[@"timeRegistryRevision"]) {
        NSMutableSet *added=[NSMutableSet setWithObject:CSTimeOptionsKey];
        NSString *book=CSTimeBookKey(journal[@"account"]);
        if (book) [added addObject:book];
        if (!JournalIncludesKeys(journal,added)) [excluded unionSet:added];
    }
    NSSet *desktopLogin = [NSSet setWithObject:CSHideDesktopLoginEnabledKey];
    if (!journal[@"desktopLoginRegistryRevision"] && !JournalIncludesKeys(journal, desktopLogin))
        [excluded unionSet:desktopLogin];
    return excluded;
}
static NSString *StartupSession(void){static NSString *identifier;static dispatch_once_t once;dispatch_once(&once,^{identifier=NSUUID.UUID.UUIDString;});return identifier;}
@interface CSBackupEngine ()
@property(nonatomic) NSDictionary<NSString *,NSUserDefaults *> *defaults;
@property(nonatomic) NSDictionary<NSString *,NSString *> *domains;
@property(nonatomic,readwrite) NSDictionary *appliedContext;
@property(nonatomic) NSDictionary *activationRecord;
@property(nonatomic,readwrite) NSError *recoveryNotice;
@end
@implementation CSBackupEngine
- (instancetype)initWithDefaults:(NSDictionary *)defaults domains:(NSDictionary *)domains store:(CSBackupStore *)store resources:(NSURL *)resources {
    if((self=[super init])){_defaults=defaults;_domains=domains;_store=store;_resourceRoot=resources;_context=^{return @{@"account":@"",@"installationID":@"",@"pluginVersion":@""};};}return self;
}
- (id)runRestoreStage:(NSString *)stage category:(CSBackupRestoreErrorCode)category details:(NSDictionary *)details work:(id(^)(NSError **))work error:(NSError **)error {
    NSMutableDictionary *context=[@{@"resourceRoot":self.resourceRoot.path} mutableCopy];[context addEntriesFromDictionary:details];
    [self.store recordRestoreStage:stage status:@"started" error:nil details:context];
    NSError *failure=nil;id result=nil;
    @try {result=work(&failure);}
    @catch(NSException *exception){
        NSError *caught=CSBackupRestoreError(CSBackupFailure(exception.reason?:@"恢复操作异常中断"),stage,category,self.store.root.path);
        [self.store recordRestoreStage:stage status:@"failed" error:caught details:context];@throw;
    }
    if(!result)failure=CSBackupRestoreError(failure,stage,category,self.store.root.path);
    [self.store recordRestoreStage:stage status:result?@"ok":@"failed" error:result?nil:failure details:context];
    if(!result&&error)*error=failure;return result;
}
- (NSDictionary *)preview:(NSDictionary *)snapshot modules:(NSSet *)modules accounts:(NSSet *)accounts error:(NSError **)error {
    return [self runRestoreStage:@"validate" category:CSBackupRestoreValidation details:@{@"snapshotID":snapshot[@"id"]?:@""}
        work:^id(NSError **failure){return [self previewContent:snapshot modules:modules accounts:accounts error:failure];} error:error];
}
- (BOOL)prepare:(NSDictionary *)preview error:(NSError **)error {
    BOOL ok=[self runRestoreStage:@"prepare" category:CSBackupRestoreState details:@{@"snapshotID":preview[@"snapshot"][@"id"]?:@""}
        work:^id(NSError **failure){return [self prepareContent:preview error:failure]?@YES:nil;} error:error]!=nil;
    if(ok)[self.store recordRestoreStage:@"prepared" status:@"restart-required" error:nil details:@{}];return ok;
}
- (BOOL)applyPending:(NSError **)error {
    NSError *failure=nil;BOOL ok=[self runRestoreStage:@"apply" category:CSBackupRestoreState details:@{}
        work:^id(NSError **cause){return [self applyPendingContent:cause]?@YES:nil;} error:&failure]!=nil;
    if(!ok){
        NSMutableDictionary *journal=[[self.store journal:NULL] mutableCopy];
        id attempt=journal[@"startupAttempt"];
        if([journal[@"state"] isEqual:@"prepared"]&&[attempt isKindOfClass:NSDictionary.class]&&[attempt[@"sessionID"] isEqual:StartupSession()]&&[self validJournal:journal error:NULL]){
            NSString *reason=failure.localizedDescription?:@"上次启动未完成恢复前检查";
            journal[@"startupFailure"]=[reason substringToIndex:MIN(reason.length,(NSUInteger)2048)];
            NSError *recordError=nil;if(![self.store writeJournal:journal error:&recordError])
                [self.store recordRestoreStage:@"attempt-failure" status:@"failed" error:recordError details:@{}];
        }
        if(error)*error=failure;
    }return ok;
}
- (BOOL)finishStartup:(NSError **)error {
    return [self runRestoreStage:@"verify" category:CSBackupRestoreState details:@{}
        work:^id(NSError **failure){return [self finishStartupContent:failure]?@YES:nil;} error:error]!=nil;
}
- (BOOL)confirmStartup:(NSError **)error {
    return [self runRestoreStage:@"activation" category:CSBackupRestoreStorage details:@{}
        work:^id(NSError **failure){return [self confirmStartupContent:failure]?@YES:nil;} error:error]!=nil;
}
- (BOOL)cancelPending:(NSError **)error {
    return [self runRestoreStage:@"cancel" category:CSBackupRestoreState details:@{}
        work:^id(NSError **failure){return [self cancelPendingContent:failure]?@YES:nil;} error:error]!=nil;
}
- (NSArray *)preferenceFieldsForAccount:(NSString *)account excluding:(NSSet *)excluded error:(NSError **)error {
    __block NSArray *fields=nil;__block NSError *readError=nil;
    void (^read)(void)=^{fields=[self readRawFieldsForAccount:account excluding:excluded error:&readError];};
    if(!self.readPreferencesOnMain||NSThread.isMainThread)read();
    else dispatch_sync(dispatch_get_main_queue(),read);
    if(!fields&&error)*error=readError;return fields;
}
- (NSArray *)rawFieldsForAccount:(NSString *)account excluding:(NSSet *)excluded error:(NSError **)error {
    NSArray *fields=[self preferenceFieldsForAccount:account excluding:excluded error:error];if(!fields)return nil;
    NSMutableArray *result=[fields mutableCopy];
    if(account.length){NSDictionary *scheduled=[self scheduledFieldForAccount:account error:error];if(!scheduled)return nil;if([scheduled[@"present"] boolValue])[result addObject:scheduled];NSDictionary *ai=[self aiFieldForAccount:account error:error];if(!ai)return nil;if([ai[@"present"] boolValue])[result addObject:ai];NSDictionary *groups=[self groupChatFieldForAccount:account error:error];if(!groups)return nil;if([groups[@"present"] boolValue])[result addObject:groups];NSDictionary *automation=[self automationFieldForAccount:account error:error];if(!automation)return nil;if([automation[@"present"] boolValue])[result addObject:automation];}
    [result sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [Identity(a) compare:Identity(b)];}];return result;
}
- (NSDictionary *)scheduledFieldForAccount:(NSString *)account error:(NSError **)error {
    if(![CSBackupRegistry entryForDomain:CSScheduledTaskBackupDomain key:account]){EngineFail(error,@"定时任务所属账号无效");return nil;}
    NSError *failure=nil;NSDictionary *state=[CSScheduledTaskStore readStateAtURL:CSScheduledTaskFileURL(self.resourceRoot,account) account:account error:&failure];
    if(failure){if(error)*error=failure;return nil;}
    NSMutableDictionary *field=[@{@"domain":CSScheduledTaskBackupDomain,@"key":account,@"present":state?@YES:@NO} mutableCopy];if(state)field[@"value"]=state;return field;
}
- (NSDictionary *)aiFieldForAccount:(NSString *)account error:(NSError **)error {
    if(![CSBackupRegistry entryForDomain:CSAIReplyBackupDomain key:account]){EngineFail(error,@"AI 配置所属账号无效");return nil;}
    NSError *failure=nil;NSDictionary *state=[CSAIReplyStore readStateAtURL:CSAIReplyFileURL(self.resourceRoot,account) account:account error:&failure];
    if(failure){if(error)*error=failure;return nil;}
    NSMutableDictionary *field=[@{@"domain":CSAIReplyBackupDomain,@"key":account,@"present":state?@YES:@NO} mutableCopy];if(state)field[@"value"]=state;return field;
}
- (NSDictionary *)groupChatFieldForAccount:(NSString *)account error:(NSError **)error {
    if(![CSBackupRegistry entryForDomain:CSGroupChatBackupDomain key:account]){EngineFail(error,@"群聊功能配置所属账号无效");return nil;}
    NSError *failure=nil;NSDictionary *state=CSGroupChatReadState(CSGroupChatFileURL(self.resourceRoot,account),account,&failure);
    if(failure){if(error)*error=failure;return nil;}
    NSMutableDictionary *field=[@{@"domain":CSGroupChatBackupDomain,@"key":account,@"present":state?@YES:@NO} mutableCopy];if(state)field[@"value"]=state;return field;
}
- (NSDictionary *)automationFieldForAccount:(NSString *)account error:(NSError **)error {
    if(![CSBackupRegistry entryForDomain:CSAutomationBackupDomain key:account]){EngineFail(error,@"自动功能配置所属账号无效");return nil;}
    NSError *failure=nil;NSDictionary *state=CSAutomationReadState(CSAutomationFileURL(self.resourceRoot,account),account,&failure);
    if(failure){if(error)*error=failure;return nil;}
    // Only the portable configuration file is read; the owned-action ledger stays local.
    NSMutableDictionary *field=[@{@"domain":CSAutomationBackupDomain,@"key":account,@"present":state?@YES:@NO} mutableCopy];if(state)field[@"value"]=state;return field;
}
- (NSArray *)readRawFieldsForAccount:(NSString *)owner excluding:(NSSet *)excluded error:(NSError **)error {
    NSMutableDictionary *values=[NSMutableDictionary dictionary];
    for(NSString *alias in self.domains)values[alias]=[self.defaults[alias] persistentDomainForName:self.domains[alias]]?:@{};
    NSMutableArray *entries=[CSBackupRegistry.entries mutableCopy];NSMutableSet *keys=[NSMutableSet setWithArray:[values[@"standard"] allKeys]];
    id profiles=values[@"standard"][Profiles];if([profiles isKindOfClass:NSDictionary.class])for(NSString *account in profiles)[keys addObject:[Selection stringByAppendingString:account]];
    for(NSString *key in keys)if([key hasPrefix:Selection]){NSDictionary *entry=[CSBackupRegistry entryForDomain:@"standard" key:key];if(entry)[entries addObject:entry];}
    NSString *coverKey=CSCalendarProfileKey(owner);
    NSDictionary *coverEntry=coverKey ? [CSBackupRegistry entryForDomain:@"standard" key:coverKey] : nil;
    if (coverEntry) [entries addObject:coverEntry];
    NSString *book=CSTimeBookKey(owner), *records=CSTimeJournalKey(owner);
    NSDictionary *bookEntry=book ? [CSBackupRegistry entryForDomain:@"standard" key:book] : nil;
    if (bookEntry) [entries addObject:bookEntry];
    if (records && values[@"standard"][records] && ![excluded containsObject:CSTimeJournalPrefix])
        [entries addObject:[CSBackupRegistry entryForDomain:@"standard" key:records]];
    NSString *memoKey=CSCalendarMemoOwnerKey(owner);
    if (memoKey && values[@"standard"][memoKey] && ![excluded containsObject:CSCalendarMemoPrefix])
        [entries addObject:[CSBackupRegistry entryForDomain:@"standard" key:memoKey]];
    // Capture the current account only, including absent values for selective reset.
    for (NSString *key in [CSBackupRegistry statisticsKeysForAccount:owner])
        [entries addObject:[CSBackupRegistry entryForDomain:@"standard" key:key]];
    NSMutableArray *fields=[NSMutableArray array];
    for(NSDictionary *entry in entries){
        if([excluded containsObject:entry[@"key"]] && [entry[@"domain"] isEqual:@"standard"])continue;
        NSString *domain=entry[@"domain"],*key=entry[@"key"];id value=values[domain][key];
        if(value&&![CSBackupRegistry validateValue:value entry:entry error:error])return nil;
        NSMutableDictionary *field=[@{@"domain":domain,@"key":key,@"present":(value?@YES:@NO)} mutableCopy];if(value)field[@"value"]=value;[fields addObject:field];}
    [fields sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [Identity(a) compare:Identity(b)];}];return fields;
}
- (NSDictionary *)capture:(NSString *)name kind:(NSString *)kind error:(NSError **)error {
    // Memo text and private time-machine records require separate, explicit consent.
    return [self capture:name kind:kind allowingMissingAssets:NO excluding:[NSSet setWithObjects:CSCalendarMemoPrefix,CSTimeJournalPrefix,nil] error:error];
}
- (NSDictionary *)capture:(NSString *)name kind:(NSString *)kind allowingMissingAssets:(BOOL)allowMissing
    excluding:(NSSet *)excluded error:(NSError **)error {
    // Retry instead of publishing a snapshot spanning an observed configuration/image change.
    for(NSUInteger attempt=0;attempt<3;attempt++) {
        uint64_t generation=CSBackupResourceRevision();if(CSBackupResourceWriteInProgress())continue;
        NSDictionary *context=self.context();NSArray *raw=[self rawFieldsForAccount:context[@"account"] excluding:excluded error:error];if(!raw)return nil;
        NSMutableArray *missing=allowMissing?[NSMutableArray array]:nil;
        NSMutableArray *imageWarnings=[NSMutableArray array], *secondWarnings=[NSMutableArray array];
        NSMutableDictionary *assets=[NSMutableDictionary dictionary];NSArray *fields=[CSBackupAssets captureFields:raw root:self.resourceRoot assets:assets missing:missing warnings:imageWarnings error:error];if(!fields)return nil;
        NSArray *again=[self rawFieldsForAccount:context[@"account"] excluding:excluded error:error];if(!again)return nil;NSMutableDictionary *secondAssets=[NSMutableDictionary dictionary];
        NSMutableArray *secondMissing=allowMissing?[NSMutableArray array]:nil;
        NSArray *second=[CSBackupAssets captureFields:again root:self.resourceRoot assets:secondAssets missing:secondMissing warnings:secondWarnings error:error];if(!second)return nil;
        if(CSBackupResourceWriteInProgress()||generation!=CSBackupResourceRevision()||![context isEqual:self.context()]||![fields isEqual:second]||![assets isEqual:secondAssets]||![raw isEqual:again]||![imageWarnings isEqual:secondWarnings]||(allowMissing&&![missing isEqual:secondMissing]))continue;
        NSMutableDictionary *source=[context mutableCopy];NSMutableSet *coverage=[NSMutableSet set];if([context[@"account"] length])[coverage addObject:context[@"account"]];
        for(NSDictionary *f in raw)if([f[@"key"] isEqual:Profiles]&&[f[@"value"] isKindOfClass:NSDictionary.class])[coverage addObjectsFromArray:[f[@"value"] allKeys]];
        source[@"accounts"]=[coverage.allObjects sortedArrayUsingSelector:@selector(compare:)];
        NSMutableDictionary *snapshot=[@{@"magic":@"WeChatImproveBackup",@"formatVersion":@2,@"id":NSUUID.UUID.UUIDString,@"name":name,@"kind":kind,@"createdAt":NSDate.date,@"source":source,@"fields":fields,@"assets":assets,@"warnings":[context[@"account"] length]?@[]:@[@"当前账号尚未就绪；已保存现有账号记录，恢复关系配置前需要确认账号。"]} mutableCopy];
        if (imageWarnings.count) snapshot[@"warnings"]=[snapshot[@"warnings"] arrayByAddingObjectsFromArray:[NSOrderedSet orderedSetWithArray:imageWarnings].array];
        NSMutableArray *portable=[NSMutableArray array],*scheduledState=[NSMutableArray array],*aiState=[NSMutableArray array];
        for(NSDictionary *field in fields){
            if ([field[@"key"] isEqual:CSTimeOptionsKey] && [field[@"present"] boolValue] && ![kind isEqual:@"protection"]) {
                // Authentication is local. Do not export it or allow a foreign
                // device's backup to make an existing local lock disappear.
                NSMutableDictionary *item=[field mutableCopy], *options=[field[@"value"] mutableCopy];
                [options removeObjectForKey:@"lock"];
                item[@"value"]=options;
                [portable addObject:item];
            } else if([field[@"domain"] isEqual:CSScheduledTaskBackupDomain]&&[field[@"present"] boolValue]){
                [scheduledState addObject:field];NSMutableDictionary *copy=[field mutableCopy];copy[@"value"]=CSScheduledTaskBackupConfiguration(field[@"value"]);[portable addObject:copy];
            }else if([field[@"domain"] isEqual:CSAIReplyBackupDomain]&&[field[@"present"] boolValue]){[aiState addObject:field];NSMutableDictionary *copy=[field mutableCopy];copy[@"value"]=CSAIReplyPortableState(field[@"value"]);[portable addObject:copy];}else [portable addObject:field];
        }
        snapshot[@"fields"]=portable;
        // Claims affect the restore revision, but are never exported as replayable work.
        if(scheduledState.count)snapshot[@"scheduledTaskRevision"]=[CSBackupCodec digest:scheduledState];
        if(aiState.count)snapshot[@"aiReplyRevision"]=[CSBackupCodec digest:aiState];
        if(allowMissing){
            snapshot[@"resetRawRevision"]=[CSBackupCodec digest:raw];snapshot[@"missingAssets"]=missing;
            NSMutableArray *warnings=[snapshot[@"warnings"] mutableCopy];
            for(NSDictionary *record in missing){
                NSDictionary *entry=[CSBackupRegistry entryForDomain:record[@"domain"] key:record[@"key"]];
                [warnings addObject:[NSString stringWithFormat:@"%@：图片 %@ 已丢失，保护备份无法找回该图片；其余可读配置和图片会保存。",CSBackupRegistry.moduleTitles[entry[@"module"]],[record[@"path"] lastPathComponent]]];
            }
            snapshot[@"warnings"]=[NSOrderedSet orderedSetWithArray:warnings].array;
        }
        NSData *data=[CSBackupCodec encode:snapshot error:error];return data?[CSBackupCodec decode:data error:error]:nil;
    }
    EngineFail(error,@"配置或图片正在变化，未保存混合快照，请停止编辑后重试");return nil;
}
- (NSDictionary *)save:(NSString *)name error:(NSError **)error {
    return [self save:name includingMemos:NO error:error];
}
- (NSDictionary *)save:(NSString *)name includingMemos:(BOOL)include error:(NSError **)error {
    return [self save:name includingMemos:include expectedEpoch:nil error:error];
}
- (NSDictionary *)save:(NSString *)name includingMemos:(BOOL)include expectedEpoch:(NSNumber *)epoch error:(NSError **)error {
    return [self save:name includingMemos:include includingTimeJournal:NO expectedEpoch:epoch error:error];
}
- (NSDictionary *)save:(NSString *)name includingMemos:(BOOL)memos includingTimeJournal:(BOOL)records
          expectedEpoch:(NSNumber *)epoch error:(NSError **)error {
    BOOL include=memos || records;
    // Even a standard UI save can contain the current account's custom album.
    NSDictionary *owner=(include || epoch) ? self.context() : nil;
    if (epoch && ![owner[@"epoch"] isEqual:epoch]) {
        EngineFail(error,@"微信账号已变化，请重新确认备份范围。"); return nil;
    }
    if (include && !CSCalendarMemoOwnerKey(owner[@"account"])) { EngineFail(error,@"请先登录需要备份的微信账号"); return nil; }
    NSMutableSet *excluded=[NSMutableSet set];
    if (!memos) [excluded addObject:CSCalendarMemoPrefix];
    if (!records) [excluded addObject:CSTimeJournalPrefix];
    NSDictionary *snapshot=[self capture:name kind:@"manual" allowingMissingAssets:NO excluding:excluded error:error];
    if (!snapshot) return nil;
    if (owner && (![owner isEqual:self.context()] || ![owner[@"account"] isEqual:snapshot[@"source"][@"account"]] ||
        (owner[@"epoch"] && ![owner[@"epoch"] isEqual:snapshot[@"source"][@"epoch"]]))) {
        EngineFail(error,@"备份期间微信账号已变化，请重新选择备份范围"); return nil;
    }
    return [self.store publish:snapshot error:error]?snapshot:nil;
}
- (NSDictionary *)previewContent:(NSDictionary *)snapshot modules:(NSSet *)modules accounts:(NSSet *)accounts error:(NSError **)error {
    NSData *encoded=[CSBackupCodec encode:snapshot error:error];if(!encoded)return nil;
    BOOL reset=IsReset(snapshot);
    if(reset){
        if([snapshot[@"assets"] count]){EngineFail(error,@"重置计划不能包含图片写入");return nil;}
        for(NSDictionary *field in snapshot[@"fields"])if([field[@"present"] boolValue]||field[@"fallbackAsset"]){EngineFail(error,@"重置计划只能清除已登记的配置");return nil;}
    }
    // Unrelated recovery must not read, validate, or copy private journal photos.
    NSString *recordKey=CSTimeJournalKey(snapshot[@"source"][@"account"]);
    BOOL restoringRecords=!reset && recordKey && [modules containsObject:@"time_journal"] &&
        [accounts containsObject:snapshot[@"source"][@"account"]] &&
        [snapshot[@"source"][@"account"] isEqual:self.context()[@"account"]] &&
        [[snapshot[@"fields"] valueForKey:@"key"] containsObject:recordKey];
    NSSet *excluded=restoringRecords ? nil : [NSSet setWithObject:CSTimeJournalPrefix];
    NSDictionary *current=[self capture:@"预览状态" kind:@"protection" allowingMissingAssets:reset excluding:excluded error:error];if(!current)return nil;
    NSDictionary *context=self.context(),*source=snapshot[@"source"];
    NSMutableDictionary *byID=[NSMutableDictionary dictionary];for(NSDictionary *f in current[@"fields"])byID[Identity(f)]=f;
    // Show removal of a missing reference as a real change, although the portable
    // protection snapshot deliberately cannot recreate an image that no longer exists.
    for(NSDictionary *record in current[@"missingAssets"]){
        NSString *identity=Identity(record);NSMutableDictionary *field=[byID[identity] mutableCopy];
        if(record[@"contact"]){NSMutableDictionary *contacts=[field[@"value"] mutableCopy];NSMutableDictionary *config=[contacts[record[@"contact"]] mutableCopy];config[@"separatorImagePath"]=record[@"path"];contacts[record[@"contact"]]=config;field[@"value"]=contacts;}
        else {field[@"present"]=@YES;field[@"value"]=record[@"path"];}
        byID[identity]=field;
    }
    NSMutableArray *selected=[NSMutableArray array],*changes=[NSMutableArray array],*warnings=[(reset?current[@"warnings"]:snapshot[@"warnings"]) mutableCopy];
    if(!reset&&![source[@"pluginVersion"] isEqual:context[@"pluginVersion"]])
        [warnings addObject:[NSString stringWithFormat:@"备份来自插件 %@；已校验 v2 资源引用，图片会按当前资源目录重新生成路径。",source[@"pluginVersion"]?:@"未知版本"]];
    BOOL relationships=[source[@"installationID"] isEqual:context[@"installationID"]]&&[context[@"account"] length]&&[source[@"account"] isEqual:context[@"account"]];
    NSMutableArray *retiredKeys=[NSMutableArray array];
    BOOL useWeather=[byID[[@"standard/" stringByAppendingString:CSWeatherEnabledKey]][@"value"] boolValue];
    for (NSDictionary *field in snapshot[@"fields"]) {
        if ([field[@"key"] isEqual:CSWeatherEnabledKey]) { useWeather=[field[@"value"] boolValue]; break; }
    }
    for(NSDictionary *field in snapshot[@"fields"]) {
        if(RetiredGuardField(field)){[retiredKeys addObject:field[@"key"]];continue;}
        NSDictionary *entry=[CSBackupRegistry entryForDomain:field[@"domain"] key:field[@"key"]];if(![modules containsObject:entry[@"module"]])continue;
        if ([entry[@"resource"] isEqual:@"covers"]) {
            NSString *owner=CSCalendarProfileOwner(field[@"key"]);
            if (![owner isEqual:context[@"account"]] || ![owner isEqual:source[@"account"]] || ![accounts containsObject:owner]) {
                [warnings addObject:@"已跳过未选中或非当前账号的专属封面和时光机。"];
                continue;
            }
        }
        NSString *timeOwner=[CSBackupRegistry timeAccountForKey:field[@"key"]];
        if (timeOwner && (![timeOwner isEqual:context[@"account"]] || ![timeOwner isEqual:source[@"account"]] ||
            ![accounts containsObject:timeOwner] || (reset && [entry[@"module"] isEqual:@"time_journal"]))) {
            [warnings addObject:@"已跳过未选中或非当前账号的时光机数据。"];
            continue;
        }
        if ([entry[@"module"] isEqual:@"time_journal"])
            [warnings addObject:@"将用备份替换当前账号的时光机私人记录和附图。原文定位需要本机仍有对应消息。"];
        if ([entry[@"module"] isEqual:@"calendar_memos"]) {
            NSString *owner=[CSBackupRegistry memoAccountForKey:field[@"key"]];
            if (reset || ![accounts containsObject:owner] || ![owner isEqual:context[@"account"]] || ![owner isEqual:source[@"account"]]) {
                [warnings addObject:@"已跳过未选中或非当前账号的日历备忘录。"];
                continue;
            }
        }
        if ([entry[@"module"] isEqual:@"message_statistics"]) {
            NSString *owner=[CSBackupRegistry statisticsAccountForKey:field[@"key"]];
            if (owner && (![accounts containsObject:owner] || ![owner isEqual:context[@"account"]])) {
                [warnings addObject:@"已跳过未选中或非当前账号的消息统计偏好及会话授权。"];
                continue;
            }
        }
        if([entry[@"scope"] isEqual:@"relationship"]&&!relationships){[warnings addObject:@"已跳过联系人/群关系配置：仅允许同一本机来源及同一当前账号恢复。"];continue;}
        NSMutableDictionary *f=[field mutableCopy];NSString *key=f[@"key"];
        if ([key isEqual:CSTimeOptionsKey]) {
            NSNumber *localLock=byID[Identity(f)][@"value"][@"lock"];
            NSMutableDictionary *options=[f[@"value"] mutableCopy] ?: [NSMutableDictionary dictionary];
            options[@"lock"]=localLock;
            if (localLock || [f[@"present"] boolValue]) { f[@"present"]=@YES; f[@"value"]=options; }
        } else if ([key isEqual:CSCalendarEnabledKey] && useWeather && [f[@"value"] boolValue]) {
            f[@"value"]=@NO;
            [warnings addObject:@"日历与天气事项不能同时显示，恢复后将保留天气事项。"];
        } else if([f[@"domain"] isEqual:CSScheduledTaskBackupDomain]) {
            if(![accounts containsObject:key]||![key isEqual:context[@"account"]]||![key isEqual:source[@"account"]]){
                [warnings addObject:@"已跳过其他账号的定时任务：请登录备份原账号后选择恢复。"];continue;
            }
            if([f[@"present"] boolValue]){
                NSMutableDictionary *state=[CSScheduledTaskBackupConfiguration(f[@"value"]) mutableCopy];state[@"enabled"]=@NO;state[@"history"]=@[];f[@"value"]=state;
                [warnings addObject:@"定时任务恢复后总开关关闭；不导入执行记录或待发送状态。请确认会话和时间规则后手动开启，关闭期间的消息不会补发。"];
            }
        }else if([f[@"domain"] isEqual:CSAIReplyBackupDomain]) {
            if(![accounts containsObject:key] || ![key isEqual:context[@"account"]] || ![key isEqual:source[@"account"]]){[warnings addObject:@"已跳过其他账号的 AI 回复配置：请登录备份原账号后恢复。"];continue;}
            if([f[@"present"] boolValue]){
                NSMutableDictionary *state=[CSAIReplyPortableState(f[@"value"]) mutableCopy],*configuration=[state[@"configuration"] mutableCopy];
                configuration[@"enabled"]=@NO;configuration[@"credentialRevision"]=@"";configuration[@"verifiedConnection"]=@"";
                state[@"configuration"]=configuration;state[@"handled"]=@{};state[@"history"]=@[];f[@"value"]=state;
                [warnings addObject:@"AI 回复恢复后总开关关闭；API Key、连接验证和运行记录不随备份导入。请重新设置 Key 并测试连接。"];
            }
        }else if([f[@"domain"] isEqual:CSGroupChatBackupDomain]) {
            if(![accounts containsObject:key] || ![key isEqual:context[@"account"]] || ![key isEqual:source[@"account"]]){[warnings addObject:@"已跳过其他账号的群聊功能配置：请登录备份原账号后恢复。"];continue;}
            if([f[@"present"] boolValue])[warnings addObject:@"群聊功能恢复所选群、文案、延迟和开关；重新建立成员基线，不导入待发送欢迎或批量退群任务，也不补发历史事件。"];
        }else if([f[@"domain"] isEqual:CSAutomationBackupDomain]) {
            if(![accounts containsObject:key] || ![key isEqual:context[@"account"]] || ![key isEqual:source[@"account"]]){[warnings addObject:@"已跳过其他账号的自动功能配置：请登录备份原账号后恢复。"];continue;}
            if([f[@"present"] boolValue]){
                NSMutableDictionary *state=[f[@"value"] mutableCopy],*configuration=[CSAutomationNormalizeConfiguration(state[@"configuration"]) mutableCopy];
                if(!configuration){EngineFail(error,@"自动功能配置无效，未准备恢复计划");return nil;}
                for(NSString *module in @[@"patBack",@"patReply",@"mentionReply",@"keywordReply"]){NSMutableDictionary *value=[configuration[module] mutableCopy];value[@"enabled"]=@NO;configuration[module]=value;}
                state[@"configuration"]=configuration;f[@"value"]=state;
                [warnings addObject:@"自动功能恢复后四个模块开关均关闭；只恢复会话名单、延迟、回复内容和关键词规则，不导入待执行动作或运行记录。请检查后手动开启，不补发历史事件。"];
            }
        }else if([key isEqual:Profiles]) {
            if(!accounts.count)continue;
            NSDictionary *old=byID[Identity(f)][@"value"]?:@{};NSMutableDictionary *merged=[old mutableCopy];NSDictionary *incoming=f[@"value"]?:@{};
            for(NSString *account in accounts){if(incoming[account])merged[account]=incoming[account];else if(![f[@"present"] boolValue]&&old[account]&&([source[@"accounts"] containsObject:account]||[source[@"account"] isEqual:account]))[merged removeObjectForKey:account];}
            if(merged.count){f[@"present"]=@YES;f[@"value"]=merged;}else{f[@"present"]=@NO;[f removeObjectForKey:@"value"];}
        }else if([key hasPrefix:Selection]&&![accounts containsObject:[key substringFromIndex:Selection.length]])continue;
        [selected addObject:f];NSDictionary *before=byID[Identity(f)]?:@{@"domain":f[@"domain"],@"key":key,@"present":@NO};
        NSMutableDictionary *comparison=[f mutableCopy];if([f[@"domain"] isEqual:CSScheduledTaskBackupDomain]&&f[@"value"])comparison[@"value"]=CSScheduledTaskBackupConfiguration(f[@"value"]);if([f[@"domain"] isEqual:CSAIReplyBackupDomain]&&f[@"value"])comparison[@"value"]=CSAIReplyPortableState(f[@"value"]);
        if(![before isEqual:comparison])[changes addObject:@{@"module":entry[@"module"],@"key":key,@"before":before,@"after":f,@"reset":([f[@"present"] boolValue]?@NO:@YES)}];
    }
    if(retiredKeys.count)[warnings addObject:[NSString stringWithFormat:@"已跳过 %lu 项已撤销的反检测配置；不会恢复或清除这些旧值，当前存储保持不变。",(unsigned long)retiredKeys.count]];
    if(!selected.count){EngineFail(error,@"没有可恢复的配置，请选择模块和账号");return nil;}
    NSMutableDictionary *writes=[NSMutableDictionary dictionary];NSArray *desired=[CSBackupAssets materializeFields:selected assets:snapshot[@"assets"] root:self.resourceRoot writes:writes error:error];if(!desired)return nil;
    return @{@"snapshot":snapshot,@"fields":desired,@"writes":writes,@"changes":changes,@"warnings":[NSOrderedSet orderedSetWithArray:warnings].array,@"revision":Revision(current,HasRuntimeFields(desired)),@"context":context,@"modules":modules.allObjects,@"accounts":accounts.allObjects};
}
- (NSArray *)beforeFields:(NSArray *)fields error:(NSError **)error {
    // Verification and rollback must use the original owner's preference keys
    // even if the live WeChat account changed during the transaction.
    NSString *owner=@"";
    for (NSDictionary *field in fields) {
        if (![field[@"domain"] isEqual:@"standard"]) continue;
        NSString *account=[CSBackupRegistry timeAccountForKey:field[@"key"]] ?: CSCalendarProfileOwner(field[@"key"]) ?: [CSBackupRegistry statisticsAccountForKey:field[@"key"]] ?: [CSBackupRegistry memoAccountForKey:field[@"key"]];
        if (account) { owner=account; break; }
    }
    NSString *recordKey=CSTimeJournalKey(owner);
    NSSet *excluded=recordKey && [[fields valueForKey:@"key"] containsObject:recordKey] ? nil : [NSSet setWithObject:CSTimeJournalPrefix];
    NSArray *raw=[self preferenceFieldsForAccount:owner excluding:excluded error:error];if(!raw)return nil;NSMutableDictionary *byID=[NSMutableDictionary dictionary];for(NSDictionary *f in raw)byID[Identity(f)]=f;
    NSMutableArray *result=[NSMutableArray array];for(NSDictionary *f in fields){
        if(RetiredGuardField(f))continue;
        // Rollback may run after an account change; verify the journal's original file.
        NSDictionary *before=[f[@"domain"] isEqual:CSScheduledTaskBackupDomain]?[self scheduledFieldForAccount:f[@"key"] error:error]:([f[@"domain"] isEqual:CSAIReplyBackupDomain]?[self aiFieldForAccount:f[@"key"] error:error]:([f[@"domain"] isEqual:CSGroupChatBackupDomain]?[self groupChatFieldForAccount:f[@"key"] error:error]:([f[@"domain"] isEqual:CSAutomationBackupDomain]?[self automationFieldForAccount:f[@"key"] error:error]:byID[Identity(f)])));
        if(([f[@"domain"] isEqual:CSScheduledTaskBackupDomain]||[f[@"domain"] isEqual:CSAIReplyBackupDomain]||[f[@"domain"] isEqual:CSGroupChatBackupDomain]||[f[@"domain"] isEqual:CSAutomationBackupDomain])&&!before)return nil;
        [result addObject:before?:@{@"domain":f[@"domain"],@"key":f[@"key"],@"present":@NO}];
    }return result;
}
- (NSDictionary *)beforeWrites:(NSDictionary *)writes error:(NSError **)error {
    NSUInteger total=0;NSMutableDictionary *blobs=[NSMutableDictionary dictionary];NSMutableDictionary *result=[NSMutableDictionary dictionary];for(NSString *name in writes){NSURL *url=[self.resourceRoot URLByAppendingPathComponent:name];
        struct stat metadata;int status=lstat(url.fileSystemRepresentation,&metadata);
        if(status&&errno!=ENOENT){if(error)*error=CSBackupFileError(url.path,@"inspect-resource",errno);return nil;}
        if(!status){NSData *data=CSBackupReadFile(url,4*1024*1024,error);if(!data)return nil;NSString *hash=[CSBackupCodec digest:data];if(blobs[hash])data=blobs[hash];else{blobs[hash]=data;total+=data.length;}if(total>48*1024*1024){EngineFail(error,@"恢复前图片保护数据超过 48 MiB，未创建待恢复计划");return nil;}result[name]=@{@"present":@YES,@"data":data};}else result[name]=@{@"present":@NO};}
    return result;
}
- (BOOL)prepareContent:(NSDictionary *)preview error:(NSError **)error {
    NSError *existingError=nil;NSDictionary *existing=[self.store journal:&existingError];if(existingError){if(error)*error=existingError;return NO;}
    if(existing){if([existing[@"state"] isEqual:@"rolledBack"]||([existing[@"state"] isEqual:@"committed"]&&[self.store activationConfirmed:existing])){if(![self.store archiveJournal:error])return NO;}else return EngineFail(error,@"已有待处理的恢复，请先取消或完成它");}
    if(![self.context()[@"account"] length])return EngineFail(error,@"当前账号尚未就绪，请登录后重新预览恢复");
    BOOL reset=IsReset(preview[@"snapshot"]);
    NSString *recordKey=CSTimeJournalKey(preview[@"context"][@"account"]);
    NSSet *excluded=recordKey && [[preview[@"fields"] valueForKey:@"key"] containsObject:recordKey] ? nil : [NSSet setWithObject:CSTimeJournalPrefix];
    NSDictionary *current=[self capture:reset?@"重置状态核验":@"恢复状态核验" kind:@"protection" allowingMissingAssets:reset excluding:excluded error:error];if(!current)return NO;
    if(![preview[@"context"] isEqual:self.context()]||![preview[@"revision"] isEqual:Revision(current,HasRuntimeFields(preview[@"fields"]))])return EngineFail(error,@"配置或账号已变化，请重新打开恢复预览");
    NSDictionary *rebuilt=[self preview:preview[@"snapshot"] modules:[NSSet setWithArray:preview[@"modules"]?:@[]] accounts:[NSSet setWithArray:preview[@"accounts"]?:@[]] error:error];
    if(!rebuilt)return NO;
    if(![rebuilt[@"fields"] isEqual:preview[@"fields"]]||![rebuilt[@"writes"] isEqual:preview[@"writes"]]||![rebuilt[@"revision"] isEqual:preview[@"revision"]])return EngineFail(error,@"恢复计划已变化，请重新预览");
    // Only transaction before-images are persisted; no backup file is published here.
    NSArray *before=[self beforeFields:preview[@"fields"] error:error];NSDictionary *beforeWrites=[self beforeWrites:preview[@"writes"] error:error];if(!before||!beforeWrites)return NO;
    NSDictionary *journal=@{@"operation":reset?@"reset":@"restore",@"version":@1,@"guardRegistryRevision":@1,@"videoParseRegistryRevision":@1,
        @"appearanceRegistryRevision":@1,@"calendarImageRegistryRevision":@1,@"calendarMemoRegistryRevision":@1,@"weatherRegistryRevision":@2,@"coverRegistryRevision":@1,@"timeRegistryRevision":@1,
        @"desktopLoginRegistryRevision":@1,@"transactionID":NSUUID.UUID.UUIDString,@"state":@"prepared",@"sourceID":preview[@"snapshot"][@"id"],@"account":preview[@"context"][@"account"],@"installationID":preview[@"context"][@"installationID"],@"revision":preview[@"revision"],@"before":before,@"after":preview[@"fields"],@"beforeWrites":beforeWrites,@"afterWrites":preview[@"writes"]};
    if(![self validJournal:journal error:error])return NO;
    BOOL ok=[self.store writeJournal:journal error:error];if(ok)CSBackupCheckpoint(self, @"prepared");return ok;
}
- (BOOL)validJournal:(NSDictionary *)journal error:(NSError **)error {
    if(![journal[@"version"] isEqual:@1]||![@[@"prepared",@"applying",@"rollingBack",@"rolledBack",@"committed"] containsObject:journal[@"state"]])return EngineFail(error,@"恢复日志版本或状态无效");
    if(journal[@"guardRegistryRevision"]&&![journal[@"guardRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志反检测登记版本无效");
    if(journal[@"videoParseRegistryRevision"]&&![journal[@"videoParseRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志视频解析登记版本无效");
    if(journal[@"appearanceRegistryRevision"]&&![journal[@"appearanceRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志首页及消息统计登记版本无效");
    if(journal[@"timeRegistryRevision"]&&![journal[@"timeRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志时光机登记版本无效");
    if(journal[@"coverRegistryRevision"]&&![journal[@"coverRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志分组封面登记版本无效");
    if(journal[@"weatherRegistryRevision"]&&![@[@1,@2] containsObject:journal[@"weatherRegistryRevision"]])return EngineFail(error,@"恢复日志天气事项登记版本无效");
    if(journal[@"calendarMemoRegistryRevision"]&&![journal[@"calendarMemoRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志备忘录登记版本无效");
    if(journal[@"calendarImageRegistryRevision"]&&![journal[@"calendarImageRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志日历图片登记版本无效");
    if(journal[@"desktopLoginRegistryRevision"]&&![journal[@"desktopLoginRegistryRevision"] isEqual:@1])return EngineFail(error,@"恢复日志电脑微信登录登记版本无效");
    id attempt=journal[@"startupAttempt"];
    if(attempt&&(![attempt isKindOfClass:NSDictionary.class]||![attempt[@"sessionID"] isKindOfClass:NSString.class]||![[NSUUID alloc]initWithUUIDString:attempt[@"sessionID"]]||![attempt[@"startedAt"] isKindOfClass:NSDate.class]))return EngineFail(error,@"恢复启动记录无效，原事务已保留");
    for(NSString *key in @[@"startupFailure",@"resolutionReason"])if(journal[key]&&(![journal[key] isKindOfClass:NSString.class]||[journal[key] length]>2048))return EngineFail(error,@"恢复失败说明无效");
    if(journal[@"resolution"]&&(![journal[@"resolution"] isEqual:@"cancelledBeforeApply"]||![journal[@"state"] isEqual:@"rolledBack"]))return EngineFail(error,@"恢复撤销状态无效");
    NSNumber *lockBefore=nil, *lockAfter=nil;
    for(NSString *part in @[@"before",@"after"]){NSArray *fields=journal[part];if(![fields isKindOfClass:NSArray.class]||fields.count>4096)return EngineFail(error,@"恢复日志配置列表无效");
        NSMutableSet *seen=[NSMutableSet set];for(NSDictionary *f in fields){if(![f isKindOfClass:NSDictionary.class])return EngineFail(error,@"恢复字段损坏");NSDictionary *entry=[CSBackupRegistry entryForDomain:f[@"domain"] key:f[@"key"]];BOOL retired=RetiredGuardField(f);if((!entry&&!retired)||![f[@"present"] isKindOfClass:NSNumber.class]||[seen containsObject:Identity(f)])return EngineFail(error,@"恢复日志包含未登记或重复的配置");[seen addObject:Identity(f)];if(retired){if(![CSBackupRegistry validateRetiredClientGuardField:f error:error])return NO;continue;}if([f[@"present"] boolValue]&&![CSBackupRegistry validateValue:f[@"value"] entry:entry error:error])return NO;
            NSString *timeOwner=[CSBackupRegistry timeAccountForKey:f[@"key"]];
            if (timeOwner && (![timeOwner isEqual:journal[@"account"]] || !journal[@"timeRegistryRevision"] ||
                ([entry[@"module"] isEqual:@"time_journal"] && ([journal[@"operation"] isEqual:@"reset"] ||
                    ([part isEqual:@"after"] && ![f[@"present"] boolValue])))))
                return EngineFail(error,@"时光机恢复日志所属账号或操作无效");
            if ([f[@"key"] isEqual:CSTimeOptionsKey]) {
                if (!journal[@"timeRegistryRevision"]) return EngineFail(error,@"时光机恢复日志缺少登记版本");
                NSNumber *lock=[f[@"present"] boolValue] ? f[@"value"][@"lock"] : nil;
                if ([part isEqual:@"before"]) lockBefore=lock;
                else lockAfter=lock;
            }
            if ([entry[@"resource"] isEqual:@"covers"] && ![CSCalendarProfileOwner(f[@"key"]) isEqual:journal[@"account"]])
                return EngineFail(error,@"分组封面恢复日志所属账号无效");
            if ([entry[@"module"] isEqual:@"calendar_memos"] &&
                ![[CSBackupRegistry memoAccountForKey:f[@"key"]] isEqual:journal[@"account"]])
                return EngineFail(error,@"日历备忘录恢复日志所属账号无效");
            if ([entry[@"module"] isEqual:@"message_statistics"]) {
                NSString *owner=[CSBackupRegistry statisticsAccountForKey:f[@"key"]];
                if (owner && ![owner isEqual:journal[@"account"]]) return EngineFail(error,@"消息统计恢复日志所属账号无效");
            }
            if([f[@"domain"] isEqual:CSAIReplyBackupDomain]&&(![f[@"key"] isEqual:journal[@"account"]]||([f[@"present"] boolValue]&&(!f[@"value"][@"history"]||!f[@"value"][@"handled"]))))return EngineFail(error,@"AI 回复恢复日志所属账号或状态无效");
            if([f[@"domain"] isEqual:CSGroupChatBackupDomain]&&![f[@"key"] isEqual:journal[@"account"]])return EngineFail(error,@"群聊功能恢复日志所属账号无效");
            if([f[@"domain"] isEqual:CSAutomationBackupDomain]&&![f[@"key"] isEqual:journal[@"account"]])return EngineFail(error,@"自动功能恢复日志所属账号无效");
            if([f[@"domain"] isEqual:CSScheduledTaskBackupDomain]&&(![f[@"key"] isEqual:journal[@"account"]]||([f[@"present"] boolValue]&&!f[@"value"][@"history"])))return EngineFail(error,@"定时任务恢复日志所属账号或状态无效");}
    }
    if (lockBefore.boolValue!=lockAfter.boolValue) return EngineFail(error,@"恢复计划不能变更时光机本机身份验证设置");
    for(NSString *part in @[@"beforeWrites",@"afterWrites"]){NSDictionary *writes=journal[part];if(![writes isKindOfClass:NSDictionary.class]||writes.count>256)return EngineFail(error,@"恢复日志资源无效");
        for(NSString *name in writes){BOOL valid=[name isEqual:@"separator_image.png"]||[name isEqual:@"touch_trail.png"]||([name hasPrefix:@"backup_"]&&[name hasSuffix:@".png"]&&name.length==75&&[[name substringWithRange:NSMakeRange(7,64)] rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"] invertedSet]].location==NSNotFound);
            id r=writes[name];if(!valid||![r isKindOfClass:NSDictionary.class]||![r[@"present"] isKindOfClass:NSNumber.class]||([r[@"present"] boolValue]&&(![r[@"data"] isKindOfClass:NSData.class]||[r[@"data"] length]>4*1024*1024)))return EngineFail(error,@"恢复日志资源路径或数据无效");}
    }return YES;
}
- (BOOL)writeFields:(NSArray *)fields writes:(NSDictionary *)writes context:(NSDictionary *)context error:(NSError **)error {
    for(NSString *name in [[writes allKeys] sortedArrayUsingSelector:@selector(compare:)]){
        if(context&&![context isEqual:self.context()])return EngineFail(error,@"恢复期间账号发生变化");
        NSURL *url=[self.resourceRoot URLByAppendingPathComponent:name];NSDictionary *r=writes[name];
        NSDictionary *details=@{@"path":url.path,@"action":[r[@"present"] boolValue]?@"write":@"remove"};
        [self.store recordRestoreStage:@"write-resource" status:@"started" error:nil details:details];
        NSError *failure=nil;BOOL ok=[r[@"present"] boolValue]?CSBackupAtomicWrite(r[@"data"],url,&failure):CSManagedImageRemoveInDirectory(url.path,self.resourceRoot,&failure);
        if(!ok)failure=CSBackupRestoreError(failure,@"write-resource",CSBackupRestoreStorage,url.path);
        [self.store recordRestoreStage:@"write-resource" status:ok?@"ok":@"failed" error:failure details:details];
        if(!ok){if(error)*error=failure;return NO;}
        CSBackupCheckpoint(self, @"resource");
    }
    return [self runRestoreStage:@"write-preferences" category:CSBackupRestoreStorage details:@{@"fieldCount":@(fields.count)}
        work:^id(NSError **failure){return [self writePreferences:fields writes:writes context:context error:failure]?@YES:nil;} error:error]!=nil;
}
- (BOOL)writePreferences:(NSArray *)fields writes:(NSDictionary *)writes context:(NSDictionary *)context error:(NSError **)error {
    for(NSDictionary *f in fields){if(context&&![context isEqual:self.context()])return EngineFail(error,@"恢复期间账号发生变化");NSUserDefaults *defaults=self.defaults[f[@"domain"]];
        if(RetiredGuardField(f))continue;
        if([f[@"domain"] isEqual:CSAIReplyBackupDomain]){
            BOOL ok=[CSAIReplyStore replaceState:[f[@"present"] boolValue]?f[@"value"]:nil atURL:CSAIReplyFileURL(self.resourceRoot,f[@"key"]) account:f[@"key"] error:error];
            if(!ok)return NO;CSBackupCheckpoint(self, @"preference");continue;
        }
        if([f[@"domain"] isEqual:CSGroupChatBackupDomain]){
            NSURL *url=CSGroupChatFileURL(self.resourceRoot,f[@"key"]);NSDictionary *details=@{@"path":url.path,@"action":[f[@"present"] boolValue]?@"write":@"reset"};
            [self.store recordRestoreStage:@"write-group-chat-tools" status:@"started" error:nil details:details];NSError *failure=nil;
            BOOL ok=CSGroupChatWriteState([f[@"present"] boolValue]?f[@"value"]:nil,url,f[@"key"],&failure);
            [self.store recordRestoreStage:@"write-group-chat-tools" status:ok?@"ok":@"failed" error:failure details:details];
            if(!ok){if(error)*error=failure;return NO;}
            CSBackupCheckpoint(self, @"group-chat-tools");continue;
        }
        if([f[@"domain"] isEqual:CSAutomationBackupDomain]){
            NSURL *url=CSAutomationFileURL(self.resourceRoot,f[@"key"]);NSDictionary *details=@{@"path":url.path,@"action":[f[@"present"] boolValue]?@"write":@"reset"};
            [self.store recordRestoreStage:@"write-automation" status:@"started" error:nil details:details];NSError *failure=nil;
            BOOL ok=CSAutomationWriteState([f[@"present"] boolValue]?f[@"value"]:nil,url,f[@"key"],&failure);
            [self.store recordRestoreStage:@"write-automation" status:ok?@"ok":@"failed" error:failure details:details];
            if(!ok){if(error)*error=failure;return NO;}
            CSBackupCheckpoint(self, @"automation");continue;
        }
        if([f[@"domain"] isEqual:CSScheduledTaskBackupDomain]){
            NSURL *url=CSScheduledTaskFileURL(self.resourceRoot,f[@"key"]);NSDictionary *details=@{@"path":url.path,@"action":[f[@"present"] boolValue]?@"write":@"reset"};
            [self.store recordRestoreStage:@"write-scheduled-tasks" status:@"started" error:nil details:details];NSError *failure=nil;
            BOOL ok=[CSScheduledTaskStore replaceState:[f[@"present"] boolValue]?f[@"value"]:nil atURL:url account:f[@"key"] error:&failure];
            [self.store recordRestoreStage:@"write-scheduled-tasks" status:ok?@"ok":@"failed" error:failure details:details];
            if(!ok){if(error)*error=failure;return NO;}
            CSBackupCheckpoint(self, @"scheduled-tasks");
        }else if([f[@"present"] boolValue])[defaults setObject:f[@"value"] forKey:f[@"key"]];else [defaults removeObjectForKey:f[@"key"]];CSBackupCheckpoint(self, @"field");}
    for(NSUserDefaults *defaults in self.defaults.allValues)if(![defaults synchronize])return EngineFail(error,@"偏好持久化失败");
    CSBackupCheckpoint(self, @"synchronized");
    if(context&&![context isEqual:self.context()])return EngineFail(error,@"恢复期间账号发生变化");
    BOOL verified=[self verifyFields:fields writes:writes error:error];
    if(context&&![context isEqual:self.context()])return EngineFail(error,@"核验期间账号发生变化");
    if(verified)for(NSDictionary *field in fields)if([field[@"domain"] isEqual:CSAutomationBackupDomain]){
        dispatch_async(dispatch_get_main_queue(),^{[NSNotificationCenter.defaultCenter postNotificationName:@"CSAutomationRestoreDidComplete" object:nil];});break;
    }
    return verified;
}
- (BOOL)verifyFields:(NSArray *)fields writes:(NSDictionary *)writes error:(NSError **)error {
    NSArray *current=[self beforeFields:fields error:error];if(!current)return NO;
    NSMutableArray *expected=[NSMutableArray arrayWithCapacity:fields.count];
    for(NSDictionary *field in fields){
        if(RetiredGuardField(field))continue;
        if([field[@"domain"] isEqual:CSAutomationBackupDomain] && [field[@"present"] boolValue]){
            NSDictionary *configuration=CSAutomationNormalizeConfiguration(field[@"value"][@"configuration"]);
            if(!configuration)return EngineFail(error,@"自动功能配置回读校验失败");
            // A journal from before 2.5-2 may still contain the removed private
            // mention list. Compare its canonical meaning during rollback too.
            NSMutableDictionary *state=[field[@"value"] mutableCopy],*normalized=[field mutableCopy];
            state[@"configuration"]=configuration;normalized[@"value"]=state;[expected addObject:normalized];
        }else [expected addObject:field];
    }
    if(![current isEqual:expected])return EngineFail(error,@"恢复配置回读校验失败");
    NSDictionary *resources=[self beforeWrites:writes error:error];if(!resources)return NO;if(![resources isEqual:writes])return EngineFail(error,@"恢复图片回读校验失败");return YES;
}
- (BOOL)retireUnappliedJournal:(NSMutableDictionary *)journal reason:(NSString *)reason error:(NSError **)error {
    // Prepared transactions have made no live writes. Never replay their old
    // before-image while cancelling a schema-stale or interrupted preflight.
    if(![journal[@"state"] isEqual:@"prepared"])return EngineFail(error,@"只有未应用的恢复计划可以安全撤销");
    reason=[reason substringToIndex:MIN(reason.length,(NSUInteger)2048)];
    journal[@"state"]=@"rolledBack";journal[@"resolution"]=@"cancelledBeforeApply";journal[@"resolutionReason"]=reason;
    [self.store recordRestoreStage:@"prepared-expired" status:@"started" error:nil details:@{@"transactionID":journal[@"transactionID"]?:@"",@"liveWrites":@NO}];
    if(![self.store writeJournal:journal error:error]||![self.store archiveJournal:error]){
        [self.store recordRestoreStage:@"prepared-expired" status:@"failed" error:error?*error:nil details:@{@"liveWrites":@NO}];return NO;
    }
    self.recoveryNotice=CSBackupRestoreError(CSBackupFailure(reason),@"prepared-expired",CSBackupRestoreState,self.store.root.path);
    [self.store recordRestoreStage:@"prepared-expired" status:@"cancelled" error:self.recoveryNotice details:@{@"liveWrites":@NO,@"sourceRetained":@YES}];
    return YES;
}
- (BOOL)applyPendingContent:(NSError **)error {
    if(![self.store prepareForWriting:error])return NO;
    self.appliedContext=nil;self.activationRecord=nil;self.recoveryNotice=nil;
    NSError *readError=nil;NSDictionary *record=[self.store journal:&readError];if(readError){if(error)*error=readError;return NO;}if(!record)return YES;
    if(![self validJournal:record error:error]){if(error)*error=CSBackupRestoreError(*error,@"journal-validate",CSBackupRestoreValidation,[self.store.root URLByAppendingPathComponent:@"transaction.plist"].path);return NO;}
    NSMutableDictionary *journal=[record mutableCopy];NSString *state=journal[@"state"];
    [self.store recordRestoreStage:@"journal-read" status:@"ok" error:nil details:@{@"state":state?:@"",@"transactionID":journal[@"transactionID"]?:@""}];
    if([state isEqual:@"rolledBack"]){
        if([record[@"resolution"] isEqual:@"cancelledBeforeApply"])self.recoveryNotice=CSBackupRestoreError(CSBackupFailure(record[@"resolutionReason"]?:@"上次未应用的恢复计划已撤销，当前配置和原备份已保留。"),@"prepared-expired",CSBackupRestoreState,self.store.root.path);
        return [self.store archiveJournal:error];
    }
    if([state isEqual:@"prepared"]){
        NSDictionary *attempt=journal[@"startupAttempt"];
        if(HasRetiredGuardFields(journal[@"before"])||HasRetiredGuardFields(journal[@"after"]))
            return [self retireUnappliedJournal:journal reason:@"恢复计划包含已撤销的反检测配置，已安全撤销未应用计划；当前配置和原备份已保留，请重新打开恢复预览。" error:error];
        if(attempt&&![attempt[@"sessionID"] isEqual:StartupSession()]){
            // Prepared has never written live fields/resources. Rewriting its stale
            // before-image would lose edits or cross an account boundary. Retire it
            // durably without touching live state; applying still uses real rollback.
            NSString *reason=[NSString stringWithFormat:@"上次启动未能应用恢复计划，已自动撤销；当前配置和原备份已保留。原因：%@。请检查后重新准备恢复。",journal[@"startupFailure"]?:@"恢复前检查中断"];
            return [self retireUnappliedJournal:journal reason:reason error:error];
        }
        if(!attempt){journal[@"startupAttempt"]=@{@"sessionID":StartupSession(),@"startedAt":NSDate.date};
            if(![self.store writeJournal:journal error:error])return NO;
            [self.store recordRestoreStage:@"startup-attempt" status:@"saved" error:nil details:@{@"sessionID":StartupSession(),@"transactionID":journal[@"transactionID"]?:@""}];
            CSBackupCheckpoint(self, @"startupAttempt");
        }
    }
    if([state isEqual:@"committed"]&&[self.store activationConfirmed:journal]){
        // A durable handoff occurred before hooks were released. Subsequent edits win.
        return [self.store archiveJournal:error];
    }
    if([state isEqual:@"committed"]){
        NSDictionary *now=self.context();
        if([now[@"account"] isEqual:journal[@"account"]]&&[now[@"installationID"] isEqual:journal[@"installationID"]]&&[self verifyFields:journal[@"after"] writes:journal[@"afterWrites"] error:NULL]){self.appliedContext=now;return YES;}
        // Committed but never handed off: recover the protected before-image.
        state=@"rollingBack";
    }
    BOOL rollback=[@[@"applying",@"rollingBack"] containsObject:state];
    NSDictionary *context=self.context();
    if(!rollback){
        if(![context[@"installationID"] isEqual:journal[@"installationID"]]||![context[@"account"] length]||![context[@"account"] isEqual:journal[@"account"]])return EngineFail(error,@"当前账号未就绪或已变化，恢复保持待处理；可在备份页取消");
        // Earlier prepared plans covered the complete prior registry. Use that
        // field set for both the portable and raw (reset) revision components.
        NSMutableSet *excluded=EarlierRegistryExclusions(journal);
        NSString *recordKey=CSTimeJournalKey(journal[@"account"]);
        if (!recordKey || !JournalIncludesKeys(journal,[NSSet setWithObject:recordKey]))
            [excluded addObject:CSTimeJournalPrefix];
        BOOL reset=[journal[@"operation"] isEqual:@"reset"];
        NSDictionary *current=[self capture:@"恢复核验" kind:@"protection" allowingMissingAssets:reset excluding:excluded error:error];
        if (!current) return NO;
        // beta19 added the crystal switch without a journal marker. Older plans
        // can match only their exact original digest and may never target it.
        NSSet *crystal=[NSSet setWithObject:@"com.wechat.enhance.tabbar_style.center_crystal_enabled"];
        if (!journal[@"appearanceRegistryRevision"] && journal[@"guardRegistryRevision"] &&
            !JournalIncludesKeys(journal,crystal) && ![Revision(current,HasRuntimeFields(journal[@"after"])) isEqual:journal[@"revision"]]) {
            [excluded unionSet:crystal];
            current=[self capture:@"旧版恢复核验" kind:@"protection" allowingMissingAssets:reset excluding:excluded error:error];
            if (!current) return NO;
        }
        if(![Revision(current,HasRuntimeFields(journal[@"after"])) isEqual:journal[@"revision"]]){
            // A beta01 revision hashed all historical guard entries even when
            // the selected module was unrelated. It cannot authorize any new
            // write under the reduced registry. Cancel only the legacy plan;
            // a plan prepared with this registry retains normal conflict checks.
            if(!journal[@"guardRegistryRevision"])
                return [self retireUnappliedJournal:journal reason:@"旧恢复计划的配置登记或当前状态已变化，已安全撤销未应用计划；当前配置和原备份已保留，请重新打开恢复预览。" error:error];
            return EngineFail(error,@"准备恢复后配置已变化，请取消待恢复计划并重新预览");
        }
        journal[@"state"]=@"applying";if(![self.store writeJournal:journal error:error])return NO;CSBackupCheckpoint(self, @"applying");
        NSError *applyError=nil;
        if([self writeFields:journal[@"after"] writes:journal[@"afterWrites"] context:context error:&applyError]){
            journal[@"state"]=@"committed";if([context isEqual:self.context()]&&[self.store writeJournal:journal error:&applyError]){CSBackupCheckpoint(self, @"committed");if([context isEqual:self.context()]){self.appliedContext=context;[self.store recordRestoreStage:@"applied" status:@"committed" error:nil details:@{@"transactionID":journal[@"transactionID"]?:@""}];return YES;}}
        }
        [self.store recordRestoreStage:@"write-back" status:@"failed" error:applyError details:@{}];
        if(error)*error=applyError;rollback=YES;
    }
    if(rollback){journal[@"state"]=@"rollingBack";NSError *rollbackError=nil;
        [self.store recordRestoreStage:@"rollback" status:@"started" error:nil details:@{@"sourceRetained":@YES}];
        [self.store recordRestoreStage:@"failure-cleanup" status:@"rollingBack" error:nil details:@{@"sourceRetained":@YES}];
        if(![self.store writeJournal:journal error:&rollbackError]||![self writeFields:journal[@"before"] writes:journal[@"beforeWrites"] context:nil error:&rollbackError]){[self.store recordRestoreStage:@"failure-cleanup" status:@"failed" error:rollbackError details:@{@"sourceRetained":@YES}];[self.store recordRestoreStage:@"rollback" status:@"failed" error:rollbackError details:@{}];if(error)*error=rollbackError;return NO;}
        journal[@"state"]=@"rolledBack";if(![self.store writeJournal:journal error:&rollbackError]){[self.store recordRestoreStage:@"rollback" status:@"failed" error:rollbackError details:@{}];if(error)*error=rollbackError;return NO;}CSBackupCheckpoint(self, @"rolledBack");
        [self.store recordRestoreStage:@"failure-cleanup" status:@"rolledBack" error:nil details:@{@"sourceRetained":@YES}];
        [self.store recordRestoreStage:@"rollback" status:@"verified" error:nil details:@{@"sourceRetained":@YES}];
        // Recovery of an interrupted transaction succeeds only after the before-image is verified.
        if([@[@"applying",@"rollingBack"] containsObject:state])return YES;
        return NO;
    }return NO;
}
- (BOOL)rollbackBeforeActivation:(NSError **)error {
    NSError *readError=nil;NSDictionary *record=[self.store journal:&readError];if(readError){if(error)*error=readError;return NO;}if(!record)return YES;
    if(![record[@"state"] isEqual:@"committed"])return [self applyPending:error];
    NSMutableDictionary *journal=[record mutableCopy];journal[@"state"]=@"rollingBack";[journal removeObjectForKey:@"activated"];
    if(![self.store writeJournal:journal error:error])return NO;return [self applyPending:error];
}
- (BOOL)finishStartupContent:(NSError **)error {
    NSError *readError=nil;NSDictionary *record=[self.store journal:&readError];if(readError){if(error)*error=readError;return NO;}if(!record)return YES;
    NSMutableDictionary *journal=[record mutableCopy];
    if([journal[@"state"] isEqual:@"committed"]){
        BOOL valid=[self.appliedContext isEqual:self.context()]&&[self verifyFields:journal[@"after"] writes:journal[@"afterWrites"] error:NULL]&&[self.appliedContext isEqual:self.context()];
        if(valid){CSBackupCheckpoint(self, @"activationPrepared");valid=[self.appliedContext isEqual:self.context()];}
        if(valid)self.activationRecord=@{@"transactionID":journal[@"transactionID"],@"account":journal[@"account"],@"installationID":journal[@"installationID"]};
        if(!valid){if(![self rollbackBeforeActivation:error])return NO;return EngineFail(error,@"启动期间账号或配置变化，已回滚，请重新打开微信");}
        return YES;
    }
    return [journal[@"state"] isEqual:@"rolledBack"];
}
- (BOOL)confirmStartupContent:(NSError **)error {
    // Called on main under the native account boundary lock while the serial IO queue
    // waits for this handoff. Only the <=4 KiB confirmation is written here; all
    // preference/image work and the large journal have already completed off main.
    if(!self.activationRecord)return YES;
    NSError *publicationError=nil;
    if([self.store confirmActivation:self.activationRecord error:&publicationError])return YES;
    // rename can succeed before parent-directory fsync reports failure. If our exact
    // confirmation is already visible, finish the handoff under the account lock;
    // never leave a readable success marker while releasing that lock to roll back.
    // This guarantees process-interruption recovery, not storage/power-loss durability.
    if([self.store activationConfirmed:self.activationRecord])return YES;
    if(error)*error=publicationError?:CSBackupFailure(@"启动交接标记未保存");
    return NO;
}
- (BOOL)cancelPendingContent:(NSError **)error {
    NSError *readError=nil;NSDictionary *journal=[self.store journal:&readError];if(readError){if(error)*error=readError;return NO;}if(!journal)return YES;
    if([journal[@"state"] isEqual:@"committed"]&&![self.store activationConfirmed:journal]){if(![self rollbackBeforeActivation:error])return NO;return [self.store archiveJournal:error];}
    if(![@[@"prepared",@"committed",@"rolledBack"] containsObject:journal[@"state"]])return EngineFail(error,@"恢复已开始，必须先完成回滚才能取消");
    return [self.store archiveJournal:error];
}
- (NSDictionary *)resetSnapshot:(NSError **)error {
    NSDictionary *snapshot=[self capture:@"重置插件配置" kind:@"manual" allowingMissingAssets:YES excluding:[NSSet setWithObjects:CSCalendarMemoPrefix,CSTimeJournalPrefix,nil] error:error];if(!snapshot)return nil;
    NSMutableDictionary *result=[snapshot mutableCopy];NSMutableArray *fields=[NSMutableArray array];for(NSDictionary *f in snapshot[@"fields"])[fields addObject:@{@"domain":f[@"domain"],@"key":f[@"key"],@"present":@NO}];result[@"fields"]=fields;result[@"assets"]=@{};result[@"operation"]=@"reset";result[@"warnings"]=@[];[result removeObjectsForKeys:@[@"integrity",@"resetRawRevision",@"missingAssets"]];return result;
}
@end
