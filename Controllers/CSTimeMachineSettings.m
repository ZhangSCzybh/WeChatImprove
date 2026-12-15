#import "CSTimeMachineView.h"
#import "CSTimeMachineSession.h"
#import "CSTimePortal.h"
#import "CSCalendarProfile.h"
#import "CSBackupBootstrap.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarMemoStore.h"
#import "CSCloseFriendBridge.h"
#import "CSGroupNativeBridge.h"
#import "CSNativeContactPicker.h"
#import "CSSettingTableViewCell.h"
#import "CSSettingsPresentation.h"

@interface CSTimeMachineSettingsController : UITableViewController
@property(nonatomic, strong) NSUserDefaults *preferences;
@property(nonatomic, copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic, copy) NSDictionary *config;
@property(nonatomic, copy) NSArray<NSArray<CSSettingItem *> *> *sections;
@property(nonatomic, weak) UIAlertController *editor;
@property(nonatomic) BOOL locked;
@end

UIViewController *CSTimeMachineSettings(NSUserDefaults *preferences) {
    CSTimeMachineSettingsController *page = [[CSTimeMachineSettingsController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    page.preferences = preferences;
    page.epoch = CSBackupAccountEpoch();
    page.account = CSGroupCurrentAccountID();
    return page;
}

@implementation CSTimeMachineSettingsController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"时光机器";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0,54,0,0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    for (NSString *name in @[@"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,UIApplicationDidEnterBackgroundNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(revalidate:) name:name object:nil];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}
- (void)revalidate:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self revalidate:note]; }); return; }
    if ([note.name isEqual:UIApplicationDidEnterBackgroundNotification]) {
        if (!CSTimeOption(@"lock")) return;
        self.locked = YES;
        self.viewIfLoaded.hidden = YES;
        if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
        NSArray *stack = self.navigationController.viewControllers;
        NSUInteger index = [stack indexOfObjectIdenticalTo:self];
        if (index && index != NSNotFound) [self.navigationController popToViewController:stack[index-1] animated:NO];
    }
    [self.editor dismissViewControllerAnimated:NO completion:nil];
    CSNativeContactPickerRevalidate(self);
    [self reload];
}
- (BOOL)active {
    return !self.locked && CSBackupIsReady() && !CSBackupAccountIsSuspended() && self.account.length && self.epoch == CSBackupAccountEpoch() &&
        [CSGroupCurrentAccountID() isEqual:self.account] && [self.preferences boolForKey:CSTimeMachineEnabledKey];
}
- (void)write:(NSString *)key value:(id)value {
    if (!self.active) { [self reload]; return; }
    NSMutableDictionary *config = [self.config mutableCopy];
    if ([key isEqual:@"conversation"] && config[key] && ![config[key] isEqual:value]) {
        [config removeObjectsForKeys:@[@"start",@"caption",@"previewText"]];
    }
    config[key] = value;
    BOOL selectsStyle = [key isEqual:@"style"];
    if (selectsStyle) [config removeObjectForKey:@"rotate"];
    if ([key isEqual:@"memory"] && ![value boolValue]) [config removeObjectForKey:@"previewText"];
    if (!CSTimeMachineConfigValid(config)) return;
    CSTimeMachineSession *session = [[CSTimeMachineSession alloc] initWithConfig:config];
    if (!session.current) { [self reload]; return; }
    if (selectsStyle && config[@"conversation"] && [self.preferences isKindOfClass:CSCalendarProfile.class]) {
        CSCalendarProfile *profile=(CSCalendarProfile *)self.preferences;
        __block BOOL saved=NO;
        CSBackupPerformAtAccountEpoch(self.epoch, ^{
            saved=[profile saveTimeMachineStyle:value conversation:config[@"conversation"]];
        });
        [self reload];
        if (saved) CSTimePostStyleSelection(profile);
        return;
    }
    CSBackupPerformAtAccountEpoch(self.epoch, ^{
        NSDictionary *seed = nil;
        if ([key isEqual:@"conversation"] && value && ![self.config[key] isEqual:value] &&
            [self.preferences isKindOfClass:CSCalendarProfile.class]) {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            NSString *tab = ((CSCalendarProfile *)self.preferences).tab;
            NSDictionary *profile = [defaults dictionaryForKey:CSCalendarProfileKey(self.account)][tab];
            if (!profile[CSCalendarAlbumKey][value]) seed = CSTimeBooks(defaults,self.account)[value];
        }
        [self.preferences setObject:config.copy forKey:CSTimeMachineConfigKey];
        if (seed) {
            NSMutableDictionary *loaded = [[self.preferences dictionaryForKey:CSTimeMachineConfigKey] mutableCopy];
            if (![loaded[@"conversation"] isEqual:value]) return;
            for (NSString *field in @[@"start",@"caption",@"style"])
                if (!loaded[field] && seed[@"config"][field]) loaded[field] = seed[@"config"][field];
            [self.preferences setObject:loaded forKey:CSTimeMachineConfigKey];
            if (seed[@"photo"] && ![self.preferences stringForKey:CSCalendarPhotoKey])
                [self.preferences setObject:seed[@"photo"] forKey:CSCalendarPhotoKey];
        }
    });
    [self reload];
    [NSNotificationCenter.defaultCenter postNotificationName:@"com.wechat.tweak.settings_changed" object:nil];
}
- (CSSettingItem *)toggle:(NSString *)title key:(NSString *)key icon:(NSString *)icon {
    __weak typeof(self) weakSelf = self;
    return [CSSettingItem switchItemWithTitle:title iconName:icon iconColor:UIColor.systemTealColor
        switchValue:CSTimeMachineShows(self.config,key) valueChangedBlock:^(BOOL enabled) {
            [weakSelf write:key value:@(enabled)];
        }];
}
- (void)reload {
    if ([self.preferences isKindOfClass:CSCalendarProfile.class]) [(CSCalendarProfile *)self.preferences refresh];
    if (!self.active) {
        self.sections = nil;
        self.config = nil;
        [self.tableView reloadData];
        return;
    }
    NSDictionary *config = [self.preferences dictionaryForKey:CSTimeMachineConfigKey];
    self.config = CSTimeMachineConfigValid(config) && [config[@"account"] isEqual:self.account] ? config : @{@"account":self.account};
    CSTimeMachineSession *session = [[CSTimeMachineSession alloc] initWithConfig:self.config];
    BOOL visible = session.current;
    CSSettingItem *chat = [CSSettingItem actionItemWithTitle:@"好友或群聊" iconName:@"person.2.fill" iconColor:UIColor.systemBlueColor];
    chat.detail = visible ? (session.displayName ?: @"请选择") : @"不可用";
    CSSettingItem *date = [CSSettingItem actionItemWithTitle:@"纪念起始日期" iconName:@"calendar" iconColor:UIColor.systemOrangeColor];
    date.detail = self.config[@"start"] ?: @"最早聊天";
    CSSettingItem *caption = [CSSettingItem actionItemWithTitle:@"纪念文案" iconName:@"text.quote" iconColor:UIColor.systemPinkColor];
    caption.detail = self.config[@"caption"] ?: @"未设置";
    NSArray *stats = @[[self toggle:@"认识或相伴天数" key:@"days" icon:@"heart.fill"],
        [self toggle:@"最早聊天日期" key:@"first" icon:@"clock.fill"],
        [self toggle:@"本月消息数量" key:@"month" icon:@"text.bubble.fill"],
        [self toggle:@"连续聊天天数" key:@"streak" icon:@"flame.fill"]];
    NSMutableArray *memory = [NSMutableArray arrayWithObject:[self toggle:@"那年今日" key:@"memory" icon:@"clock.arrow.circlepath"]];
    if (CSTimeMachineShows(self.config,@"memory") && !CSTimeOption(@"lock") && !CSTimeOption(@"hideText"))
        [memory addObject:[self toggle:@"首页预览一行原文" key:@"previewText" icon:@"text.alignleft"]];
    BOOL enabled = CSTimeMachineActive();
    BOOL linked = visible && self.config[@"conversation"];
    CSSettingItem *portal = [CSSettingItem actionItemWithTitle:enabled && linked ? @"打开时光机器" : @"时光机器设置"
        iconName:@"clock.arrow.circlepath" iconColor:UIColor.systemIndigoColor];
    NSMutableArray *styles = [NSMutableArray arrayWithObject:portal];
    if (enabled) {
        CSSettingItem *style = [CSSettingItem actionItemWithTitle:@"首页卡片样式" iconName:@"rectangle.on.rectangle" iconColor:UIColor.systemPurpleColor];
        style.detail = self.config[@"style"] ? CSTimeStyleName(self.config[@"style"]) : @"跟随默认";
        [styles addObjectsFromArray:@[style,[self toggle:@"智能轮换" key:@"rotate" icon:@"arrow.triangle.2.circlepath"]]];
    } else portal.detail = @"未启用";
    self.sections = visible ? @[@[chat,date,caption], stats, memory, styles] : @[@[chat]];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.sections[section].count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"纪念对象",@"首页展示",@"聊天回忆",@"时光机器"][section];
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @[@"合照可在上一级设置。起始日当天为第 0 天，未设置时按最早聊天日期计算。合照、日期和文案按会话保存，切换对象后需重新开启原文预览。",
        @"仅统计本机可读的收发消息。今天还没有消息时，连续天数计算到昨天。微信低于 8.0.81 或读取受限时仍可使用手动日期。",
        CSTimeOption(@"lock") || CSTimeOption(@"hideText") ? @"当前隐私设置已隐藏首页原文。" :
        @"默认点开后才读取往年同日的文字消息。打开原文预览后，其他人也可能在会话首页看到消息内容。",
        CSTimeMachineActive() ? @"左右滑动可临时切换样式。手动选择首页卡片样式会退出智能轮换，可随时重新开启。" :
        @"启用独立时光机后，可选择卡片样式、智能轮换并从聊天详情页进入。"][section];
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path { return 52; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
    [cell configureWithItem:self.sections[path.section][path.row]];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!self.active || !CSSettingsCanPresentFrom(self)) return;
    if (path.section == 3) {
        if (!path.row) {
            if (CSTimeMachineActive() && self.config[@"conversation"]) CSTimeShowProfilePortal(self,self.config[@"conversation"],self.preferences);
            else CSTimeShowSettings(self);
        } else if (path.row == 1 && CSTimeMachineActive()) {
            UIAlertController *styles = [UIAlertController alertControllerWithTitle:@"首页卡片样式" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
            __weak typeof(self) weakSelf = self;
            for (NSString *name in [@[@""] arrayByAddingObjectsFromArray:CSTimeStyles()]) {
                [styles addAction:[UIAlertAction actionWithTitle:name.length ? CSTimeStyleName(name) : @"跟随默认"
                    style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { [weakSelf write:@"style" value:name.length ? name : nil]; }]];
            }
            [styles addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
            styles.popoverPresentationController.sourceView = tableView;
            styles.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:path];
            self.editor = styles;
            [self presentViewController:styles animated:YES completion:nil];
        }
        return;
    }
    if (path.section) return;
    if (path.row) { [self editDate:path.row == 1]; return; }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"选择纪念对象"
        message:@"保存后将仅在本机读取所选会话，用于首页统计和那年今日。可随时取消关联。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakSheet = sheet;
    for (NSNumber *group in @[@NO,@YES]) {
        [sheet addAction:[UIAlertAction actionWithTitle:group.boolValue ? @"选择群聊" : @"选择好友" style:UIAlertActionStyleDefault
            handler:^(UIAlertAction *action) {
                CSSettingsAfterDismissingSheet(weakSheet, ^{ [weakSelf choose:group.boolValue]; });
            }]];
    }
    if (self.config[@"conversation"]) [sheet addAction:[UIAlertAction actionWithTitle:@"取消关联" style:UIAlertActionStyleDestructive
        handler:^(UIAlertAction *action) { [weakSelf write:@"conversation" value:nil]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = tableView;
    sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:path];
    self.editor = sheet;
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)choose:(BOOL)group {
    if (!self.active || !CSSettingsCanPresentFrom(self)) return;
    __weak typeof(self) weakSelf = self;
    NSError *error = nil;
    BOOL shown = CSNativeContactPickerPresentSingleWithNativeSave(self, group ? @"选择群聊" : @"选择好友", group, nil,
        ^BOOL{ return weakSelf.active; }, ^(NSString *conversation) {
            [weakSelf write:@"conversation" value:conversation];
        }, &error);
    if (!shown) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"暂时无法选择" message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    }
}
- (void)dateChanged:(UIDatePicker *)sender {
    self.editor.textFields.firstObject.text = CSCalendarMemoDateKey(sender.date);
}
- (void)editDate:(BOOL)date {
    NSString *key = date ? @"start" : @"caption";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:date ? @"纪念起始日期" : @"纪念文案"
        message:date ? @"请选择今天或更早的日期" : @"最多 80 字，留空可清除。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = self.config[key];
        if (!date) return;
        UIDatePicker *picker = [UIDatePicker new];
        picker.preferredDatePickerStyle = UIDatePickerStyleWheels;
        picker.datePickerMode = UIDatePickerModeDate;
        picker.maximumDate = NSDate.date;
        picker.date = CSCalendarMemoDateFromKey(field.text) ?: NSDate.date;
        field.text = CSCalendarMemoDateKey(picker.date);
        [picker addTarget:self action:@selector(dateChanged:) forControlEvents:UIControlEventValueChanged];
        field.inputView = picker;
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (date) [alert addAction:[UIAlertAction actionWithTitle:@"自动计算" style:UIAlertActionStyleDefault
        handler:^(UIAlertAction *action) { [weakSelf write:key value:nil]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UITextField *field = weakAlert.textFields.firstObject;
        NSString *text = date ? CSCalendarMemoDateKey([(UIDatePicker *)field.inputView date]) :
            [field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [weakSelf write:key value:text.length ? text : nil];
    }]];
    self.editor = alert;
    [self presentViewController:alert animated:YES completion:^{
        if (!date) {
            UITextField *field = alert.textFields.firstObject;
            UIAlertAction *save = alert.actions.lastObject;
            [field addAction:[UIAction actionWithHandler:^(UIAction *action) {
                NSString *text = [(UITextField *)action.sender text];
                save.enabled = !text.length || (text.length <= 80 && CSCalendarMemoValidSourceText(text));
            }] forControlEvents:UIControlEventEditingChanged];
        }
    }];
}
@end
