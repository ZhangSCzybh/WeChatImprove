#import "CSCalendarImageSettingsViewController.h"
#import "CSBackupBootstrap.h"
#import "CSBackupMutation.h"
#import "CSCalendarProfile.h"
#import "CSTimeMachineView.h"
#import "CSTimePortal.h"
#import "CSTimeMachineSession.h"
#import "CSCloseFriendBridge.h"
#import "CSGroupPreferences.h"
#import "CSWeatherAccess.h"
#import "CSWeatherAgenda.h"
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
    CSCalendarContent, CSCalendarWeather, CSCalendarAppearance, CSCalendarMemos, CSCalendarPreview, CSCalendarCovers
};

typedef NS_ENUM(NSInteger, CSWeatherSetting) {
    CSWeatherSettingStyle = 1, CSWeatherSettingSource, CSWeatherSettingCity,
    CSWeatherSettingHomeCount, CSWeatherSettingDetailCount, CSWeatherSettingToken
};

static NSArray<NSString *> *CSWeatherStyleNames(void) { return @[@"清透双栏", @"雨雾山景", @"轻量摘要"]; }

@interface CSCalendarCoverList : CSSettingsTableViewController
@property(nonatomic, copy) NSString *account;
@property(nonatomic, copy) NSArray<WESessionTabItem *> *tabs;
@property(nonatomic) NSUInteger revision;
@end

@interface CSCalendarImageSettingsViewController () <PHPickerViewControllerDelegate, UIColorPickerViewControllerDelegate>
@property(nonatomic, strong) CSCalendarImagePreview *preview;
@property(nonatomic, strong) CSCalendarProfile *preferences;
@property(nonatomic, strong) WESessionTabItem *group;
@property(nonatomic, strong) CSSettingItem *machineItem;
@property(nonatomic, strong) CSSettingItem *photoItem;
@property(nonatomic, copy) NSString *failedImage;
@property(nonatomic, strong) CSSettingItem *coverItem;
@property(nonatomic, copy) NSArray<CSSettingItem *> *memoItems;
@property(nonatomic, copy) NSArray<NSNumber *> *sections;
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
    self.title = self.group ? self.group.displayName : @"日历图片";
    if (!self.preferences) self.preferences = [[CSCalendarProfile alloc] initWithDefaults:NSUserDefaults.standardUserDefaults
        account:CSGroupCurrentAccountID() tab:CSCalendarDefaultTab];
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    [self.tableView registerClass:CSSettingsPreviewCell.class forCellReuseIdentifier:CSSettingsPreviewCell.reuseIdentifier];
    self.preview = [CSCalendarImagePreview new];
    for (NSString *name in @[CSCalendarMemosDidChangeNotification, @"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(memosChanged:) name:name object:nil];
    }
    __weak typeof(self) weakSelf = self;
    self.preview.card.onImageRead = ^(NSString *reference, BOOL loaded) {
        typeof(self) controller = weakSelf;
        if (!controller || ![reference isEqual:controller.imagePath]) return;
        controller.failedImage = loaded ? nil : reference;
        if (!controller.photoItem || controller.importing || controller.preferences.following) return;
        controller.photoItem.detail = [controller photoDetail];
        NSUInteger row = [controller.content indexOfObjectIdenticalTo:controller.photoItem];
        if (row == NSNotFound) return;
        NSIndexPath *path = [NSIndexPath indexPathForRow:row inSection:0];
        CSSettingTableViewCell *cell = (id)[controller.tableView cellForRowAtIndexPath:path];
        [cell configureWithItem:controller.photoItem];
    };
    self.preview.card.onHeightChanged = ^{
        [weakSelf.preview setNeedsLayout];
        [weakSelf.tableView reloadData];
    };
}

- (void)memosChanged:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self memosChanged:note]; }); return; }
    if ([note.name isEqual:CSCloseFriendPolicyDidChangeNotification]) {
        if (![self mayAccessPhoto]) {
            self.selectionGeneration++;
            self.importing = NO;
            if ([self.presentedViewController isKindOfClass:CSCalendarImageCropViewController.class])
                [self dismissViewControllerAnimated:NO completion:nil];
        }
        [self reloadSettings];
        return;
    }
    if ([note.name isEqual:@"CSBackupAccountChanged"]) {
        self.selectionGeneration++;
        self.importing = NO;
        self.preview.card.hidden = YES;
        self.tableView.userInteractionEnabled = NO;
        if (self.navigationController.topViewController == self) [self.navigationController popViewControllerAnimated:NO];
        return;
    }
    CSCalendarMemoStore *store = CSCalendarMemoStore.currentStore;
    self.memos.detail = store ? [NSString stringWithFormat:@"%lu 条", (unsigned long)store.count] : @"请先登录";
    if (note && self.memos) [self.tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (![self.preferences.account isEqual:CSGroupCurrentAccountID() ?: @""]) {
        self.preview.card.hidden = YES;
        [self.navigationController popViewControllerAnimated:NO];
        return;
    }
    self.tableView.userInteractionEnabled = YES;
    self.preview.card.hidden = NO;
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
    NSUserDefaults *defaults = self.preferences;
    BOOL on = [defaults boolForKey:key];
    if ([key isEqual:CSCalendarRecognizeTimeKey] || [key isEqual:CSCalendarShowEventsKey])
        on = ![defaults objectForKey:key] || on;
    if ([key isEqual:CSCalendarAboveKey]) on = CSCalendarImageAbove(defaults);
    if ([key isEqual:CSCalendarEnabledKey]) on = CSCalendarIsVisible(defaults);
    if ([key isEqual:CSWeatherAirKey]) on = CSWeatherShowAir(defaults);
    if ([key isEqual:CSWeatherRemindKey]) on = CSWeatherRemind(defaults);
    __weak typeof(self) weakSelf = self;
    return [CSSettingItem switchItemWithTitle:title iconName:icon iconColor:color switchValue:on valueChangedBlock:^(BOOL enabled) {
        CSCalendarImageSettingsViewController *controller = weakSelf;
        if (!controller) return;
        if (![controller canEditProfile] || defaults != controller.preferences) {
            [controller reloadSettings];
            return;
        }
        if (([key isEqual:CSCalendarImageEnabledKey] && !enabled) || [key isEqual:CSTimeMachineEnabledKey]) {
            controller.selectionGeneration++;
            controller.importing = NO;
        }
        CSCalendarSetSwitch(defaults,key,enabled);
        if (enabled && [key isEqual:CSCalendarShowEventsKey]) [CSWeatherAccess requestEventsFrom:controller];
        [controller publishChange];
        if (enabled && [key isEqual:CSWeatherEnabledKey] && !CSWeatherCity(defaults).length)
            [CSWeatherAccess requestLocationFrom:controller];
    }];
}

- (BOOL)canEditProfile {
    return CSBackupIsReady() && !CSBackupAccountIsSuspended() && self.preferences.account.length &&
        [self.preferences.account isEqual:CSGroupCurrentAccountID()];
}

- (void)publishChange {
    [self reloadSettings];
    [NSNotificationCenter.defaultCenter postNotificationName:@"com.wechat.tweak.settings_changed" object:nil];
}

- (NSArray<CSSettingItem *> *)weatherItems:(NSUserDefaults *)defaults {
    CSSettingItem *style = [CSSettingItem actionItemWithTitle:@"卡片样式" iconName:@"square.3.layers.3d.top.filled" iconColor:UIColor.systemBlueColor];
    style.detail = CSWeatherStyleNames()[CSWeatherStyle(defaults)];
    CSSettingItem *source = [CSSettingItem actionItemWithTitle:@"事项来源" iconName:@"calendar.badge.clock" iconColor:UIColor.systemOrangeColor];
    source.detail = CSWeatherSourceNames()[CSWeatherSource(defaults)];
    CSSettingItem *city = [CSSettingItem actionItemWithTitle:@"天气位置" iconName:@"location.fill" iconColor:UIColor.systemBlueColor];
    city.detail = CSWeatherCity(defaults).length ? CSWeatherCity(defaults) : @"自动定位";
    CSSettingItem *count = [CSSettingItem actionItemWithTitle:@"首页显示事项数量" iconName:@"list.number" iconColor:UIColor.systemIndigoColor];
    count.detail = [NSString stringWithFormat:@"%ld 条", (long)CSWeatherCount(defaults)];
    CSSettingItem *detailCount = [CSSettingItem actionItemWithTitle:@"详情显示事项数量" iconName:@"list.bullet.rectangle" iconColor:UIColor.systemIndigoColor];
    detailCount.detail = [NSString stringWithFormat:@"%ld 条", (long)CSWeatherDetailCount(defaults)];
    CSSettingItem *token = [CSSettingItem actionItemWithTitle:@"彩云天气密钥" iconName:@"key.fill" iconColor:UIColor.systemOrangeColor];
    token.detail = [CSWeatherAccess hasToken] ? @"已设置" : @"选填";
    style.identifier = CSWeatherSettingStyle;
    source.identifier = CSWeatherSettingSource;
    city.identifier = CSWeatherSettingCity;
    count.identifier = CSWeatherSettingHomeCount;
    detailCount.identifier = CSWeatherSettingDetailCount;
    token.identifier = CSWeatherSettingToken;
    return @[style, source, city, count, detailCount,
             [self toggle:@"显示空气质量" icon:@"wind" color:UIColor.systemTealColor key:CSWeatherAirKey],
             [self toggle:@"显示天气提醒" icon:@"umbrella.fill" color:UIColor.systemBlueColor key:CSWeatherRemindKey],
             token];
}

- (void)editWeather:(NSIndexPath *)path {
    CSSettingItem *item = self.weather[path.row];
    if (item.itemType != CSSettingItemTypeAction) return;
    NSString *key;
    NSArray<NSString *> *options = nil;
    NSArray<NSNumber *> *counts = nil;
    NSString *hint = nil;
    switch (item.identifier) {
        case CSWeatherSettingCity:
        case CSWeatherSettingToken:
            [self editWeatherText:item.title secret:item.identifier == CSWeatherSettingToken];
            return;
        case CSWeatherSettingStyle:
            key = CSWeatherStyleKey;
            options = CSWeatherStyleNames();
            break;
        case CSWeatherSettingSource:
            key = CSWeatherSourceKey;
            options = CSWeatherSourceNames();
            hint = @"备忘录只显示未完成的事项。合并模式按时间排列备忘录与已授权的系统日程，日历订阅内容也计入显示数量。";
            break;
        case CSWeatherSettingHomeCount:
            key = CSWeatherCountKey;
            counts = @[@1, @2, @3];
            break;
        case CSWeatherSettingDetailCount:
            key = CSWeatherDetailCountKey;
            counts = CSWeatherDetailCountOptions();
            break;
        default: return;
    }
    if (counts) {
        NSMutableArray *titles = [NSMutableArray arrayWithCapacity:counts.count];
        for (NSNumber *value in counts) [titles addObject:[NSString stringWithFormat:@"%@ 条", value]];
        options = titles;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:item.title message:hint preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [options enumerateObjectsUsingBlock:^(NSString *option, NSUInteger index, BOOL *stop) {
        NSString *title = [option isEqual:item.detail] ? [@"✓ " stringByAppendingString:option] : option;
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            typeof(self) controller = weakSelf;
            if (![controller canEditProfile]) return;
            [controller.preferences setInteger:counts ? counts[index].integerValue : (NSInteger)index forKey:key];
            [controller publishChange];
            if ([key isEqual:CSWeatherSourceKey] && index > 0) [CSWeatherAccess requestEventsFrom:controller];
        }]];
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.tableView;
    sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:path];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)saveWeatherText:(NSString *)text secret:(BOOL)secret {
    if (![self canEditProfile]) return;
    if (secret) {
        if (![CSWeatherAccess saveToken:text]) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法更新密钥" message:@"请检查本机钥匙串是否可用后重试。" preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleCancel handler:nil]];
            [self presentViewController:alert animated:YES completion:nil];
            return;
        }
    } else {
        if (!CSWeatherValidCity(text)) return;
        if (text.length) [self.preferences setObject:text forKey:CSWeatherCityKey];
        else [self.preferences removeObjectForKey:CSWeatherCityKey];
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
        if (!secret) field.text = CSWeatherCity(self.preferences);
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
    CSCalendarProfile *defaults = self.preferences;
    [defaults refresh];
    BOOL machine = [defaults boolForKey:CSTimeMachineEnabledKey];
    NSMutableArray *items = [NSMutableArray array];
    if (self.group) {
        __weak typeof(self) weakSelf = self;
        [items addObject:[CSSettingItem switchItemWithTitle:@"跟随默认配置" iconName:@"link" iconColor:UIColor.systemBlueColor
            switchValue:defaults.following valueChangedBlock:^(BOOL on) {
                typeof(self) controller = weakSelf;
                if (![controller canEditProfile]) return;
                controller.selectionGeneration++;
                controller.importing = NO;
                defaults.following = on;
                [controller publishChange];
            }]];
    }
    self.machineItem = nil;
    self.photoItem = nil;
    CSSettingItem *image = [self toggle:@"会话首页显示图片" icon:@"photo.fill" color:UIColor.systemBlueColor key:CSCalendarImageEnabledKey];
    if (!machine) [items addObject:image];
    if (image.switchValue || machine) {
        CSSettingItem *picker = [CSSettingItem actionItemWithTitle:machine ? @"时光机合照" : @"自定义图片" iconName:@"photo.on.rectangle.angled" iconColor:UIColor.systemOrangeColor];
        picker.detail = [self photoDetail];
        self.photoItem = picker;
        if (!machine) [items addObject:picker];
    }
    [items addObject:[self toggle:@"会话首页显示日历" icon:@"calendar" color:UIColor.systemRedColor key:CSCalendarEnabledKey]];
    [items addObject:[self toggle:@"会话首页显示天气事项" icon:@"cloud.sun.fill" color:UIColor.systemCyanColor key:CSWeatherEnabledKey]];
    [items addObject:[self toggle:@"会话首页显示时光机器" icon:@"clock.arrow.circlepath" color:UIColor.systemIndigoColor key:CSTimeMachineEnabledKey]];
    if (machine) {
        self.machineItem = [CSSettingItem actionItemWithTitle:@"时光机设置" iconName:@"person.2.fill" iconColor:UIColor.systemPinkColor];
        self.machineItem.detail = [defaults dictionaryForKey:CSTimeMachineConfigKey][@"conversation"] ? @"会话与纪念设置" : @"选择好友或群聊";
        if (![self mayAccessPhoto]) self.photoItem.detail = @"不可用";
        [items addObjectsFromArray:@[self.machineItem, self.photoItem]];
    }
    self.content = defaults.following ? @[items.firstObject] : items;
    self.coverItem = [CSSettingItem actionItemWithTitle:@"聊天分组专属封面" iconName:@"rectangle.stack.fill" iconColor:UIColor.systemIndigoColor];
    self.preview.above = CSCalendarImageAbove(self.preferences);
    self.position = [self toggle:@"显示在分组上方" icon:self.preview.above ? @"rectangle.tophalf.filled" : @"rectangle.bottomhalf.filled"
                            color:UIColor.systemIndigoColor key:CSCalendarAboveKey];
    self.weather = !defaults.following && [defaults boolForKey:CSWeatherEnabledKey] ? [self weatherItems:defaults] : nil;
    CSSettingItem *top = [CSSettingItem actionItemWithTitle:@"上间距" iconName:@"arrow.up.to.line" iconColor:UIColor.systemBlueColor];
    CSSettingItem *bottom = [CSSettingItem actionItemWithTitle:@"下间距" iconName:@"arrow.down.to.line" iconColor:UIColor.systemBlueColor];
    top.detail = [NSString stringWithFormat:@"%ld pt", (long)CSCalendarTopGap(defaults, !self.preview.above)];
    bottom.detail = [NSString stringWithFormat:@"%ld pt", (long)CSCalendarBottomGap(defaults)];
    NSInteger rgb = CSCalendarTodayRGB(defaults);
    CSSettingItem *color = [CSSettingItem actionItemWithTitle:@"今日高亮颜色" iconName:@"circle.fill" iconColor:CSCalendarColor(rgb)];
    color.detail = [defaults objectForKey:CSCalendarTodayRGBKey] ? [NSString stringWithFormat:@"#%06lX", (long)rgb] : @"默认绿色";
    NSMutableArray *appearance = self.group ? [NSMutableArray array] : [@[self.position, top, bottom] mutableCopy];
    if (!machine && !self.weather.count && !defaults.following) [appearance addObject:color];
    self.appearance = appearance;
    self.memos = [CSSettingItem actionItemWithTitle:@"全部备忘录" iconName:@"list.bullet.rectangle" iconColor:UIColor.systemOrangeColor];
    NSMutableArray *memoItems = [NSMutableArray arrayWithObjects:self.memos,
        [self toggle:@"日历显示系统日程" icon:@"calendar.badge.clock" color:UIColor.systemRedColor key:CSCalendarShowEventsKey],
        [self toggle:@"聊天消息添加到备忘录" icon:@"text.bubble.fill" color:UIColor.systemGreenColor key:CSCalendarMessageMemoKey], nil];
    if ([defaults boolForKey:CSCalendarMessageMemoKey])
        [memoItems addObject:[self toggle:@"智能识别时间" icon:@"clock.fill" color:UIColor.systemBlueColor key:CSCalendarRecognizeTimeKey]];
    self.memoItems = memoItems;
    NSMutableArray *sections = [NSMutableArray arrayWithObject:@(CSCalendarContent)];
    if (self.weather.count) [sections addObject:@(CSCalendarWeather)];
    if (!self.group) [sections addObject:@(CSCalendarCovers)];
    if (self.appearance.count) [sections addObject:@(CSCalendarAppearance)];
    if (!self.group) [sections addObject:@(CSCalendarMemos)];
    [sections addObject:@(CSCalendarPreview)];
    self.sections = sections;
    [self memosChanged:nil];
    self.preview.card.preferences = defaults;
    [self.preview.card reloadPreferences];
    [self.preview setNeedsLayout];
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }

- (CSCalendarSection)sectionAtIndex:(NSInteger)index {
    return self.sections[index].integerValue;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case CSCalendarContent: return self.content.count;
        case CSCalendarMemos: return self.memoItems.count;
        case CSCalendarWeather: return self.weather.count;
        case CSCalendarAppearance: return self.appearance.count;
        default: return 1;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @[@"显示内容", @"天气事项", @"位置与外观", @"备忘录与日程", @"样式预览", @"分组封面"][[self sectionAtIndex:section]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch ([self sectionAtIndex:section]) {
        case CSCalendarContent:
            if (self.preferences.following) return @"当前使用「全部」的配置。首次关闭跟随后会复制默认配置，再次跟随时保留本组的设置。";
            if ([self.preferences boolForKey:CSTimeMachineEnabledKey]) return @"时光机合照独立保存。只读取当前账号本机可用的记录，默认隐藏回忆正文。";
            return CSCalendarIsVisible(self.preferences)
                ? @"点日期查看节日、系统日程和备忘录。绿点表示待完成，灰点表示已完成，蓝点表示日程，橙点表示节日。"
                : @"日历、天气事项、时光机器只能开启一项，也可全部关闭。天气查询使用大致位置或手动指定的城市。";
        case CSCalendarCovers: return @"开启聊天分组后生效。分组间共用显示位置与上下间距。";
        case CSCalendarWeather:
            return @"默认使用 Open-Meteo，配置个人彩云天气密钥后可显示气象预警。首页和详情可分别设置事项数量。详情默认显示 10 条，轻量摘要首页仅显示最近一项。";
        case CSCalendarAppearance: return self.group ? nil : @"关闭后，卡片显示在分组下方。未启用聊天分组时，显示在搜索栏下方。";
        case CSCalendarMemos: return @"备忘录按账号保存在本机。开启消息菜单后，长按文字消息可添加备忘录。识别时间可以修改，不会设置系统提醒。";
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
    BOOL image = [self.preferences boolForKey:CSCalendarImageEnabledKey] && ![self.preferences boolForKey:CSTimeMachineEnabledKey];
    BOOL active = image || [self.preferences boolForKey:CSTimeMachineEnabledKey] || [self.preferences boolForKey:CSWeatherEnabledKey] || CSCalendarIsVisible(self.preferences);
    CSCalendarSection section = [self sectionAtIndex:path.section];
    if (section == CSCalendarPreview) {
        CSSettingsPreviewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingsPreviewCell.reuseIdentifier forIndexPath:path];
        NSString *caption = active ? (self.preview.above ? @"显示在示例分组上方。" : @"显示在示例分组下方。") : @"首页卡片已关闭。";
        if (image && ![self imagePath].length)
            caption = @"请从相册选择一张静态图片，拖动或缩放来调整显示区域。";
        [cell configureWithPreview:self.preview caption:caption];
        return cell;
    }
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
    CSSettingItem *item = section == CSCalendarAppearance ? self.appearance[path.row] :
        section == CSCalendarWeather ? self.weather[path.row] : section == CSCalendarMemos ? self.memoItems[path.row] :
        section == CSCalendarCovers ? self.coverItem : self.content[path.row];
    [cell configureWithItem:item];
    BOOL enabled = item != self.photoItem || (!self.importing && [self mayAccessPhoto]);
    cell.settingSwitch.enabled = enabled;
    cell.textLabel.enabled = enabled;
    cell.userInteractionEnabled = enabled;
    return cell;
}

- (BOOL)mayAccessPhoto {
    if (![self.preferences boolForKey:CSTimeMachineEnabledKey]) return YES;
    NSDictionary *config = [self.preferences dictionaryForKey:CSTimeMachineConfigKey];
    return !config[@"conversation"] || [[CSTimeMachineSession alloc] initWithConfig:config].current;
}

- (NSString *)photoDetail {
    if (self.importing) return @"正在处理…";
    NSString *path = self.imagePath;
    if (!path.length) return @"从相册选择";
    return [self.failedImage isEqual:path] ? @"暂时无法读取 · 点击更换" : @"已选择 · 点击更换";
}

- (NSString *)imagePath {
    return [self mayAccessPhoto] ? [self.preferences stringForKey:CSCalendarImagePathKey] : nil;
}

- (void)saveAppearance:(NSNumber *)number key:(NSString *)key {
    if (![self canEditProfile]) return;
    if (number) [self.preferences setObject:number forKey:key];
    else [self.preferences removeObjectForKey:key];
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
        picker.selectedColor = CSCalendarColor(CSCalendarTodayRGB(weakSelf.preferences));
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
    if (section == CSCalendarMemos) { if (path.row == 0) CSCalendarPresentMemos(self, nil); return; }
    if (section == CSCalendarCovers) {
        if (![self canEditProfile]) return;
        CSCalendarCoverList *list = [[CSCalendarCoverList alloc] initWithStyle:UITableViewStyleInsetGrouped];
        list.account = self.preferences.account;
        [self.navigationController pushViewController:list animated:YES];
        return;
    }
    if (section == CSCalendarAppearance) {
        if (path.row == 1 || path.row == 2) [self editGap:path.row];
        if (self.group || path.row == 3) [self editTodayColor:path];
        return;
    }
    if (section != CSCalendarContent || ![self canEditProfile]) return;
    if (self.content[path.row] == self.machineItem) {
        CSTimeAuthenticate(self, ^{
            if ([self canEditProfile] && [self.preferences boolForKey:CSTimeMachineEnabledKey])
                [self.navigationController pushViewController:CSTimeMachineSettings(self.preferences) animated:YES];
        });
        return;
    }
    if (self.content[path.row] != self.photoItem || self.importing || ![self mayAccessPhoto]) return;
    if ([self.preferences boolForKey:CSTimeMachineEnabledKey]) {
        CSTimeAuthenticate(self, ^{
            if ([self.preferences boolForKey:CSTimeMachineEnabledKey]) [self photoActions:path];
        });
    } else [self photoActions:path];
}

- (void)photoActions:(NSIndexPath *)path {
    UITableView *tableView = self.tableView;
    if (![self canEditProfile] || self.importing || ![self mayAccessPhoto] ||
        (NSUInteger)path.row >= self.content.count || self.content[path.row] != self.photoItem) return;
    NSString *previous = [self imagePath];
    if (!previous.length) { [self showPicker]; return; }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:self.photoItem.title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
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
    if (![self canEditProfile] || ![self mayAccessPhoto]) return;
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
        ([self.preferences boolForKey:CSCalendarImageEnabledKey] || [self.preferences boolForKey:CSTimeMachineEnabledKey]) &&
        !self.preferences.following && [self canEditProfile] && [self mayAccessPhoto];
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
    if (![self canEditProfile] || self.preferences.following || ![self mayAccessPhoto]) return;
    CSBackupResourceMutationScope();
    NSString *previous = [self imagePath];
    if (path.length) {
        if (![CSCalendarImageStore isManagedImagePath:path]) return;
        [self.preferences setObject:path.lastPathComponent forKey:CSCalendarImagePathKey];
    } else [self.preferences removeObjectForKey:CSCalendarImagePathKey];
    if (previous.length && ![previous isEqual:path] && ![self.preferences referencesImage:previous]) {
        [CSCalendarImageCropSource removeForBanner:previous];
        [CSCalendarImageStore removeImageAtPath:previous error:NULL];
    }
    [self publishChange];
}

@end

@implementation CSCalendarCoverList

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"聊天分组专属封面";
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accountChanged:) name:@"CSBackupAccountChanged" object:nil];
}

- (void)accountChanged:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self accountChanged:note]; }); return; }
    self.revision++;
    self.tabs = @[];
    [self.tableView reloadData];
    if (self.navigationController.topViewController == self) [self.navigationController popViewControllerAnimated:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (![self.account isEqual:CSGroupCurrentAccountID()]) { [self accountChanged:nil]; return; }
    CSGroupPreferences *groups = [[CSGroupPreferences alloc] initWithDefaults:NSUserDefaults.standardUserDefaults accountID:self.account];
    NSMutableArray *tabs = [NSMutableArray arrayWithObject:[WESessionTabItem tabWithType:WETabTypeAll]];
    for (WESessionTabItem *tab in groups.tabs) {
        if ([tab.tabId isEqual:CSCalendarDefaultTab]) tabs[0] = tab;
        else [tabs addObject:tab];
    }
    self.revision++;
    self.tabs = tabs;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.tabs.count; }

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"「全部」使用日历图片的默认设置。其他分组可单独设置，切换分组时自动更换封面。关闭聊天分组后只显示默认配置。";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
    WESessionTabItem *tab = self.tabs[path.row];
    CSCalendarProfile *defaults = [[CSCalendarProfile alloc] initWithDefaults:NSUserDefaults.standardUserDefaults account:self.account tab:tab.tabId];
    CSSettingItem *item = [CSSettingItem actionItemWithTitle:tab.displayName iconName:path.row ? @"folder.fill" : @"square.grid.2x2.fill"
                                                 iconColor:path.row ? UIColor.systemBlueColor : UIColor.systemIndigoColor];
    if (!path.row) item.detail = @"默认配置";
    else if (defaults.following) item.detail = @"跟随默认配置";
    else if ([defaults boolForKey:CSTimeMachineEnabledKey]) item.detail = @"时光机器";
    else {
        NSMutableArray *parts = [NSMutableArray array];
        if ([defaults boolForKey:CSCalendarImageEnabledKey]) [parts addObject:@"图片"];
        if (CSCalendarIsVisible(defaults)) [parts addObject:@"日历"];
        if ([defaults boolForKey:CSWeatherEnabledKey]) [parts addObject:@"天气事项"];
        item.detail = parts.count ? [parts componentsJoinedByString:@" · "] : @"不显示";
    }
    [cell configureWithItem:item];
    // Only ordinary banners can be thumbnails. Conversation photos stay on the protected card.
    if (![defaults boolForKey:CSTimeMachineEnabledKey] && [defaults boolForKey:CSCalendarImageEnabledKey]) {
        NSString *file = [defaults stringForKey:CSCalendarImagePathKey];
        __weak typeof(self) weakSelf = self;
        NSUInteger revision = self.revision;
        __weak CSSettingTableViewCell *weakCell = cell;
        if (file.length) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
            NSData *bytes = [CSCalendarImageStore imageDataAtPath:file];
            UIImage *image = bytes ? [[UIImage imageWithData:bytes] imageByPreparingThumbnailOfSize:CGSizeMake(256, 80)] : nil;
            if (!image) return;
            dispatch_async(dispatch_get_main_queue(), ^{
                CSSettingTableViewCell *live = weakCell;
                if (!live || weakSelf.revision != revision || ![[weakSelf.tableView indexPathForCell:live] isEqual:path] || ![weakSelf.account isEqual:CSGroupCurrentAccountID()]) return;
                CGFloat side = MIN(image.size.width, image.size.height);
                CGRect rect = CGRectMake((image.size.width-side)/2, (image.size.height-side)/2, side, side);
                CGImageRef square = CGImageCreateWithImageInRect(image.CGImage, CGRectApplyAffineTransform(rect,CGAffineTransformMakeScale(image.scale,image.scale)));
                if (!square) return;
                item.customImage = [UIImage imageWithCGImage:square];
                CGImageRelease(square);
                [live configureWithItem:item];
            });
        });
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (![self.account isEqual:CSGroupCurrentAccountID()]) return;
    if (!path.row) { [self.navigationController popViewControllerAnimated:YES]; return; }
    WESessionTabItem *tab = self.tabs[path.row];
    CSCalendarImageSettingsViewController *editor = [[CSCalendarImageSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    editor.group = tab;
    editor.preferences = [[CSCalendarProfile alloc] initWithDefaults:NSUserDefaults.standardUserDefaults account:self.account tab:tab.tabId];
    [self.navigationController pushViewController:editor animated:YES];
}
@end
