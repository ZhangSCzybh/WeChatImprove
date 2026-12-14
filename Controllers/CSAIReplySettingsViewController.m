#import "CSAIReplySettingsViewController.h"
#import "CSAIReplyManager.h"
#import "CSSettingTableViewCell.h"
#import "CSNativeSettingsHost.h"
#import "CSCloseFriendBridge.h"
#import "CSCloseFriendAutomationProjection.h"
#import "CSSettingsNavigation.h"
#import "CSSettingsPresentation.h"

static void CSAIConfigureEditorLayout(UIViewController *page){
    page.edgesForExtendedLayout=UIRectEdgeNone;
    page.extendedLayoutIncludesOpaqueBars=NO;
    // Keep the legacy controller policy aligned with each scroll view's modern inset policy.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    page.automaticallyAdjustsScrollViewInsets=NO;
#pragma clang diagnostic pop
    page.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeNever;
    CSSettingsPrepareGlassNavigation(page);
}
static void AIAlert(UIViewController *page,NSString *message){
    if(page.presentedViewController)return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"AI 自动回复" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];[page presentViewController:alert animated:YES completion:nil];
}
static void AIPopIfVisible(UIViewController *page){
    if(page.navigationController.topViewController==page)[page.navigationController popViewControllerAnimated:YES];
}
void CSAIPresentModelPicker(UIViewController *controller, NSDictionary *configuration,
    NSString *selection, void (^choose)(NSString *identifier)) {
    if (!CSSettingsCanPresentFrom(controller)) return;

    UIAlertController *picker = [UIAlertController alertControllerWithTitle:@"选择模型"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    NSString *selectedID = CSAIModelForSelection(configuration, selection)[@"id"];
    __weak UIAlertController *weakPicker = picker;
    __weak UIViewController *weakController = controller;
    for (NSDictionary *model in CSAIModelProfiles(configuration)) {
        if (!CSAIModelHasConnection(model)) continue;
        NSString *identifier = model[@"id"];
        NSString *title = CSAIModelTitle(model);
        if ([identifier isEqualToString:selectedID]) title = [title stringByAppendingString:@"（当前）"];
        [picker addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            CSSettingsAfterDismissingSheet(weakPicker, ^{
                if (CSSettingsCanPresentFrom(weakController)) choose(identifier);
            });
        }]];
    }
    if (picker.actions.count) {
        [picker addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    } else {
        picker.message = @"请先在「设置 → 其他设置 → 模型连接配置」添加可用模型。";
        [picker addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    }
    [controller presentViewController:picker animated:YES completion:nil];
}
static CSSettingItem *AIRow(NSString *title,NSString *icon,NSString *detail,void(^action)(void)){
    CSSettingItem *item=[CSSettingItem itemWithTitle:title iconName:icon iconColor:UIColor.systemBlueColor detail:detail];item.actionBlock=action;return item;
}
@interface CSAISettingsCell : CSSettingTableViewCell
@end
@implementation CSAISettingsCell
+ (NSString *)reuseIdentifier{return @"CSAISettingsCell";}
- (void)configureWithItem:(CSSettingItem *)item{
    [super configureWithItem:item];self.textLabel.numberOfLines=1;self.detailTextLabel.numberOfLines=1;
    self.textLabel.lineBreakMode=NSLineBreakByTruncatingTail;self.detailTextLabel.lineBreakMode=NSLineBreakByTruncatingTail;
    if(item.actionBlock)self.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    else if(item.itemType!=CSSettingItemTypeSwitch)self.selectionStyle=UITableViewCellSelectionStyleNone;
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat left=54,available=MAX(0,CGRectGetWidth(self.contentView.bounds)-left-15);
    CGFloat detailWidth=self.detailTextLabel.text.length?MIN(available*0.52,[self.detailTextLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX,CGFLOAT_MAX)].width):0;
    CGFloat trailing=detailWidth?detailWidth+8:0;
    for(UIView *view in self.contentView.subviews)if([view isKindOfClass:UISwitch.class])trailing=CGRectGetWidth(view.bounds)+8;
    CGRect title=self.textLabel.frame;title.origin.x=left;title.size.width=MAX(0,available-trailing);self.textLabel.frame=title;
    CGRect detail=self.detailTextLabel.frame;detail.origin.x=left+available-detailWidth;detail.size.width=detailWidth;self.detailTextLabel.frame=detail;
}
@end
static void AIConfigureTable(UITableView *table){table.backgroundColor=UIColor.systemGroupedBackgroundColor;table.separatorInset=UIEdgeInsetsMake(0,54,0,0);[CSAISettingsCell registerToTableView:table];}

@interface CSAISettingsPage ()
@property(nonatomic,copy) NSString *account;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic) BOOL saving;
@property(nonatomic,copy) NSArray<CSSettingSection *> *sections;
@property(nonatomic,copy) NSArray<NSString *> *footers;
- (BOOL)current;
- (void)reload;
- (void)save:(NSDictionary *)configuration;
- (void)save:(NSDictionary *)configuration completion:(void(^)(BOOL))completion;
@end
@implementation CSAISettingsPage
- (void)viewDidLoad{
    [super viewDidLoad];AIConfigureTable(self.tableView);
    if(!self.account){[CSAIReplyManager.sharedManager refresh];self.account=CSAIReplyManager.sharedManager.store.account?:@"";self.epoch=CSAIReplyManager.sharedManager.epoch;}
    for(NSString *name in @[CSAIReplyDidChange,CSCloseFriendPolicyDidChangeNotification,@"CSBackupAccountChanged"])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    [self reload];
}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self reload];}
- (void)changed:(NSNotification *)note{(void)note;[self reload];}
- (BOOL)current{return !self.saving && [CSAIReplyManager.sharedManager isCurrentAccount:self.account epoch:self.epoch];}
- (void)reload{[self.tableView reloadData];}
- (void)save:(NSDictionary *)configuration {[self save:configuration completion:nil];}
- (void)save:(NSDictionary *)configuration completion:(void(^)(BOOL))completion {
    if(self.saving)return;self.saving=YES;[self reload];
    [CSAIReplyManager.sharedManager saveConfiguration:configuration account:self.account epoch:self.epoch completion:^(BOOL success,NSError *error){
        self.saving=NO;[self reload];if(!success)AIAlert(self,error.localizedDescription);if(completion)completion(success);
    }];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{(void)tableView;return self.sections.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{(void)tableView;return self.sections[section].items.count;}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{(void)tableView;return self.sections[section].header;}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section{(void)tableView;return section<(NSInteger)self.footers.count?self.footers[section]:nil;}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path{
    CSAISettingsCell *cell=[tableView dequeueReusableCellWithIdentifier:CSAISettingsCell.reuseIdentifier forIndexPath:path];[cell configureWithItem:self.sections[path.section].items[path.row]];
    cell.userInteractionEnabled=[self current];cell.contentView.alpha=cell.userInteractionEnabled?1:0.5;return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path{[tableView deselectRowAtIndexPath:path animated:YES];if(![self current]){AIAlert(self,@"账号已改变，请重新打开 AI 设置。");return;}CSSettingItem *item=self.sections[path.section].items[path.row];if(item.actionBlock)item.actionBlock();}
@end

@interface CSAIOptionsPage : CSAISettingsPage
@property NSArray<NSDictionary *> *options;
@property NSString *selected;
@property NSString *optionsHeader;
@property(copy) void(^choose)(NSString *);
@end
@implementation CSAIOptionsPage
- (void)reload{
    NSMutableArray *rows=[NSMutableArray array];__weak typeof(self) weakSelf=self;
    for(NSDictionary *option in self.options)[rows addObject:AIRow(option[@"title"],@"text.bubble",[option[@"id"] isEqual:self.selected]?@"已选择":nil,^{if([weakSelf current] && weakSelf.choose)weakSelf.choose(option[@"id"]);})];
    self.sections=@[[CSSettingSection sectionWithHeader:self.optionsHeader?:@"选择预设" items:rows]];[super reload];
}
@end
void CSAIPresentPresetPicker(UIViewController *controller,NSString *conversation,NSString *account,NSUInteger epoch){
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;
    if(![manager isCurrentAccount:account epoch:epoch])return;
    NSDictionary *config=manager.store.configuration;CSAIOptionsPage *picker=[[CSAIOptionsPage alloc]initWithStyle:UITableViewStyleInsetGrouped];
    picker.title=@"回复预设";picker.account=account;picker.epoch=epoch;
    NSMutableArray *options=[NSMutableArray array];if(conversation)[options addObject:@{@"id":@"",@"title":[@"跟随全局默认 · " stringByAppendingString:[manager presetNameForConversation:nil]]}];
    for(NSDictionary *preset in config[@"presets"])[options addObject:@{@"id":preset[@"id"],@"title":preset[@"name"]}];
    picker.options=options;picker.selected=conversation?config[@"conversations"][conversation][@"presetID"]?:@"":config[@"defaultPreset"];
    __weak CSAIOptionsPage *weakPicker=picker;
    picker.choose=^(NSString *identifier){
        CSAIOptionsPage *page=weakPicker;if(!page || page.saving)return;page.saving=YES;[page reload];
        CSAIReplyStoreCompletion finish=^(BOOL success,NSError *error){page.saving=NO;[page reload];if(success)AIPopIfVisible(page);else AIAlert(page,error.localizedDescription);};
        if(conversation){BOOL enabled=[manager.store.configuration[@"conversations"][conversation][@"enabled"] boolValue];[manager setConversation:conversation enabled:enabled presetID:identifier account:account epoch:epoch completion:finish];}
        else{NSMutableDictionary *updated=[manager.store.configuration mutableCopy];updated[@"defaultPreset"]=identifier;[manager saveConfiguration:updated account:account epoch:epoch completion:finish];}
    };
    [controller.navigationController pushViewController:picker animated:YES];
}

@interface CSAIPresetEditor : UIViewController
@property NSString *account;
@property NSUInteger epoch;
@property NSDictionary *preset;
@property NSDictionary *original;
@property BOOL saving;
@property UITextField *nameField;
@property UITextView *promptView;
@end
@implementation CSAIPresetEditor
- (instancetype)init{if((self=[super init]))CSAIConfigureEditorLayout(self);return self;}
- (instancetype)initWithCoder:(NSCoder *)coder{if((self=[super initWithCoder:coder]))CSAIConfigureEditorLayout(self);return self;}
- (BOOL)hidesBottomBarWhenPushed { return YES; }
- (void)viewDidLoad{
    CSAIConfigureEditorLayout(self);[super viewDidLoad];self.title=self.original?@"编辑预设":@"新增预设";self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"保存" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    UITextField *name=[UITextField new];self.nameField=name;name.borderStyle=UITextBorderStyleRoundedRect;name.placeholder=@"预设名称";name.text=self.preset[@"name"];name.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];name.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:name];
    UILabel *label=[UILabel new];label.text=@"角色与回复规则";label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];label.textColor=UIColor.secondaryLabelColor;label.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:label];
    UITextView *prompt=[UITextView new];prompt.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;prompt.automaticallyAdjustsScrollIndicatorInsets=NO;self.promptView=prompt;prompt.text=self.preset[@"prompt"];prompt.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];prompt.adjustsFontForContentSizeCategory=YES;prompt.textColor=UIColor.labelColor;prompt.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;prompt.layer.cornerRadius=10;prompt.textContainerInset=UIEdgeInsetsMake(12,12,12,12);prompt.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:prompt];
    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    NSLayoutYAxisAnchor *topAnchor = CSSettingsUsesGlassNavigation() ? safeArea.topAnchor : self.view.topAnchor;
    [NSLayoutConstraint activateConstraints:@[
        [name.topAnchor constraintEqualToAnchor:topAnchor constant:20],
        [name.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor constant:16],
        [name.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor constant:-16],
        [name.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        [label.topAnchor constraintEqualToAnchor:name.bottomAnchor constant:16],
        [label.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [prompt.topAnchor constraintEqualToAnchor:label.bottomAnchor constant:8],
        [prompt.leadingAnchor constraintEqualToAnchor:name.leadingAnchor],
        [prompt.trailingAnchor constraintEqualToAnchor:name.trailingAnchor],
        [prompt.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-16],
    ]];
}
- (void)save{
    if(self.saving)return;
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;if(![manager isCurrentAccount:self.account epoch:self.epoch]){AIAlert(self,@"账号已改变，请重新打开预设。");return;}
    NSString *name=[self.nameField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet],*prompt=[self.promptView.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSMutableDictionary *configuration=[manager.store.configuration mutableCopy];NSMutableArray *presets=[configuration[@"presets"] mutableCopy];NSUInteger index=[presets indexOfObjectPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){(void)i;(void)stop;return [item[@"id"] isEqual:self.preset[@"id"]];}];
    if(self.original && (index==NSNotFound || ![presets[index] isEqual:self.original])){AIAlert(self,@"此预设已被修改，请重新打开后编辑。");return;}
    NSDictionary *updated=@{@"id":self.preset[@"id"],@"name":name?:@"",@"prompt":prompt?:@""};if(index==NSNotFound)[presets addObject:updated];else presets[index]=updated;configuration[@"presets"]=presets;self.saving=YES;self.navigationItem.rightBarButtonItem.enabled=NO;
    [manager saveConfiguration:configuration account:self.account epoch:self.epoch completion:^(BOOL success,NSError *error){self.saving=NO;self.navigationItem.rightBarButtonItem.enabled=YES;if(success)AIPopIfVisible(self);else AIAlert(self,error.localizedDescription);}];
}
@end

@interface CSAIPresetsPage : CSAISettingsPage
@end
@implementation CSAIPresetsPage
- (void)viewDidLoad{[super viewDidLoad];self.title=@"管理预设";self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:@"添加" style:UIBarButtonItemStylePlain target:self action:@selector(add)];}
- (void)open:(NSDictionary *)preset original:(NSDictionary *)original{
    CSAIPresetEditor *editor=[CSAIPresetEditor new];editor.account=self.account;editor.epoch=self.epoch;editor.preset=preset;editor.original=original;[self.navigationController pushViewController:editor animated:YES];
}
- (void)add{if(![self current])return;[self open:@{@"id":NSUUID.UUID.UUIDString,@"name":@"",@"prompt":@""} original:nil];}
- (void)reload{
    NSMutableArray *rows=[NSMutableArray array];__weak typeof(self) weakSelf=self;
    for(NSDictionary *preset in CSAIReplyManager.sharedManager.store.configuration[@"presets"])[rows addObject:AIRow(preset[@"name"],@"text.bubble",nil,^{[weakSelf open:preset original:preset];})];
    self.sections=@[[CSSettingSection sectionWithHeader:@"回复预设" items:rows]];self.footers=@[@"点击编辑，左滑复制或删除；会话未单独选择预设时使用全局默认。"];
    self.navigationItem.rightBarButtonItem.enabled=[self current];[super reload];
}
- (void)remove:(NSDictionary *)preset replacement:(NSString *)replacement completion:(void(^)(BOOL))completion{
    if(![self current])return;NSMutableDictionary *config=[CSAIReplyManager.sharedManager.store.configuration mutableCopy];NSMutableArray *presets=[config[@"presets"] mutableCopy];
    NSIndexSet *indexes=[presets indexesOfObjectsPassingTest:^BOOL(NSDictionary *item,NSUInteger i,BOOL *stop){(void)i;(void)stop;return [item[@"id"] isEqual:preset[@"id"]];}];[presets removeObjectsAtIndexes:indexes];config[@"presets"]=presets;
    if([config[@"defaultPreset"] isEqual:preset[@"id"]])config[@"defaultPreset"]=replacement;
    NSMutableDictionary *conversations=[config[@"conversations"] mutableCopy];for(NSString *conversation in conversations.allKeys){NSMutableDictionary *item=[conversations[conversation] mutableCopy];if([item[@"presetID"] isEqual:preset[@"id"]]){item[@"presetID"]=replacement;conversations[conversation]=item;}}config[@"conversations"]=conversations;[self save:config completion:completion];
}
- (void)deletePreset:(NSDictionary *)preset{
    NSDictionary *config=CSAIReplyManager.sharedManager.store.configuration;NSArray *presets=config[@"presets"];
    if(presets.count<=1){AIAlert(self,@"至少保留一个回复预设。");return;}
    NSUInteger affected=0;for(NSDictionary *conversation in [config[@"conversations"] allValues])if([conversation[@"presetID"] isEqual:preset[@"id"]] || (![conversation[@"presetID"] length] && [config[@"defaultPreset"] isEqual:preset[@"id"]]))affected++;
    CSAIOptionsPage *picker=[[CSAIOptionsPage alloc]initWithStyle:UITableViewStyleInsetGrouped];picker.account=self.account;picker.epoch=self.epoch;picker.title=@"选择替代预设";
    picker.footers=@[[NSString stringWithFormat:@"删除“%@”后，%lu 个会话改用所选预设。",preset[@"name"],(unsigned long)affected]];
    NSMutableArray *options=[NSMutableArray array];for(NSDictionary *item in presets)if(![item[@"id"] isEqual:preset[@"id"]])[options addObject:@{@"id":item[@"id"],@"title":item[@"name"]}];picker.options=options;
    __weak typeof(self) weakSelf=self;__weak CSAIOptionsPage *weakPicker=picker;
    picker.choose=^(NSString *replacement){if(weakPicker.saving)return;weakPicker.saving=YES;[weakPicker reload];[weakSelf remove:preset replacement:replacement completion:^(BOOL success){weakPicker.saving=NO;[weakPicker reload];if(success)AIPopIfVisible(weakPicker);}];};[self.navigationController pushViewController:picker animated:YES];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path{
    (void)tableView;if(![self current])return nil;NSArray *presets=CSAIReplyManager.sharedManager.store.configuration[@"presets"];if(path.row>=(NSInteger)presets.count)return nil;NSDictionary *preset=presets[path.row];__weak typeof(self) weakSelf=self;
    UIContextualAction *copy=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"复制" handler:^(UIContextualAction *action,UIView *view,void(^completion)(BOOL)){(void)action;(void)view;NSMutableDictionary *item=[preset mutableCopy];item[@"id"]=NSUUID.UUID.UUIDString;item[@"name"]=[preset[@"name"] stringByAppendingString:@" 副本"];[weakSelf open:item original:nil];completion(YES);}];
    UIContextualAction *remove=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除" handler:^(UIContextualAction *action,UIView *view,void(^completion)(BOOL)){(void)action;(void)view;[weakSelf deletePreset:preset];completion(YES);}];
    UISwipeActionsConfiguration *actions=[UISwipeActionsConfiguration configurationWithActions:@[remove,copy]];actions.performsFirstActionWithFullSwipe=NO;return actions;
}
@end

@interface CSAIConversationPage : CSAISettingsPage
@property NSString *conversation;
@end
@implementation CSAIConversationPage
- (void)reload{
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;self.title=[manager displayNameForConversation:self.conversation];NSDictionary *item=manager.store.configuration[@"conversations"][self.conversation];__weak typeof(self) weakSelf=self;
    CSSettingItem *toggle=[CSSettingItem switchItemWithTitle:@"启用 AI 回复" iconName:@"sparkles" iconColor:UIColor.systemGreenColor switchValue:[item[@"enabled"] boolValue] valueChangedBlock:^(BOOL on){typeof(self) self=weakSelf;if(!self || self.saving)return;self.saving=YES;[self reload];[manager setConversation:self.conversation enabled:on presetID:item[@"presetID"]?:@"" account:self.account epoch:self.epoch completion:^(BOOL success,NSError *error){self.saving=NO;if(!success)AIAlert(self,error.localizedDescription);[self reload];}];}];
    NSMutableArray *items=[NSMutableArray arrayWithObject:toggle];
    if([self.conversation hasSuffix:@"@chatroom"]){
        [items addObject:[CSSettingItem switchItemWithTitle:@"免 @ 回复" iconName:@"at" iconColor:UIColor.systemGreenColor switchValue:[item[@"allowUnmentioned"] boolValue] valueChangedBlock:^(BOOL on){typeof(self) self=weakSelf;if(!self || self.saving)return;self.saving=YES;[self reload];[manager setConversation:self.conversation allowUnmentioned:on account:self.account epoch:self.epoch completion:^(BOOL success,NSError *error){self.saving=NO;if(!success)AIAlert(self,error.localizedDescription);[self reload];}];}]];
    }
    [items addObject:AIRow(@"回复预设",@"text.bubble",[manager presetNameForConversation:self.conversation],^{CSAIPresentPresetPicker(weakSelf,weakSelf.conversation,weakSelf.account,weakSelf.epoch);})];
    self.sections=@[[CSSettingSection sectionWithHeader:@"AI 回复" items:items]];self.footers=@[[manager statusForConversation:self.conversation]];[super reload];
}
@end
@interface CSAIConversationsPage : CSAISettingsPage
@end
@implementation CSAIConversationsPage
- (void)reload{
    self.title=@"已开启的会话";CSAIReplyManager *manager=CSAIReplyManager.sharedManager;NSMutableArray *rows=[NSMutableArray array];__weak typeof(self) weakSelf=self;
    NSDictionary *conversations=manager.store.configuration[@"conversations"];
    NSArray *visible=[self current]?CSCloseFriendVisibleAIConversations(conversations,self.account,CSCloseFriendCurrentSnapshot()):@[];
    for(NSString *identifier in visible){
        [rows addObject:AIRow([manager displayNameForConversation:identifier],@"bubble.left.and.bubble.right",[manager presetNameForConversation:identifier],^{
            if(![weakSelf current] || ![CSCloseFriendVisibleAIConversations(manager.store.configuration[@"conversations"],weakSelf.account,CSCloseFriendCurrentSnapshot()) containsObject:identifier])return;
            CSAIConversationPage *page=[[CSAIConversationPage alloc]initWithStyle:UITableViewStyleInsetGrouped];page.account=weakSelf.account;page.epoch=weakSelf.epoch;page.conversation=identifier;[weakSelf.navigationController pushViewController:page animated:YES];
        })];
    }
    if(!rows.count)[rows addObject:AIRow(@"暂无可显示的会话",@"bubble.left",nil,nil)];
    self.sections=@[[CSSettingSection sectionWithHeader:@"会话" items:rows]];self.footers=@[@"进入聊天右上角“…”开启该会话的 AI 回复。"];
    [super reload];
}
@end
@interface CSAIHistoryPage : CSAISettingsPage
@end
@implementation CSAIHistoryPage
- (void)reload{
    self.title=@"回复记录";CSAIReplyManager *manager=CSAIReplyManager.sharedManager;NSMutableArray *rows=[NSMutableArray array];NSDateFormatter *formatter=[NSDateFormatter new];formatter.dateFormat=@"MM-dd HH:mm:ss";__weak typeof(self) weakSelf=self;
    NSDictionary *titles=@{@"submitted":@"已提交微信",@"unknown":@"发送结果未确认",@"failed":@"处理失败",@"cancelled":@"已取消",@"expired":@"已过期",@"skipped":@"已跳过"};
    for(NSDictionary *record in [manager.store.history reverseObjectEnumerator]){
        NSString *name=[manager displayNameForConversation:record[@"conversation"]],*result=titles[record[@"result"]]?:record[@"result"];
        NSString *presetName=@"已删除的预设";for(NSDictionary *preset in manager.store.configuration[@"presets"])if([preset[@"id"] isEqual:record[@"preset"]]){presetName=preset[@"name"];break;}
        NSString *detail=[NSString stringWithFormat:@"%@\n%@\n预设：%@\n%@\n%@",name,[formatter stringFromDate:record[@"date"]],presetName,result,record[@"detail"]];
        [rows addObject:AIRow(name,@"clock",result,^{AIAlert(weakSelf,detail);})];
    }
    if(!rows.count)[rows addObject:AIRow(@"暂无回复记录",@"clock",nil,nil)];self.sections=@[[CSSettingSection sectionWithHeader:@"最近 200 条" items:rows]];self.footers=@[@"点击查看回复结果；“已提交微信”不代表已送达，结果未确认时不自动重发。"];
    [super reload];
}
@end

@implementation CSAIReplySettingsViewController
- (void)viewDidLoad{[super viewDidLoad];self.title=@"AI 自动回复";}
- (void)chooseModel {
    if (![self current]) return;
    CSAIReplyManager *manager = CSAIReplyManager.sharedManager;
    NSDictionary *configuration = manager.store.configuration;
    NSString *selectedID = CSAISelectedModel(configuration)[@"id"];
    __weak typeof(self) weakSelf = self;
    CSAIPresentModelPicker(self, configuration, selectedID, ^(NSString *identifier) {
        typeof(self) self = weakSelf;
        if (![self current]) return;
        NSDictionary *latest = manager.store.configuration;
        if (!CSAIModelHasConnection(CSAIModelForSelection(latest, identifier))) {
            AIAlert(self, @"模型已变化，请重新选择。");
            return;
        }
        if ([identifier isEqualToString:CSAISelectedModel(latest)[@"id"]]) return;
        [self save:CSAIConfigurationWithModels(latest, CSAIModelProfiles(latest), identifier)];
    });
}
- (void)openPage:(Class)cls{
    CSAISettingsPage *page=[(CSAISettingsPage *)[cls alloc]initWithStyle:UITableViewStyleInsetGrouped];page.account=self.account;page.epoch=self.epoch;[self.navigationController pushViewController:page animated:YES];
}
- (void)reload{
    CSAIReplyManager *manager=CSAIReplyManager.sharedManager;NSDictionary *config=manager.store.configuration?:CSAIReplyDefaultConfiguration();__weak typeof(self) weakSelf=self;
    CSSettingItem *toggle=[CSSettingItem switchItemWithTitle:@"启用 AI 自动回复" iconName:@"sparkles" iconColor:UIColor.systemGreenColor switchValue:[config[@"enabled"] boolValue] valueChangedBlock:^(BOOL on){NSMutableDictionary *next=[manager.store.configuration mutableCopy];next[@"enabled"]=@(on);[weakSelf save:next];}];
    CSSettingItem *fallback=[CSSettingItem switchItemWithTitle:@"后台兜底补拉" iconName:@"arrow.clockwise" iconColor:UIColor.systemBlueColor switchValue:!config[@"backgroundFallback"] || [config[@"backgroundFallback"] boolValue] valueChangedBlock:^(BOOL on){NSMutableDictionary *next=[manager.store.configuration mutableCopy];next[@"backgroundFallback"]=@(on);[weakSelf save:next];}];
    NSUInteger count=[self current]?CSCloseFriendVisibleAIConversations(config[@"conversations"],self.account,CSCloseFriendCurrentSnapshot()).count:0;
    NSDictionary *selected = CSAISelectedModel(config);
    NSString *modelTitle = selected ? CSAIModelTitle(selected) : @"请选择";
    if (selected && !CSAIModelHasConnection(selected)) modelTitle = [modelTitle stringByAppendingString:@" · 缺少连接配置"];
    self.sections=@[
        [CSSettingSection sectionWithHeader:@"功能" items:@[toggle,fallback,AIRow(@"当前状态",@"info.circle",[self current]?[manager statusForConversation:nil]:@"账号已改变或尚未就绪",nil)]],
        [CSSettingSection sectionWithHeader:@"模型" items:@[AIRow(@"选择模型",@"cpu",modelTitle,^{[weakSelf chooseModel];})]],
        [CSSettingSection sectionWithHeader:@"回复预设" items:@[AIRow(@"默认预设",@"text.bubble",[manager presetNameForConversation:nil],^{CSAIPresentPresetPicker(weakSelf,nil,weakSelf.account,weakSelf.epoch);}),AIRow(@"管理预设",@"square.stack",[NSString stringWithFormat:@"%lu 个",(unsigned long)[config[@"presets"] count]],^{[weakSelf openPage:CSAIPresetsPage.class];})]],
        [CSSettingSection sectionWithHeader:@"回复管理" items:@[AIRow(@"已开启的会话",@"bubble.left.and.bubble.right",[NSString stringWithFormat:@"%lu 个",(unsigned long)count],^{[weakSelf openPage:CSAIConversationsPage.class];}),AIRow(@"回复记录",@"clock",nil,^{[weakSelf openPage:CSAIHistoryPage.class];})]]
    ];
    self.footers=@[@"开启总开关后，在聊天详情中开启会话 AI。后台兜底补拉可改善后台收消息，关闭更省电；重新开启不补历史消息。",@"在「设置 → 其他设置」管理模型连接。",@"预设用于设置角色和回复规则，可按会话单独选择。符合规则的消息、上下文及可选图片会发送至所配服务，并自动回复。",@"群聊默认被单独 @ 时回复，发图后需同一人在 30 秒内 @ 提问；开启“免 @ 回复”可直接发图。微信挂起或退出时无法保证回复。"];
    [super reload];
}
@end
