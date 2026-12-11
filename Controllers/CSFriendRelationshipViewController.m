#import "CSFriendRelationshipViewController.h"
#import "CSFriendRelationshipCoordinator.h"
#import "CSFriendRelationshipNativeAdapter.h"
#import "CSFriendRelationshipProgressOverlay.h"
#import "CSSettingTableViewCell.h"
#import "CSNativeContactPicker.h"
#import "CSSettingsPresentation.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"
#import "CSCloseFriendBridge.h"

static BOOL CSFriendPageIsCurrent(NSString *account, NSUInteger epoch) {
    return account.length && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        epoch == CSBackupAccountEpoch() && [CSGroupCurrentAccountID() isEqualToString:account];
}

static void CSFriendPageAlert(UIViewController *page, NSString *title, NSString *message) {
    if (!CSSettingsCanPresentFrom(page)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

static void CSFriendConfirmDeletion(UIViewController *page, NSString *title, NSString *message, void (^confirm)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"删除好友" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        CSSettingsAfterDismissingSheet(weakAlert, confirm);
    }]];
    [page presentViewController:alert animated:YES completion:nil];
}

static void CSFriendShowDeletionResult(UIViewController *page, NSString *title, NSUInteger removed, NSUInteger remaining, NSError *error) {
    NSString *summary = [NSString stringWithFormat:@"已删除 %lu 位，未删除 %lu 位。", (unsigned long)removed, (unsigned long)remaining];
    if (error.localizedDescription.length) summary = [summary stringByAppendingFormat:@"\n%@", error.localizedDescription];
    CSFriendPageAlert(page, title, summary);
}

static CSSettingItem *CSFriendRow(NSString *title, NSString *icon, UIColor *color, NSString *detail, void (^action)(void)) {
    CSSettingItem *item = [CSSettingItem itemWithTitle:title iconName:icon iconColor:color detail:detail];
    item.actionBlock = action;
    return item;
}

@interface CSFriendSettingsCell : CSSettingTableViewCell @end
@implementation CSFriendSettingsCell
+ (NSString *)reuseIdentifier { return @"CSFriendSettingsCell"; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat available = MAX(0, CGRectGetWidth(self.contentView.bounds) - 69);
    CGFloat detailWidth = MIN([self.detailTextLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, 30)].width, available * 0.46);
    CGRect detail = self.detailTextLabel.frame;
    detail.origin.x = CGRectGetWidth(self.contentView.bounds) - 15 - detailWidth;
    detail.size.width = detailWidth;
    self.detailTextLabel.frame = detail;
    CGRect title = self.textLabel.frame;
    title.origin.x = 54;
    title.size.width = MAX(0, available - detailWidth - (detailWidth > 0 ? 8 : 0));
    self.textLabel.frame = title;
}
@end

static void CSFriendConfigureTable(UITableView *table) {
    table.backgroundColor = UIColor.systemGroupedBackgroundColor;
    table.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    table.rowHeight = 52;
    [CSFriendSettingsCell registerToTableView:table];
}

static CSSettingTableViewCell *CSFriendCell(UITableView *table, NSIndexPath *path, CSSettingItem *item) {
    CSSettingTableViewCell *cell = [table dequeueReusableCellWithIdentifier:CSFriendSettingsCell.reuseIdentifier forIndexPath:path];
    [cell configureWithItem:item];
    cell.accessoryType = item.actionBlock ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle = item.actionBlock ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.textLabel.textColor = UIColor.labelColor;
    cell.textLabel.numberOfLines = 1;
    cell.detailTextLabel.numberOfLines = 1;
    return cell;
}

@interface CSFriendRelationshipResultsController : CSSettingsTableViewController
@property(nonatomic, copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic) CSFriendRelationshipStatus category;
@property(nonatomic, copy) NSArray<NSString *> *names;
@property(nonatomic) BOOL deleting;
@end

@implementation CSFriendRelationshipResultsController
- (void)viewDidLoad {
    [super viewDidLoad];
    CSFriendConfigureTable(self.tableView);
    if (CSFriendRelationshipCategoryAllowsBatchDeletion(self.category)) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"批量删除"
            style:UIBarButtonItemStylePlain target:self action:@selector(confirmBatchDeletion)];
    }
    for (NSString *name in @[CSFriendRelationshipDidChangeNotification, @"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification,
                             UIApplicationDidBecomeActiveNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    [self refresh];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self refresh]; }
- (void)changed:(NSNotification *)note {
    BOOL privacyChanged = [note.name isEqual:@"CSBackupAccountChanged"] || [note.name isEqual:CSCloseFriendPolicyDidChangeNotification];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (privacyChanged && [self.presentedViewController isKindOfClass:UIAlertController.class])
            [self.presentedViewController dismissViewControllerAnimated:NO completion:nil];
        if (!self.viewIfLoaded.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        [self refresh];
    });
}
- (void)refresh {
    NSMutableArray *visible = [NSMutableArray array];
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    if (self.category != CSFriendRelationshipStatusMutual &&
        CSFriendPageIsCurrent(self.account, self.epoch) && [manager.accountID isEqual:self.account]) {
        for (NSString *name in manager.targets) {
            NSDictionary *result = [manager visibleResultForContact:name];
            if (!result || ![manager isEligibleContactName:name]) continue;
            CSFriendRelationshipStatus status = [result[@"status"] integerValue];
            if (status == self.category || (self.category == CSFriendRelationshipStatusUnknown && status == CSFriendRelationshipStatusSkipped))
                [visible addObject:name];
        }
    }
    self.names = visible;
    [self updateDeleteButton];
    [self.tableView reloadData];
}
- (void)updateDeleteButton {
    if (!CSFriendRelationshipCategoryAllowsBatchDeletion(self.category)) return;
    UIBarButtonItem *button = self.navigationItem.rightBarButtonItem;
    button.title = self.deleting ? @"删除中…" : @"批量删除";
    button.enabled = self.names.count > 0 && !self.deleting;
}
- (BOOL)canActOnResults {
    return CSFriendRelationshipCategoryAllowsBatchDeletion(self.category) && !self.deleting &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        CSFriendPageIsCurrent(self.account, self.epoch) && CSSettingsCanPresentFrom(self);
}
- (void)confirmBatchDeletion {
    if (![self canActOnResults]) return;
    NSArray<NSString *> *selection = [self.names copy];
    if (!selection.count) return;
    NSString *message = [NSString stringWithFormat:@"将从微信通讯录中删除此页的 %lu 位好友。删除后如需恢复，请重新添加。", (unsigned long)selection.count];
    __weak typeof(self) weakSelf = self;
    CSFriendConfirmDeletion(self, @"批量删除好友", message, ^{ [weakSelf deleteContacts:selection title:@"批量删除好友"]; });
}
- (void)deleteContacts:(NSArray<NSString *> *)selection title:(NSString *)title {
    if (![self canActOnResults]) return;
    self.deleting = YES;
    [self updateDeleteButton];
    __weak typeof(self) weakSelf = self;
    [CSFriendRelationshipCoordinator.shared deleteContacts:selection category:self.category account:self.account epoch:self.epoch
        completion:^(NSUInteger removed, NSUInteger remaining, NSError *error) {
            typeof(self) page = weakSelf;
            if (!page) return;
            page.deleting = NO;
            if (!page.viewIfLoaded.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            [page refresh];
            if (!CSFriendPageIsCurrent(page.account, page.epoch)) return;
            CSFriendShowDeletionResult(page, title, removed, remaining, error);
        }];
}
- (BOOL)canActOnContact:(NSString *)name result:(NSDictionary *)result {
    if (!result || ![self canActOnResults]) return NO;
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    return [manager.accountID isEqual:self.account] && [manager visibleResultForContact:name] == result &&
        [result[@"status"] integerValue] == self.category && [manager isEligibleContactName:name];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (path.row >= self.names.count || ![self canActOnResults]) return nil;
    NSString *name = self.names[path.row];
    NSDictionary *result = [CSFriendRelationshipCoordinator.shared visibleResultForContact:name];
    if (![self canActOnContact:name result:result]) return nil;
    __weak typeof(self) weakSelf = self;

    UIContextualAction *jump = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"跳转"
        handler:^(__unused UIContextualAction *action, __unused UIView *source, void (^finish)(BOOL)) {
            finish(YES);
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) page = weakSelf;
                if (![page canActOnContact:name result:result]) return;
                __block BOOL opened = NO;
                CSBackupPerformAtAccountEpoch(page.epoch, ^{
                    opened = CSFriendRelationshipNativeOpenConversation(name, page.navigationController);
                });
                if (!opened && CSFriendPageIsCurrent(page.account, page.epoch))
                    CSFriendPageAlert(page, @"跳转会话", @"当前无法打开该好友的会话。");
            });
        }];
    jump.backgroundColor = UIColor.systemBlueColor;

    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"移除"
        handler:^(__unused UIContextualAction *action, __unused UIView *source, void (^finish)(BOOL)) {
            finish(YES);
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) page = weakSelf;
                if (![page canActOnContact:name result:result]) return;
                [CSFriendRelationshipCoordinator.shared removeResultForContact:name category:page.category account:page.account epoch:page.epoch];
            });
        }];
    remove.backgroundColor = UIColor.systemGrayColor;

    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
        handler:^(__unused UIContextualAction *action, __unused UIView *source, void (^finish)(BOOL)) {
            finish(YES);
            dispatch_async(dispatch_get_main_queue(), ^{
                typeof(self) page = weakSelf;
                if (![page canActOnContact:name result:result]) return;
                NSString *displayName = [CSFriendRelationshipCoordinator.shared displayNameForContact:name];
                NSString *message = [NSString stringWithFormat:@"从微信通讯录中删除「%@」？", displayName];
                CSFriendConfirmDeletion(page, @"删除好友", message, ^{
                    typeof(self) confirmedPage = weakSelf;
                    if ([confirmedPage canActOnContact:name result:result])
                        [confirmedPage deleteContacts:@[name] title:@"删除好友"];
                });
            });
        }];

    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[delete, remove, jump]];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.names.count; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!CSFriendPageIsCurrent(self.account, self.epoch)) return @"微信账号已变化，请返回重新进入。";
    if (!self.names.count) return @"暂无可显示的检测结果。";
    return CSFriendRelationshipCategoryAllowsBatchDeletion(self.category)
        ? @"点按查看检测详情，左滑可跳转、移除或删除。" : @"点按好友查看检测详情。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    NSString *name = self.names[path.row];
    CSSettingItem *item = CSFriendRow([manager displayNameForContact:name], @"person.crop.circle", UIColor.systemBlueColor,
        [manager visibleResultForContact:name][@"detail"], ^{});
    return CSFriendCell(tableView, path, item);
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.deleting || path.row >= self.names.count || !CSFriendPageIsCurrent(self.account, self.epoch)) return;
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    NSString *name = self.names[path.row];
    if (![manager.accountID isEqual:self.account] || ![manager isEligibleContactName:name]) { [self refresh]; return; }
    NSDictionary *result = [manager visibleResultForContact:name];
    if (!result) { [self refresh]; return; }
    NSMutableArray *lines = [NSMutableArray arrayWithObject:result[@"detail"] ?: @"结果待复查"];
    NSString *code = result[@"code"];
    if ([code isKindOfClass:NSString.class] && code.length) [lines addObject:[NSString stringWithFormat:@"返回码 %@", code]];
    NSNumber *date = result[@"date"];
    if ([date isKindOfClass:NSNumber.class]) {
        NSString *time = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:date.doubleValue]
            dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle];
        [lines addObject:time];
    }
    CSFriendPageAlert(self, [manager displayNameForContact:name], [lines componentsJoinedByString:@"\n"]);
}
@end

@interface CSFriendRelationshipViewController ()
@property(nonatomic, copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic, copy) NSArray<NSString *> *selectedNames;
@property(nonatomic, copy) NSArray<NSString *> *selectedDeletionNames;
@property(nonatomic) BOOL deletingSelectedContacts;
@property(nonatomic, copy) NSArray<CSSettingSection *> *sections;
@end

@implementation CSFriendRelationshipViewController
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.title = @"好友检测";
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    CSFriendConfigureTable(self.tableView);
    self.account = CSGroupCurrentAccountID() ?: @"";
    self.epoch = CSBackupAccountEpoch();
    self.selectedNames = @[];
    self.selectedDeletionNames = @[];
    for (NSString *name in @[CSFriendRelationshipDidChangeNotification, @"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification,
                             UIApplicationDidBecomeActiveNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    [self refresh];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [CSFriendRelationshipCoordinator.shared invalidateProgressSnapshot];
    [self refresh];
    [self updateProgressOverlay];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self updateProgressOverlay]; }
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated]; [self updateProgressOverlay]; }
- (void)viewDidDisappear:(BOOL)animated { [super viewDidDisappear:animated]; [self updateProgressOverlay]; }
- (void)updateProgressOverlay {
    [CSFriendRelationshipProgressOverlay.shared settingsPageVisibilityChanged:self account:self.account epoch:self.epoch];
}
- (void)changed:(NSNotification *)note {
    (void)note;
    dispatch_async(dispatch_get_main_queue(), ^{
        CSNativeContactPickerRevalidate(self);
        if (!self.viewIfLoaded.window || self.navigationController.topViewController != self ||
            UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        [self refresh];
    });
}
- (BOOL)isCurrent { return CSFriendPageIsCurrent(self.account, self.epoch); }
- (void)refresh {
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    BOOL valid = [self isCurrent];
    NSMutableArray *selected = [NSMutableArray array];
    if (valid) for (NSString *name in self.selectedNames) if ([manager isEligibleContactName:name]) [selected addObject:name];
    self.selectedNames = selected;
    NSMutableArray<NSString *> *deletionSelection = [NSMutableArray array];
    if (valid) for (NSString *name in self.selectedDeletionNames) {
        if ([manager isEligibleContactName:name]) [deletionSelection addObject:name];
    }
    self.selectedDeletionNames = deletionSelection;
    BOOL own = valid && [manager.accountID isEqual:self.account];
    CSFriendRelationshipProgressSnapshot *snapshot = manager.progressSnapshot;
    NSUInteger completed = own ? snapshot.completedCount : 0;
    NSUInteger visibleTotal = own ? snapshot.totalCount : 0;
    NSArray<NSNumber *> *counts = own ? snapshot.categoryCounts : @[@0, @0, @0, @0];
    BOOL running = own && manager.running;
    NSString *state = !valid ? @"账号已变化" : running ? @"正在检测" : visibleTotal && completed == visibleTotal ? @"检测完成" : visibleTotal ? @"已暂停" : @"尚未开始";
    __weak typeof(self) weakSelf = self;
    CSSettingItem *progress = CSFriendRow(state, @"waveform.path.ecg", UIColor.systemGreenColor,
        [NSString stringWithFormat:@"%lu / %lu", (unsigned long)completed, (unsigned long)visibleTotal], nil);
    CSSettingItem *select = CSFriendRow(@"选择好友", @"person.crop.circle.badge.plus", UIColor.systemBlueColor,
        [NSString stringWithFormat:@"%lu 位", (unsigned long)selected.count], valid && !running ? ^{ [weakSelf selectFriends]; } : nil);
    CSSettingItem *start = CSFriendRow(@"检测所选好友", @"play.fill", UIColor.systemGreenColor, nil,
        valid && !running && selected.count ? ^{ [weakSelf confirmStart:weakSelf.selectedNames]; } : nil);
    CSSettingItem *all = CSFriendRow(@"检测全部好友", @"person.2.fill", UIColor.systemBlueColor, nil,
        valid && !running ? ^{ [weakSelf confirmStart:[CSFriendRelationshipCoordinator.shared eligibleContactNames]]; } : nil);
    NSMutableArray *controls = [NSMutableArray arrayWithObjects:select, start, all, nil];
    if (running) [controls addObject:CSFriendRow(@"暂停检测", @"pause.fill", UIColor.systemOrangeColor, nil, ^{ [CSFriendRelationshipCoordinator.shared pause]; })];
    else if (valid && visibleTotal > completed)
        [controls addObject:CSFriendRow(@"继续检测", @"play.circle", UIColor.systemGreenColor, nil, ^{ [weakSelf resume]; })];
    if (own && !running && snapshot.hasRecheckableResults)
        [controls addObject:CSFriendRow(@"复查异常结果", @"arrow.clockwise", UIColor.systemOrangeColor, nil, ^{ [weakSelf recheck]; })];
    NSArray *titles = @[@"互为好友", @"被删除或拉黑", @"账号或支付异常", @"待复查"];
    NSArray *icons = @[@"checkmark.circle.fill", @"person.crop.circle.badge.xmark", @"exclamationmark.triangle.fill", @"questionmark.circle"];
    NSArray *colors = @[UIColor.systemGreenColor, UIColor.systemRedColor, UIColor.systemOrangeColor, UIColor.systemGrayColor];
    NSMutableArray *categories = [NSMutableArray array];
    for (NSUInteger index = 0; index < titles.count; index++) {
        NSUInteger category = index;
        [categories addObject:CSFriendRow(titles[index], icons[index], colors[index], counts[index].stringValue,
            valid && category != CSFriendRelationshipStatusMutual && counts[index].unsignedIntegerValue
                ? ^{ [weakSelf openCategory:category title:titles[category]]; } : nil)];
    }
    CSSettingItem *clear = CSFriendRow(@"清空检测记录", @"trash", UIColor.systemRedColor, nil,
        own && !running && manager.targets.count ? ^{ [weakSelf confirmClear]; } : nil);
    BOOL canSelectForDeletion = own && !self.deletingSelectedContacts;
    CSSettingItem *selectForDeletion = CSFriendRow(@"选择好友", @"person.2", UIColor.systemBlueColor,
        [NSString stringWithFormat:@"%lu 位", (unsigned long)deletionSelection.count],
        canSelectForDeletion ? ^{ [weakSelf selectFriendsForDeletion]; } : nil);
    CSSettingItem *deleteSelected = CSFriendRow(self.deletingSelectedContacts ? @"删除中…" : @"批量删除", @"trash", UIColor.systemRedColor,
        nil, canSelectForDeletion && deletionSelection.count ? ^{ [weakSelf confirmSelectedDeletion]; } : nil);
    self.sections = @[
        [CSSettingSection sectionWithHeader:@"检测进度" items:@[progress]],
        [CSSettingSection sectionWithHeader:@"开始检测" items:controls],
        [CSSettingSection sectionWithHeader:@"检测结果" items:categories],
        [CSSettingSection sectionWithHeader:@"批量删除好友" items:@[selectForDeletion, deleteSelected]],
        [CSSettingSection sectionWithHeader:@"记录" items:@[clear]]
    ];
    [self.tableView reloadData];
}
- (void)selectFriends {
    CSFriendRelationshipCoordinator *manager = CSFriendRelationshipCoordinator.shared;
    if (![self isCurrent] || manager.running || !CSSettingsCanPresentFrom(self)) return;
    __weak typeof(self) weakSelf = self;
    NSError *error = nil;
    BOOL shown = CSNativeContactPickerPresent(self, @"选择检测好友", NO, self.selectedNames, ^BOOL{
        return [weakSelf isCurrent] && !CSFriendRelationshipCoordinator.shared.running;
    }, ^(NSArray<NSString *> *names) {
        if (![weakSelf isCurrent]) return;
        weakSelf.selectedNames = names;
        [weakSelf refresh];
    }, &error);
    if (!shown) CSFriendPageAlert(self, @"好友检测", error.localizedDescription ?: @"暂时无法打开好友选择器。");
}
- (BOOL)canUseSelectedDeletion {
    return [self isCurrent] && !self.deletingSelectedContacts &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive && CSSettingsCanPresentFrom(self);
}
- (void)selectFriendsForDeletion {
    if (![self canUseSelectedDeletion]) return;
    __weak typeof(self) weakSelf = self;
    NSError *error = nil;
    BOOL shown = CSNativeContactPickerPresent(self, @"选择要删除的好友", NO, self.selectedDeletionNames, ^BOOL{
        return [weakSelf isCurrent] && !weakSelf.deletingSelectedContacts;
    }, ^(NSArray<NSString *> *names) {
        if (![weakSelf isCurrent]) return;
        weakSelf.selectedDeletionNames = names;
        [weakSelf refresh];
    }, &error);
    if (!shown) CSFriendPageAlert(self, @"批量删除好友", error.localizedDescription ?: @"暂时无法打开好友选择器。");
}
- (void)confirmSelectedDeletion {
    if (![self canUseSelectedDeletion]) return;
    NSArray<NSString *> *selection = [self.selectedDeletionNames copy];
    if (!selection.count) return;
    NSString *message = [NSString stringWithFormat:@"将从微信通讯录中删除所选的 %lu 位好友。删除后如需恢复，请重新添加。", (unsigned long)selection.count];
    __weak typeof(self) weakSelf = self;
    CSFriendConfirmDeletion(self, @"批量删除好友", message, ^{ [weakSelf deleteSelectedContacts:selection]; });
}
- (void)deleteSelectedContacts:(NSArray<NSString *> *)selection {
    if (![self canUseSelectedDeletion]) return;
    self.deletingSelectedContacts = YES;
    [self refresh];
    __weak typeof(self) weakSelf = self;
    [CSFriendRelationshipCoordinator.shared deleteSelectedContacts:selection account:self.account epoch:self.epoch
        completion:^(NSUInteger removed, NSUInteger remaining, NSError *error) {
            typeof(self) page = weakSelf;
            if (!page) return;
            page.deletingSelectedContacts = NO;
            if (!page.viewIfLoaded.window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
            [page refresh];
            if ([page isCurrent]) CSFriendShowDeletionResult(page, @"批量删除好友", removed, remaining, error);
        }];
}
- (void)confirmStart:(NSArray<NSString *> *)names {
    if (![self isCurrent] || CSFriendRelationshipCoordinator.shared.running || !CSSettingsCanPresentFrom(self)) return;
    NSArray *selection = [names copy];
    if (!selection.count) { CSFriendPageAlert(self, @"好友检测", @"暂无可检测的好友。"); return; }
    NSString *message = [NSString stringWithFormat:@"将检测 %lu 位好友的关系。检测期间请暂停使用微信支付。支付状态和网络可能影响结果。", (unsigned long)selection.count];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"开始好友检测" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"开始检测" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        if (![weakSelf isCurrent]) return;
        NSError *error = nil;
        if (![CSFriendRelationshipCoordinator.shared startNames:selection error:&error])
            dispatch_async(dispatch_get_main_queue(), ^{ CSFriendPageAlert(weakSelf, @"好友检测", error.localizedDescription ?: @"暂时无法开始检测。"); });
        [weakSelf refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)resume {
    if (![self isCurrent]) return;
    NSError *error = nil;
    if (![CSFriendRelationshipCoordinator.shared resume:&error]) CSFriendPageAlert(self, @"好友检测", error.localizedDescription);
    [self refresh];
}
- (void)recheck {
    if (![self isCurrent]) return;
    NSError *error = nil;
    if (![CSFriendRelationshipCoordinator.shared recheck:&error]) CSFriendPageAlert(self, @"好友检测", error.localizedDescription);
    [self refresh];
}
- (void)confirmClear {
    if (![self isCurrent] || CSFriendRelationshipCoordinator.shared.running || !CSSettingsCanPresentFrom(self)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"清空检测记录" message:@"清空当前账号的检测进度和结果？" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        if ([weakSelf isCurrent]) [CSFriendRelationshipCoordinator.shared clear];
        [weakSelf refresh];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)openCategory:(CSFriendRelationshipStatus)category title:(NSString *)title {
    if (![self isCurrent] || category < CSFriendRelationshipStatusRemovedOrBlocked || category > CSFriendRelationshipStatusUnknown) return;
    CSFriendRelationshipResultsController *page = [[CSFriendRelationshipResultsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    page.title = title;
    page.account = self.account;
    page.epoch = self.epoch;
    page.category = category;
    [self.navigationController pushViewController:page animated:YES];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.sections[section].items.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.sections[section].header; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section != 0) return nil;
    if (![self isCurrent]) return @"微信账号已变化，请返回重新进入。";
    NSString *reason = CSFriendRelationshipCoordinator.shared.pauseReason;
    return reason.length ? reason : @"检测结果按微信回包显示。遇到网络或支付异常时，可稍后复查。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    return CSFriendCell(tableView, path, self.sections[path.section].items[path.row]);
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (![self isCurrent]) return;
    CSSettingItem *item = self.sections[path.section].items[path.row];
    if (item.actionBlock) item.actionBlock();
}
@end
