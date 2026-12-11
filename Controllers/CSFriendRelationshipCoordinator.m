#import "CSFriendRelationshipCoordinator.h"
#import "CSFriendRelationshipNativeAdapter.h"
#import "CSMessageNativeActionAdapter.h"
#import "CSGroupNativeBridge.h"
#import "CSCloseFriendBridge.h"
#import "CSBackupBootstrap.h"
#import "CSAuthorizationManager.h"
#import "CSBackgroundRunManager.h"
#import <UIKit/UIKit.h>

NSString *const CSFriendRelationshipDidChangeNotification = @"CSFriendRelationshipDidChange";

BOOL CSFriendRelationshipCategoryAllowsBatchDeletion(CSFriendRelationshipStatus category) {
    return category == CSFriendRelationshipStatusRemovedOrBlocked || category == CSFriendRelationshipStatusAccountAbnormal;
}

static const NSTimeInterval CSFriendTimeout = 5;
static const NSTimeInterval CSFriendInterval = 1;

static BOOL CSFriendName(id value) {
    return [value isKindOfClass:NSString.class] && [value length] > 0 && [value length] <= 256;
}
static NSError *CSFriendError(NSString *detail) {
    return [NSError errorWithDomain:@"CSFriendRelationship" code:1 userInfo:@{NSLocalizedDescriptionKey:detail}];
}

@interface CSFriendRelationshipProgressSnapshot ()
@property(nonatomic, copy, readwrite) NSString *accountID;
@property(nonatomic, readwrite) NSUInteger accountEpoch;
@property(nonatomic, readwrite) NSUInteger generation;
@property(nonatomic, readwrite) BOOL running;
@property(nonatomic, readwrite) NSUInteger completedCount;
@property(nonatomic, readwrite) NSUInteger totalCount;
@property(nonatomic, readwrite) BOOL hasRecheckableResults;
@property(nonatomic, copy, readwrite) NSArray<NSNumber *> *categoryCounts;
@property(nonatomic, copy, readwrite) NSString *pauseReason;
@end

@implementation CSFriendRelationshipProgressSnapshot
- (instancetype)init {
    if ((self = [super init])) {
        _accountID = @"";
        _categoryCounts = @[@0, @0, @0, @0];
        _pauseReason = @"";
    }
    return self;
}
@end

@interface CSFriendRelationshipCoordinator ()
@property(nonatomic, readwrite) BOOL running;
@property(nonatomic, copy, readwrite) NSString *accountID;
@property(nonatomic, copy, readwrite) NSArray<NSString *> *targets;
@property(nonatomic, copy, readwrite) NSDictionary<NSString *, NSDictionary *> *results;
@property(nonatomic, copy, readwrite) NSString *pauseReason;
@property(nonatomic, strong) CSMessageNativeEnvironment *environment;
@property(nonatomic, strong) NSUserDefaults *defaults;
@property(nonatomic, copy) NSString *inFlight;
@property(nonatomic) NSUInteger epoch, generation;
@property(nonatomic) NSTimeInterval deadline, nextSendTime;
@property(nonatomic, strong) dispatch_source_t timer;
@property(nonatomic) BOOL waitingForExecution, wasBackground;
@property(nonatomic) BOOL deletingContacts;
@property(nonatomic, strong) CSFriendRelationshipProgressSnapshot *cachedProgress;
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults;
- (void)refreshAccount;
- (void)tick;
@end

@implementation CSFriendRelationshipCoordinator
+ (instancetype)shared {
    static CSFriendRelationshipCoordinator *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ instance = [[self alloc] initWithDefaults:NSUserDefaults.standardUserDefaults]; });
    [instance refreshAccount];
    return instance;
}
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults {
    if ((self = [super init])) {
        _defaults = defaults;
        _environment = [CSMessageNativeEnvironment new];
        _accountID = @"";
        _targets = @[];
        _results = @{};
        _pauseReason = @"";
        for (NSString *name in @[@"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(environmentChanged:) name:name object:nil];
        }
        for (NSString *name in @[UIApplicationDidEnterBackgroundNotification, UIApplicationDidBecomeActiveNotification,
                                 CSBackgroundRunStateChangedNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(executionChanged:) name:name object:nil];
        }
        [self refreshAccount];
    }
    return self;
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (_timer) dispatch_source_cancel(_timer);
    if (_running) [CSBackgroundRunManager.sharedManager setFriendRelationshipBackgroundRequested:NO];
}
- (NSString *)storageKey {
    return self.accountID.length ? [@"com.wechat.enhance.friend_check.state." stringByAppendingString:self.accountID] : nil;
}
- (void)notify {
    self.cachedProgress = nil;
    [NSNotificationCenter.defaultCenter postNotificationName:CSFriendRelationshipDidChangeNotification object:self];
}
- (void)save {
    NSString *key = [self storageKey];
    if (!key) return;
    // One replacement keeps the target snapshot, results and in-flight marker consistent.
    [self.defaults setObject:@{@"schema":@1, @"account":self.accountID, @"targets":self.targets,
        @"results":self.results, @"pauseReason":self.pauseReason, @"inFlight":self.inFlight ?: @""} forKey:key];
}
- (void)refreshAccount {
    if (!NSThread.isMainThread) return;
    NSString *account = [self.environment currentAccountID] ?: @"";
    NSUInteger epoch = CSBackupAccountEpoch();
    if ([self.accountID isEqual:account] && self.epoch == epoch) return;
    if (self.running) [self halt:@"账号已变化，当前检测已暂停。"];
    self.cachedProgress = nil;
    self.accountID = account;
    self.epoch = epoch;
    self.targets = @[];
    self.results = @{};
    self.pauseReason = @"";
    self.inFlight = nil;
    NSDictionary *state = self.storageKey ? [self.defaults objectForKey:self.storageKey] : nil;
    if (![state isKindOfClass:NSDictionary.class] || ![state[@"schema"] isEqual:@1] ||
        ![state[@"account"] isEqual:account] || ![state[@"targets"] isKindOfClass:NSArray.class] ||
        ![state[@"results"] isKindOfClass:NSDictionary.class]) return;
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
    for (id name in state[@"targets"]) if (CSFriendName(name)) [names addObject:name];
    NSMutableDictionary *results = [NSMutableDictionary dictionary];
    for (NSString *name in names) {
        NSDictionary *row = state[@"results"][name];
        if (![row isKindOfClass:NSDictionary.class] || ![row[@"status"] isKindOfClass:NSNumber.class] ||
            ![row[@"detail"] isKindOfClass:NSString.class]) continue;
        NSInteger status = [row[@"status"] integerValue];
        if (status >= CSFriendRelationshipStatusMutual && status <= CSFriendRelationshipStatusSkipped) results[name] = row;
    }
    NSString *pending = state[@"inFlight"];
    if (CSFriendName(pending) && [names containsObject:pending]) {
        results[pending] = @{@"status":@(CSFriendRelationshipStatusUnknown), @"detail":@"上次检测中断，请复查。"};
    }
    self.targets = names.array;
    self.results = results;
    self.pauseReason = [state[@"pauseReason"] isKindOfClass:NSString.class] ? state[@"pauseReason"] : @"";
}
- (BOOL)accountValid {
    return NSThread.isMainThread && self.accountID.length && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        self.epoch == CSBackupAccountEpoch() && [[self.environment currentAccountID] isEqual:self.accountID];
}
- (CSFriendRelationshipProgressSnapshot *)progressSnapshot {
    NSAssert(NSThread.isMainThread, @"好友检测进度须在主线程读取。");
    [self refreshAccount];
    BOOL valid = [self accountValid];
    if (valid && self.cachedProgress) return self.cachedProgress;
    CSFriendRelationshipProgressSnapshot *snapshot = [CSFriendRelationshipProgressSnapshot new];
    snapshot.accountID = self.accountID;
    snapshot.accountEpoch = self.epoch;
    snapshot.generation = self.generation;
    snapshot.running = valid && self.running;
    snapshot.pauseReason = self.pauseReason;
    if (!valid) return snapshot;
    NSUInteger completed = 0, total = 0;
    NSUInteger counts[4] = {0, 0, 0, 0};
    for (NSString *name in self.targets) {
        if (![self isEligibleContactName:name]) continue;
        total++;
        NSDictionary *result = self.results[name];
        if (!result) continue;
        completed++;
        NSUInteger category = MIN([result[@"status"] unsignedIntegerValue], (NSUInteger)3);
        if (category != CSFriendRelationshipStatusMutual) snapshot.hasRecheckableResults = YES;
        if (![result[@"excludedFromResultList"] isEqual:@YES]) counts[category]++;
    }
    snapshot.completedCount = completed;
    snapshot.totalCount = total;
    snapshot.categoryCounts = @[@(counts[0]), @(counts[1]), @(counts[2]), @(counts[3])];
    self.cachedProgress = snapshot;
    return snapshot;
}
- (void)invalidateProgressSnapshot {
    NSAssert(NSThread.isMainThread, @"好友检测进度须在主线程更新。");
    self.cachedProgress = nil;
}
- (id)contactForName:(NSString *)name manager:(id)manager {
    @try {
        for (NSString *selector in @[@"getContactByNameFromCache:", @"getContactByNameFromDB:", @"getContactByName:"]) {
            if (!CSMessageNativeSupports(manager, selector, @"@", @[@"@"])) continue;
            id contact = CSMessageNativeInvoke(manager, selector, @[name]);
            if ([[CSMessageActionNativeObject(contact, @"m_nsUsrName") description] isEqual:name]) return contact;
        }
    } @catch (__unused NSException *exception) {}
    return nil;
}
- (id)eligibleContactForName:(NSString *)name manager:(id)manager {
    if (![self accountValid] || !CSFriendName(name) || [name isEqual:self.accountID] ||
        [name containsString:@"@"] || [name hasPrefix:@"gh_"]) return nil;
    CSCloseFriendSnapshot *privacy = CSCloseFriendCurrentSnapshot();
    if (privacy.blocked || ![privacy.accountID isEqual:self.accountID] ||
        CSCloseFriendShouldHideUserName(name, CSCloseFriendSurfaceContact)) return nil;
    id contact = [self contactForName:name manager:manager ?: [self.environment serviceNamed:@"CContactMgr"]];
    if (!contact || CSGroupCategoryForContact(contact) != CSGroupRowCategoryPrivate) return nil;
    for (NSString *flag in @[@"m_isPlugin", @"isPluginPresentedContact", @"isHolderContact",
                              @"isBrandSessionHolder", @"isOpenImContact", @"isOpenImKefuContact"]) {
        if (CSMessageNativeUnsigned(contact, flag)) return nil;
    }
    return contact;
}
- (BOOL)isEligibleContactName:(NSString *)name {
    return [self eligibleContactForName:name manager:nil] != nil;
}
- (NSArray<NSString *> *)eligibleContactNames {
    [self refreshAccount];
    if (![self accountValid]) return @[];
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
    id manager = [self.environment serviceNamed:@"CContactMgr"];
    @try {
        id list = nil;
        if (CSMessageNativeSupports(manager, @"getContactList:contactType:", @"@", @[@"I", @"I"]))
            list = CSMessageNativeInvoke(manager, @"getContactList:contactType:", @[@1, @0]);
        if (![list isKindOfClass:NSArray.class]) {
            for (NSString *selector in @[@"getAllContactUserName", @"getAllContactUserNameFromCache"]) {
                list = CSMessageActionNativeObject(manager, selector);
                if ([list isKindOfClass:NSArray.class]) break;
            }
        }
        if ([list isKindOfClass:NSArray.class]) for (id item in list) {
            NSString *name = [item isKindOfClass:NSString.class] ? item : CSMessageActionNativeObject(item, @"m_nsUsrName");
            if ([self isEligibleContactName:name]) [names addObject:name];
        }
    } @catch (__unused NSException *exception) {}
    return [names.array sortedArrayUsingSelector:@selector(compare:)];
}
- (NSString *)displayNameForContact:(NSString *)name {
    id contact = [self eligibleContactForName:name manager:nil];
    if (!contact) return @"联系人不可用";
    for (NSString *selector in @[@"m_nsRemark", @"m_nsNickName"]) {
        id value = CSMessageActionNativeObject(contact, selector);
        if ([value isKindOfClass:NSString.class] && [value length]) return value;
    }
    return name;
}
- (NSDictionary *)visibleResultForContact:(NSString *)name {
    NSDictionary *result = self.results[name];
    return [result[@"excludedFromResultList"] isEqual:@YES] ? nil : result;
}
- (BOOL)removeResultForContact:(NSString *)name
                       category:(CSFriendRelationshipStatus)category
                        account:(NSString *)account
                          epoch:(NSUInteger)epoch {
    [self refreshAccount];
    if (![self accountValid] || self.epoch != epoch || ![self.accountID isEqual:account] ||
        !CSFriendRelationshipCategoryAllowsBatchDeletion(category) || ![self isEligibleContactName:name]) return NO;
    __block BOOL removed = NO;
    CSBackupPerformAtAccountEpoch(epoch, ^{
        NSDictionary *result = [self visibleResultForContact:name];
        if (![result[@"status"] isEqual:@(category)]) return;
        NSMutableDictionary *hiddenResult = [result mutableCopy];
        hiddenResult[@"excludedFromResultList"] = @YES;
        NSMutableDictionary *rows = [self.results mutableCopy];
        rows[name] = [hiddenResult copy];
        self.results = rows;
        [self save];
        removed = YES;
    });
    if (removed) [self notify];
    return removed;
}
- (void)deleteNextContact:(NSEnumerator<NSString *> *)names
                 manager:(id)manager
                   epoch:(NSUInteger)epoch
                    rows:(NSDictionary<NSString *, NSDictionary *> *)rows
                 removed:(NSUInteger)removed
              completion:(void (^)(NSUInteger, NSError *))completion {
    NSString *name = names.nextObject;
    if (!name) { completion(removed, nil); return; }
    __block BOOL accountCurrent = NO;
    __block BOOL deleted = NO;
    CSBackupPerformAtAccountEpoch(epoch, ^{
        @try {
            accountCurrent = [self accountValid];
            NSDictionary *row = rows[name];
            if (!accountCurrent || (rows && (!row || [self visibleResultForContact:name] != row))) return;
            id contact = [self eligibleContactForName:name manager:manager];
            if (contact) deleted = CSFriendRelationshipNativeDeleteContact(manager, contact);
        } @catch (__unused NSException *exception) {}
    });
    if (!accountCurrent) {
        completion(removed, CSFriendError(@"微信账号已变化，批量删除已停止。"));
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [self deleteNextContact:names manager:manager epoch:epoch rows:rows
                        removed:removed + (deleted ? 1 : 0) completion:completion];
    });
}
- (void)deleteContacts:(NSArray<NSString *> *)names
      matchingCategory:(NSNumber *)category
               account:(NSString *)account
                 epoch:(NSUInteger)epoch
            completion:(void (^)(NSUInteger, NSUInteger, NSError *))completion {
    NSAssert(NSThread.isMainThread, @"批量删除须在主线程提交。");
    [self refreshAccount];
    NSArray<NSString *> *uniqueNames = [NSOrderedSet orderedSetWithArray:names].array;
    NSString *error = nil;
    id manager = nil;
    if (category && !CSFriendRelationshipCategoryAllowsBatchDeletion(category.integerValue))
        error = @"当前结果分类不支持批量删除。";
    else if (self.deletingContacts) error = @"正在批量删除，请稍候。";
    else if (![self accountValid] || self.epoch != epoch || ![self.accountID isEqual:account])
        error = @"微信账号已变化，请返回重新进入。";
    else {
        manager = [self.environment serviceNamed:@"CContactMgr"];
        if (!CSFriendRelationshipNativeCanDeleteContacts(manager)) error = @"当前微信的原生删除接口不可用。";
    }
    if (error) { completion(0, uniqueNames.count, CSFriendError(error)); return; }

    // Result pages bind each name to its current record. Picker selections supply their own confirmed list.
    NSMutableDictionary<NSString *, NSDictionary *> *rows = nil;
    if (category) {
        rows = [NSMutableDictionary dictionary];
        for (NSString *name in uniqueNames) {
            NSDictionary *row = [self visibleResultForContact:name];
            if (row && [row[@"status"] isEqual:category]) rows[name] = row;
        }
    }
    self.deletingContacts = YES;
    [self deleteNextContact:uniqueNames.objectEnumerator manager:manager epoch:epoch rows:rows removed:0
                 completion:^(NSUInteger removed, NSError *batchError) {
        self.deletingContacts = NO;
        [self notify];
        completion(removed, uniqueNames.count - removed, batchError);
    }];
}
- (void)deleteContacts:(NSArray<NSString *> *)names
              category:(CSFriendRelationshipStatus)category
               account:(NSString *)account
                 epoch:(NSUInteger)epoch
            completion:(void (^)(NSUInteger, NSUInteger, NSError *))completion {
    [self deleteContacts:names matchingCategory:@(category) account:account epoch:epoch completion:completion];
}
- (void)deleteSelectedContacts:(NSArray<NSString *> *)names
                       account:(NSString *)account
                         epoch:(NSUInteger)epoch
                    completion:(void (^)(NSUInteger, NSUInteger, NSError *))completion {
    [self deleteContacts:names matchingCategory:nil account:account epoch:epoch completion:completion];
}
- (BOOL)canStart:(NSError **)error {
    [self refreshAccount];
    NSString *detail = nil;
    if (self.running) detail = @"已有检测正在进行。";
    else if (![self accountValid]) detail = @"当前账号尚未就绪，请稍后重试。";
    else if (!CSAuthorizationManager.sharedManager.isAuthorized) detail = @"请先完成插件授权。";
    else if (!CSFriendRelationshipNativeAvailable()) detail = @"当前微信的好友检测接口不可用。";
    else if (CSFriendRelationshipNativeBusy()) detail = @"微信支付正在使用中，请结束后重试。";
    if (detail && error) *error = CSFriendError(detail);
    return detail == nil;
}
- (BOOL)startNames:(NSArray<NSString *> *)names error:(NSError **)error {
    if (![self canStart:error]) return NO;
    if (![names isKindOfClass:NSArray.class] || !names.count) {
        if (error) *error = CSFriendError(@"请先选择好友。");
        return NO;
    }
    NSMutableOrderedSet *unique = [NSMutableOrderedSet orderedSet];
    for (id name in names) if ([self isEligibleContactName:name]) [unique addObject:name];
    if (!unique.count || unique.count != [NSSet setWithArray:names].count) {
        if (error) *error = CSFriendError(@"所选好友已变化或不可见，请重新选择。");
        return NO;
    }
    self.targets = unique.array;
    self.results = @{};
    [self begin];
    return YES;
}
- (BOOL)resume:(NSError **)error {
    if (![self canStart:error]) return NO;
    if (self.targets.count == self.results.count) {
        if (error) *error = CSFriendError(@"没有等待检测的好友。");
        return NO;
    }
    [self begin];
    return YES;
}
- (BOOL)recheck:(NSError **)error {
    if (![self canStart:error]) return NO;
    NSMutableDictionary *rows = [self.results mutableCopy];
    BOOL changed = NO;
    for (NSString *name in self.targets) {
        NSDictionary *row = rows[name];
        if (row && [row[@"status"] integerValue] != CSFriendRelationshipStatusMutual && [self isEligibleContactName:name]) {
            [rows removeObjectForKey:name];
            changed = YES;
        }
    }
    if (!changed) {
        if (error) *error = CSFriendError(@"没有需要复查的可用好友。");
        return NO;
    }
    self.results = rows;
    self.cachedProgress = nil;
    [self begin];
    return YES;
}
- (void)begin {
    self.cachedProgress = nil;
    self.generation++;
    self.pauseReason = @"";
    self.running = YES;
    self.waitingForExecution = NO;
    self.wasBackground = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
    CSBackgroundRunManager *background = CSBackgroundRunManager.sharedManager;
    [background start];
    [background setFriendRelationshipBackgroundRequested:YES];
    self.nextSendTime = NSProcessInfo.processInfo.systemUptime;
    self.timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(self.timer, dispatch_time(DISPATCH_TIME_NOW, 0), NSEC_PER_SEC / 2, 50 * NSEC_PER_MSEC);
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(self.timer, ^{ [weakSelf tick]; });
    dispatch_resume(self.timer);
    [self save];
    [self notify];
}
- (void)setResult:(NSDictionary *)result forName:(NSString *)name {
    self.cachedProgress = nil;
    NSMutableDictionary *rows = [self.results mutableCopy];
    NSMutableDictionary *row = [result mutableCopy];
    row[@"date"] = @(NSDate.date.timeIntervalSince1970);
    rows[name] = [row copy];
    self.results = rows;
}
- (void)tick {
    if (!self.running) return;
    if (![self accountValid] || !CSAuthorizationManager.sharedManager.isAuthorized) {
        [self halt:@"账号或授权状态已变化，检测已暂停。"];
        return;
    }
    if (self.results.count == self.targets.count) { [self halt:@""]; return; }
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    BOOL background = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
    if (!background && self.wasBackground && self.inFlight) self.deadline = now + CSFriendTimeout;
    self.wasBackground = background;
    if (background && !CSBackgroundRunManager.sharedManager.canAttemptFriendRelationshipWork) {
        self.waitingForExecution = YES;
        return;
    }
    if (self.waitingForExecution) {
        self.waitingForExecution = NO;
        if (self.inFlight) self.deadline = now + CSFriendTimeout;
    }
    if (self.inFlight) {
        if (now >= self.deadline) {
            [self setResult:@{@"status":@(CSFriendRelationshipStatusUnknown), @"detail":@"等待响应超时，请复查。"} forName:self.inFlight];
            CSFriendRelationshipNativeInvalidate();
            self.inFlight = nil;
            self.nextSendTime = now + CSFriendInterval;
            [self save];
            [self notify];
        }
        return;
    }
    if (now < self.nextSendTime) return;
    if (CSFriendRelationshipNativeBusy()) {
        [self halt:@"微信支付正在使用中，检测已暂停。"];
        return;
    }
    NSString *name = nil;
    for (NSString *candidate in self.targets) if (!self.results[candidate]) { name = candidate; break; }
    if (!name) { [self halt:@""]; return; }
    if (![self isEligibleContactName:name]) {
        [self setResult:@{@"status":@(CSFriendRelationshipStatusSkipped), @"detail":@"联系人已变化或不可见，已跳过。"} forName:name];
        [self save];
        [self notify];
        return;
    }
    self.inFlight = name;
    self.deadline = now + CSFriendTimeout;
    [self save];
    NSUInteger generation = self.generation;
    __weak typeof(self) weakSelf = self;
    __block BOOL submitted = NO;
    CSBackupPerformAtAccountEpoch(self.epoch, ^{
        if (![self accountValid] || !self.running || self.generation != generation) return;
        submitted = CSFriendRelationshipNativeSubmit(name, ^(NSDictionary *payload, BOOL transportFailed) {
            CSFriendRelationshipCoordinator *owner = weakSelf;
            if (!owner.running || owner.generation != generation || ![owner.inFlight isEqual:name]) return;
            if (![owner accountValid]) { [owner halt:@"账号已变化，检测已暂停。"]; return; }
            NSDictionary *result = CSFriendRelationshipClassify(payload, transportFailed);
            [owner setResult:result forName:name];
            owner.inFlight = nil;
            owner.nextSendTime = NSProcessInfo.processInfo.systemUptime + CSFriendInterval;
            if ([result[@"pause"] boolValue]) [owner halt:result[@"detail"]];
            else if (owner.results.count == owner.targets.count) [owner halt:@""];
            else { [owner save]; [owner notify]; }
        });
    });
    if (!submitted) [self halt:@"好友检测请求未能提交，请稍后重试。"];
}
- (void)halt:(NSString *)reason {
    self.cachedProgress = nil;
    self.generation++;
    self.running = NO;
    self.waitingForExecution = NO;
    if (self.timer) { dispatch_source_cancel(self.timer); self.timer = nil; }
    CSFriendRelationshipNativeInvalidate();
    if (self.inFlight) {
        [self setResult:@{@"status":@(CSFriendRelationshipStatusUnknown), @"detail":@"本次检测已中断，请复查。"} forName:self.inFlight];
        self.inFlight = nil;
    }
    self.pauseReason = reason ?: @"";
    [self save];
    [CSBackgroundRunManager.sharedManager setFriendRelationshipBackgroundRequested:NO];
    [self notify];
}
- (void)pause { if (self.running) [self halt:@"已暂停，可继续检测或复查结果。"]; }
- (void)clear {
    if (!NSThread.isMainThread) return;
    [self refreshAccount];
    if (self.running) [self pause];
    self.cachedProgress = nil;
    self.targets = @[];
    self.results = @{};
    self.pauseReason = @"";
    NSString *key = self.storageKey;
    if (key) [self.defaults removeObjectForKey:key];
    [self notify];
}
- (void)environmentChanged:(NSNotification *)notification {
    (void)notification;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.running) [self halt:@"账号或联系人可见性已变化，检测已暂停。"];
        [self refreshAccount];
        [self notify];
    });
}
- (void)executionChanged:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([notification.name isEqual:UIApplicationDidEnterBackgroundNotification]) self.wasBackground = YES;
        [self tick];
    });
}
@end
