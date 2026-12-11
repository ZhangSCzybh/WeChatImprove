#import "CSInputTextStyle.h"
#import "CSInputTextDimensions.h"
#import "CSInputTextGesturePreferences.h"
#import "CSInputTextSettingsViewController.h"
#import <UIKit/UIKit.h>

// UserDefaults Key常量
static NSString * const kInputTextEnabledKey = @"com.wechat.enhance.inputText.enabled";
static NSString * const kInputTextContentKey = @"com.wechat.enhance.inputText.content";
static NSString * const kInputTextColorKey = @"com.wechat.enhance.inputText.color";
static NSString * const kInputTextAlphaKey = @"com.wechat.enhance.inputText.alpha";
static NSString * const kInputTextFontSizeKey = @"com.wechat.enhance.inputText.fontSize";
static NSString * const kInputTextBoldKey = @"com.wechat.enhance.inputText.bold";
// 默认值
static NSString * const kDefaultInputText = @"我爱你呀";
static CGFloat const kDefaultFontSize = 15.0f;
static CGFloat const kDefaultTextAlpha = 0.5f;
@interface CSInputTextSettingsViewController ()
@property(nonatomic, strong) CSSettingItem *backgroundColorItem;
@property(nonatomic, strong) CSSettingItem *voicePlaceholderItem;
@property(nonatomic, strong) UIColor *inputBackgroundColor;
@property(nonatomic, copy) NSString *colorPickerKey;
@property(nonatomic) BOOL colorPickerChanged;
@end

@implementation CSInputTextSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    // 设置导航标题
    self.title = @"文本占位";

    // 设置UI样式
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);

    // 注册设置单元格
    [CSSettingTableViewCell registerToTableView:self.tableView];

    // 加载保存的颜色
    [self loadSavedColors];

    // 设置数据
    [self setupData];
}

- (void)loadSavedColors {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSError *error = nil;

    // 加载文字颜色
    NSData *textColorData = [defaults objectForKey:kInputTextColorKey];
    if (textColorData) {
        self.textColor = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIColor class] fromData:textColorData error:&error];
        if (error || !self.textColor) {
            // 处理错误并使用默认值
            NSLog(@"解档文字颜色时出错: %@", error);
            self.textColor = [UIColor colorWithWhite:0.5 alpha:kDefaultTextAlpha];
            error = nil;
        }
    } else {
        // 默认灰色
        self.textColor = [UIColor colorWithWhite:0.5 alpha:kDefaultTextAlpha];
    }

    id backgroundData = [defaults objectForKey:CSInputTextBackgroundColorKey];
    self.inputBackgroundColor = nil;
    if ([backgroundData isKindOfClass:NSData.class] && [backgroundData length] <= 1048576) {
        @try {
            self.inputBackgroundColor = [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:backgroundData error:NULL];
        } @catch (__unused NSException *exception) {}
    }
}

- (void)setupData {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    // 基本设置组
    __weak typeof(self) weakSelf = self; // 使用弱引用避免循环引用

    // 显示占位文本开关
    CSSettingItem *enableItem = [CSSettingItem switchItemWithTitle:@"启用输入框占位"
                                                         iconName:@"text.bubble"
                                                        iconColor:[UIColor systemBlueColor]
                                                      switchValue:[defaults boolForKey:kInputTextEnabledKey]
                                                valueChangedBlock:^(BOOL isOn) {
        [defaults setBool:isOn forKey:kInputTextEnabledKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();

        // 重新构建菜单并刷新整个表格
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];

    self.backgroundColorItem = [CSSettingItem itemWithTitle:@"输入栏背景色"
                                                  iconName:@"paintpalette"
                                                 iconColor:UIColor.systemIndigoColor
                                                    detail:self.inputBackgroundColor ? @"" : @"跟随微信"];
    CSSettingSection *basicSection = [CSSettingSection sectionWithHeader:@"基本设置" items:@[enableItem, self.backgroundColorItem]];

    // 判断是否启用了功能
    BOOL isInputTextEnabled = [defaults boolForKey:kInputTextEnabledKey];
    NSMutableArray *sectionsArray = [NSMutableArray arrayWithObject:basicSection];

    // Input gestures are independent of placeholder and border appearance.
    CSSettingItem *gestureEnabledItem = [CSSettingItem switchItemWithTitle:@"启用输入框滑动"
                                                                iconName:@"hand.draw"
                                                               iconColor:UIColor.systemTealColor
                                                             switchValue:CSInputTextGesturePreferences.enabled
                                                       valueChangedBlock:^(BOOL isOn) {
        [CSInputTextGesturePreferences setEnabled:isOn];
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];
    NSMutableArray *gestureItems = [NSMutableArray arrayWithObject:gestureEnabledItem];
    if (CSInputTextGesturePreferences.enabled) {
        [gestureItems addObject:[CSSettingItem itemWithTitle:@"左滑输入框"
                                                   iconName:@"arrow.left"
                                                  iconColor:UIColor.systemPurpleColor
                                                     detail:[CSInputTextGesturePreferences titleForAction:
                                                             [CSInputTextGesturePreferences actionForKey:CSInputTextGestureLeftActionKey]]]];
        [gestureItems addObject:[CSSettingItem itemWithTitle:@"右滑输入框"
                                                   iconName:@"arrow.right"
                                                  iconColor:UIColor.systemBlueColor
                                                     detail:[CSInputTextGesturePreferences titleForAction:
                                                             [CSInputTextGesturePreferences actionForKey:CSInputTextGestureRightActionKey]]]];
    }
    [sectionsArray addObject:[CSSettingSection sectionWithHeader:@"输入框滑动" items:gestureItems]];

    id savedText = [defaults objectForKey:kInputTextContentKey];
    CSSettingItem *textContentItem = [CSSettingItem itemWithTitle:@"输入框占位文本"
                                                       iconName:@"text.quote"
                                                      iconColor:UIColor.systemGreenColor
                                                         detail:[savedText isKindOfClass:NSString.class] && [savedText length] ? savedText : kDefaultInputText];
    NSString *voiceText = CSInputTextVoicePlaceholder([defaults objectForKey:CSInputTextVoicePlaceholderKey]);
    self.voicePlaceholderItem = [CSSettingItem itemWithTitle:@"语音占位文本"
                                                     iconName:@"waveform"
                                                    iconColor:UIColor.systemBlueColor
                                                       detail:voiceText ?: @"跟随微信"];
    [sectionsArray addObject:[CSSettingSection sectionWithHeader:@"内容设置" items:@[textContentItem, self.voicePlaceholderItem]]];

    if (isInputTextEnabled || voiceText.length>0) {
        // 添加样式设置组
        CSSettingItem *boldFontItem = [CSSettingItem switchItemWithTitle:@"占位文本粗体字"
                                                            iconName:@"bold"
                                                           iconColor:[UIColor systemOrangeColor]
                                                         switchValue:[defaults boolForKey:kInputTextBoldKey]
                                                   valueChangedBlock:^(BOOL isOn) {
            [defaults setBool:isOn forKey:kInputTextBoldKey];
            [defaults synchronize];
            CSInputTextStylePreferencesChanged();
        }];

        CSSettingSection *styleSection = [CSSettingSection sectionWithHeader:@"样式设置"
                                                                   items:@[boldFontItem]];

        [sectionsArray addObject:styleSection];

        // 添加高级样式设置组
        CGFloat savedFontSize = [defaults floatForKey:kInputTextFontSizeKey];
        if (savedFontSize <= 0) {
            savedFontSize = kDefaultFontSize;
        }

        CSSettingItem *fontSizeItem = [CSSettingItem itemWithTitle:@"占位文字体大小"
                                                       iconName:@"textformat.size"
                                                      iconColor:[UIColor systemOrangeColor]
                                                        detail:[NSString stringWithFormat:@"%.1f", savedFontSize]];

        CSSettingItem *textColorItem = [CSSettingItem itemWithTitle:@"占位文颜色选择"
                                                        iconName:@"paintbrush.fill"
                                                       iconColor:[UIColor systemRedColor]
                                                         detail:@""];

        CGFloat savedTextAlpha = [defaults floatForKey:kInputTextAlphaKey];
        if (savedTextAlpha == 0 && ![defaults objectForKey:kInputTextAlphaKey]) {
            savedTextAlpha = kDefaultTextAlpha;
        }

        CSSettingItem *textAlphaItem = [CSSettingItem itemWithTitle:@"占位文字透明度"
                                                        iconName:@"slider.horizontal.3"
                                                       iconColor:[UIColor systemTealColor]
                                                         detail:[NSString stringWithFormat:@"%.1f", savedTextAlpha]];

        CSSettingSection *advancedStyleSection = [CSSettingSection sectionWithHeader:@"高级样式"
                                                                   items:@[fontSizeItem,
                                                                          textColorItem,
                                                                          textAlphaItem]];

        [sectionsArray addObject:advancedStyleSection];
    }

    // 设置最终的sections数组
    self.sections = sectionsArray;
}

#pragma mark - UITableViewDataSource

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:[CSSettingTableViewCell reuseIdentifier]];

    // 获取当前项数据并配置cell
    CSSettingItem *item = self.sections[indexPath.section].items[indexPath.row];

    // 获取当前部分的头部标题
    NSString *sectionHeader = self.sections[indexPath.section].header;

    // 为颜色项提前处理，覆盖detail值
    if ([sectionHeader isEqualToString:@"高级样式"] && indexPath.row == 1) { // 文字颜色
        item.detail = @"";
    }

    [cell configureWithItem:item];
    if (item == self.backgroundColorItem) {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        if (self.inputBackgroundColor) {
            [self addColorIndicator:cell forColor:self.inputBackgroundColor alpha:CGColorGetAlpha(self.inputBackgroundColor.CGColor)];
        }
        return cell;
    }
    if (item == self.voicePlaceholderItem) {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    // 为所有可调整选项添加披露指示器
    if ([sectionHeader isEqualToString:@"内容设置"] ||
        [sectionHeader isEqualToString:@"高级样式"] ||
        ([sectionHeader isEqualToString:@"输入框滑动"] && indexPath.row > 0)) {

        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;

        // 为颜色项添加颜色预览指示器
        if ([sectionHeader isEqualToString:@"高级样式"] && indexPath.row == 1) { // 文字颜色
            [self addColorIndicator:cell forColor:self.textColor alpha:[self getTextAlpha]];
        }
    }

    return cell;
}


// 为颜色项添加颜色预览指示器
- (void)addColorIndicator:(CSSettingTableViewCell *)cell forColor:(UIColor *)color alpha:(CGFloat)alpha {
    // 创建颜色指示器
    UIView *colorIndicator = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
    colorIndicator.layer.cornerRadius = 11;
    colorIndicator.layer.borderWidth = 1;
    colorIndicator.layer.borderColor = [UIColor systemGray4Color].CGColor;

    // 使用实际颜色及透明度
    if (color) {
        colorIndicator.backgroundColor = [color colorWithAlphaComponent:alpha];
    } else {
        colorIndicator.backgroundColor = [UIColor colorWithWhite:0.5 alpha:alpha];
    }

    // 设置为accessoryView之前的视图，保持倒三角
    UIView *accessoryContainer = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 30, 30)];
    [accessoryContainer addSubview:colorIndicator];
    colorIndicator.center = CGPointMake(15, 15);

    cell.accessoryView = accessoryContainer;
}

// 获取文字透明度
- (CGFloat)getTextAlpha {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat textAlpha = [defaults floatForKey:kInputTextAlphaKey];
    if (textAlpha == 0 && ![defaults objectForKey:kInputTextAlphaKey]) {
        textAlpha = kDefaultTextAlpha;
    }
    return textAlpha;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section].header;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {

    // 获取当前部分的头部标题
    NSString *sectionHeader = self.sections[section].header;

    if ([sectionHeader isEqualToString:@"输入框滑动"]) {
        return @"在输入框内左右滑执行操作，默认禁用。清空、复制、剪切作用于全部内容；粘贴作用于光标或选区。输入法选词时不触发。";
    } else if ([sectionHeader isEqualToString:@"内容设置"]) {
        return @"输入框占位需开启上方开关；语音占位留空时跟随微信。";
    } else if ([sectionHeader isEqualToString:@"样式设置"]) {
        return @"样式同时用于输入框和语音占位文本。";
    } else if ([sectionHeader isEqualToString:@"高级样式"]) {
        return @"设置字号、颜色与透明度。";
    }

    return nil;
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    // 获取当前部分的头部标题
    NSString *sectionHeader = self.sections[indexPath.section].header;
    CSSettingItem *item = self.sections[indexPath.section].items[indexPath.row];

    // 根据部分标题判断
    if (item == self.backgroundColorItem) {
        [self showBackgroundColorOptions];
    } else if (item == self.voicePlaceholderItem) {
        [self showInputTextAlertForVoice:YES];
    } else if ([sectionHeader isEqualToString:@"输入框滑动"] && indexPath.row > 0) {
        [self showInputGestureActionPickerAtIndexPath:indexPath];
    } else if ([sectionHeader isEqualToString:@"内容设置"] && indexPath.row == 0) {
        [self showInputTextAlertForVoice:NO];
    } else if ([sectionHeader isEqualToString:@"高级样式"]) {
        switch (indexPath.row) {
            case 0: // 字体大小
                [self showFontSizeInputAlert];
                break;
            case 1: // 文字颜色
                [self showColorPicker:self.textColor key:kInputTextColorKey title:@"选择文字颜色"];
                break;
            case 2: // 文字透明度
                [self showAlphaInputAlert];
                break;
        }
    }
}

#pragma mark - 辅助方法

- (void)showInputGestureActionPickerAtIndexPath:(NSIndexPath *)indexPath {
    NSString *key = indexPath.row == 1 ? CSInputTextGestureLeftActionKey : CSInputTextGestureRightActionKey;
    NSString *title = indexPath.row == 1 ? @"左滑输入框" : @"右滑输入框";
    CSInputTextGestureAction current = [CSInputTextGesturePreferences actionForKey:key];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                 message:@"请选择滑动后执行的操作"
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSInteger value = CSInputTextGestureActionDisabled; value <= CSInputTextGestureActionSend; value++) {
        CSInputTextGestureAction action = (CSInputTextGestureAction)value;
        NSString *actionTitle = [CSInputTextGesturePreferences titleForAction:action];
        if (action == current) actionTitle = [actionTitle stringByAppendingString:@" ✓"];
        [alert addAction:[UIAlertAction actionWithTitle:actionTitle style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *selected) {
            [CSInputTextGesturePreferences setAction:action forKey:key];
            [weakSelf setupData];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *popover = alert.popoverPresentationController;
    if (popover) {
        popover.sourceView = self.tableView;
        popover.sourceRect = [self.tableView rectForRowAtIndexPath:indexPath];
    }
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showInputTextAlertForVoice:(BOOL)voice {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *key = voice ? CSInputTextVoicePlaceholderKey : kInputTextContentKey;
    id stored = [defaults objectForKey:key];
    NSString *currentText = voice ? CSInputTextVoicePlaceholder(stored) : ([stored isKindOfClass:NSString.class] ? stored : kDefaultInputText);
    NSString *title = voice ? @"语音占位文本" : @"设置占位文本";
    NSString *message = voice ? @"设置语音按钮文字，留空跟随微信。" : @"请输入要在输入框中显示的文本";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.text = currentText;
        textField.placeholder = voice ? @"按住说话" : @"请输入文本";
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *inputValue = weakAlert.textFields.firstObject.text;
        if (voice) inputValue = CSInputTextVoicePlaceholder(inputValue);
        if (inputValue.length) [defaults setObject:inputValue forKey:key];
        else if (voice) [defaults removeObjectForKey:key];
        else return;
        CSInputTextStylePreferencesChanged();
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }]];

    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showFontSizeInputAlert {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat currentFontSize = [defaults floatForKey:kInputTextFontSizeKey];
    if (currentFontSize <= 0) currentFontSize = kDefaultFontSize;

    NSString *currentValue = [NSString stringWithFormat:@"%.1f", currentFontSize];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置字体大小"
                                                                   message:@"请输入字体大小（建议范围：12.0-18.0）"
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.keyboardType = UIKeyboardTypeDecimalPad;
        textField.text = currentValue;
        textField.placeholder = @"请输入数字";
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *inputValue = alert.textFields.firstObject.text;
        CGFloat fontSize = [inputValue floatValue];

        // 确保字体大小在合理范围内
        if (fontSize < 10.0) fontSize = 10.0;
        if (fontSize > 20.0) fontSize = 20.0;

        // 保存设置
        [defaults setFloat:fontSize forKey:kInputTextFontSizeKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();

        // 更新UI
        // 找到高级样式组的索引
        for (NSUInteger i = 0; i < self.sections.count; i++) {
            CSSettingSection *section = self.sections[i];
            if ([section.header isEqualToString:@"高级样式"]) {
                CSSettingItem *fontSizeItem = section.items[0];
                fontSizeItem.detail = [NSString stringWithFormat:@"%.1f", fontSize];
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:i] withRowAnimation:UITableViewRowAnimationNone];
                break;
            }
        }
    }]];

    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showAlphaInputAlert {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat currentAlpha = [defaults floatForKey:kInputTextAlphaKey];
    if (currentAlpha == 0 && ![defaults objectForKey:kInputTextAlphaKey]) {
        currentAlpha = kDefaultTextAlpha;
    }

    NSString *currentValue = [NSString stringWithFormat:@"%.1f", currentAlpha];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置文字透明度"
                                                                   message:@"请输入透明度（范围：0.0-1.0）"
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.keyboardType = UIKeyboardTypeDecimalPad;
        textField.text = currentValue;
        textField.placeholder = @"请输入0.0-1.0之间的数字";
    }];

    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *inputValue = alert.textFields.firstObject.text;
        CGFloat alpha = [inputValue floatValue];

        // 确保透明度在合理范围内
        if (alpha < 0.0) alpha = 0.0;
        if (alpha > 1.0) alpha = 1.0;

        // 保存设置
        [defaults setFloat:alpha forKey:kInputTextAlphaKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();

        // 更新UI
        // 找到高级样式组的索引
        for (NSUInteger i = 0; i < self.sections.count; i++) {
            CSSettingSection *section = self.sections[i];
            if ([section.header isEqualToString:@"高级样式"]) {
                CSSettingItem *alphaItem = section.items[2];
                alphaItem.detail = [NSString stringWithFormat:@"%.1f", alpha];
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:i] withRowAnimation:UITableViewRowAnimationNone];
                break;
            }
        }
    }]];

    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showBackgroundColorOptions {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"输入栏背景色"
                                                                   message:@"设置输入栏与底部安全区域的背景色。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"选择颜色" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        [weakSelf showColorPicker:weakSelf.inputBackgroundColor ?: UIColor.secondarySystemBackgroundColor
                              key:CSInputTextBackgroundColorKey title:@"选择输入栏背景色"];
    }]];
    if (self.inputBackgroundColor) {
        [alert addAction:[UIAlertAction actionWithTitle:@"恢复默认" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [NSUserDefaults.standardUserDefaults removeObjectForKey:CSInputTextBackgroundColorKey];
            weakSelf.inputBackgroundColor = nil;
            CSInputTextStylePreferencesChanged();
            [weakSelf setupData];
            [weakSelf.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showColorPicker:(UIColor *)initialColor key:(NSString *)key title:(NSString *)title {
    UIColorPickerViewController *colorPicker = [[UIColorPickerViewController alloc] init];
    self.colorPickerKey = key;
    self.colorPickerChanged = NO;
    colorPicker.delegate = self;
    colorPicker.selectedColor = initialColor ?: UIColor.blackColor;
    colorPicker.supportsAlpha = YES;
    colorPicker.title = title;
    [self presentViewController:colorPicker animated:YES completion:nil];
}

- (void)updateColor:(UIColor *)color forKey:(NSString *)key {
    if ([key isEqualToString:kInputTextColorKey]) self.textColor = color;
    else if ([key isEqualToString:CSInputTextBackgroundColorKey]) self.inputBackgroundColor = color;
}

#pragma mark - UIColorPickerViewControllerDelegate

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController {
    NSString *key = self.colorPickerKey;
    self.colorPickerKey = nil;
    if (!key || ([key isEqualToString:CSInputTextBackgroundColorKey] && !self.colorPickerChanged)) return;
    UIColor *color = viewController.selectedColor;
    NSError *error = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:color requiringSecureCoding:YES error:&error];
    if (data && !error) {
        [NSUserDefaults.standardUserDefaults setObject:data forKey:key];
        [self updateColor:color forKey:key];
        CSInputTextStylePreferencesChanged();
    } else {
        [self loadSavedColors];
    }
    [self setupData];
    [self.tableView reloadData];
}

- (void)colorPickerViewController:(__unused UIColorPickerViewController *)viewController
                  didSelectColor:(UIColor *)color continuously:(__unused BOOL)continuously {
    if (!self.colorPickerKey) return;
    self.colorPickerChanged = YES;
    [self updateColor:color forKey:self.colorPickerKey];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    // 使用secondarySystemGroupedBackgroundColor来获得正确的深色模式下的背景色
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];

    // 配置选中状态的背景色
    UIView *selectedBackgroundView = [[UIView alloc] init];
    selectedBackgroundView.backgroundColor = [UIColor tertiarySystemGroupedBackgroundColor];
    cell.selectedBackgroundView = selectedBackgroundView;
}

@end
