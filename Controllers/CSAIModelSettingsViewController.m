#import "CSAIModelSettingsViewController.h"
#import "CSAIReplyManager.h"
#import "CSSettingTableViewCell.h"

static NSString *ModelConnectionStatus(NSDictionary *model) {
    if (![model[@"credentialRevision"] length]) return @"待设置 API Key";
    return [model[@"verifiedConnection"] isEqual:CSAIConnectionIdentifier(model)] ? @"连接已验证" : @"待验证";
}

static void ModelSettingsAlert(UIViewController *page, NSString *message) {
    if (!page.viewIfLoaded.window || page.presentedViewController) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"模型连接配置" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

@interface CSAIModelSettingsCell : CSSettingTableViewCell
@end

@implementation CSAIModelSettingsCell
- (void)configureWithItem:(CSSettingItem *)item {
    [super configureWithItem:item];
    self.textLabel.lineBreakMode=NSLineBreakByTruncatingTail;
    self.detailTextLabel.lineBreakMode=NSLineBreakByTruncatingTail;
    self.textLabel.adjustsFontForContentSizeCategory=YES;
    self.detailTextLabel.adjustsFontForContentSizeCategory=YES;
    if (!item.actionBlock && item.itemType!=CSSettingItemTypeSwitch) self.selectionStyle=UITableViewCellSelectionStyleNone;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat leading=54, trailing=15;
    CGFloat available=MAX(0,CGRectGetWidth(self.contentView.bounds)-leading-trailing);
    CGFloat detailWidth=MIN(available*0.52,CGRectGetWidth(self.detailTextLabel.frame));
    if (!self.detailTextLabel.text.length) detailWidth=0;
    CGRect detail=self.detailTextLabel.frame;
    detail.origin.x=leading+available-detailWidth;
    detail.size.width=detailWidth;
    self.detailTextLabel.frame=detail;
    CGFloat accessoryWidth=self.settingSwitch ? CGRectGetWidth(self.settingSwitch.bounds) : detailWidth;
    CGRect title=self.textLabel.frame;
    title.origin.x=leading;
    title.size.width=MAX(0,available-accessoryWidth-(accessoryWidth>0 ? 8 : 0));
    self.textLabel.frame=title;
}
@end

static void ModelConfigureTable(UITableView *table) {
    table.backgroundColor=UIColor.systemGroupedBackgroundColor;
    table.separatorInset=UIEdgeInsetsMake(0,54,0,0);
    [CSAIModelSettingsCell registerToTableView:table];
}

static CSSettingItem *ModelRow(NSString *title, NSString *icon, UIColor *color, NSString *detail, void (^action)(void)) {
    CSSettingItem *item=action ? [CSSettingItem actionItemWithTitle:title iconName:icon iconColor:color]
                               : [CSSettingItem itemWithTitle:title iconName:icon iconColor:color detail:detail];
    item.detail=detail;
    item.actionBlock=action;
    return item;
}

static NSString *ModelInputDetail(NSString *value) {
    return value.length ? value : @"未设置";
}

@interface CSAIModelEditor : CSSettingsTableViewController
@property(nonatomic,copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,copy) NSString *identifier;
@property(nonatomic,copy) NSDictionary *original;
@property(nonatomic,copy) NSString *name;
@property(nonatomic,copy) NSString *endpoint;
@property(nonatomic,copy) NSString *modelName;
@property(nonatomic,copy) NSString *pendingKey;
@property(nonatomic,copy) NSString *provider;
@property(nonatomic,copy) NSString *searchMode;
@property(nonatomic,copy) NSArray<CSSettingSection *> *sections;
@property(nonatomic,strong) id<CSAICancellable> testTask;
@property(nonatomic) BOOL clearKeyOnSave;
@property(nonatomic) BOOL imageEnabled;
@property(nonatomic) BOOL thinkingEnabled;
@property(nonatomic) BOOL saving;
@property(nonatomic) BOOL testing;
@end

@implementation CSAIModelEditor
- (void)dealloc { [_testTask cancel]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=self.original ? @"编辑模型" : @"添加模型";
    ModelConfigureTable(self.tableView);
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"保存" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    NSDictionary *model=self.original ?: @{};
    self.name=model[@"name"] ?: @"";
    self.endpoint=model[@"endpoint"] ?: @"";
    self.modelName=model[@"model"] ?: @"";
    self.provider=CSAIProvider(model);
    self.searchMode=CSAISearchMode(model);
    self.imageEnabled=[model[@"imageEnabled"] boolValue];
    self.thinkingEnabled=[model[@"thinkingEnabled"] boolValue];
    [self reloadRows];
}

- (void)showField:(NSString *)title value:(NSString *)value placeholder:(NSString *)placeholder keyboard:(UIKeyboardType)keyboard secure:(BOOL)secure completion:(void (^)(NSString *))completion {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text=value;
        field.placeholder=placeholder;
        field.accessibilityLabel=title;
        field.keyboardType=keyboard;
        field.autocapitalizationType=UITextAutocapitalizationTypeNone;
        field.autocorrectionType=UITextAutocorrectionTypeNo;
        field.secureTextEntry=secure;
        if (secure) {
            UIButton *visibility=[UIButton buttonWithType:UIButtonTypeSystem];
            visibility.frame=CGRectMake(0,0,36,32);
            visibility.accessibilityLabel=@"显示新输入的 Key";
            [visibility setImage:[UIImage systemImageNamed:@"eye"] forState:UIControlStateNormal];
            __weak UITextField *weakField=field;
            [visibility addAction:[UIAction actionWithHandler:^(UIAction *action) {
                UITextField *activeField=weakField;
                UIButton *button=(UIButton *)action.sender;
                NSString *input=activeField.text;
                activeField.secureTextEntry=!activeField.secureTextEntry;
                activeField.text=input;
                button.accessibilityLabel=activeField.secureTextEntry ? @"显示新输入的 Key" : @"隐藏新输入的 Key";
                [button setImage:[UIImage systemImageNamed:activeField.secureTextEntry ? @"eye" : @"eye.slash"] forState:UIControlStateNormal];
            }] forControlEvents:UIControlEventTouchUpInside];
            field.rightView=visibility;
            field.rightViewMode=UITextFieldViewModeAlways;
        } else {
            field.clearButtonMode=UITextFieldViewModeWhileEditing;
        }
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakAlert=alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        completion(weakAlert.textFields.firstObject.text ?: @"");
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseOption:(NSString *)title titles:(NSArray<NSString *> *)titles completion:(void (^)(NSUInteger))completion {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [titles enumerateObjectsUsingBlock:^(NSString *option, NSUInteger index, BOOL *stop) {
        [alert addAction:[UIAlertAction actionWithTitle:option style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            completion(index);
        }]];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover=alert.popoverPresentationController;
    popover.sourceView=self.tableView;
    popover.sourceRect=CGRectMake(CGRectGetMidX(self.tableView.bounds),CGRectGetMidY(self.tableView.bounds),1,1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)keyStatus {
    if (self.pendingKey.length) return @"待保存";
    if (self.clearKeyOnSave) return @"保存后清除";
    return [self.original[@"credentialRevision"] length] ? @"已设置" : @"未设置";
}

- (NSArray<CSSettingItem *> *)connectionRows {
    __weak typeof(self) weakSelf=self;
    CSSettingItem *name=ModelRow(@"显示名称",@"textformat",UIColor.systemBlueColor,ModelInputDetail(self.name),^{
        [weakSelf showField:@"显示名称" value:weakSelf.name placeholder:@"用于区分不同模型连接" keyboard:UIKeyboardTypeDefault secure:NO completion:^(NSString *value) {
            weakSelf.name=value;
            [weakSelf reloadRows];
        }];
    });
    CSSettingItem *endpoint=ModelRow(@"API 请求地址",@"link",UIColor.systemBlueColor,ModelInputDetail(self.endpoint),^{
        [weakSelf showField:@"API 请求地址" value:weakSelf.endpoint placeholder:@"https://服务域名/v1/chat/completions" keyboard:UIKeyboardTypeURL secure:NO completion:^(NSString *value) {
            weakSelf.endpoint=value;
            [weakSelf reloadRows];
        }];
    });
    CSSettingItem *model=ModelRow(@"模型名称",@"cpu",UIColor.systemIndigoColor,ModelInputDetail(self.modelName),^{
        [weakSelf showField:@"模型名称" value:weakSelf.modelName placeholder:@"填服务商提供的模型 ID" keyboard:UIKeyboardTypeASCIICapable secure:NO completion:^(NSString *value) {
            weakSelf.modelName=value;
            [weakSelf reloadRows];
        }];
    });
    CSSettingItem *key=ModelRow(@"API Key",@"key",UIColor.systemOrangeColor,[self keyStatus],^{
        NSString *placeholder=[weakSelf.original[@"credentialRevision"] length] ? @"留空保留当前 Key" : @"粘贴 API Key";
        [weakSelf showField:@"API Key" value:weakSelf.pendingKey placeholder:placeholder keyboard:UIKeyboardTypeASCIICapable secure:YES completion:^(NSString *value) {
            weakSelf.pendingKey=value;
            weakSelf.clearKeyOnSave=NO;
            [weakSelf reloadRows];
        }];
    });
    NSMutableArray *rows=[NSMutableArray arrayWithArray:@[name,endpoint,model,key]];
    if ([self.original[@"credentialRevision"] length]) {
        [rows addObject:ModelRow(@"清除当前 Key",@"trash",UIColor.systemRedColor,nil,^{
            weakSelf.pendingKey=nil;
            weakSelf.clearKeyOnSave=YES;
            [weakSelf reloadRows];
        })];
    }
    return rows;
}

- (NSArray<CSSettingItem *> *)capabilityRows {
    BOOL bailian=[self.provider isEqual:@"bailian"];
    NSArray *providerTitles=@[@"通用兼容接口",@"阿里云百炼"];
    __weak typeof(self) weakSelf=self;
    CSSettingItem *provider=ModelRow(@"服务商",@"cloud",UIColor.systemBlueColor,providerTitles[bailian ? 1 : 0],^{
        [weakSelf chooseOption:@"服务商" titles:providerTitles completion:^(NSUInteger index) {
            weakSelf.provider=index==1 ? @"bailian" : @"openai-compatible";
            if (index==0) {
                weakSelf.searchMode=@"off";
                weakSelf.thinkingEnabled=NO;
            }
            [weakSelf reloadRows];
        }];
    });
    CSSettingItem *image=[CSSettingItem switchItemWithTitle:@"图片识别" iconName:@"photo" iconColor:UIColor.systemBlueColor switchValue:self.imageEnabled valueChangedBlock:^(BOOL on) {
        weakSelf.imageEnabled=on;
    }];
    if (!bailian) return @[provider,image];

    NSArray *modes=@[@"off",@"auto",@"always"];
    NSArray *modeTitles=@[@"关闭",@"按需联网",@"每次联网"];
    NSUInteger modeIndex=[modes indexOfObject:self.searchMode];
    CSSettingItem *search=ModelRow(@"联网模式",@"globe",UIColor.systemBlueColor,modeTitles[modeIndex==NSNotFound ? 0 : modeIndex],^{
        [weakSelf chooseOption:@"联网模式" titles:modeTitles completion:^(NSUInteger index) {
            weakSelf.searchMode=modes[index];
            [weakSelf reloadRows];
        }];
    });
    CSSettingItem *thinking=[CSSettingItem switchItemWithTitle:@"思考模式" iconName:@"brain" iconColor:UIColor.systemBlueColor switchValue:self.thinkingEnabled valueChangedBlock:^(BOOL on) {
        weakSelf.thinkingEnabled=on;
    }];
    return @[provider,image,search,thinking];
}

- (void)reloadRows {
    self.navigationItem.rightBarButtonItem.enabled=!self.saving && !self.testing;
    NSString *status=self.testing ? @"正在测试…" : (self.original ? ModelConnectionStatus(self.original) : nil);
    __weak typeof(self) weakSelf=self;
    CSSettingItem *test=ModelRow(self.testing ? @"取消测试" : @"保存并测试连接",@"network",UIColor.systemBlueColor,status,^{
        [weakSelf testConnection];
    });
    self.sections=@[
        [CSSettingSection sectionWithHeader:@"连接信息" items:[self connectionRows]],
        [CSSettingSection sectionWithHeader:@"模型能力" items:[self capabilityRows]],
        [CSSettingSection sectionWithHeader:@"" items:@[test]]
    ];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.sections[section].items.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.sections[section].header; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section==0 ? @"API Key 保存在此设备的钥匙串。" : nil;
}
- (BOOL)canUseSection:(NSInteger)section { return !self.saving && (!self.testing || section==2); }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSAIModelSettingsCell *cell=[tableView dequeueReusableCellWithIdentifier:CSAIModelSettingsCell.reuseIdentifier forIndexPath:indexPath];
    [cell configureWithItem:self.sections[indexPath.section].items[indexPath.row]];
    cell.userInteractionEnabled=[self canUseSection:indexPath.section];
    cell.contentView.alpha=cell.userInteractionEnabled ? 1 : 0.5;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self canUseSection:indexPath.section]) [self.sections[indexPath.section].items[indexPath.row] performAction];
}

- (void)reloadSavedModel {
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;
    if (![manager isCurrentAccount:self.account epoch:self.epoch]) return;
    for (NSDictionary *model in CSAIModelProfiles(manager.store.configuration)) {
        if ([model[@"id"] isEqual:self.identifier]) {
            self.original=model;
            break;
        }
    }
}

- (void)startTest {
    if (!self.original) return;
    self.testing=YES;
    [self reloadRows];
    __weak typeof(self) weakSelf=self;
    id<CSAICancellable> task=[CSAIReplyManager.sharedManager testModel:self.original account:self.account epoch:self.epoch completion:^(NSString *text, NSError *error) {
        typeof(self) self=weakSelf;
        self.testing=NO;
        self.testTask=nil;
        [self reloadSavedModel];
        [self reloadRows];
        if ([error.domain isEqual:NSURLErrorDomain] && error.code==NSURLErrorCancelled) return;
        if (self.navigationController.topViewController==self) {
            ModelSettingsAlert(self,error.localizedDescription ?: [NSString stringWithFormat:@"连接成功\n返回示例：%@",text ?: @""]);
        }
    }];
    if (self.testing) self.testTask=task;
}

- (void)saveAndTest:(BOOL)test {
    if (self.saving || self.testing) return;
    NSDictionary *model=@{@"id":self.identifier, @"name":self.name,
                          @"endpoint":self.endpoint, @"model":self.modelName,
                          @"provider":self.provider, @"imageEnabled":@(self.imageEnabled),
                          @"searchMode":self.searchMode, @"thinkingEnabled":@(self.thinkingEnabled)};
    NSString *key=self.pendingKey.length ? self.pendingKey : (self.clearKeyOnSave ? @"" : nil);
    self.saving=YES;
    [self reloadRows];
    __weak typeof(self) weakSelf=self;
    [CSAIReplyManager.sharedManager saveModel:model original:self.original key:key account:self.account epoch:self.epoch completion:^(BOOL success, NSError *error) {
        typeof(self) self=weakSelf;
        if (!self) return;
        self.saving=NO;
        [self reloadRows];
        if (self.navigationController.topViewController!=self) return;
        if (!success) {
            ModelSettingsAlert(self,error.localizedDescription ?: @"保存失败，请重试。");
            return;
        }
        self.pendingKey=nil;
        self.clearKeyOnSave=NO;
        if (test) {
            [self reloadSavedModel];
            self.title=@"编辑模型";
            [self startTest];
        } else {
            [self.navigationController popViewControllerAnimated:YES];
        }
    }];
}
- (void)save { [self saveAndTest:NO]; }
- (void)testConnection {
    if (self.testing) [self.testTask cancel];
    else [self saveAndTest:YES];
}
@end

@interface CSAIModelSettingsViewController ()
@property(nonatomic,copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,copy) NSArray<NSDictionary *> *models;
@property(nonatomic) BOOL removing;
@end

@implementation CSAIModelSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"模型连接配置";
    ModelConfigureTable(self.tableView);
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;
    [manager refresh];
    self.account=manager.store.account ?: @"";
    self.epoch=manager.epoch;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(configurationChanged:) name:CSAIReplyDidChange object:manager];
    [self reloadModels];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)configurationChanged:(NSNotification *)notification { [self reloadModels]; }
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadModels];
}
- (BOOL)isCurrent {
    return [CSAIReplyManager.sharedManager isCurrentAccount:self.account epoch:self.epoch];
}
- (void)reloadModels {
    self.models=[self isCurrent] ? CSAIModelProfiles(CSAIReplyManager.sharedManager.store.configuration) : @[];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.models.count ? 2 : 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section==0 ? 1 : self.models.count;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section==1 ? @"已配置的模型" : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (![self isCurrent]) return @"账号配置尚未就绪，请稍后重新打开本页。";
    if (section==0) return @"添加后可在人工智能和消息统计中选择。";
    return @"点击模型可编辑或测试，左滑可删除。";
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSAIModelSettingsCell *cell=[tableView dequeueReusableCellWithIdentifier:CSAIModelSettingsCell.reuseIdentifier forIndexPath:indexPath];
    NSDictionary *model=indexPath.section==1 ? self.models[indexPath.row] : nil;
    CSSettingItem *item=model ? [CSSettingItem actionItemWithTitle:CSAIModelTitle(model) iconName:@"cpu" iconColor:UIColor.systemIndigoColor]
                              : [CSSettingItem actionItemWithTitle:@"添加模型" iconName:@"plus.circle" iconColor:UIColor.systemBlueColor];
    if (model) {
        NSString *status=ModelConnectionStatus(model);
        NSString *modelID=model[@"model"];
        item.detail=modelID.length && ![modelID isEqual:item.title] ? [NSString stringWithFormat:@"%@ · %@",status,modelID] : status;
    }
    [cell configureWithItem:item];
    cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    cell.userInteractionEnabled=[self isCurrent] && !self.removing;
    cell.contentView.alpha=cell.userInteractionEnabled ? 1 : 0.5;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (![self isCurrent] || self.removing) return;
    NSDictionary *model=indexPath.section==1 ? self.models[indexPath.row] : nil;
    CSAIModelEditor *editor=[[CSAIModelEditor alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.account=self.account;
    editor.epoch=self.epoch;
    editor.identifier=model[@"id"] ?: NSUUID.UUID.UUIDString;
    editor.original=model;
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)confirmRemoval:(NSDictionary *)model {
    if (![self isCurrent] || self.removing) return;
    NSString *title=[NSString stringWithFormat:@"删除“%@”？",CSAIModelTitle(model)];
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:title message:@"将从当前账号移除此连接配置。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf=self;
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        typeof(self) self=weakSelf;
        if (!self) return;
        self.removing=YES;
        [self reloadModels];
        [CSAIReplyManager.sharedManager removeModel:model account:self.account epoch:self.epoch completion:^(BOOL success, NSError *error) {
            typeof(self) self=weakSelf;
            self.removing=NO;
            [self reloadModels];
            if (!success) ModelSettingsAlert(self,error.localizedDescription ?: @"删除失败，请重试。");
        }];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (![self isCurrent] || self.removing || indexPath.section!=1 || indexPath.row>=(NSInteger)self.models.count) return nil;
    NSDictionary *model=self.models[indexPath.row];
    __weak typeof(self) weakSelf=self;
    UIContextualAction *remove=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除" handler:^(UIContextualAction *action, UIView *view, void (^completion)(BOOL)) {
        completion(YES);
        [weakSelf confirmRemoval:model];
    }];
    UISwipeActionsConfiguration *actions=[UISwipeActionsConfiguration configurationWithActions:@[remove]];
    actions.performsFirstActionWithFullSwipe=NO;
    return actions;
}
@end
