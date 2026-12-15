#import "CSTimePortal.h"
#import "CSTimeDesign.h"
#import "CSTimeRefreshPolicy.h"
#import "CSBackupBootstrap.h"
#import "CSBackupSettingsViewController.h"
#import "CSCalendarProfile.h"
#import "CSCalendarImageSettingsViewController.h"
#import "CSCalendarImageCropSource.h"
#import "CSCalendarImageCropViewController.h"
#import "CSCalendarImageStore.h"
#import "CSCalendarMemoStore.h"
#import "CSCloseFriendBridge.h"
#import "CSGroupNativeBridge.h"
#import "CSGroupPreferences.h"
#import "CSManagedImageLoad.h"
#import "CSNativeContactPicker.h"
#import "CSSettingsPresentation.h"
#import "CSTimeMachineSession.h"
#import "CSTimeMachineView.h"
#import "CSTimeJournal.h"
#import "CSTimeJournalSchema.h"
#import "CSTimeHistory.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static void Notify(void) {
    for (NSString *name in @[@"com.wechat.tweak.settings_changed",@"CSPluginFeatureSummaryDidChangeNotification"])
        [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
}
static void Notice(UIViewController *host,NSString *text) {
    if (!CSSettingsCanPresentFrom(host)) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"时光机器" message:text preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [host presentViewController:alert animated:YES completion:nil];
}
static BOOL Owner(NSString *account,NSUInteger epoch) {
    return account.length && epoch==CSBackupAccountEpoch() && !CSBackupAccountIsSuspended() &&
        CSBackupIsReady() && [CSGroupCurrentAccountID() isEqual:account];
}
BOOL CSTimeMachineActive(void) {return CSTimeOption(@"enabled");}
BOOL CSTimeMachineMessageEnabled(void) {return CSTimeMachineActive() && CSTimeOption(@"message");}
NSArray *CSTimeDetailToken(NSString *chat) {
    if (!CSTimeMachineActive() || CSCloseFriendPluginEntryHidden() || !CSCalendarMemoValidSourceText(chat) ||
        !CSTimeOption([chat hasSuffix:@"@chatroom"] ? @"group" : @"single")) return nil;
    NSString *account=CSGroupCurrentAccountID();
    if (!account.length || ![[CSTimeMachineSession alloc] initWithConfig:@{@"account":account,@"conversation":chat}].current) return nil;
    return @[account,chat,@(CSBackupAccountEpoch()),@(CSCloseFriendCurrentSnapshot().revision)];
}
static void Verify(UIViewController *host,BOOL required,void (^done)(BOOL)) {
    if (!host || !done) return;
    NSUInteger epoch=CSBackupAccountEpoch();
    if (!required) {done(YES);return;}
    LAContext *context=[LAContext new];
    NSError *error=nil;
    if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
        done(NO);Notice(host,error.localizedDescription ?: @"请先设置设备密码。");return;
    }
    // A system authentication sheet can make the app inactive. Only actual
    // backgrounding invalidates the pending request.
    __block BOOL expired=NO;
    id observer=[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note){
        expired=YES;
        [context invalidate];
    }];
    [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication localizedReason:@"验证身份以打开时光机器" reply:^(BOOL ok,__unused NSError *failure) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter removeObserver:observer];
            done(ok && !expired && epoch==CSBackupAccountEpoch() && !CSBackupAccountIsSuspended() &&
                 (!host.navigationController || host.navigationController.topViewController==host) &&
                 host.viewIfLoaded.window && !host.isBeingDismissed && !host.isMovingFromParentViewController);
        });
    }];
}
void CSTimeAuthenticate(UIViewController *host,void (^allowed)(void)) {
    Verify(host,CSTimeOption(@"lock"),^(BOOL ok){if (ok && allowed) allowed();});
}
static void Push(UIViewController *host, UIViewController *page) {
    if (!page || !CSSettingsCanPresentFrom(host)) return;
    if (host.navigationController) [host.navigationController pushViewController:page animated:YES];
    else {
        UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:page];
        [host presentViewController:nav animated:YES completion:nil];
    }
}
static void Option(NSString *key,id value) {
    NSMutableDictionary *options=CSTimeOptions().mutableCopy;
    options[key]=value;
    if (!CSTimeOptionsValid(options)) return;
    [NSUserDefaults.standardUserDefaults setObject:options forKey:CSTimeOptionsKey];
    Notify();
}
static NSString *Count(NSNumber *value) {return value.integerValue ? [NSString stringWithFormat:@"%@ 条",value] : nil;}
static NSString *DateLabel(NSDate *date) {return date ? CSCalendarMemoDateKey(date) : @"暂无记录";}
static NSString *FeatureTitle(NSString *mode) {
    return @{@"memory":@"那年今日",@"blind":@"时光盲盒",@"first":@"我们的第一次",@"compare":@"岁月对照",
        @"saved":@"珍藏回忆",@"heat":@"聊天热力图",@"report":@"聊天默契报告",@"milestone":@"纪念日与里程碑",
        @"words":@"专属暗号与口头禅",@"after":@"后来呢",@"wish":@"愿望清单",@"capsule":@"时间胶囊",
        @"guess":@"猜猜谁说的",@"quotes":@"经典语录",@"year":@"聊天年度回忆录",@"poster":@"生成纪念海报"}[mode];
}
static NSString *Symbol(NSString *mode) {
    return @{@"memory":@"clock.arrow.circlepath",@"blind":@"dice",@"first":@"heart.text.square",@"compare":@"rectangle.split.2x1",
        @"saved":@"star.fill",@"heat":@"square.grid.3x3.fill",@"report":@"chart.bar.fill",@"milestone":@"flag.fill",
        @"words":@"quote.bubble",@"after":@"square.and.pencil",@"wish":@"checklist",@"capsule":@"envelope.fill",
        @"guess":@"questionmark.bubble",@"quotes":@"text.quote",@"year":@"book.closed.fill",@"poster":@"photo.on.rectangle"}[mode];
}

@interface CSTimePanel : CSSettingsTableViewController <PHPickerViewControllerDelegate>
@property(nonatomic,copy) NSString *kind,*owner,*chat;
@property(nonatomic,strong) CSCalendarProfile *sourceProfile;
@property(nonatomic) BOOL inherited;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,strong) CSTimeMachineSession *session;
@property(nonatomic,copy) NSDictionary *entry,*summary;
@property(nonatomic,copy) NSArray *renderedState;
@property(nonatomic,strong) NSDate *refreshAfter,*milestoneStart;
@property(nonatomic) CGFloat milestoneWidth;
@property(nonatomic) BOOL loadingMilestones;
@property(nonatomic,copy) NSString *displayedPhoto;
@property(nonatomic,strong) NSMutableArray<NSArray *> *rows;
@property(nonatomic,strong) NSMutableArray<NSString *> *titles,*footers;
@property(nonatomic,strong) UIButton *cover,*total,*days,*caption;
@property(nonatomic,strong) UIImageView *photo;
@property(nonatomic) BOOL waiting,locked,backgrounded;
@property(nonatomic) NSUInteger generation;
- (void)build;
- (void)selectChat:(BOOL)group;
- (void)edit:(NSString *)key;
- (void)showPhoto;
- (void)bind:(WESessionTabItem *)tab;
@end

static CSTimePanel *Panel(NSString *kind,NSString *chat) {
    CSTimePanel *p=[[CSTimePanel alloc] initWithStyle:UITableViewStyleInsetGrouped];
    p.kind=kind;p.owner=CSGroupCurrentAccountID();p.epoch=CSBackupAccountEpoch();p.chat=chat;
    return p;
}
void CSTimeShowSettings(UIViewController *host) {
    CSTimeAuthenticate(host,^{
        if (!Owner(CSGroupCurrentAccountID(),CSBackupAccountEpoch())) {
            Notice(host,@"微信账号暂未就绪，请在登录完成后重试。");
            return;
        }
        Push(host,Panel(@"global",nil));
    });
}
void CSTimeShowPortal(UIViewController *host,NSString *chat) {
    CSTimeShowProfilePortal(host,chat,nil);
}
void CSTimeShowProfilePortal(UIViewController *host,NSString *chat,NSUserDefaults *preferences) {
    NSString *owner=CSGroupCurrentAccountID();
    NSUInteger epoch=CSBackupAccountEpoch();
    if (!chat.length || !owner.length) return;
    CSCalendarProfile *source=[preferences isKindOfClass:CSCalendarProfile.class] ? (CSCalendarProfile *)preferences : nil;
    [source refresh];
    BOOL inherited=source.following;
    CSTimeAuthenticate(host,^{
        if (!Owner(owner,epoch) || ![[CSTimeMachineSession alloc] initWithConfig:@{@"account":owner,@"conversation":chat}].current) return;
        if (!CSTimeMachineActive()) {Push(host,Panel(@"global",nil));return;}
        if (source && (![source.account isEqual:owner] || ![source timeMachineConfigForConversation:chat] ||
                       source.following!=inherited)) {
            Notice(host,@"分组绑定已变化，请从首页重新打开。");
            return;
        }
        CSTimePanel *page=Panel(@"portal",chat);
        page.sourceProfile=source;
        page.inherited=inherited;
        Push(host,page);
    });
}
void CSTimeOpenFeature(UIViewController *host,NSDictionary *config,NSString *mode) {
    NSString *chat=config[@"conversation"];
    if (!chat.length || ![[CSTimeMachineSession alloc] initWithConfig:config].current) return;
    if ([mode isEqual:@"milestone"]) Push(host,Panel(mode,chat));
    else if ([@[@"saved",@"wish",@"after",@"capsule"] containsObject:mode]) Push(host,CSTimeJournalPage(chat,mode));
    else if ([mode isEqual:@"memory"]) CSTimePresentMemories(host,config);
    else Push(host,CSTimeHistoryPage(config,mode));
}

@implementation CSTimePanel
- (BOOL)valid {
    if (self.locked || !Owner(self.owner,self.epoch)) return NO;
    if ([self.kind isEqual:@"global"]) return YES;
    if (!CSTimeMachineActive()) return NO;
    return !self.chat || [[CSTimeMachineSession alloc] initWithConfig:@{@"account":self.owner,@"conversation":self.chat}].current;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@{@"global":@"时光机器",@"portal":@"时光机器",@"edit":@"时光机设置",@"list":@"我的时光机",
                 @"bind":@"设置为首页时光机",@"milestone":@"纪念日与里程碑",@"priority":@"轮换顺序"}[self.kind];
    self.tableView.separatorInset=UIEdgeInsetsMake(0,54,0,0);
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    [CSSettingTableViewCell registerToTableView:self.tableView];
    if ([self.kind isEqual:@"milestone"]) {
        self.tableView.backgroundColor=CTPaper();
        self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3"]
            style:UIBarButtonItemStylePlain target:self action:@selector(milestoneOptions)];
        self.navigationItem.rightBarButtonItem.accessibilityLabel=@"纪念设置";
        self.navigationItem.rightBarButtonItem.tintColor=CTInk();
    }
    if ([self.kind isEqual:@"portal"]) self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"gearshape"] style:UIBarButtonItemStylePlain target:self action:@selector(settings)];
    for (NSString *name in @[@"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,UIApplicationDidBecomeActiveNotification,
                             UIApplicationWillResignActiveNotification,UIApplicationDidEnterBackgroundNotification,NSCalendarDayChangedNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
}
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];[self refreshIfNeeded];}
- (void)viewDidAppear:(BOOL)animated {[super viewDidAppear:animated];if (![self valid]) [self leave];}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.navigationController || self.isMovingFromParentViewController || self.isBeingDismissed)
        self.session.cancelled=YES;
}
- (void)leave {
    self.session.cancelled=YES;
    self.viewIfLoaded.hidden=YES;
    self.generation++;
    if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
    UINavigationController *nav=self.navigationController;
    NSUInteger i=[nav.viewControllers indexOfObjectIdenticalTo:self];
    if (i==NSNotFound || !nav) return;
    if (i>0) [nav popToViewController:nav.viewControllers[i-1] animated:NO];
    else [nav dismissViewControllerAnimated:NO completion:nil];
}
- (void)changed:(NSNotification *)n {
    if (!NSThread.isMainThread) {dispatch_async(dispatch_get_main_queue(),^{[self changed:n];});return;}
    if ([n.name isEqual:UIApplicationWillResignActiveNotification]) {self.viewIfLoaded.hidden=YES;return;}
    if ([n.name isEqual:UIApplicationDidEnterBackgroundNotification]) {
        self.backgrounded=YES;
        self.locked=CSTimeOption(@"lock");
        if (self.locked) {
            // Re-enter through the guarded root, including when a child was pushed.
            for (UIViewController *page in self.navigationController.viewControllers) {
                if ([page isKindOfClass:CSTimePanel.class]) {if (page==self) [self leave];break;}
            }
        }
        return;
    }
    if (self.locked) return;
    if (![self valid]) {[self leave];return;}
    self.viewIfLoaded.hidden=NO;
    if ([n.name isEqual:UIApplicationDidBecomeActiveNotification]) {
        if (!self.backgrounded) return;
        self.backgrounded=NO;
    }
    if (self.navigationController.topViewController==self && !self.presentedViewController) [self refreshIfNeeded];
}
- (void)settings {
    if (!self.valid) return;
    CSTimePanel *editor=Panel(@"edit",self.chat);
    editor.sourceProfile=self.sourceProfile;
    editor.inherited=self.inherited;
    Push(self,editor);
}
// Only a card-originated style edit targets a tab. Chat details keep their
// existing conversation-wide defaults, including when more than one tab is bound.
- (CSCalendarProfile *)styleProfile {
    CSCalendarProfile *profile=self.sourceProfile;
    if (![profile.account isEqual:self.owner] || ![profile timeMachineConfigForConversation:self.chat] ||
        profile.following!=self.inherited) return nil;
    if (!self.inherited) return profile;
    return [[CSCalendarProfile alloc] initWithDefaults:NSUserDefaults.standardUserDefaults
        account:self.owner tab:CSCalendarDefaultTab];
}
- (void)rowGroup:(NSString *)title items:(NSArray *)items foot:(NSString *)footer {
    if (!items.count) return;
    [self.titles addObject:title ?: @""];[self.rows addObject:items];[self.footers addObject:footer ?: @""];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t {return self.rows.count;}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s {return self.rows[s].count;}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)ip {return 53;}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s {return self.titles[s].length ? self.titles[s] : nil;}
- (NSString *)tableView:(UITableView *)t titleForFooterInSection:(NSInteger)s {return self.footers[s].length ? self.footers[s] : nil;}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    CSSettingItem *item=self.rows[path.section][path.row];
    CSSettingTableViewCell *cell=[table dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
    [cell configureWithItem:item];
    if (item.itemType!=CSSettingItemTypeSwitch) {
        cell.accessoryType=item.actionBlock ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
        cell.selectionStyle=item.actionBlock ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    }
    return cell;
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [table deselectRowAtIndexPath:ip animated:YES];
    CSSettingItem *item=self.rows[ip.section][ip.row];
    if (self.valid && item.actionBlock && CSSettingsCanPresentFrom(self)) item.actionBlock();
}
static CSSettingItem *Link(NSString *title,NSString *symbol,UIColor *color,NSString *detail,void (^block)(void)) {
    CSSettingItem *row=[CSSettingItem actionItemWithTitle:title iconName:symbol iconColor:color];
    row.detail=detail;row.actionBlock=block;return row;
}
- (void)options:(NSArray *)titles title:(NSString *)title select:(void (^)(NSInteger))select {
    if (!CSSettingsCanPresentFrom(self)) return;
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weak=self;__weak UIAlertController *weakSheet=sheet;
    [titles enumerateObjectsUsingBlock:^(NSString *label,NSUInteger i,BOOL *stop){
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){
            CSSettingsAfterDismissingSheet(weakSheet,^{if (weak.valid) select(i);});
        }]];
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView=self.tableView;
    sheet.popoverPresentationController.sourceRect=CGRectMake(CGRectGetMidX(self.tableView.bounds),CGRectGetMidY(self.tableView.bounds),1,1);
    [self presentViewController:sheet animated:YES completion:nil];
}
- (CSSettingItem *)toggle:(NSString *)title key:(NSString *)key symbol:(NSString *)symbol {
    BOOL enabled=[key isEqual:@"enabled"] ? CSTimeMachineActive() : CSTimeOption(key);
    __weak typeof(self) weak=self;
    return [CSSettingItem switchItemWithTitle:title iconName:symbol iconColor:UIColor.systemTealColor switchValue:enabled valueChangedBlock:^(BOOL on){
        if (!weak.valid) return;
        if ([key isEqual:@"lock"]) {
            Verify(weak,YES,^(BOOL success){if (success) Option(key,@(on));[weak build];});
        } else {Option(key,@(on));[weak build];}
    }];
}
// Local edits are immediate. A navigation round trip or a transient system
// sheet does not invalidate completed work or move its original deadline.
- (NSArray *)renderState {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    NSMutableArray *state=[@[CSTimeOptions(),@(CSCloseFriendCurrentSnapshot().revision),
        CSCalendarMemoDateKey(NSDate.date),NSTimeZone.localTimeZone.name] mutableCopy];
    if ([@[@"portal",@"global",@"list"] containsObject:self.kind]) [state addObject:@(CSTimeJournalRevision())];
    if (self.chat || [@[@"global",@"list"] containsObject:self.kind]) {
        [state addObject:[d dictionaryForKey:CSTimeBookKey(self.owner)] ?: @{}];
        [state addObject:[d dictionaryForKey:CSCalendarProfileKey(self.owner)] ?: @{}];
    }
    return state;
}
- (void)refreshIfNeeded {
    if (!self.valid) {self.view.hidden=YES;return;}
    self.view.hidden=NO;
    if (self.refreshAfter.timeIntervalSinceNow>0 && [self.renderedState isEqual:self.renderState]) {
        if (!self.chat || self.session.current) return;
        // Backgrounding cancels readers. Rebind completed, unchanged summary
        // views without recreating their header or clearing the visible values.
        if ([self.kind isEqual:@"portal"] && self.summary && !self.waiting &&
            (!self.entry[@"photo"] || self.photo.image)) {
            self.session=[[CSTimeMachineSession alloc] initWithConfig:self.session.config];
            if (self.session.current && self.session.recentSummary) return;
        }
    }
    [self build];
}
- (void)build {
    if (!self.valid || self.locked) {self.view.hidden=YES;return;}
    self.view.hidden=NO;
    self.renderedState=self.renderState;
    self.refreshAfter=[NSDate dateWithTimeIntervalSinceNow:CSTimeSummaryTTL];
    self.summary=nil;
    self.rows=[NSMutableArray array];self.titles=[NSMutableArray array];self.footers=[NSMutableArray array];
    self.session.cancelled=YES;self.generation++;
    if (self.chat) {
        self.entry=CSTimeEntry(NSUserDefaults.standardUserDefaults,self.owner,self.chat);
        self.session=[[CSTimeMachineSession alloc] initWithConfig:self.entry[@"config"]];
    }
    if ([self.kind isEqual:@"global"]) [self global];
    if ([self.kind isEqual:@"portal"]) [self portal];
    if ([self.kind isEqual:@"edit"]) [self editRows];
    if ([self.kind isEqual:@"list"]) [self library];
    if ([self.kind isEqual:@"bind"]) [self bindings];
    if ([self.kind isEqual:@"milestone"]) [self milestoneRows];
    if ([self.kind isEqual:@"priority"]) [self priorityRows];
    [self.tableView reloadData];
}
- (NSArray *)visibleChats {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    NSMutableSet *chats=[NSMutableSet setWithArray:CSTimeBooks(d,self.owner).allKeys];
    NSDictionary *j=[d dictionaryForKey:CSTimeJournalKey(self.owner)];
    if (CSTimeJournalValid(j,self.owner)) [chats addObjectsFromArray:j.allKeys];
    NSMutableArray *visible=[NSMutableArray array];
    for (NSString *chat in chats) {
        if ([[CSTimeMachineSession alloc] initWithConfig:@{@"account":self.owner,@"conversation":chat}].current) [visible addObject:chat];
    }
    return [visible sortedArrayUsingSelector:@selector(compare:)];
}
- (void)global {
    __weak typeof(self) weak=self;
    NSMutableArray *options=[NSMutableArray arrayWithObject:[self toggle:@"启用时光机器" key:@"enabled" symbol:@"clock.arrow.circlepath"]];
    if (CSTimeMachineActive()) [options addObjectsFromArray:@[
        [self toggle:@"好友详情页显示入口" key:@"single" symbol:@"person.fill"],
        [self toggle:@"群聊详情页显示入口" key:@"group" symbol:@"person.3.fill"],
        [self toggle:@"长按消息加入时光机" key:@"message" symbol:@"text.bubble"]]];
    [self rowGroup:@"基础设置" items:options foot:@"只在本机按需读取。关闭独立入口会保留原有首页卡片和已保存的内容。"];
    if (!CSTimeMachineActive()) return;
    NSMutableArray *items=[NSMutableArray arrayWithObject:Link(@"我的时光机",@"books.vertical",UIColor.systemBlueColor,
        [NSString stringWithFormat:@"%lu 个",(unsigned long)self.visibleChats.count],^{Push(weak,Panel(@"list",nil));})];
    NSDictionary *counts=CSTimeJournalCounts(nil);
    for (NSString *mode in @[@"saved",@"after",@"wish",@"capsule"])
        [items addObject:Link([@"全部" stringByAppendingString:FeatureTitle(mode)],Symbol(mode),UIColor.systemOrangeColor,Count(counts[mode]),^{Push(weak,CSTimeJournalPage(nil,mode));})];
    [self rowGroup:@"时光机管理" items:items foot:nil];
    [self rowGroup:@"显示设置" items:@[
        Link(@"默认展示样式",@"rectangle.3.group",UIColor.systemTealColor,CSTimeStyleName(CSTimeOptions()[@"style"]),^{[weak chooseStyle];}),
        Link(@"智能轮换顺序",@"arrow.up.arrow.down",UIColor.systemTealColor,nil,^{Push(weak,Panel(@"priority",nil));}),
        Link(@"首页时光机设置",@"house.fill",UIColor.systemBlueColor,nil,^{Push(weak,[[CSCalendarImageSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped]);})] foot:@"首页卡片可按聊天分组独立设置，默认样式对未单独设置的卡片生效。"];
    [self rowGroup:@"隐私与数据" items:@[
        [self toggle:@"进入时验证身份" key:@"lock" symbol:@"faceid"],
        [self toggle:@"隐藏首页聊天原文" key:@"hideText" symbol:@"eye.slash"],
        Link(@"清除统计缓存",@"arrow.triangle.2.circlepath",UIColor.systemGrayColor,nil,^{
            [CSTimeMachineSession invalidateCache];CSTimeHistoryClearCache();Notify();Notice(weak,@"已清除本机统计缓存，聊天记录和纪念内容均已保留。");
        }), Link(@"数据备份与恢复",@"externaldrive",UIColor.systemBlueColor,nil,^{Push(weak,[[CSBackupSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped]);})]
        foot:@"验证使用系统面容、指纹或设备密码。启用后，切到后台会退出时光机。首页封面和统计仍然可见，原文预览关闭。"];
}
- (void)priorityRows {
    __weak typeof(self) weak=self;
    NSArray *order=CSTimeOptions()[@"priority"] ?: @[@"milestone",@"capsule",@"after",@"memory",@"blind"];
    NSMutableArray *items=[NSMutableArray array];
    for(NSString *mode in order) [items addObject:Link(FeatureTitle(mode),Symbol(mode),UIColor.systemTealColor,@"移到首位",^{
        NSMutableArray *next=order.mutableCopy;[next removeObject:mode];[next insertObject:mode atIndex:0];Option(@"priority",next);[weak build];
    })];
    [self rowGroup:@"点击一项移到首位" items:items foot:@"在首页启用智能轮换后，优先显示排在前面的可用内容。时光盲盒随时可用，建议排在最后。"];
}
- (void)library {
    __weak typeof(self) weak=self;
    [self rowGroup:nil items:@[Link(@"选择好友或群聊",@"plus.circle",UIColor.systemBlueColor,nil,^{
        [weak options:@[@"选择好友",@"选择群聊"] title:@"打开时光机" select:^(NSInteger i){[weak selectChat:i==1];}];
    })] foot:@"自动汇集已设置合照、日期、首页卡片或珍藏过回忆的会话。"];
    NSMutableArray *single=[NSMutableArray array],*groups=[NSMutableArray array];
    for (NSString *chat in self.visibleChats) {
        CSTimeMachineSession *s=[[CSTimeMachineSession alloc] initWithConfig:@{@"account":self.owner,@"conversation":chat}];
        BOOL group=[chat hasSuffix:@"@chatroom"];
        if (s.current) [(group ? groups : single) addObject:Link(s.displayName ?: @"未命名",group ? @"person.3.fill":@"person.fill",UIColor.systemTealColor,nil,^{
            CSTimePanel *page=Panel(@"portal",chat);
            if (weak.valid && page.valid) Push(weak,page);
        })];
    }
    [self rowGroup:@"好友" items:single foot:nil];[self rowGroup:@"群聊" items:groups foot:nil];
}
- (void)selectChat:(BOOL)group {
    __weak typeof(self) weak=self;NSError *error=nil;
    if (!CSNativeContactPickerPresentSingleWithNativeSave(self,group ? @"选择群聊":@"选择好友",group,nil,^BOOL{return weak.valid;},^(NSString *chat) {
        if (weak.valid && chat.length) Push(weak,Panel(@"portal",chat));
    },&error)) Notice(self,error.localizedDescription ?: @"暂时无法选择会话");
}
- (void)portal {
    __weak typeof(self) weak=self;
    NSDictionary *counts=CSTimeJournalCounts(self.chat);
    BOOL group=[self.chat hasSuffix:@"@chatroom"];
    [self header];
    if ([counts[@"due"] integerValue]>0) {
        NSString *title=[NSString stringWithFormat:@"有 %@ 封时间胶囊可以拆开了",counts[@"due"]];
        [self rowGroup:@"今天" items:@[Link(title,@"envelope.open.fill",UIColor.systemOrangeColor,@"去拆信",^{
            CSTimeOpenFeature(weak,weak.entry[@"config"],@"capsule");
        })] foot:nil];
    }
    NSArray *categories=@[@"时光回忆",@"陪伴记录",@"未来约定",group ? @"群聊故事" : @"趣味回忆",@"时光纪念册"];
    NSArray *sections=@[@[@"memory",@"blind",@"first",@"compare",@"saved"],@[@"heat",@"report",@"milestone",@"words"],
                        @[@"after",@"wish",@"capsule"],@[@"guess",@"quotes"],@[@"year",@"poster"]];
    NSArray *palette=@[UIColor.systemTealColor,UIColor.systemBlueColor,UIColor.systemOrangeColor,UIColor.systemPurpleColor,UIColor.systemPinkColor];
    for (NSUInteger i=0;i<sections.count;i++) {
        NSMutableArray *items=[NSMutableArray array];
        for (NSString *mode in sections[i]) {
            NSString *title=FeatureTitle(mode),*detail=Count(counts[mode]);
            if (group) title=@{@"report":@"群聊活跃报告",@"quotes":@"群聊经典语录",@"first":@"群聊第一次",@"year":@"群聊年度回忆录"}[mode] ?: title;
            if ([mode isEqual:@"wish"] && counts[mode]) detail=[NSString stringWithFormat:@"%@ / %@",counts[@"done"],counts[mode]];
            if ([mode isEqual:@"capsule"] && [counts[@"due"] integerValue]) detail=[NSString stringWithFormat:@"%@ 封待拆",counts[@"due"]];
            [items addObject:Link(title,Symbol(mode),palette[i],detail,^{
                CSTimeOpenFeature(weak,weak.entry[@"config"],mode);
            })];
        }
        [self rowGroup:categories[i] items:items foot:i==1 ? @"统计范围为当前账号本机可读取的消息。清理记录、更换设备或权限受限会影响结果。" : nil];
    }
    [self rowGroup:nil items:@[Link(@"设置为首页时光机",@"house.fill",UIColor.systemGreenColor,nil,^{Push(weak,Panel(@"bind",weak.chat));})]
        foot:@"可以为不同分组选择不同的会话，原有分组专属合照会保留。"];
}
- (UIButton *)control:(NSString *)title size:(CGFloat)size action:(SEL)action {
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.titleLabel.font=[UIFont systemFontOfSize:size weight:size>20 ? UIFontWeightBold : UIFontWeightMedium];
    button.titleLabel.adjustsFontSizeToFitWidth=YES;button.titleLabel.minimumScaleFactor=.7;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}
- (void)editDay {[self edit:@"start"];}
- (void)editText {[self edit:@"caption"];}
- (void)report {if (self.valid) CSTimeOpenFeature(self,self.entry[@"config"],@"report");}
- (void)readTotal {
    if (!self.session.current || self.waiting) return;
    self.waiting=YES;[self.total setTitle:@"统计中…" forState:UIControlStateNormal];
    __weak typeof(self) weak=self;
    CSTimeHistoryTotal(self.session,^(NSNumber *n){
        weak.waiting=NO;
        [weak.total setTitle:n ? n.stringValue : @"暂不可用" forState:UIControlStateNormal];
        if (!n) Notice(weak,@"可读记录不完整或超出一次统计范围，请在聊天报告中按年份查看。");
    });
}
- (void)header {
    self.waiting=NO;
    UIImage *retained=[self.displayedPhoto isEqual:self.entry[@"photo"]] ? self.photo.image : nil;
    self.displayedPhoto=self.entry[@"photo"];
    CGFloat w=MAX(280,CGRectGetWidth(self.tableView.bounds)),cw=w-32;
    UIView *container=[[UIView alloc] initWithFrame:CGRectMake(0,0,w,254)];
    container.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    self.cover=[self control:nil size:12 action:@selector(showPhoto)];
    self.cover.frame=CGRectMake(16,10,cw,171);
    self.cover.accessibilityLabel=@"编辑时光机合照";
    self.cover.layer.cornerRadius=18;self.cover.clipsToBounds=YES;
    self.cover.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    UIImageView *pic=[[UIImageView alloc] initWithFrame:self.cover.bounds];
    pic.backgroundColor=[UIColor colorWithRed:.28 green:.55 blue:.56 alpha:1];pic.contentMode=UIViewContentModeScaleAspectFill;
    pic.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [self.cover addSubview:pic];self.photo=pic;
    CAGradientLayer *gradient=[CAGradientLayer layer];gradient.frame=pic.bounds;
    gradient.colors=@[(id)[UIColor colorWithRed:.05 green:.18 blue:.25 alpha:.23].CGColor,(id)[UIColor colorWithRed:.05 green:.18 blue:.25 alpha:.77].CGColor];
    [pic.layer addSublayer:gradient];[container addSubview:self.cover];
    UILabel *name=[[UILabel alloc] initWithFrame:CGRectMake(27,17,cw-54,26)];
    name.textColor=UIColor.whiteColor;name.textAlignment=NSTextAlignmentCenter;name.text=self.session.displayName ?: @"时光机器";
    name.font=[UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [self.cover addSubview:name];
    UIImageView *camera=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"camera.fill"]];
    camera.frame=CGRectMake(cw-35,16,20,17);camera.tintColor=UIColor.whiteColor;
    camera.autoresizingMask=UIViewAutoresizingFlexibleLeftMargin;[self.cover addSubview:camera];
    self.days=[self control:@"正在读取…" size:30 action:@selector(editDay)];
    self.days.frame=CGRectMake(12,46,cw-24,54);[self.cover addSubview:self.days];
    UILabel *range=[[UILabel alloc] initWithFrame:CGRectMake(8,99,cw-16,21)];
    range.textAlignment=NSTextAlignmentCenter;range.textColor=[UIColor colorWithWhite:1 alpha:.86];
    range.font=[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.cover addSubview:range];
    self.caption=[self control:self.entry[@"config"][@"caption"] ?: @"写一句纪念文案" size:14 action:@selector(editText)];
    self.caption.frame=CGRectMake(12,122,cw-24,40);[self.cover addSubview:self.caption];
    for (UIView *v in @[name,range,self.days,self.caption]) v.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    UIStackView *stats=[[UIStackView alloc] initWithFrame:CGRectMake(16,190,cw,64)];
    stats.autoresizingMask=UIViewAutoresizingFlexibleWidth;stats.distribution=UIStackViewDistributionFillEqually;
    stats.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;stats.layer.cornerRadius=14;
    [container addSubview:stats];
    for (NSUInteger i=0;i<3;i++) {
        UIButton *column=[self control:i ? @"…" : @"点击统计" size:16 action:i ? @selector(report) : @selector(readTotal)];
        [column setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        column.frame=CGRectMake(0,0,cw/3,64);
        column.titleLabel.transform=CGAffineTransformMakeTranslation(0,-8);
        UILabel *label=[[UILabel alloc] initWithFrame:CGRectMake(0,37,cw/3,18)];
        label.text=@[@"消息总数",@"本月消息",@"连续聊天"][i];label.textAlignment=NSTextAlignmentCenter;
        label.textColor=UIColor.secondaryLabelColor;label.font=[UIFont systemFontOfSize:12];
        label.autoresizingMask=UIViewAutoresizingFlexibleWidth;
        [column addSubview:label];[stats addArrangedSubview:column];
        if (!i) self.total=column;
    }
    self.tableView.tableHeaderView=container;
    __weak typeof(self) weak=self;
    NSUInteger generation=self.generation;
    NSString *photo=self.entry[@"photo"];
    if (retained) self.photo.image=retained;
    else if (photo.length) CSManagedImageLoad(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^BOOL{
        return weak.session.current && weak.generation==generation;
    },^UIImage *{
        NSData *data=[CSCalendarImageStore imageDataAtPath:photo];
        return data ? [[UIImage imageWithData:data] imageByPreparingThumbnailOfSize:CGSizeMake(1200,600)] : nil;
    },^(UIImage *img){weak.photo.image=img;});
    // The portal always displays statistics, independently of compact home switches.
    NSMutableDictionary *all=[self.entry[@"config"] mutableCopy];
    all[@"month"]=@YES;all[@"first"]=@YES;all[@"streak"]=@YES;
    self.session=[[CSTimeMachineSession alloc] initWithConfig:all];
    [self.session readSummary:^(NSDictionary *result){
        CSTimePanel *live=weak;
        if (!live.session.current || live.generation!=generation) return;
        live.summary=result;
        live.refreshAfter=CSTimeSummaryDeadline(result);
        NSDate *start=CSCalendarMemoDateFromKey(all[@"start"]) ?: result[@"first"];
        NSInteger days=start ? MAX(0,[live.session.timeline daysSince:start]) : 0;
        NSString *verb=all[@"start"] && ![live.chat hasSuffix:@"@chatroom"] ? @"认识" : @"相伴";
        NSString *title=start ? [NSString stringWithFormat:@"%@ %ld 天",verb,(long)days] : @"设置起始日期";
        [live.days setTitle:title forState:UIControlStateNormal];
        range.text=start ? [NSString stringWithFormat:@"%@  —  %@",DateLabel(start),DateLabel(NSDate.date)] : @"本机暂无可读的起始日期";
        for (NSInteger i=1;i<=2;i++) {
            UIButton *cell=stats.arrangedSubviews[i];NSNumber *n=result[i==1 ? @"month" : @"streak"];
            [cell setTitle:n ? [n.stringValue stringByAppendingString:i==1 ? @" 条":@" 天"] : @"—" forState:UIControlStateNormal];
        }
        if (start) for (NSDictionary *event in CSTimeMilestones(start,NSDate.date,live.entry)) {
            if ([event[@"delta"] integerValue]!=0) continue;
            [live.caption setTitle:live.entry[@"greeting"] ?: [@"今天值得纪念 · " stringByAppendingString:event[@"title"]] forState:UIControlStateNormal];
            if (!UIAccessibilityIsReduceMotionEnabled()) {
                live.days.transform=CGAffineTransformMakeScale(.94,.94);
                [UIView animateWithDuration:.45 animations:^{live.days.transform=CGAffineTransformIdentity;}];
            }
            break;
        }
    }];
}
- (void)editRows {
    __weak typeof(self) weak=self;
    NSDictionary *config=self.entry[@"config"];
    [self rowGroup:@"纪念设置" items:@[
        Link(@"专属合照",@"photo",UIColor.systemGreenColor,self.entry[@"photo"] ? @"已选择":@"从相册选择",^{[weak showPhoto];}),
        Link(@"起始日期",@"calendar",UIColor.systemOrangeColor,config[@"start"] ?: @"最早聊天",^{[weak editDay];}),
        Link(@"纪念文案",@"text.quote",UIColor.systemPinkColor,config[@"caption"] ?: @"未设置",^{[weak editText];}),
        Link(@"纪念日与里程碑",@"flag.fill",UIColor.systemTealColor,nil,^{Push(weak,Panel(@"milestone",weak.chat));})]
        foot:@"起始日为第 0 天。未设置时以本机最早可读聊天日期计算。"];
    NSDictionary *styleConfig=self.sourceProfile ? [self.styleProfile dictionaryForKey:CSTimeMachineConfigKey] : config;
    NSString *style=styleConfig[@"style"] ? CSTimeStyleName(styleConfig[@"style"]) : @"跟随默认";
    NSString *footer=@"更改合照、日期和文案时同步到共用此设置的分组。分组单独修改过的内容仍会保留。";
    if (self.sourceProfile) {
        BOOL root=self.inherited || [self.sourceProfile.tab isEqual:CSCalendarDefaultTab];
        footer=root ? @"这里修改「全部」和跟随它的分组的卡片样式。手动选择后退出智能轮换。" :
            @"首页卡片样式仅对当前分组生效。手动选择后退出该分组的智能轮换。";
    }
    [self rowGroup:@"会话首页" items:@[Link(@"绑定聊天分组",@"rectangle.stack",UIColor.systemBlueColor,nil,^{Push(weak,Panel(@"bind",weak.chat));}),
        Link(@"首页卡片样式",@"rectangle.on.rectangle",UIColor.systemPurpleColor,styleConfig ? style : @"绑定已变化",^{[weak chooseStyle];})]
        foot:footer];
}
- (void)save:(NSString *)field value:(id)value {
    if (!self.valid || !self.chat) return;
    if ([field isEqual:@"style"] && self.sourceProfile) {
        __block CSCalendarProfile *target=nil;
        __block BOOL saved=NO;
        CSBackupPerformAtAccountEpoch(self.epoch,^{
            target=self.styleProfile;
            saved=[target saveTimeMachineStyle:value conversation:self.chat];
        });
        if (!saved) {Notice(self,@"分组绑定已变化，请从首页重新打开。");return;}
        CSTimePostStyleSelection(target);
        [self build];
        return;
    }
    NSMutableDictionary *entry=[CSTimeEntry(NSUserDefaults.standardUserDefaults,self.owner,self.chat) mutableCopy];
    NSString *previous=entry[@"photo"];
    if ([@[@"start",@"caption",@"style"] containsObject:field]) {
        NSMutableDictionary *config=[entry[@"config"] mutableCopy];config[field]=value;entry[@"config"]=config;
    } else entry[field]=value;
    __block BOOL success=NO;
    CSBackupPerformAtAccountEpoch(self.epoch,^{ success=CSTimeSaveEntry(NSUserDefaults.standardUserDefaults,entry); });
    if (!success) {Notice(self,@"设置未保存。请检查日期、文案或账号状态。");return;}
    if ([field isEqual:@"photo"] && previous && ![previous isEqual:value]) {
        CSCalendarProfile *profile=[[CSCalendarProfile alloc] initWithDefaults:NSUserDefaults.standardUserDefaults account:self.owner tab:CSCalendarDefaultTab];
        if (![profile referencesImage:previous]) {
            [CSCalendarImageCropSource removeForBanner:previous];
            [CSCalendarImageStore removeImageAtPath:previous error:NULL];
        }
    }
    Notify();[self build];
}
- (void)chooseStyle {
    NSArray *styles=CSTimeStyles();NSMutableArray *titles=[NSMutableArray array];
    if (self.chat) [titles addObject:@"跟随默认"];
    for (NSString *style in styles) [titles addObject:CSTimeStyleName(style)];
    __weak typeof(self) weak=self;
    [self options:titles title:@"选择展示样式" select:^(NSInteger index){
        if (weak.chat) [weak save:@"style" value:index ? styles[index-1] : nil];
        else {Option(@"style",styles[index]);[weak build];}
    }];
}
- (void)dateChanged:(UIDatePicker *)picker {
    UIAlertController *a=(id)self.presentedViewController;
    if ([a isKindOfClass:UIAlertController.class]) a.textFields.firstObject.text=DateLabel(picker.date);
}
- (void)edit:(NSString *)field {
    if (!self.valid) return;
    BOOL date=[field isEqual:@"start"],numbers=[field isEqual:@"milestones"];
    NSString *title=@{@"start":@"纪念起始日期",@"caption":@"纪念文案",@"milestones":@"自定义里程碑",@"greeting":@"纪念日文案"}[field];
    NSString *message=numbers ? @"输入 1 至 99999 的天数，可用逗号分隔，最多 32 个。" : date ? @"请选择今天或以前的日期。" : @"最多 80 字，留空恢复默认。";
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *text){
        text.text=numbers ? [self.entry[field] componentsJoinedByString:@","] : self.entry[@"config"][field] ?: self.entry[field];
        if (!date) return;
        UIDatePicker *picker=[UIDatePicker new];picker.datePickerMode=UIDatePickerModeDate;picker.preferredDatePickerStyle=UIDatePickerStyleWheels;
        picker.maximumDate=NSDate.date;picker.date=CSCalendarMemoDateFromKey(text.text) ?: NSDate.date;
        [picker addTarget:self action:@selector(dateChanged:) forControlEvents:UIControlEventValueChanged];
        text.inputView=picker;text.text=DateLabel(picker.date);
    }];
    __weak typeof(self) weak=self;__weak UIAlertController *a=alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (date) [alert addAction:[UIAlertAction actionWithTitle:@"自动计算" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){[weak save:field value:nil];}]];
    UIAlertAction *save=[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        UITextField *input=a.textFields.firstObject;
        NSString *text=[input.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        id value=text.length ? text : nil;
        if(date) value=DateLabel([(UIDatePicker *)input.inputView date]);
        if (numbers) {
            NSMutableOrderedSet *values=[NSMutableOrderedSet orderedSet];
            for(NSString *part in [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@",， "]]) {
                if (!part.length) continue;
                if ([part rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location!=NSNotFound ||
                    part.integerValue<1 || part.integerValue>99999 || values.count>=32) {
                    CSSettingsAfterDismissingSheet(a,^{Notice(weak,@"请按提示填写里程碑天数。");});return;
                }
                [values addObject:@(part.integerValue)];
            }
            value=values.count ? values.array : nil;
        }
        [weak save:field value:value];
    }];
    [alert addAction:save];
    if (!numbers && !date) [alert.textFields.firstObject addAction:[UIAction actionWithHandler:^(UIAction *action){
        NSString *text=[(UITextField *)action.sender text];save.enabled=!text.length || (text.length<=80 && CSCalendarMemoValidSourceText(text));
    }] forControlEvents:UIControlEventEditingChanged];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)milestoneOptions {
    if (!self.valid) return;
    __weak typeof(self) weak=self;
    [self options:@[@"自定义里程碑",@"纪念日文案",@"纪念日背景 · 专属合照",@"纪念起始日期"]
            title:@"纪念设置" select:^(NSInteger choice) {
        if (choice==2) [weak showPhoto];
        else if (choice==3) [weak editDay];
        else [weak edit:choice==0 ? @"milestones" : @"greeting"];
    }];
}
static UILabel *MilestoneLabel(UIView *parent,CGRect frame,NSString *text,CGFloat size,UIFontWeight weight,UIColor *color) {
    UILabel *label=CTLabel(text,size,weight,color);
    label.numberOfLines=1;
    label.adjustsFontSizeToFitWidth=YES;
    label.minimumScaleFactor=.80;
    label.frame=frame;
    [parent addSubview:label];
    return label;
}
static NSString *MilestoneNumber(NSInteger value) {
    return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
}
// Horizontal strips keep the complete sequence, including user-added days and
// anniversaries that share a date. The vertical page remains a normal table.
static CGFloat MilestoneStrip(UIView *content,CGFloat y,NSArray<NSDictionary *> *events,BOOL past) {
    CGFloat width=CGRectGetWidth(content.bounds);
    MilestoneLabel(content,CGRectMake(5,y,width-10,26),past ? @"已经走过" : @"即将到来",18,UIFontWeightSemibold,CTInk());
    y+=40;
    if (!events.count) {
        MilestoneLabel(content,CGRectMake(5,y,width-10,26),past ? @"还在走向第一个里程碑" : @"暂时没有即将到来的里程碑",
            14,UIFontWeightRegular,CTMuted());
        return y+26;
    }
    CGFloat slot=MAX(125,round(width*.35));
    CGFloat height=past ? 102 : 119;
    UIScrollView *strip=[[UIScrollView alloc] initWithFrame:CGRectMake(0,y,width,height)];
    strip.scrollsToTop=NO;
    strip.showsHorizontalScrollIndicator=NO;
    strip.contentSize=CGSizeMake(slot*events.count-(past ? 10 : 0),height);
    [content addSubview:strip];
    UIColor *line=CTColor(0xd8e5df,0x465e55);
    if (!past && events.count>1) {
        UIView *axis=[[UIView alloc] initWithFrame:CGRectMake(10,48,slot*(events.count-1),2)];
        axis.backgroundColor=line;
        [strip addSubview:axis];
    }
    NSCalendar *calendar=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone=NSTimeZone.localTimeZone;
    for (NSUInteger i=0;i<events.count;i++) {
        NSDictionary *event=events[i];
        NSDateComponents *parts=[calendar components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:event[@"date"]];
        NSString *shortDate=[NSString stringWithFormat:@"%02ld.%02ld",(long)parts.month,(long)parts.day];
        NSString *year=[NSString stringWithFormat:@"%ld",(long)parts.year];
        NSString *title=event[@"title"];
        if ([title hasPrefix:@"第 "]) {
            NSInteger day=[[title substringFromIndex:2] integerValue];
            if (day>0) title=[NSString stringWithFormat:@"第 %@ 天",MilestoneNumber(day)];
        }
        UIView *card=[[UIView alloc] initWithFrame:CGRectMake(i*slot,0,slot-(past ? 10 : 0),height)];
        [strip addSubview:card];
        card.isAccessibilityElement=YES;
        NSString *date=[NSString stringWithFormat:@"%@.%@",year,shortDate];
        card.accessibilityLabel=[NSString stringWithFormat:@"%@，%@",title,date];
        if (past) {
            card.backgroundColor=i ? CTColor(0xe7eee8,0x253630) : CTColor(0xf6e8cf,0x493a28);
            card.layer.cornerRadius=16;
            UIColor *ink=i ? CTInk() : CTColor(0x925125,0xffc787);
            UIImageView *flag=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"flag"]];
            flag.tintColor=ink;flag.frame=CGRectMake(16,15,14,14);
            [card addSubview:flag];
            MilestoneLabel(card,CGRectMake(13,36,slot-34,24),title,15,UIFontWeightSemibold,ink);
            MilestoneLabel(card,CGRectMake(13,62,slot-34,20),date,13,UIFontWeightRegular,i ? CTMuted() : ink);
        } else {
            UIColor *key=i ? CTMuted() : CTAccent();
            UILabel *month=MilestoneLabel(card,CGRectMake(4,0,slot-12,23),shortDate,21,UIFontWeightSemibold,key);
            month.font=[UIFont fontWithName:@"Georgia-Bold" size:18] ?: CTSerif(19);
            MilestoneLabel(card,CGRectMake(4,23,slot-12,17),year,12,UIFontWeightRegular,CTMuted());
            UIView *point=[[UIView alloc] initWithFrame:CGRectMake(3,42,14,14)];
            point.backgroundColor=i ? CTColor(0xa7bdb4,0x728e83) : CTAccent();
            point.layer.cornerRadius=7;
            point.layer.borderWidth=2;point.layer.borderColor=CTPaper().CGColor;
            [card addSubview:point];
            NSInteger remaining=[event[@"delta"] integerValue];
            NSString *count=remaining ? [NSString stringWithFormat:@"还有 %@ 天",MilestoneNumber(remaining)] : @"就是今天";
            MilestoneLabel(card,CGRectMake(4,65,slot-10,23),title,15,UIFontWeightSemibold,i ? CTInk() : key);
            MilestoneLabel(card,CGRectMake(4,91,slot-10,19),count,13,UIFontWeightRegular,key);
            card.accessibilityValue=count;
        }
    }
    return y+height;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if ([self.kind isEqual:@"milestone"] && fabs(CGRectGetWidth(self.tableView.bounds)-self.milestoneWidth)>.5)
        [self layoutMilestones];
}
- (void)layoutMilestones {
    if (!self.session.current || !self.valid) return;
    CGFloat w=CGRectGetWidth(self.tableView.bounds);
    if (w<100) return;
    self.milestoneWidth=w;
    CGFloat width=MIN(520,w-36);
    CGFloat h=round(width*270/357);
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,w,1)];
    UIView *content=[[UIView alloc] initWithFrame:CGRectMake((w-width)/2,17,width,1)];
    [header addSubview:content];
    UIImageView *art=[[UIImageView alloc] initWithImage:CTArt(@"hills")];
    art.frame=CGRectMake(0,0,width,h);art.clipsToBounds=YES;art.layer.cornerRadius=23;
    art.backgroundColor=CTColor(0xebe8cc,0xebe8cc);
    [content addSubview:art];
    UIColor *ink=CTColor(0x234740,0x234740);
    NSString *name=self.session.displayName ?: @"你";
    NSString *companion=[NSString stringWithFormat:@"我和%@已经相伴",name];
    CGFloat inset=20;
    UILabel *intro=MilestoneLabel(art,CGRectMake(inset,h*.062,width-2*inset,22),companion,15,UIFontWeightMedium,ink);
    intro.lineBreakMode=NSLineBreakByTruncatingMiddle;
    intro.textAlignment=NSTextAlignmentCenter;
    NSDate *start=self.milestoneStart;
    NSInteger elapsed=MAX(0,[self.session.timeline daysSince:start ?: self.session.timeline.today]);
    NSString *count=start ? [MilestoneNumber(elapsed) stringByAppendingString:@" 天"] :
        self.loadingMilestones ? @"正在读取…" : @"设置起始日期";
    UILabel *days=MilestoneLabel(art,CGRectMake(10,h*.146,width-20,h*.22),count,24,UIFontWeightMedium,ink);
    days.textAlignment=NSTextAlignmentCenter;
    if (start) {
        NSMutableAttributedString *number=[[NSMutableAttributedString alloc] initWithString:count];
        UIFont *dayFont=[UIFont fontWithName:@"Georgia" size:MIN(48,h*.18)] ?: CTSerif(MIN(48,h*.18));
        [number addAttribute:NSFontAttributeName value:dayFont range:NSMakeRange(0,count.length-2)];
        days.attributedText=number;
    } else intro.text=name;
    NSDateComponents *parts=start ? [self.session.timeline.calendar components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:start] : nil;
    NSString *origin=parts ? [NSString stringWithFormat:@"从 %ld 年 %ld 月 %ld 日起",(long)parts.year,(long)parts.month,(long)parts.day] :
        self.loadingMilestones ? @"从最早聊天开始计算" : @"本机没有可读取的起始日期";
    MilestoneLabel(art,CGRectMake(12,h*.385,width-24,23),origin,13,UIFontWeightRegular,ink).textAlignment=NSTextAlignmentCenter;
    __weak typeof(self) weak=self;
    CTTap(art,^{if (weak.session.current) [weak editDay];});
    art.isAccessibilityElement=YES;
    art.accessibilityLabel=[NSString stringWithFormat:@"%@，%@，%@",intro.text,count,origin];
    art.accessibilityHint=@"修改纪念起始日期";
    CGFloat y=h+25;
    if (start) {
        NSMutableArray *past=[NSMutableArray array],*future=[NSMutableArray array];
        for (NSDictionary *event in CSTimeMilestones(start,self.session.timeline.today,self.entry))
            [([event[@"delta"] integerValue]<0 ? past : future) addObject:event];
        y=MilestoneStrip(content,y,future,NO)+27;
        y=MilestoneStrip(content,y,past.reverseObjectEnumerator.allObjects,YES)+25;
    }
    UIButton *edit=CTButton(@"自定义里程碑",@"flag",NO,^{if (weak.session.current) [weak edit:@"milestones"];});
    edit.backgroundColor=CTColor(0xe4efe9,0x234438);
    edit.frame=CGRectMake((width-168)/2,y,168,46);edit.layer.cornerRadius=23;
    [content addSubview:edit];
    content.frame=CGRectMake((w-width)/2,17,width,y+46);
    header.frame=CGRectMake(0,0,w,CGRectGetMaxY(content.frame)+22);
    self.tableView.tableHeaderView=header;
}
- (void)milestoneRows {
    self.milestoneStart=CSCalendarMemoDateFromKey(self.entry[@"config"][@"start"]);
    self.loadingMilestones=!self.milestoneStart;
    if (!self.loadingMilestones) { [self layoutMilestones];return; }
    NSMutableDictionary *config=[self.entry[@"config"] mutableCopy];
    config[@"first"]=@YES;config[@"streak"]=@NO;config[@"month"]=@NO;
    self.session=[[CSTimeMachineSession alloc] initWithConfig:config];
    [self layoutMilestones];
    __weak typeof(self) weak=self;
    NSUInteger generation=self.generation;
    [self.session readSummary:^(NSDictionary *result) {
        if (!weak.session.current || generation!=weak.generation) return;
        weak.loadingMilestones=NO;
        weak.milestoneStart=result[@"first"];
        weak.refreshAfter=CSTimeSummaryDeadline(result);
        [weak layoutMilestones];
    }];
}
- (void)bindings {
    __weak typeof(self) weak=self;
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    CSGroupPreferences *groups=[[CSGroupPreferences alloc] initWithDefaults:d accountID:self.owner];
    NSMutableArray *items=[NSMutableArray array];
    NSMutableArray *tabs=[d boolForKey:@"com.wechat.enhance.chat_group.enabled"] ? groups.tabs.mutableCopy : [NSMutableArray array];
    if (![[tabs valueForKey:@"tabId"] containsObject:CSCalendarDefaultTab]) [tabs insertObject:[WESessionTabItem tabWithType:WETabTypeAll] atIndex:0];
    for (WESessionTabItem *tab in tabs) {
        CSCalendarProfile *p=[[CSCalendarProfile alloc] initWithDefaults:d account:self.owner tab:tab.tabId];
        NSString *status=p.following ? @"跟随默认" : [p boolForKey:CSTimeMachineEnabledKey] ?
            ([[p dictionaryForKey:CSTimeMachineConfigKey][@"conversation"] isEqual:self.chat] ? @"已绑定" : @"其他时光机") :
            [p boolForKey:CSWeatherEnabledKey] ? @"天气事项" : CSCalendarIsVisible(p) ? @"日历" : @"未绑定";
        [items addObject:Link([tab.tabId isEqual:CSCalendarDefaultTab] ? @"全部会话" : tab.displayName,@"rectangle.stack",UIColor.systemTealColor,status,^{[weak bind:tab];})];
    }
    [self rowGroup:@"选择要展示的分组" items:items foot:@"分组未开启时仅展示「全部会话」。指定分组会停止跟随默认设置。原有日历、天气和其他会话配置会保留。"];
}
- (void)bind:(WESessionTabItem *)tab {
    NSString *title=[NSString stringWithFormat:@"在「%@」显示当前时光机？",tab.displayName];
    __weak typeof(self) weak=self;
    [self options:@[@"切换为时光机并保留原配置"] title:title select:^(NSInteger index){
        if (!weak.valid) return;
        __block BOOL ok=NO;
        CSBackupPerformAtAccountEpoch(weak.epoch,^{ok=CSTimeBind(NSUserDefaults.standardUserDefaults,weak.entry,tab.tabId);});
        if (ok) {Notify();[weak build];} else Notice(weak,@"绑定未生效，请重新打开会话后再试。");
    }];
}
- (void)showPhoto {
    if (!self.valid) return;
    BOOL has=self.entry[@"photo"]!=nil;
    __weak typeof(self) weak=self;
    [self options:has ? @[@"从相册选择",@"重新调整区域",@"移除专属合照"] : @[@"从相册选择"] title:@"专属合照" select:^(NSInteger index){
        if (index==2) {[weak save:@"photo" value:nil];return;}
        if (index==1) {[weak preparePhoto:nil];return;}
        PHPickerConfiguration *config=[PHPickerConfiguration new];config.filter=PHPickerFilter.imagesFilter;config.selectionLimit=1;
        PHPickerViewController *picker=[[PHPickerViewController alloc] initWithConfiguration:config];
        picker.delegate=weak;[weak presentViewController:picker animated:YES completion:nil];
    }];
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider=results.firstObject.itemProvider;
    [picker dismissViewControllerAnimated:YES completion:^{if (provider && self.valid) [self preparePhoto:provider];}];
}
- (void)preparePhoto:(NSItemProvider *)provider {
    __weak typeof(self) weak=self;NSString *owner=self.owner,*previous=self.entry[@"photo"];
    NSUInteger generation=++self.generation;
    void (^read)(NSURL *)=^(NSURL *url) {
        CSCalendarImageCropSource *source=provider ? [CSCalendarImageCropSource sourceAtURL:url error:NULL] :
            [CSCalendarImageCropSource sourceForBanner:previous account:owner];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (generation!=weak.generation || !weak.valid || !CSSettingsCanPresentFrom(weak)) return;
            if (!source) {Notice(weak,@"本机没有可用原图，请重新从相册选择静态图片。");return;}
            CSCalendarImageCropViewController *editor=[[CSCalendarImageCropViewController alloc] initWithSource:source account:owner completion:^(NSString *path){
                if (weak.valid && CSSettingsCanPresentFrom(weak) && [CSCalendarImageStore isManagedImagePath:path] &&
                    [(weak.entry[@"photo"] ?: @"") isEqual:(previous ?: @"")]) [weak save:@"photo" value:path.lastPathComponent];
                else {[CSCalendarImageCropSource removeForBanner:path];[CSCalendarImageStore removeImageAtPath:path error:NULL];}
            }];
            editor.modalPresentationStyle=UIModalPresentationFullScreen;
            [weak presentViewController:editor animated:YES completion:nil];
        });
    };
    if (provider) [provider loadFileRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSURL *url,NSError *e){read(url);}];
    else dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{read(nil);});
}
@end
