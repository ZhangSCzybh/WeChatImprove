#import "CSMessageStatisticsViewController.h"
#import "CSMessageStatisticsSettings.h"
#import "CSSettingTableViewCell.h"
#import "CSAIReplyManager.h"
#import "CSAIReplySettingsViewController.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"
#import "CSGroupChatNativeAdapter.h"
#import "CSNativeContactPicker.h"
#import "CSCloseFriendBridge.h"
#import "CSSettingsNavigation.h"
#import "CSSettingsPresentation.h"

static BOOL CSStatisticsSettingsAccountIsCurrent(NSString *accountID, NSUInteger epoch) {
    return accountID.length && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        epoch == CSBackupAccountEpoch() && [CSGroupCurrentAccountID() isEqualToString:accountID];
}

static void CSStatisticsSettingsShowAlert(UIViewController *page, NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

@interface CSMessageStatisticsPromptEditor : UIViewController
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic, strong) UITextView *textView;
@property(nonatomic, strong) UIButton *resetButton;
@end

@implementation CSMessageStatisticsPromptEditor

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"AI 总结提示词";
        self.edgesForExtendedLayout = UIRectEdgeNone;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"保存"
            style:UIBarButtonItemStyleDone target:self action:@selector(savePrompt)];
        CSSettingsPrepareGlassNavigation(self);
    }
    return self;
}

- (BOOL)hidesBottomBarWhenPushed { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.textView = [UITextView new];
    self.textView.text = CSMessageStatisticsAIPrompt(self.accountID);
    self.textView.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.textView.adjustsFontForContentSizeCategory = YES;
    self.textView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.textView.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    self.textView.layer.cornerRadius = 10;
    self.textView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.textView];

    self.resetButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.resetButton setTitle:@"恢复默认" forState:UIControlStateNormal];
    [self.resetButton addTarget:self action:@selector(resetPrompt) forControlEvents:UIControlEventTouchUpInside];
    self.resetButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.resetButton];

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.textView.topAnchor constraintEqualToAnchor:safeArea.topAnchor constant:16],
        [self.textView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor constant:-16],
        [self.resetButton.topAnchor constraintEqualToAnchor:self.textView.bottomAnchor constant:4],
        [self.resetButton.leadingAnchor constraintEqualToAnchor:self.textView.leadingAnchor],
        [self.resetButton.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [self.resetButton.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-8],
    ]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accountChanged:)
        name:@"CSBackupAccountChanged" object:nil];
    [self invalidateIfAccountChanged];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)accountChanged:(__unused NSNotification *)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf invalidateIfAccountChanged]; });
}

- (void)invalidateIfAccountChanged {
    if (CSStatisticsSettingsAccountIsCurrent(self.accountID, self.epoch)) return;
    self.textView.text = @"";
    self.textView.editable = NO;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    self.resetButton.enabled = NO;
}

- (void)resetPrompt {
    self.textView.text = CSMessageStatisticsAIDefaultPrompt();
}

- (void)savePrompt {
    __block BOOL saved = NO;
    CSBackupPerformAtAccountEpoch(self.epoch, ^{
        if (CSStatisticsSettingsAccountIsCurrent(self.accountID, self.epoch))
            saved = CSMessageStatisticsAISetPrompt(self.accountID, self.textView.text ?: @"");
    });
    if (saved) {
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    NSString *message = CSStatisticsSettingsAccountIsCurrent(self.accountID, self.epoch)
        ? [NSString stringWithFormat:@"提示词限 %lu 字。", (unsigned long)CSMessageStatisticsAIPromptLengthLimit]
        : @"当前微信账号已变化，请返回后重新编辑。";
    CSStatisticsSettingsShowAlert(self, @"AI 总结提示词", message);
}

@end

static BOOL CSStatisticsCanConfigureConversation(NSString *account, NSUInteger epoch, NSString *conversation) {
    if (!CSStatisticsSettingsAccountIsCurrent(account, epoch)) return NO;
    CSCloseFriendSnapshot *privacy = CSCloseFriendCurrentSnapshot();
    return !privacy.blocked && [privacy.accountID isEqual:account] &&
        ![privacy hidesUserName:conversation surface:CSCloseFriendSurfaceMessageStatistics];
}

static void CSStatisticsConfigureTableLayout(UITableViewController *page) {
    page.edgesForExtendedLayout = UIRectEdgeNone;
    page.extendedLayoutIncludesOpaqueBars = NO;
    page.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    page.automaticallyAdjustsScrollViewInsets = CSSettingsUsesGlassNavigation();
#pragma clang diagnostic pop
    CSSettingsPrepareGlassNavigation(page);
}

@interface CSMessageStatisticsMemberPicker : UITableViewController <UISearchResultsUpdating>
@property(nonatomic, copy) NSDictionary<NSString *, NSString *> *names;
@property(nonatomic, copy) NSArray<NSString *> *members;
@property(nonatomic, copy) NSArray<NSString *> *visibleMembers;
@property(nonatomic, strong) NSMutableSet<NSString *> *selected;
@property(nonatomic, copy) BOOL (^isValid)(void);
@property(nonatomic, copy) BOOL (^saveSelection)(NSArray<NSString *> *);
@end

@implementation CSMessageStatisticsMemberPicker

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super initWithStyle:style])) CSStatisticsConfigureTableLayout(self);
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.tableView.automaticallyAdjustsScrollIndicatorInsets = NO;
    self.title = @"允许触发 AI 总结的成员";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"保存"
        style:UIBarButtonItemStyleDone target:self action:@selector(saveMembers)];
    UISearchController *search = [[UISearchController alloc] initWithSearchResultsController:nil];
    search.searchResultsUpdater = self;
    search.obscuresBackgroundDuringPresentation = NO;
    search.searchBar.placeholder = @"搜索群成员";
    self.navigationItem.searchController = search;
    self.definesPresentationContext = YES;
    CSSettingsConnectGlassScrollView(self, self.tableView);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(revalidate:) name:@"CSBackupAccountChanged" object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(revalidate:) name:CSCloseFriendPolicyDidChangeNotification object:nil];
    [self updateSearchResultsForSearchController:search];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)revalidate:(__unused NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{ [self updateSearchResultsForSearchController:self.navigationItem.searchController]; });
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    if (!self.isValid()) {
        self.navigationItem.rightBarButtonItem.enabled = NO;
        self.visibleMembers = @[];
    } else {
        NSString *query = searchController.searchBar.text;
        self.visibleMembers = query.length ? [self.members filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *member, __unused NSDictionary *bindings) {
            return [self.names[member] localizedCaseInsensitiveContainsString:query] || [member localizedCaseInsensitiveContainsString:query];
        }]] : self.members;
    }
    [self.tableView reloadData];
}

- (void)saveMembers {
    if (self.isValid() && self.saveSelection(self.selected.allObjects)) {
        self.navigationItem.searchController.active = NO;
        [self.navigationController popViewControllerAnimated:YES];
    } else {
        CSStatisticsSettingsShowAlert(self, @"保存成员", @"群成员资料或会话状态已变化，请返回后重新选择。");
    }
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.visibleMembers.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *member = self.visibleMembers[indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"MessageStatisticsMember"] ?:
        [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"MessageStatisticsMember"];
    cell.textLabel.text = self.names[member] ?: member;
    cell.detailTextLabel.text = self.names[member] ? member : nil;
    cell.accessoryType = [self.selected containsObject:member] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.isValid()) return;
    NSString *member = self.visibleMembers[indexPath.row];
    if ([self.selected containsObject:member]) [self.selected removeObject:member];
    else [self.selected addObject:member];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}
@end

@interface CSMessageStatisticsIncomingViewController : UITableViewController
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic, copy, nullable) NSString *conversationID;
@property(nonatomic, copy) NSArray<NSArray<CSSettingItem *> *> *sections;
@end

@implementation CSMessageStatisticsIncomingViewController

- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self = [super initWithStyle:style])) CSStatisticsConfigureTableLayout(self);
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    self.tableView.automaticallyAdjustsScrollIndicatorInsets = NO;
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    [CSSettingTableViewCell registerToTableView:self.tableView];
    CSSettingsConnectGlassScrollView(self, self.tableView);
    for (NSNotificationName name in @[CSMessageStatisticsIncomingSettingsDidChangeNotification,
        CSCloseFriendPolicyDidChangeNotification, @"CSBackupAccountChanged"])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(settingsChanged:) name:name object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRules];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)settingsChanged:(__unused NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        CSNativeContactPickerRevalidate(self);
        if (self.viewIfLoaded.window) [self reloadRules];
    });
}

- (CSSettingItem *)action:(NSString *)title icon:(NSString *)icon handler:(void (^)(void))handler {
    CSSettingItem *item = [CSSettingItem actionItemWithTitle:title iconName:icon iconColor:UIColor.systemBlueColor];
    item.actionBlock = handler;
    return item;
}

- (void)reloadRules {
    self.title = @"允许他人触发";
    if (!CSStatisticsCanConfigureConversation(self.accountID, self.epoch, self.conversationID)) {
        self.sections = @[];
    } else if (self.conversationID.length) {
        self.title = [CSAIReplyManager.sharedManager displayNameForConversation:self.conversationID];
        self.sections = @[[self.ruleItems copy]];
    } else {
        __weak typeof(self) weakSelf = self;
        CSSettingItem *group = [self action:@"配置群聊" icon:@"person.2" handler:^{ [weakSelf chooseConversation:YES]; }];
        CSSettingItem *direct = [self action:@"配置私聊" icon:@"person" handler:^{ [weakSelf chooseConversation:NO]; }];
        NSMutableArray<CSSettingItem *> *configured = [NSMutableArray array];
        NSDictionary *rules = CSMessageStatisticsIncomingRules(self.accountID);
        for (NSString *conversation in [rules.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
            if (!CSStatisticsCanConfigureConversation(self.accountID, self.epoch, conversation)) continue;
            id rule = rules[conversation];
            if (![rule isKindOfClass:NSDictionary.class]) continue;
            CSSettingItem *item = [self action:[CSAIReplyManager.sharedManager displayNameForConversation:conversation]
                icon:[conversation hasSuffix:@"@chatroom"] ? @"person.2" : @"person" handler:^{ [weakSelf openConversation:conversation]; }];
            BOOL statistics = [rule[@"statistics"] isEqual:@YES];
            BOOL analyze = [rule[@"analyze"] isEqual:@YES];
            item.detail = statistics && analyze ? @"消息统计 · AI 总结" : statistics ? @"消息统计" : analyze ? @"AI 总结" : @"已设成员";
            [configured addObject:item];
        }
        self.sections = configured.count ? @[@[group, direct], configured] : @[@[group, direct]];
    }
    [self.tableView reloadData];
}

- (NSArray<CSSettingItem *> *)ruleItems {
    NSDictionary *rule = [self currentRule];
    __weak typeof(self) weakSelf = self;
    CSSettingItem *statistics = [CSSettingItem switchItemWithTitle:@"允许消息统计" iconName:@"chart.bar"
        iconColor:UIColor.systemBlueColor switchValue:[rule[@"statistics"] isEqual:@YES] valueChangedBlock:^(BOOL enabled) {
            [weakSelf changePermission:NO enabled:enabled];
        }];
    CSSettingItem *analyze = [CSSettingItem switchItemWithTitle:@"允许 AI 总结" iconName:@"sparkles"
        iconColor:UIColor.systemBlueColor switchValue:[rule[@"analyze"] isEqual:@YES] valueChangedBlock:^(BOOL enabled) {
            [weakSelf changePermission:YES enabled:enabled];
        }];
    NSMutableArray *items = [NSMutableArray arrayWithArray:@[statistics, analyze]];
    if ([self.conversationID hasSuffix:@"@chatroom"]) {
        CSSettingItem *members = [self action:@"允许触发 AI 总结的成员" icon:@"person.badge.key" handler:^{ [weakSelf chooseMembers]; }];
        NSArray *selected = [self membersInRule:rule];
        members.detail = selected.count ? [NSString stringWithFormat:@"%lu 人", (unsigned long)selected.count] : @"未选择";
        [items addObject:members];
    }
    return items;
}

- (NSDictionary *)currentRule {
    id rule = CSMessageStatisticsIncomingRules(self.accountID)[self.conversationID];
    return [rule isKindOfClass:NSDictionary.class] ? rule : @{};
}

- (NSArray<NSString *> *)membersInRule:(NSDictionary *)rule {
    id members = rule[@"aiMembers"];
    return [members isKindOfClass:NSArray.class] ? members : @[];
}

- (void)chooseConversation:(BOOL)group {
    if (!CSSettingsCanPresentFrom(self)) return;
    NSString *account = self.accountID;
    NSUInteger epoch = self.epoch;
    __weak typeof(self) weakSelf = self;
    NSError *error = nil;
    BOOL shown = CSNativeContactPickerPresentSingleWithNativeSave(self, group ? @"选择群聊" : @"选择私聊", group, nil, ^BOOL{
        return weakSelf && CSStatisticsCanConfigureConversation(account, epoch, nil);
    }, ^(NSString *conversation) {
        [weakSelf openConversation:conversation];
    }, &error);
    if (!shown) CSStatisticsSettingsShowAlert(self, @"选择会话", error.localizedDescription ?: @"请稍后重试。");
}

- (void)openConversation:(NSString *)conversation {
    if (!CSStatisticsCanConfigureConversation(self.accountID, self.epoch, conversation)) return;
    CSMessageStatisticsIncomingViewController *editor = [[CSMessageStatisticsIncomingViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.accountID = self.accountID;
    editor.epoch = self.epoch;
    editor.conversationID = conversation;
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)changePermission:(BOOL)analyze enabled:(BOOL)enabled {
    NSDictionary *rule = [self currentRule];
    NSArray *members = [self membersInRule:rule];
    if (analyze && enabled && [self.conversationID hasSuffix:@"@chatroom"] && !members.count) {
        [self reloadRules];
        CSStatisticsSettingsShowAlert(self, @"允许 AI 总结", @"请先选择允许触发 AI 总结的群成员。");
        return;
    }
    BOOL saved = [self saveStatistics:analyze ? [rule[@"statistics"] isEqual:@YES] : enabled
        analyze:analyze ? enabled : [rule[@"analyze"] isEqual:@YES] members:members];
    [self reloadRules];
    if (!saved) CSStatisticsSettingsShowAlert(self, @"保存权限", @"当前账号或会话状态已变化，请返回后重新设置。");
}

- (BOOL)saveStatistics:(BOOL)statistics analyze:(BOOL)analyze members:(NSArray<NSString *> *)members {
    __block BOOL saved = NO;
    CSBackupPerformAtAccountEpoch(self.epoch, ^{
        if (CSStatisticsCanConfigureConversation(self.accountID, self.epoch, self.conversationID))
            saved = CSMessageStatisticsIncomingSetRule(self.accountID, self.conversationID, statistics, analyze, members);
    });
    return saved;
}

- (void)chooseMembers {
    NSString *room = self.conversationID;
    NSString *account = self.accountID;
    NSUInteger epoch = self.epoch;
    if (!CSStatisticsCanConfigureConversation(account, epoch, room)) return;
    NSSet<NSString *> *roster = CSGroupChatMemberIDs(room);
    if (!roster.count) {
        CSStatisticsSettingsShowAlert(self, @"选择群成员", @"当前无法读取群成员，请打开该群后重试。");
        return;
    }
    CSCloseFriendSnapshot *privacy = CSCloseFriendCurrentSnapshot();
    NSMutableArray<NSString *> *members = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSString *> *names = [NSMutableDictionary dictionary];
    for (NSString *member in roster) {
        if ([member isEqual:account] || [member hasSuffix:@"@chatroom"] ||
            [privacy hidesUserName:member surface:CSCloseFriendSurfaceMessageStatistics]) continue;
        [members addObject:member];
        NSString *name = CSGroupChatMemberName(room, member);
        if (name.length) names[member] = name;
    }
    [members sortUsingComparator:^NSComparisonResult(NSString *left, NSString *right) {
        NSComparisonResult order = [(names[left] ?: left) localizedStandardCompare:(names[right] ?: right)];
        return order == NSOrderedSame ? [left compare:right] : order;
    }];
    CSMessageStatisticsMemberPicker *picker = [[CSMessageStatisticsMemberPicker alloc] initWithStyle:UITableViewStyleInsetGrouped];
    picker.names = names;
    picker.members = members;
    picker.selected = [NSMutableSet setWithArray:[self membersInRule:[self currentRule]]];
    [picker.selected intersectSet:[NSSet setWithArray:members]];
    picker.isValid = ^BOOL{
        return CSStatisticsCanConfigureConversation(account, epoch, room) &&
            CSCloseFriendCurrentSnapshot().revision == privacy.revision;
    };
    __weak typeof(self) weakSelf = self;
    picker.saveSelection = ^BOOL(NSArray<NSString *> *selected) {
        NSSet *currentRoster = CSGroupChatMemberIDs(room);
        if (!weakSelf || !currentRoster.count || ![[NSSet setWithArray:selected] isSubsetOfSet:currentRoster]) return NO;
        NSDictionary *rule = [weakSelf currentRule];
        return [weakSelf saveStatistics:[rule[@"statistics"] isEqual:@YES]
            analyze:selected.count && [rule[@"analyze"] isEqual:@YES] members:selected];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.sections[section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"已配置会话" : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 0) return nil;
    if (!self.conversationID.length) return @"为每个会话分别开启消息统计和 AI 总结。微信在前台时接收指令，结果发回原会话。";
    return [self.conversationID hasSuffix:@"@chatroom"]
        ? @"消息统计面向本群成员。AI 总结仅接受所选成员的指令，并将聊天正文发送给已选模型服务。"
        : @"开启后，对方可以发送对应指令。AI 总结会将聊天正文发送给已选模型服务。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:[CSSettingTableViewCell reuseIdentifier] forIndexPath:indexPath];
    CSSettingItem *item = self.sections[indexPath.section][indexPath.row];
    [cell configureWithItem:item];
    cell.selectionStyle = item.itemType == CSSettingItemTypeAction ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.sections[indexPath.section][indexPath.row] performAction];
}
@end

typedef NS_ENUM(NSInteger, CSMessageStatisticsSettingsSection) {
    CSMessageStatisticsSettingsSectionGeneral,
    CSMessageStatisticsSettingsSectionAI,
    CSMessageStatisticsSettingsSectionIncoming,
    CSMessageStatisticsSettingsSectionCommands,
};

@interface CSMessageStatisticsViewController ()
@property(nonatomic, copy) NSArray<NSArray<CSSettingItem *> *> *sections;
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) NSUInteger accountEpoch;
@end

@implementation CSMessageStatisticsViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"消息统计";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    for (NSString *name in @[CSAIReplyDidChange, CSMessageStatisticsAISettingsDidChangeNotification, @"CSBackupAccountChanged"])
        [center addObserver:self selector:@selector(settingsChanged:) name:name object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSettings];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)settingsChanged:(__unused NSNotification *)notification {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        CSMessageStatisticsViewController *page = weakSelf;
        if (page.viewIfLoaded.window) [page reloadSettings];
    });
}

- (void)reloadSettings {
    self.accountEpoch = CSBackupAccountEpoch();
    self.accountID = CSBackupIsReady() && !CSBackupAccountIsSuspended() ? CSGroupCurrentAccountID() : @"";
    CSSettingItem *enabled = [CSSettingItem switchItemWithTitle:@"启用消息统计" iconName:@"chart.bar"
        iconColor:UIColor.systemBlueColor switchValue:CSMessageStatisticsIsEnabled() valueChangedBlock:^(BOOL on) {
            CSMessageStatisticsSetEnabled(on);
        }];
    CSSettingItem *displayName = [CSSettingItem actionItemWithTitle:@"名称显示"
        iconName:@"person.text.rectangle" iconColor:UIColor.systemBlueColor];
    displayName.detail = CSMessageStatisticsPrefersRemark(self.accountID) ? @"备注" : @"昵称";
    CSSettingItem *incoming = [CSSettingItem actionItemWithTitle:@"允许他人触发"
        iconName:@"bubble.left.and.bubble.right" iconColor:UIColor.systemBlueColor];
    NSArray<CSSettingItem *> *commands = @[
        [CSSettingItem itemWithTitle:@"/zybh xxtj d1" iconName:nil iconColor:nil detail:@"今天"],
        [CSSettingItem itemWithTitle:@"/zybh xxtj d2" iconName:nil iconColor:nil detail:@"昨天"],
        [CSSettingItem itemWithTitle:@"/zybh xxtj d3" iconName:nil iconColor:nil detail:@"近一周"],
        [CSSettingItem itemWithTitle:@"/zybh xxtj d4" iconName:nil iconColor:nil detail:@"近 30 天"],
        [CSSettingItem itemWithTitle:@"/zybh xxtj N" iconName:nil iconColor:nil detail:@"近N天"],
        [CSSettingItem itemWithTitle:@"/zybh aifx" iconName:nil iconColor:nil detail:@"总结今天"],
        [CSSettingItem itemWithTitle:@"/zybh aifx N" iconName:nil iconColor:nil detail:@"总结近N天"],
    ];
    self.sections = @[@[enabled, displayName], [self aiSettingsItems], @[incoming], commands];
    [self.tableView reloadData];
}

- (void)chooseDisplayNameFromCell:(UITableViewCell *)cell {
    if (!CSSettingsCanPresentFrom(self)) return;
    NSString *accountID = self.accountID;
    NSUInteger epoch = self.accountEpoch;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"名称显示"
        message:@"用于消息统计和 AI 总结中的名称。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSNumber *option in @[@NO, @YES]) {
        BOOL prefersRemark = option.boolValue;
        NSString *title = prefersRemark ? @"备注" : @"昵称";
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            CSBackupPerformAtAccountEpoch(epoch, ^{
                if (CSStatisticsSettingsAccountIsCurrent(accountID, epoch))
                    CSMessageStatisticsSetPrefersRemark(accountID, prefersRemark);
            });
            [weakSelf reloadSettings];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIView *anchor = cell ?: (UIView *)self.tableView;
    sheet.popoverPresentationController.sourceView = anchor;
    sheet.popoverPresentationController.sourceRect = anchor.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (NSArray<CSSettingItem *> *)aiSettingsItems {
    NSString *accountID = self.accountID;
    NSUInteger epoch = self.accountEpoch;
    if (!accountID.length)
        return @[[CSSettingItem itemWithTitle:@"当前账号尚未就绪" iconName:nil iconColor:nil detail:nil]];

    CSSettingItem *enabled = [CSSettingItem switchItemWithTitle:@"启用 AI 总结" iconName:@"sparkles"
        iconColor:UIColor.systemBlueColor switchValue:CSMessageStatisticsAIIsEnabled(accountID) valueChangedBlock:^(BOOL on) {
        CSBackupPerformAtAccountEpoch(epoch, ^{
            if (CSStatisticsSettingsAccountIsCurrent(accountID, epoch)) CSMessageStatisticsAISetEnabled(accountID, on);
        });
    }];
    CSSettingItem *prompt = [CSSettingItem actionItemWithTitle:@"提示词" iconName:@"text.alignleft" iconColor:UIColor.systemBlueColor];
    NSString *savedPrompt = CSMessageStatisticsAIPrompt(accountID);
    prompt.detail = [savedPrompt isEqualToString:CSMessageStatisticsAIDefaultPrompt()] ? @"默认" : @"自定义";

    CSAIReplyManager *manager = CSAIReplyManager.sharedManager;
    NSDictionary *configuration = [manager isCurrentAccount:accountID epoch:epoch] ? manager.store.configuration : nil;
    NSString *selected = CSMessageStatisticsAIConnectionIdentifier(accountID);
    NSDictionary *profile = CSAIModelForSelection(configuration, selected);
    CSSettingItem *model = [CSSettingItem actionItemWithTitle:@"模型" iconName:@"cpu" iconColor:UIColor.systemBlueColor];
    if (CSAIModelHasConnection(profile)) model.detail = CSAIModelTitle(profile);
    else if (profile) model.detail = @"缺少连接配置";
    else if (!CSAIModelProfiles(configuration).count) model.detail = @"尚无已配置模型";
    else model.detail = selected.length ? @"请重新选择" : @"请选择";
    return @[enabled, prompt, model];
}

- (void)chooseAIModel {
    NSString *accountID = self.accountID;
    NSUInteger epoch = self.accountEpoch;
    CSAIReplyManager *manager = CSAIReplyManager.sharedManager;
    if (![manager isCurrentAccount:accountID epoch:epoch]) return;
    CSAIPresentModelPicker(self, manager.store.configuration, CSMessageStatisticsAIConnectionIdentifier(accountID), ^(NSString *identifier) {
        CSBackupPerformAtAccountEpoch(epoch, ^{
            if ([manager isCurrentAccount:accountID epoch:epoch] &&
                CSAIModelHasConnection(CSAIModelForSelection(manager.store.configuration, identifier)))
                CSMessageStatisticsAISetConnectionIdentifier(accountID, identifier);
        });
    });
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == CSMessageStatisticsSettingsSectionCommands) return @"聊天指令";
    return section == CSMessageStatisticsSettingsSectionAI ? @"AI 总结" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == CSMessageStatisticsSettingsSectionCommands)
        return @"在单聊或群聊中长按输入框旁的加号 1 秒，选择指令并预览结果，再发送或复制。也可直接发送指令。N 为天数，含今天。";
    return section == CSMessageStatisticsSettingsSectionAI
        ? @"启用后请选择模型。聊天正文会发送至所选模型服务，最多 100,000 字。\n在「设置 → 其他设置 → 模型连接配置」管理模型连接。" : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:[CSSettingTableViewCell reuseIdentifier] forIndexPath:indexPath];
    CSSettingItem *item = self.sections[indexPath.section][indexPath.row];
    [cell configureWithItem:item];
    if (item.itemType != CSSettingItemTypeAction) cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!CSStatisticsSettingsAccountIsCurrent(self.accountID, self.accountEpoch)) return;
    if (indexPath.section == CSMessageStatisticsSettingsSectionGeneral && indexPath.row == 1) {
        [self chooseDisplayNameFromCell:[tableView cellForRowAtIndexPath:indexPath]];
        return;
    }
    if (indexPath.section == CSMessageStatisticsSettingsSectionIncoming) {
        CSMessageStatisticsIncomingViewController *incoming = [[CSMessageStatisticsIncomingViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        incoming.accountID = self.accountID;
        incoming.epoch = self.accountEpoch;
        [self.navigationController pushViewController:incoming animated:YES];
        return;
    }
    if (indexPath.section != CSMessageStatisticsSettingsSectionAI) return;
    if (indexPath.row == 1) {
        CSMessageStatisticsPromptEditor *editor = [CSMessageStatisticsPromptEditor new];
        editor.accountID = self.accountID;
        editor.epoch = self.accountEpoch;
        [self.navigationController pushViewController:editor animated:YES];
    } else if (indexPath.row == 2) {
        [self chooseAIModel];
    }
}

@end
