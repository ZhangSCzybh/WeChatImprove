#import "CSCalendarImageSettingsViewController.h"
#import "CSBackupBootstrap.h"
#import "CSBackupMutation.h"
#import "CSCalendarImagePreferences.h"
#import "CSWeatherAccess.h"
#import "CSCalendarImageStore.h"
#import "CSCalendarImageCropSource.h"
#import "CSCalendarImageCropViewController.h"
#import "CSGroupNativeBridge.h"
#import "CSCalendarImageView.h"
#import "CSCalendarMemoListViewController.h"
#import "CSCalendarMemoStore.h"
#import "CSSettingTableViewCell.h"
#import "CSSettingsPreviewCell.h"
#import "WESessionTabContainerView.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

// Reuse the actual header renderers, with fixed examples instead of conversation data.
@interface CSCalendarImagePreview : UIView
@property(nonatomic, strong) CSCalendarImageView *card;
@property(nonatomic, strong) WESessionTabContainerView *groups;
@property(nonatomic, strong) UITableViewCell *sample;
@property(nonatomic) BOOL above;
@end

@implementation CSCalendarImagePreview

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.systemGray6Color;
        self.userInteractionEnabled = NO;
        _card = [CSCalendarImageView new];
        _groups = [WESessionTabContainerView new];
        [_groups updateTabs:@[[WESessionTabItem tabWithType:WETabTypeAll],
                              [WESessionTabItem tabWithType:WETabTypeGroup],
                              [WESessionTabItem tabWithType:WETabTypePrivate],
                              [WESessionTabItem tabWithType:WETabTypeOfficial]]];
        _sample = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        _sample.backgroundColor = UIColor.systemBackgroundColor;
        _sample.imageView.image = [UIImage systemImageNamed:@"person.crop.circle.fill"];
        _sample.imageView.tintColor = UIColor.systemTealColor;
        _sample.textLabel.text = @"微信好友";
        _sample.textLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        _sample.detailTextLabel.text = @"这是一条示例消息";
        _sample.detailTextLabel.font = [UIFont systemFontOfSize:11];
        _sample.detailTextLabel.textColor = UIColor.secondaryLabelColor;
        for (UIView *view in @[_card, _groups, _sample]) {
            view.clipsToBounds = YES;
            view.layer.cornerRadius = 10;
            [self addSubview:view];
        }
    }
    return self;
}

- (CGFloat)layoutForWidth:(CGFloat)width apply:(BOOL)apply {
    CGFloat w = MAX(0, width - 16);
    CGFloat height = [self.card heightForWidth:w];
    CGFloat tabHeight = self.groups.intrinsicContentSize.height;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    CGFloat top = height > 0 ? CSCalendarTopGap(defaults, !self.above) : 0;
    CGFloat offset = height > 0 ? top + height + CSCalendarBottomGap(defaults) : 0;
    CGFloat sampleY = 8 + tabHeight + offset + ((self.above || !height) ? 8 : 0);
    if (apply) {
        self.card.frame = CGRectMake(8, 8 + top + (self.above ? 0 : tabHeight), w, height);
        self.groups.frame = CGRectMake(8, self.above ? 8 + offset : 8, w, tabHeight);
        self.sample.frame = CGRectMake(8, sampleY, w, 46);
    }
    return sampleY + 46 + 8;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutForWidth:CGRectGetWidth(self.bounds) apply:YES];
}
@end

typedef NS_ENUM(NSInteger, CSCalendarSection) {
    CSCalendarContent, CSCalendarWeather, CSCalendarAppearance, CSCalendarMemos, CSCalendarPreview
};

static NSArray<NSString *> *CSWeatherStyleNames(void) { return @[@"清透双栏", @"雨雾山景", @"轻量摘要"]; }
static NSArray<NSString *> *CSWeatherSourceNames(void) { return @[@"备忘录与节假日", @"系统日历"]; }

@interface CSCalendarImageSettingsViewController () <PHPickerViewControllerDelegate, UIColorPickerViewControllerDelegate>
@property(nonatomic, strong) CSCalendarImagePreview *preview;
@property(nonatomic, copy) NSArray<CSSettingItem *> *content;
@property(nonatomic, copy) NSArray<CSSettingItem *> *weather;
@property(nonatomic, strong) CSSettingItem *position;
@property(nonatomic, copy) NSArray<CSSettingItem *> *appearance;
@property(nonatomic, strong) CSSettingItem *memos;
@property(nonatomic) BOOL importing;
@property(nonatomic) NSUInteger selectionGeneration;
@property(nonatomic) NSUInteger pickerEpoch;
@end

@implementation CSCalendarImageSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"日历图片";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    [self.tableView registerClass:CSSettingsPreviewCell.class forCellReuseIdentifier:CSSettingsPreviewCell.reuseIdentifier];
    self.preview = [CSCalendarImagePreview new];
    for (NSString *name in @[CSCalendarMemosDidChangeNotification, @"CSBackupAccountChanged"]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(memosChanged:) name:name object:nil];
    }
    __weak typeof(self) weakSelf = self;
    self.preview.card.onHeightChanged = ^{
        [weakSelf.preview setNeedsLayout];
        [weakSelf.tableView reloadData];
    };
}

- (void)memosChanged:(NSNotification *)note {
    CSCalendarMemoStore *store = CSCalendarMemoStore.currentStore;
    self.memos.detail = store ? [NSString stringWithFormat:@"%lu 条", (unsigned long)store.count] : @"请先登录";
    if (note && self.memos) [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:self.weather.count ? 3 : 2] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadSettings];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) {
        self.selectionGeneration++;
        self.importing = NO;
    }
}

- (CSSettingItem *)toggle:(NSString *)title icon:(NSString *)icon color:(UIColor *)color key:(NSString *)key {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL on = [defaults boolForKey:key];
    if ([key isEqual:CSCalendarAboveKey]) on = CSCalendarImageAbove(defaults);
    if ([key isEqual:CSCalendarEnabledKey]) on = CSCalendarIsVisible(defaults);
    if ([key isEqual:CSWeatherAirKey]) on = CSWeatherShowAir(defaults);
    if ([key isEqual:CSWeatherRemindKey]) on = CSWeatherRemind(defaults);
    __weak typeof(self) weakSelf = self;
    return [CSSettingItem switchItemWithTitle:title iconName:icon iconColor:color switchValue:on valueChangedBlock:^(BOOL enabled) {
        CSCalendarImageSettingsViewController *controller = weakSelf;
        if (!controller) return;
        if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) {
            [controller reloadSettings];
            return;
        }
        if ([key isEqual:CSCalendarImageEnabledKey] && !enabled) {
            controller.selectionGeneration++;
            controller.importing = NO;
        }
        CSCalendarSetSwitch(defaults,key,enabled);
        [controller publishChange];
        if (enabled && [key isEqual:CSWeatherEnabledKey] && !CSWeatherCity(defaults).length)
            [CSWeatherAccess requestLocationFrom:controller];
    }];
}

- (void)publishChange {
    [self reloadSettings];
    [NSNotificationCenter.defaultCenter postNotificationName:@"com.wechat.tweak.settings_changed" object:nil];
}

- (NSArray<CSSettingItem *> *)weatherItems:(NSUserDefaults *)defaults {
    CSSettingItem *style = [CSSettingItem actionItemWithTitle:@"卡片样式" iconName:@"square.3.layers.3d.top.filled" iconColor:UIColor.systemBlueColor];
    style.detail = CSWeatherStyleNames()[CSWeatherStyle(defaults)];
    CSSettingItem *source = [CSSettingItem actionItemWithTitle:@"事项来源" iconName:@"calendar.badge.clock" iconColor:UIColor.systemOrangeColor];
    source.detail = CSWeatherSourceNames()[CSWeatherUsesEvents(defaults)];
    CSSettingItem *city = [CSSettingItem actionItemWithTitle:@"天气位置" iconName:@"location.fill" iconColor:UIColor.systemBlueColor];
    city.detail = CSWeatherCity(defaults).length ? CSWeatherCity(defaults) : @"自动定位";
    CSSettingItem *count = [CSSettingItem actionItemWithTitle:@"显示事项数量" iconName:@"list.number" iconColor:UIColor.systemIndigoColor];
    count.detail = [NSString stringWithFormat:@"%ld 条", (long)CSWeatherCount(defaults)];
    CSSettingItem *token = [CSSettingItem actionItemWithTitle:@"彩云天气密钥" iconName:@"key.fill" iconColor:UIColor.systemOrangeColor];
    token.detail = [CSWeatherAccess hasToken] ? @"已设置" : @"选填";
    return @[style, source, city, count,
             [self toggle:@"显示空气质量" icon:@"wind" color:UIColor.systemTealColor key:CSWeatherAirKey],
             [self toggle:@"显示天气提醒" icon:@"umbrella.fill" color:UIColor.systemBlueColor key:CSWeatherRemindKey],
             token];
}

- (void)editWeather:(NSIndexPath *)path {
    CSSettingItem *item = self.weather[path.row];
    if (item.itemType != CSSettingItemTypeAction) return;
    if (path.row == 2 || path.row == 6) { [self editWeatherText:item.title secret:path.row == 6]; return; }
    NSString *key = path.row == 0 ? CSWeatherStyleKey : path.row == 1 ? CSWeatherSourceKey : CSWeatherCountKey;
    NSArray *options = path.row == 0 ? CSWeatherStyleNames() : path.row == 1 ? CSWeatherSourceNames() : @[@"1 条", @"2 条", @"3 条"];
    NSString *hint = path.row == 1 ? @"当前账号的未完成备忘录与中国节日按日期排列，同日优先显示备忘录。节日只标注当天，不含调休。选择系统日历后需授权读取日程。" : nil;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:item.title message:hint preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [options enumerateObjectsUsingBlock:^(NSString *option, NSUInteger index, BOOL *stop) {
        NSString *title = [option isEqual:item.detail] ? [@"✓ " stringByAppendingString:option] : option;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            typeof(self) controller = weakSelf;
            if (!controller || !CSBackupIsReady() || CSBackupAccountIsSuspended()) return;
            [NSUserDefaults.standardUserDefaults setInteger:index + (path.row == 3) forKey:key];
            [controller publishChange];
            if ([key isEqual:CSWeatherSourceKey] && index == 1) [CSWeatherAccess requestEventsFrom:controller];
        }]];
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.tableView;
    sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)saveWeatherText:(NSString *)text secret:(BOOL)secret {
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) return;
    if (secret) {
        if (![CSWeatherAccess saveToken:text]) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法更新密钥" message:@"请检查本机钥匙串是否可用后重试。" preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }
    } else {
        if (!CSWeatherValidCity(text)) return;
        if (text.length) [NSUserDefaults.standardUserDefaults setObject:text forKey:CSWeatherCityKey];
        else [NSUserDefaults.standardUserDefaults removeObjectForKey:CSWeatherCityKey];
    }
    [self publishChange];
    if (!secret && !text.length) [CSWeatherAccess requestLocationFrom:self];
}

- (void)editWeatherText:(NSString *)title secret:(BOOL)secret {
    NSString *message = secret ? @"密钥保存在本机钥匙串，不随备份导出。清除后恢复使用 Open-Meteo。" :
                                 @"输入城市或区县名称，最多 64 个字符。手动指定时不使用设备位置。";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *text = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (text.length) [weakSelf saveWeatherText:text secret:secret];
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.secureTextEntry = secret;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.placeholder = secret ? @"输入个人 API Token" : @"例如，杭州市临平区";
        if (!secret) field.text = CSWeatherCity(NSUserDefaults.standardUserDefaults);
        else field.keyboardType = UIKeyboardTypeASCIICapable;
        save.enabled = field.text.length > 0;
        __weak UITextField *weakField = field;
        [field addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
            NSString *text = [weakField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-"] invertedSet];
            save.enabled = text.length && (secret ? text.length <= 128 && [text rangeOfCharacterFromSet:invalid].location == NSNotFound : CSWeatherValidCity(text));
        }] forControlEvents:UIControlEventEditingChanged];
    }];
    if (!secret || [CSWeatherAccess hasToken]) {
        [alert addAction:[UIAlertAction actionWithTitle:secret ? @"清除密钥" : @"自动定位" style:secret ? UIAlertActionStyleDestructive : UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [weakSelf saveWeatherText:@"" secret:secret];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:save];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)reloadSettings {
    NSMutableArray *items = [NSMutableArray array];
    CSSettingItem *image = [self toggle:@"会话首页显示图片" icon:@"photo.fill" color:UIColor.systemBlueColor key:CSCalendarImageEnabledKey];
    [items addObject:image];
    if (image.switchValue) {
        CSSettingItem *picker = [CSSettingItem actionItemWithTitle:@"自定义图片" iconName:@"photo.on.rectangle.angled" iconColor:UIColor.systemOrangeColor];
        picker.detail = self.importing ? @"正在处理…" : ([self imagePath].length ? @"已选择 · 点击更换" : @"从相册选择");
        [items addObject:picker];
    }
    [items addObject:[self toggle:@"会话首页显示日历" icon:@"calendar" color:UIColor.systemRedColor key:CSCalendarEnabledKey]];
    [items addObject:[self toggle:@"会话首页显示天气事项" icon:@"cloud.sun.fill" color:UIColor.systemCyanColor key:CSWeatherEnabledKey]];
    self.content = items;
    self.preview.above = CSCalendarImageAbove(NSUserDefaults.standardUserDefaults);
    self.position = [self toggle:@"显示在分组上方" icon:self.preview.above ? @"rectangle.tophalf.filled" : @"rectangle.bottomhalf.filled"
                            color:UIColor.systemIndigoColor key:CSCalendarAboveKey];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    self.weather = [defaults boolForKey:CSWeatherEnabledKey] ? [self weatherItems:defaults] : nil;
    CSSettingItem *top = [CSSettingItem actionItemWithTitle:@"上间距" iconName:@"arrow.up.to.line" iconColor:UIColor.systemBlueColor];
    CSSettingItem *bottom = [CSSettingItem actionItemWithTitle:@"下间距" iconName:@"arrow.down.to.line" iconColor:UIColor.systemBlueColor];
    top.detail = [NSString stringWithFormat:@"%ld pt", (long)CSCalendarTopGap(defaults, !self.preview.above)];
    bottom.detail = [NSString stringWithFormat:@"%ld pt", (long)CSCalendarBottomGap(defaults)];
    NSInteger rgb = CSCalendarTodayRGB(defaults);
    CSSettingItem *color = [CSSettingItem actionItemWithTitle:@"今日高亮颜色" iconName:@"circle.fill" iconColor:CSCalendarColor(rgb)];
    color.detail = [defaults objectForKey:CSCalendarTodayRGBKey] ? [NSString stringWithFormat:@"#%06lX", (long)rgb] : @"默认绿色";
    self.appearance = self.weather.count ? @[self.position, top, bottom] : @[self.position, top, bottom, color];
    self.memos = [CSSettingItem actionItemWithTitle:@"全部备忘录" iconName:@"list.bullet.rectangle" iconColor:UIColor.systemOrangeColor];
    [self memosChanged:nil];
    [self.preview.card reloadPreferences];
    [self.preview setNeedsLayout];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.position ? (self.weather.count ? 5 : 4) : 0; }

- (CSCalendarSection)sectionAtIndex:(NSInteger)index {
    return !self.weather.count && index >= CSCalendarWeather ? index + 1 : index;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case CSCalendarContent: return self.content.count;
        case CSCalendarWeather: return self.weather.count;
        case CSCalendarAppearance: return self.appearance.count;
        default: return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"显示内容", @"天气事项", @"位置与外观", @"备忘录", @"样式预览"][[self sectionAtIndex:section]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case CSCalendarContent:
            return CSCalendarIsVisible(NSUserDefaults.standardUserDefaults)
                ? @"日历与天气事项只能开启一项，也可全部关闭。日历显示未来 14 天，点按日期可查看或新增备忘录。绿点表示待完成，灰点表示已完成。"
                : @"日历与天气事项只能开启一项，也可全部关闭。天气查询会向天气服务商发送大致坐标，可手动指定城市。";
        case CSCalendarWeather:
            return @"默认使用 Open-Meteo。配置个人彩云天气密钥后可显示气象预警。事项仅在本机读取，轻量摘要只显示最近一项，点按卡片查看更多。";
        case CSCalendarAppearance: return @"关闭后，卡片显示在分组下方。未启用聊天分组时，显示在搜索栏下方。";
        case CSCalendarMemos: return @"备忘录按微信账号保存在本机。切换显示内容不影响已保存的备忘录。";
        default: return nil;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path {
    if ([self sectionAtIndex:path.section] != CSCalendarPreview) return tableView.rowHeight;
    UIEdgeInsets insets = tableView.layoutMargins;
    CGFloat width = CGRectGetWidth(tableView.bounds) - insets.left - insets.right - 24;
    // The shared preview cell reserves a caption and 12 pt insets on both ends.
    return [self.preview layoutForWidth:width apply:NO] + 82;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    BOOL active = self.content.firstObject.switchValue || self.weather.count || CSCalendarIsVisible(NSUserDefaults.standardUserDefaults);
    CSCalendarSection section = [self sectionAtIndex:path.section];
    if (section == CSCalendarPreview) {
        CSSettingsPreviewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingsPreviewCell.reuseIdentifier forIndexPath:path];
        NSString *caption = active ? (self.preview.above ? @"显示在示例分组上方。" : @"显示在示例分组下方。") : @"图片、日历和天气事项均已关闭。";
        if (self.content.firstObject.switchValue && ![self imagePath].length)
            caption = @"请从相册选择一张静态图片，拖动或缩放来调整显示区域。";
        [cell configureWithPreview:self.preview caption:caption];
        return cell;
    }
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
    CSSettingItem *item = section == CSCalendarAppearance ? self.appearance[path.row] :
        section == CSCalendarWeather ? self.weather[path.row] : section == CSCalendarMemos ? self.memos : self.content[path.row];
    [cell configureWithItem:item];
    BOOL enabled = item == self.position ? active : !(path.section == 0 && item.itemType == CSSettingItemTypeAction && self.importing);
    cell.settingSwitch.enabled = enabled;
    cell.textLabel.enabled = enabled;
    cell.userInteractionEnabled = enabled;
    return cell;
}

- (NSString *)imagePath {
    return [NSUserDefaults.standardUserDefaults stringForKey:CSCalendarImagePathKey];
}

- (void)saveAppearance:(NSNumber *)number key:(NSString *)key {
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) return;
    if (number) [NSUserDefaults.standardUserDefaults setObject:number forKey:key];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    [self publishChange];
}

- (void)editGap:(NSInteger)row {
    NSString *key = row == 1 ? CSCalendarTopGapKey : CSCalendarBottomGapKey;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:self.appearance[row].title
        message:[NSString stringWithFormat:@"输入 0–%ld 之间的整数，单位为 pt。", (long)CSCalendarMaxGap] preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf saveAppearance:@(weakAlert.textFields.firstObject.text.integerValue) key:key];
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = @(self.appearance[row].detail.integerValue).stringValue;
        __weak UITextField *weakField = field;
        [field addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
            NSString *text = weakField.text;
            save.enabled = text.length && text.length <= 2 && text.integerValue <= CSCalendarMaxGap &&
                [text rangeOfCharacterFromSet:[[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet]].location == NSNotFound;
        }] forControlEvents:UIControlEventEditingChanged];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf saveAppearance:nil key:key];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:save];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)editTodayColor:(NSIndexPath *)path {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"今日高亮颜色" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"选择颜色" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        UIColorPickerViewController *picker = [UIColorPickerViewController new];
        picker.delegate = weakSelf;
        picker.supportsAlpha = NO;
        picker.selectedColor = CSCalendarColor(CSCalendarTodayRGB(NSUserDefaults.standardUserDefaults));
        [weakSelf presentViewController:picker animated:YES completion:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"恢复默认绿色" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf saveAppearance:nil key:CSCalendarTodayRGBKey];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.tableView;
    sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    CGFloat red, green, blue;
    if (![viewController.selectedColor getRed:&red green:&green blue:&blue alpha:NULL]) return;
    NSInteger (^byte)(CGFloat) = ^NSInteger(CGFloat v) { return lround(MIN(1, MAX(0, v)) * 255); };
    [self saveAppearance:@((byte(red)<<16) | (byte(green)<<8) | byte(blue)) key:CSCalendarTodayRGBKey];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    CSCalendarSection section = [self sectionAtIndex:path.section];
    if (section == CSCalendarWeather) { [self editWeather:path]; return; }
    if (section == CSCalendarMemos) { CSCalendarPresentMemos(self, nil); return; }
    if (section == CSCalendarAppearance) {
        if (path.row == 1 || path.row == 2) [self editGap:path.row];
        if (path.row == 3) [self editTodayColor:path];
        return;
    }
    if (path.section != 0 || self.content[path.row].itemType != CSSettingItemTypeAction || self.importing) return;
    NSString *previous = [self imagePath];
    if (!previous.length) { [self showPicker]; return; }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"自定义图片" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    NSUInteger epoch = CSBackupAccountEpoch();
    [sheet addAction:[UIAlertAction actionWithTitle:@"重新调整区域" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        if (epoch == CSBackupAccountEpoch() && [[weakSelf imagePath] isEqual:previous])
            [weakSelf beginImageSelection:previous];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"从相册更换" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        if (epoch == CSBackupAccountEpoch()) [weakSelf showPicker];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"移除图片" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        if (epoch == CSBackupAccountEpoch() && [[weakSelf imagePath] isEqual:previous] && CSBackupIsReady() && !CSBackupAccountIsSuspended())
            [weakSelf replaceImageWithPath:nil];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = tableView;
    sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showPicker {
    [self beginImageSelection:nil];
}

- (void)beginImageSelection:(NSString *)existing {
    if (!CSBackupIsReady() || CSBackupAccountIsSuspended()) return;
    if (self.presentedViewController) {
        if (![self.presentedViewController isKindOfClass:UIAlertController.class]) return;
        __weak typeof(self) weakSelf = self;
        NSUInteger epoch = CSBackupAccountEpoch();
        id<UIViewControllerTransitionCoordinator> transition = self.presentedViewController.transitionCoordinator;
        if (![transition animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            if (epoch == CSBackupAccountEpoch()) [weakSelf beginImageSelection:existing];
        }]) {
            [self.presentedViewController dismissViewControllerAnimated:YES completion:^{
                if (epoch == CSBackupAccountEpoch()) [weakSelf beginImageSelection:existing];
            }];
        }
        return;
    }
    self.pickerEpoch = CSBackupAccountEpoch();
    if (existing) {
        [self prepareCrop:nil generation:++self.selectionGeneration epoch:self.pickerEpoch previous:existing];
        return;
    }
    PHPickerConfiguration *configuration = [PHPickerConfiguration new];
    configuration.filter = PHPickerFilter.imagesFilter;
    configuration.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    NSItemProvider *provider = results.firstObject.itemProvider;
    NSUInteger generation = ++self.selectionGeneration;
    NSUInteger epoch = self.pickerEpoch;
    __weak typeof(self) weakSelf = self;
    [picker dismissViewControllerAnimated:YES completion:^{
        CSCalendarImageSettingsViewController *controller = weakSelf;
        if (!controller || !provider || generation != controller.selectionGeneration || epoch != CSBackupAccountEpoch()) return;
        [controller prepareCrop:provider generation:generation epoch:epoch previous:controller.imagePath];
    }];
}

- (BOOL)canApplyCrop:(NSUInteger)generation epoch:(NSUInteger)epoch previous:(NSString *)previous {
    return self.selectionGeneration == generation && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        epoch == CSBackupAccountEpoch() && [self.imagePath ?: @"" isEqual:previous ?: @""] &&
        self.viewIfLoaded.window && self.navigationController.topViewController == self &&
        !self.isMovingFromParentViewController && !self.navigationController.isBeingDismissed &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        [NSUserDefaults.standardUserDefaults boolForKey:CSCalendarImageEnabledKey];
}

- (void)prepareCrop:(NSItemProvider *)provider generation:(NSUInteger)generation epoch:(NSUInteger)epoch previous:(NSString *)previous {
    NSString *account = CSGroupCurrentAccountID();
    if (!account.length || ![self canApplyCrop:generation epoch:epoch previous:previous]) return;
    self.importing = YES;
    [self reloadSettings];
    __weak typeof(self) weakSelf = self;
    void (^show)(CSCalendarImageCropSource *,NSError *) = ^(CSCalendarImageCropSource *source, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            CSCalendarImageSettingsViewController *live = weakSelf;
            if (!live || live.selectionGeneration != generation) return;
            live.importing = NO;
            [live reloadSettings];
            if (![live canApplyCrop:generation epoch:epoch previous:previous] || ![account isEqual:CSGroupCurrentAccountID()]) return;
            if (!source) {
                NSString *message = provider ? (error.localizedDescription ?: @"请选择一张静态图片，原图已保留。")
                    : @"当前横幅没有可用的本机原图，请重新选择照片。";
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法调整图片" message:message preferredStyle:UIAlertControllerStyleAlert];
                if (!provider) [alert addAction:[UIAlertAction actionWithTitle:@"从相册选择" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    if (epoch == CSBackupAccountEpoch()) [weakSelf showPicker];
                }]];
                [alert addAction:[UIAlertAction actionWithTitle:provider ? @"确定" : @"取消" style:UIAlertActionStyleCancel handler:nil]];
                [live presentViewController:alert animated:YES completion:nil];
                return;
            }
            CSCalendarImageCropViewController *editor = [[CSCalendarImageCropViewController alloc] initWithSource:source account:account completion:^(NSString *path) {
                CSCalendarImageSettingsViewController *host = weakSelf;
                if ([host canApplyCrop:generation epoch:epoch previous:previous] && [account isEqual:CSGroupCurrentAccountID()]) {
                    [host replaceImageWithPath:path];
                } else {
                    [CSCalendarImageCropSource removeForBanner:path];
                    [CSCalendarImageStore removeImageAtPath:path error:nil];
                }
            }];
            [live presentViewController:editor animated:YES completion:nil];
        });
    };
    if (provider) {
        // The temporary picker URL expires when this callback returns.
        [provider loadFileRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSURL *url, NSError *providerError) {
            NSError *error = providerError;
            CSCalendarImageCropSource *source = url && !error ? [CSCalendarImageCropSource sourceAtURL:url error:&error] : nil;
            show(source,error);
        }];
    } else {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
            show([CSCalendarImageCropSource sourceForBanner:previous account:account],nil);
        });
    }
}

- (void)replaceImageWithPath:(NSString *)path {
    CSBackupResourceMutationScope();
    NSString *previous = [self imagePath];
    if (path.length) [NSUserDefaults.standardUserDefaults setObject:path forKey:CSCalendarImagePathKey];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:CSCalendarImagePathKey];
    if (previous.length && ![previous isEqual:path]) {
        [CSCalendarImageCropSource removeForBanner:previous];
        [CSCalendarImageStore removeImageAtPath:previous error:NULL];
    }
    [self publishChange];
}

@end
