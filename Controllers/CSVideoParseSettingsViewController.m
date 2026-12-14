#import "CSVideoParseSettingsViewController.h"
#import "CSSettingTableViewCell.h"
#import "CSSettingsPresentation.h"
#import "CSVideoParseCore.h"

static NSString *CSVideoQualityLabel(NSString *quality) {
    return [quality isEqual:@"1080"] ? @"1080P" : @"原画";
}

static CSSettingItem *CSVideoSettingRow(NSString *title, NSString *icon, UIColor *color,
                                       NSString *detail, dispatch_block_t action) {
    CSSettingItem *item = [CSSettingItem itemWithTitle:title iconName:icon iconColor:color detail:detail];
    item.actionBlock = action;
    return item;
}

@interface CSVideoParseSettingsCell : CSSettingTableViewCell
@end

@implementation CSVideoParseSettingsCell
+ (NSString *)reuseIdentifier { return @"CSVideoParseSettingsCell"; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat right = MAX(54, CGRectGetWidth(self.contentView.bounds) - 15);
    CGFloat available = right - 54;
    CGFloat detailWidth = self.detailTextLabel.text.length
        ? MIN(available * 0.55, self.detailTextLabel.intrinsicContentSize.width) : 0;
    CGRect detailFrame = self.detailTextLabel.frame;
    detailFrame.origin.x = right - detailWidth;
    detailFrame.size.width = detailWidth;
    self.detailTextLabel.frame = detailFrame;
    if (self.settingSwitch) right = MIN(right, CGRectGetMinX(self.settingSwitch.frame) - 8);
    else if (detailWidth > 0) right -= detailWidth + 8;
    CGRect titleFrame = self.textLabel.frame;
    titleFrame.size.width = MAX(0, right - 54);
    self.textLabel.frame = titleFrame;
}
@end

@interface CSVideoParseSettingsViewController ()
@property(nonatomic, copy) NSArray<CSSettingSection *> *sections;
@end

@implementation CSVideoParseSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"视频解析";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    self.tableView.rowHeight = 52;
    [CSVideoParseSettingsCell registerToTableView:self.tableView];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadRows];
}

- (void)showError:(NSString *)message {
    if (!CSSettingsCanPresentFrom(self)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"视频解析"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)saveSettings:(NSDictionary *)settings {
    NSError *error = nil;
    BOOL saved = CSVideoParseSaveSettings(settings, &error);
    [self reloadRows];
    if (!saved) [self showError:error.localizedDescription ?: @"设置未能保存，请重试。"];
}

- (void)updateValue:(id)value forKey:(NSString *)key {
    NSMutableDictionary *settings = [CSVideoParseSettings() mutableCopy];
    settings[key] = value;
    [self saveSettings:settings];
}

- (void)reloadRows {
    NSDictionary *settings = CSVideoParseSettings();
    NSString *activeID = settings[@"activeID"];
    __weak typeof(self) weakSelf = self;
    CSSettingItem *automatic = [CSSettingItem switchItemWithTitle:@"发送自动解析视频"
        iconName:@"paperplane" iconColor:UIColor.systemBlueColor switchValue:[settings[@"automatic"] boolValue]
        valueChangedBlock:^(BOOL enabled) { [weakSelf updateValue:@(enabled) forKey:@"automatic"]; }];
    CSSettingItem *menu = [CSSettingItem switchItemWithTitle:@"长按链接解析视频"
        iconName:@"hand.tap" iconColor:UIColor.systemPurpleColor switchValue:[settings[@"menu"] boolValue]
        valueChangedBlock:^(BOOL enabled) { [weakSelf updateValue:@(enabled) forKey:@"menu"]; }];
    CSSettingItem *current = CSVideoSettingRow(@"当前接口", @"network", UIColor.systemBlueColor,
        CSVideoParseActiveProfile()[@"name"], ^{ [weakSelf chooseCurrentProfile]; });
    CSSettingItem *quality = CSVideoSettingRow(@"抖音画质", @"film", UIColor.systemIndigoColor,
        CSVideoQualityLabel(settings[@"defaultQuality"]), ^{ [weakSelf chooseQuality]; });
    NSMutableArray<CSSettingItem *> *profiles = [NSMutableArray array];
    for (NSDictionary *profile in settings[@"profiles"]) {
        NSString *detail = [profile[@"id"] isEqual:activeID] ? @"使用中" : nil;
        [profiles addObject:CSVideoSettingRow(profile[@"name"], @"link", UIColor.systemTealColor, detail, ^{
            [weakSelf showProfileEditor:profile];
        })];
    }
    [profiles addObject:CSVideoSettingRow(@"添加接口", @"plus.circle", UIColor.systemGreenColor, nil, ^{
        [weakSelf showProfileEditor:nil];
    })];
    self.sections = @[
        [CSSettingSection sectionWithHeader:@"解析入口" items:@[automatic, menu]],
        [CSSettingSection sectionWithHeader:@"解析接口" items:@[current, quality]],
        [CSSettingSection sectionWithHeader:@"自定义接口" items:profiles]
    ];
    [self.tableView reloadData];
}

- (void)presentOptions:(UIAlertController *)alert {
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = alert.popoverPresentationController;
    popover.sourceView = self.tableView;
    popover.sourceRect = CGRectMake(CGRectGetMidX(self.tableView.bounds), CGRectGetMidY(self.tableView.bounds), 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseCurrentProfile {
    if (!CSSettingsCanPresentFrom(self)) return;
    NSDictionary *settings = CSVideoParseSettings();
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"当前解析接口" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *profiles = [@[CSVideoParseDefaultProfile()] arrayByAddingObjectsFromArray:settings[@"profiles"]];
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *profile in profiles) {
        NSString *identifier = profile[@"id"];
        NSString *title = profile[@"name"];
        if ([identifier isEqual:settings[@"activeID"]]) title = [title stringByAppendingString:@"（当前）"];
        [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action) { [weakSelf updateValue:identifier forKey:@"activeID"]; }]];
    }
    [self presentOptions:alert];
}

- (void)chooseQuality {
    if (!CSSettingsCanPresentFrom(self)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"抖音画质" message:nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSString *quality in @[@"origin", @"1080"]) {
        [alert addAction:[UIAlertAction actionWithTitle:CSVideoQualityLabel(quality) style:UIAlertActionStyleDefault
            handler:^(__unused UIAlertAction *action) { [weakSelf updateValue:quality forKey:@"defaultQuality"]; }]];
    }
    [self presentOptions:alert];
}

- (void)showProfileEditor:(NSDictionary *)profile {
    if (!CSSettingsCanPresentFrom(self)) return;
    UIAlertController *editor = [UIAlertController alertControllerWithTitle:profile ? @"编辑解析接口" : @"添加解析接口"
        message:@"填写 HTTPS 地址和适用域名，用空格或逗号分隔多个域名。接口接收 url 参数，返回 JSON，媒体地址填入 data.url 或 data.images。"
        preferredStyle:UIAlertControllerStyleAlert];
    [editor addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = profile[@"name"];
        field.placeholder = @"接口名称";
        field.accessibilityLabel = @"接口名称";
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [editor addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = profile[@"endpoint"];
        field.placeholder = @"https://example.com/parse?url=";
        field.accessibilityLabel = @"HTTPS 接口地址";
        field.keyboardType = UIKeyboardTypeURL;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [editor addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [profile[@"domains"] componentsJoinedByString:@", "];
        field.placeholder = @"适用域名";
        field.accessibilityLabel = @"适用域名";
        field.keyboardType = UIKeyboardTypeASCIICapable;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [editor addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakEditor = editor;
    [editor addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        UIAlertController *activeEditor = weakEditor;
        NSArray<UITextField *> *fields = activeEditor.textFields;
        if (fields.count != 3) return;
        NSMutableCharacterSet *separators = [NSCharacterSet.whitespaceAndNewlineCharacterSet mutableCopy];
        [separators addCharactersInString:@",，、"];
        NSArray *domains = [[(fields[2].text ?: @"") componentsSeparatedByCharactersInSet:separators]
            filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
        NSString *identifier = profile[@"id"] ?: NSUUID.UUID.UUIDString;
        NSDictionary *updated = @{
            @"id": identifier,
            @"name": (fields[0].text ?: @""),
            @"endpoint": (fields[1].text ?: @""),
            @"domains": domains,
            @"quality": profile[@"quality"] ?: @"standard"
        };
        CSSettingsAfterDismissingSheet(activeEditor, ^{ [weakSelf saveProfile:updated editing:profile != nil]; });
    }]];
    if (profile) {
        [editor addAction:[UIAlertAction actionWithTitle:@"删除接口" style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *action) {
                CSSettingsAfterDismissingSheet(weakEditor, ^{ [weakSelf confirmDeletion:profile]; });
            }]];
    }
    [self presentViewController:editor animated:YES completion:nil];
}

- (void)saveProfile:(NSDictionary *)profile editing:(BOOL)editing {
    NSMutableDictionary *settings = [CSVideoParseSettings() mutableCopy];
    NSMutableArray *profiles = [settings[@"profiles"] mutableCopy];
    if (editing) {
        NSUInteger index = [[profiles valueForKey:@"id"] indexOfObject:profile[@"id"]];
        if (index == NSNotFound) {
            [self reloadRows];
            [self showError:@"此接口已删除。"];
            return;
        }
        profiles[index] = profile;
    } else {
        [profiles addObject:profile];
    }
    settings[@"profiles"] = profiles;
    [self saveSettings:settings];
}

- (void)confirmDeletion:(NSDictionary *)profile {
    if (!CSSettingsCanPresentFrom(self)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"删除解析接口"
        message:profile[@"name"] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive
        handler:^(__unused UIAlertAction *action) {
            CSSettingsAfterDismissingSheet(weakAlert, ^{ [weakSelf deleteProfile:profile[@"id"]]; });
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)deleteProfile:(NSString *)identifier {
    NSMutableDictionary *settings = [CSVideoParseSettings() mutableCopy];
    NSMutableArray *profiles = [settings[@"profiles"] mutableCopy];
    NSUInteger index = [[profiles valueForKey:@"id"] indexOfObject:identifier];
    if (index == NSNotFound) {
        [self reloadRows];
        return;
    }
    [profiles removeObjectAtIndex:index];
    settings[@"profiles"] = profiles;
    if ([settings[@"activeID"] isEqual:identifier]) settings[@"activeID"] = CSVideoParseDefaultProfile()[@"id"];
    [self saveSettings:settings];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].items.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section].header;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"发送前会询问是否解析。也可从消息的长按菜单发起解析。";
    if (section == 1) {
        if (CSVideoParseUsesBuiltinProfile(CSVideoParseActiveProfile()))
            return @"内置解析从抖音、小红书、快手、哔哩哔哩和微博的公开来源获取媒体。抖音分享页未提供媒体时会尝试兼容接口。";
        return @"解析时会把你选中的链接发送给当前接口。";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSVideoParseSettingsCell *cell = [tableView dequeueReusableCellWithIdentifier:CSVideoParseSettingsCell.reuseIdentifier forIndexPath:path];
    CSSettingItem *item = self.sections[path.section].items[path.row];
    [cell configureWithItem:item];
    cell.accessoryType = item.actionBlock ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle = item.actionBlock ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    [self.sections[path.section].items[path.row] performAction];
}

@end
