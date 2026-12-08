#import "CSInputTextStyle.h"
#import "CSInputTextDimensions.h"
#import "CSInputTextGesturePreferences.h"
#import "CSInputTextSettingsViewController.h"
#import "CSInputTextPreviewView.h"
#import "CSSettingsPreviewCell.h"
#import <UIKit/UIKit.h>

// UserDefaults Key常量
static NSString * const kInputTextEnabledKey = @"com.wechat.enhance.inputText.enabled";
static NSString * const kInputTextContentKey = @"com.wechat.enhance.inputText.content";
static NSString * const kInputTextColorKey = @"com.wechat.enhance.inputText.color";
static NSString * const kInputTextAlphaKey = @"com.wechat.enhance.inputText.alpha";
static NSString * const kInputTextFontSizeKey = @"com.wechat.enhance.inputText.fontSize";
static NSString * const kInputTextBoldKey = @"com.wechat.enhance.inputText.bold";
static NSString * const kInputTextRoundedCornersKey = @"com.wechat.enhance.inputText.roundedCorners";
// 添加圆角大小设置键
static NSString * const kInputTextCornerRadiusKey = @"com.wechat.enhance.inputText.cornerRadius";
// 添加边框相关设置键
static NSString * const kInputTextBorderEnabledKey = @"com.wechat.enhance.inputText.border.enabled";
static NSString * const kInputTextBorderWidthKey = @"com.wechat.enhance.inputText.border.width";
static NSString * const kInputTextBorderColorKey = @"com.wechat.enhance.inputText.border.color";

// 默认值
static NSString * const kDefaultInputText = @"我爱你呀";
static CGFloat const kDefaultFontSize = 15.0f;
static CGFloat const kDefaultTextAlpha = 0.5f;
// 输入框圆角大小默认值
static CGFloat const kDefaultCornerRadius = 18.0f;
// 输入框边框默认值
static CGFloat const kDefaultBorderWidth = 1.0f;

static double CSInputDimensionValue(NSString *key, id value) {
    if ([key isEqualToString:CSInputTextWidthPercentKey]) return CSInputTextWidthPercent(value);
    if ([key isEqualToString:CSInputTextBaseHeightKey]) return CSInputTextBaseHeight(value);
    return CSInputTextIconSize(value);
}

static double CSInputDimensionFromText(NSString *text, NSString *key) {
    NSScanner *scanner = [NSScanner scannerWithString:text ?: @""];
    scanner.locale = NSLocale.currentLocale;
    double value = 0;
    if (![scanner scanDouble:&value] || !scanner.isAtEnd) return 0;
    return CSInputDimensionValue(key, @(value));
}

static NSString *CSInputDimensionText(double value) {
    return [NSNumberFormatter localizedStringFromNumber:@(value) numberStyle:NSNumberFormatterDecimalStyle];
}

@interface CSInputTextSettingsViewController ()
@property(nonatomic, strong) CSSettingItem *previewItem;
@property(nonatomic, strong) CSInputTextPreviewView *stylePreview;
@property(nonatomic, strong) CSSettingItem *backgroundColorItem;
@property(nonatomic, strong) CSSettingItem *inputWidthItem, *inputHeightItem;
@property(nonatomic, strong) CSSettingItem *voicePlaceholderItem;
@property(nonatomic, copy) NSArray<CSSettingItem *> *iconSizeItems;
@property(nonatomic, strong) UIColor *inputBackgroundColor;
@property(nonatomic, copy) NSString *colorPickerKey;
@property(nonatomic) BOOL colorPickerChanged;
@property(nonatomic) BOOL liquidGlassEnabled;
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
    [self.tableView registerClass:CSSettingsPreviewCell.class forCellReuseIdentifier:CSSettingsPreviewCell.reuseIdentifier];
    
    // 加载保存的颜色
    [self loadSavedColors];
    
    // 设置数据
    [self setupData];
}

- (void)refreshInputPreview {
    [self.stylePreview reloadWithDefaults:NSUserDefaults.standardUserDefaults
                                textColor:self.textColor
                              borderColor:self.borderColor
                          backgroundColor:self.inputBackgroundColor];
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
    
    // 加载边框颜色
    NSData *borderColorData = [defaults objectForKey:kInputTextBorderColorKey];
    if (borderColorData) {
        self.borderColor = [NSKeyedUnarchiver unarchivedObjectOfClass:[UIColor class] fromData:borderColorData error:&error];
        if (error || !self.borderColor) {
            // 处理错误并使用默认值
            NSLog(@"解档边框颜色时出错: %@", error);
            self.borderColor = [UIColor systemGrayColor];
        }
    } else {
        // 默认边框颜色为系统灰色
        self.borderColor = [UIColor systemGrayColor];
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
    self.liquidGlassEnabled = [defaults boolForKey:CSInputTextLiquidGlassEnabledKey];
    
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
        [weakSelf refreshInputPreview];
        
        // 重新构建菜单并刷新整个表格
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];
    
    // 输入框圆角开关
    CSSettingItem *roundedCornersItem = [CSSettingItem switchItemWithTitle:@"启用输入框圆角" 
                                                          iconName:@"rectangle.roundedtop" 
                                                         iconColor:[UIColor systemPurpleColor] 
                                                       switchValue:[defaults boolForKey:kInputTextRoundedCornersKey]
                                                 valueChangedBlock:^(BOOL isOn) {
        [defaults setBool:isOn forKey:kInputTextRoundedCornersKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();
        [weakSelf refreshInputPreview];
        
        // 重新构建菜单并刷新整个表格
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];
    
    // 输入框边框开关
    CSSettingItem *borderEnabledItem = [CSSettingItem switchItemWithTitle:@"启用输入框边框" 
                                                          iconName:@"rectangle" 
                                                         iconColor:[UIColor systemOrangeColor] 
                                                       switchValue:[defaults boolForKey:kInputTextBorderEnabledKey]
                                                 valueChangedBlock:^(BOOL isOn) {
        [defaults setBool:isOn forKey:kInputTextBorderEnabledKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();
        [weakSelf refreshInputPreview];
        
        // 重新构建菜单并刷新整个表格
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];
    
    CSSettingItem *glassItem = [CSSettingItem switchItemWithTitle:@"启用输入区液态玻璃"
                                                       iconName:@"capsule"
                                                      iconColor:UIColor.systemCyanColor
                                                    switchValue:self.liquidGlassEnabled
                                              valueChangedBlock:^(BOOL isOn) {
        [defaults setBool:isOn forKey:CSInputTextLiquidGlassEnabledKey];
        CSInputTextStylePreferencesChanged();
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    }];
    self.backgroundColorItem = [CSSettingItem itemWithTitle:@"输入栏背景色"
                                                  iconName:@"paintpalette"
                                                 iconColor:UIColor.systemIndigoColor
                                                    detail:self.inputBackgroundColor ? @"" : @"跟随微信"];
    NSMutableArray *basicItems = [NSMutableArray arrayWithArray:@[enableItem, glassItem, self.backgroundColorItem, roundedCornersItem]];
    if (!self.liquidGlassEnabled) [basicItems addObject:borderEnabledItem];
    CSSettingSection *basicSection = [CSSettingSection sectionWithHeader:@"基本设置" items:basicItems];
    
    // 判断是否启用了功能
    BOOL isInputTextEnabled = [defaults boolForKey:kInputTextEnabledKey];
    BOOL isRoundedCornersEnabled = [defaults boolForKey:kInputTextRoundedCornersKey];
    BOOL isBorderEnabled = !self.liquidGlassEnabled && [defaults boolForKey:kInputTextBorderEnabledKey];
    
    // 准备可能的section数组
    if (!self.stylePreview) self.stylePreview=[CSInputTextPreviewView new];
    self.previewItem=[CSSettingItem itemWithTitle:@"样式预览" iconName:nil iconColor:nil detail:nil];
    NSMutableArray *sectionsArray = [NSMutableArray arrayWithObjects:basicSection,
        [CSSettingSection sectionWithHeader:@"样式预览" items:@[self.previewItem]],nil];
    [self refreshInputPreview];

    double inputWidth = CSInputTextWidthPercent([defaults objectForKey:CSInputTextWidthPercentKey]);
    double inputHeight = CSInputTextBaseHeight([defaults objectForKey:CSInputTextBaseHeightKey]);
    self.inputWidthItem = [CSSettingItem itemWithTitle:@"输入框宽度"
                                              iconName:@"arrow.left.and.right"
                                             iconColor:UIColor.systemTealColor
                                                detail:inputWidth>0 ? [CSInputDimensionText(inputWidth) stringByAppendingString:@"%"] : @"跟随微信"];
    self.inputHeightItem = [CSSettingItem itemWithTitle:@"输入框基础高度"
                                               iconName:@"arrow.up.and.down"
                                              iconColor:UIColor.systemTealColor
                                                 detail:inputHeight>0 ? [CSInputDimensionText(inputHeight) stringByAppendingString:@" pt"] : @"跟随微信"];
    [sectionsArray addObject:[CSSettingSection sectionWithHeader:@"输入框尺寸" items:@[self.inputWidthItem, self.inputHeightItem]]];

    NSArray<NSString *> *iconSizeKeys = CSInputTextIconSizePreferences();
    NSArray<NSString *> *iconTitles = @[@"语音与键盘切换图标", @"麦克风图标", @"表情图标", @"加号图标"];
    NSArray<NSString *> *iconSymbols = @[@"keyboard", @"mic", @"face.smiling", @"plus.circle"];
    NSMutableArray<CSSettingItem *> *iconSizeItems = [NSMutableArray arrayWithCapacity:iconSizeKeys.count];
    for (NSUInteger index = 0; index < iconSizeKeys.count; index++) {
        double size = CSInputTextIconSize([defaults objectForKey:iconSizeKeys[index]]);
        NSString *detail = size>0 ? [CSInputDimensionText(size) stringByAppendingString:@" pt"] : @"跟随微信";
        [iconSizeItems addObject:[CSSettingItem itemWithTitle:iconTitles[index] iconName:iconSymbols[index]
                                                   iconColor:UIColor.systemTealColor detail:detail]];
    }
    self.iconSizeItems = iconSizeItems;
    [sectionsArray addObject:[CSSettingSection sectionWithHeader:@"输入栏图标大小" items:self.iconSizeItems]];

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
    
    // 如果启用了圆角，添加圆角设置组
    if (isRoundedCornersEnabled) {
        // 获取保存的圆角大小或默认值
        CGFloat savedCornerRadius = [defaults floatForKey:kInputTextCornerRadiusKey];
        if (savedCornerRadius <= 0) {
            savedCornerRadius = kDefaultCornerRadius;
        }
        
        // 添加圆角大小调整选项
        CSSettingItem *cornerRadiusItem = [CSSettingItem itemWithTitle:@"输入框圆角大小" 
                                                         iconName:@"slider.horizontal.below.rectangle" 
                                                        iconColor:[UIColor systemIndigoColor] 
                                                          detail:[NSString stringWithFormat:@"%.1f", savedCornerRadius]];
        
        // 创建圆角设置组
        CSSettingSection *cornerSection = [CSSettingSection sectionWithHeader:@"圆角设置" 
                                                                items:@[cornerRadiusItem]];
        
        [sectionsArray addObject:cornerSection];
    }
    
    // 如果启用了边框，添加边框设置组
    if (isBorderEnabled) {
        // 获取保存的边框宽度或默认值
        CGFloat savedBorderWidth = [defaults floatForKey:kInputTextBorderWidthKey];
        if (savedBorderWidth <= 0) {
            savedBorderWidth = kDefaultBorderWidth;
        }
        
        // 添加边框宽度调整选项
        CSSettingItem *borderWidthItem = [CSSettingItem itemWithTitle:@"输入框边框宽度" 
                                                         iconName:@"increase.indent" 
                                                        iconColor:[UIColor systemIndigoColor] 
                                                          detail:[NSString stringWithFormat:@"%.1f", savedBorderWidth]];
        
        // 添加边框颜色选项
        CSSettingItem *borderColorItem = [CSSettingItem itemWithTitle:@"输入框边框颜色" 
                                                        iconName:@"paintbrush.pointed" 
                                                       iconColor:[UIColor systemRedColor] 
                                                         detail:@""];
        
        // 创建边框设置组
        CSSettingSection *borderSection = [CSSettingSection sectionWithHeader:@"边框设置" 
                                                                items:@[borderWidthItem, borderColorItem]];
        
        [sectionsArray addObject:borderSection];
    }
    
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
            [weakSelf refreshInputPreview];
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
    if (self.sections[indexPath.section].items[indexPath.row]==self.previewItem) {
        CSSettingsPreviewCell *previewCell=[tableView dequeueReusableCellWithIdentifier:CSSettingsPreviewCell.reuseIdentifier forIndexPath:indexPath];
        NSString *caption = self.stylePreview.showsModeSelector ? @"切换打字或语音，预览输入框尺寸和样式" : @"示例输入栏，按聊天比例展示占位、圆角、边框和背景色";
        [previewCell configureWithPreview:self.stylePreview caption:caption];
        return previewCell;
    }
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:[CSSettingTableViewCell reuseIdentifier]];
    
    // 获取当前项数据并配置cell
    CSSettingItem *item = self.sections[indexPath.section].items[indexPath.row];
    
    // 获取当前部分的头部标题
    NSString *sectionHeader = self.sections[indexPath.section].header;
    
    // 为颜色项提前处理，覆盖detail值
    if ([sectionHeader isEqualToString:@"高级样式"] && indexPath.row == 1) { // 文字颜色
        item.detail = @"";
    } else if ([sectionHeader isEqualToString:@"边框设置"] && indexPath.row == 1) { // 边框颜色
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
    if (item == self.inputWidthItem || item == self.inputHeightItem || item == self.voicePlaceholderItem ||
        [self.iconSizeItems containsObject:item]) {
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    
    // 为所有可调整选项添加披露指示器
    if ([sectionHeader isEqualToString:@"圆角设置"] || 
        [sectionHeader isEqualToString:@"边框设置"] ||
        [sectionHeader isEqualToString:@"内容设置"] || 
        [sectionHeader isEqualToString:@"高级样式"] ||
        ([sectionHeader isEqualToString:@"输入框滑动"] && indexPath.row > 0)) {
        
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        
        // 为颜色项添加颜色预览指示器
        if ([sectionHeader isEqualToString:@"高级样式"] && indexPath.row == 1) { // 文字颜色
            [self addColorIndicator:cell forColor:self.textColor alpha:[self getTextAlpha]];
        } else if ([sectionHeader isEqualToString:@"边框设置"] && indexPath.row == 1) { // 边框颜色
            [self addColorIndicator:cell forColor:self.borderColor alpha:1.0]; // 边框一般不透明
        }
    }
    
    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.sections[indexPath.section].items[indexPath.row]==self.previewItem) return self.stylePreview.preferredRowHeight;
    return tableView.rowHeight;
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
    if (section == 0) {
        return self.liquidGlassEnabled ? @"液态玻璃使用材质自带的边缘。关闭后恢复已保存的边框设置。" : nil;
    }
    
    // 获取当前部分的头部标题
    NSString *sectionHeader = self.sections[section].header;
    
    if ([sectionHeader isEqualToString:@"输入框滑动"]) {
        return @"在当前聊天输入框内单指左滑或右滑执行操作。清空、复制、剪切针对全部输入内容；粘贴插入光标处或替换选区；发送等同点击微信发送按钮。输入法选词期间不触发，左右滑默认禁用。";
    } else if ([sectionHeader isEqualToString:@"输入框尺寸"]) {
        return @"宽度按两侧按钮之间的可用空间计算。基础高度适用于单行输入和按住说话，文字换行时输入框仍会自动增高。";
    } else if ([sectionHeader isEqualToString:@"输入栏图标大小"]) {
        return @"分别设置四个图标的大小，支持 16–36 pt。点击区域沿用微信的按钮范围。";
    } else if ([sectionHeader isEqualToString:@"圆角设置"]) {
        return @"调整输入框圆角的大小，数值越大圆角越明显";
    } else if ([sectionHeader isEqualToString:@"边框设置"]) {
        return @"自定义输入框边框的宽度和颜色";
    } else if ([sectionHeader isEqualToString:@"内容设置"]) {
        return @"输入框占位文本需开启「启用输入框占位」。语音占位文本留空时跟随微信。";
    } else if ([sectionHeader isEqualToString:@"样式设置"]) {
        return @"样式设置和高级样式会同时用于已启用的输入框占位文本与自定义语音占位文本。";
    } else if ([sectionHeader isEqualToString:@"高级样式"]) {
        return @"进一步自定义文本的外观";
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
    } else if (item == self.inputWidthItem) {
        [self showDimensionInputAlertForItem:item key:CSInputTextWidthPercentKey
                                     message:@"输入 50–100。100 表示使用两侧按钮之间的全部可用宽度。"];
    } else if (item == self.inputHeightItem) {
        [self showDimensionInputAlertForItem:item key:CSInputTextBaseHeightKey
                                     message:@"输入 30–64 pt。此高度用于单行输入和按住说话。"];
    } else if ([sectionHeader isEqualToString:@"输入栏图标大小"]) {
        [self showDimensionInputAlertForItem:item key:CSInputTextIconSizePreferences()[indexPath.row]
                                     message:@"输入 16–36 pt。"];
    } else if ([sectionHeader isEqualToString:@"输入框滑动"] && indexPath.row > 0) {
        [self showInputGestureActionPickerAtIndexPath:indexPath];
    } else if ([sectionHeader isEqualToString:@"圆角设置"] && indexPath.row == 0) {
        [self showCornerRadiusInputAlert];
    } else if ([sectionHeader isEqualToString:@"边框设置"]) {
        if (indexPath.row == 0) { // 边框宽度
            [self showBorderWidthInputAlert];
        } else if (indexPath.row == 1) { // 边框颜色
            [self showColorPicker:self.borderColor key:kInputTextBorderColorKey title:@"选择边框颜色"];
        }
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

- (void)showDimensionInputAlertForItem:(CSSettingItem *)item key:(NSString *)key message:(NSString *)message {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    id stored = [defaults objectForKey:key];
    double current = CSInputDimensionValue(key, stored);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:item.title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeDecimalPad;
        field.placeholder = @"跟随微信";
        if (current>0) field.text = CSInputDimensionText(current);
    }];
    __weak typeof(self) weakSelf = self;
    UITextField *field = alert.textFields.firstObject;
    __weak UITextField *weakField = field;
    void (^reload)(void) = ^{
        CSInputTextStylePreferencesChanged();
        [weakSelf setupData];
        [weakSelf.tableView reloadData];
    };
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        double value = CSInputDimensionFromText(weakField.text, key);
        if (value<=0) return;
        [defaults setDouble:value forKey:key];
        reload();
    }];
    save.enabled = current>0;
    __weak UIAlertAction *weakSave = save;
    [field addAction:[UIAction actionWithHandler:^(__unused UIAction *action) {
        weakSave.enabled = CSInputDimensionFromText(weakField.text, key)>0;
    }] forControlEvents:UIControlEventEditingChanged];
    if (stored) {
        [alert addAction:[UIAlertAction actionWithTitle:@"跟随微信" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [defaults removeObjectForKey:key];
            reload();
        }]];
    }
    [alert addAction:save];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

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
    NSString *message = voice ? @"请输入语音按钮在空闲时显示的文字。留空恢复微信默认文字。" : @"请输入要在输入框中显示的文本";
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
        [self refreshInputPreview];
        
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
        [self refreshInputPreview];
        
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
                                                                   message:@"调整输入栏和底部安全区域的底色，覆盖输入框及两侧按钮下方。"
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

- (void)updatePreviewColor:(UIColor *)color forKey:(NSString *)key {
    if ([key isEqualToString:kInputTextColorKey]) self.textColor = color;
    else if ([key isEqualToString:kInputTextBorderColorKey]) self.borderColor = color;
    else if ([key isEqualToString:CSInputTextBackgroundColorKey]) self.inputBackgroundColor = color;
    [self refreshInputPreview];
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
        [self updatePreviewColor:color forKey:key];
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
    [self updatePreviewColor:color forKey:self.colorPickerKey];
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    // 使用secondarySystemGroupedBackgroundColor来获得正确的深色模式下的背景色
    cell.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    
    // 配置选中状态的背景色
    UIView *selectedBackgroundView = [[UIView alloc] init];
    selectedBackgroundView.backgroundColor = [UIColor tertiarySystemGroupedBackgroundColor];
    cell.selectedBackgroundView = selectedBackgroundView;
}

// 添加圆角大小设置对话框
- (void)showCornerRadiusInputAlert {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat currentRadius = [defaults floatForKey:kInputTextCornerRadiusKey];
    if (currentRadius <= 0) currentRadius = kDefaultCornerRadius;
    
    NSString *currentValue = [NSString stringWithFormat:@"%.1f", currentRadius];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置圆角大小"
                                                                   message:@"请输入圆角大小（建议范围：5.0-25.0）"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.keyboardType = UIKeyboardTypeDecimalPad;
        textField.text = currentValue;
        textField.placeholder = @"请输入数字";
    }];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *inputValue = alert.textFields.firstObject.text;
        CGFloat radius = [inputValue floatValue];
        
        // 确保圆角大小在合理范围内
        if (radius < 1.0) radius = 1.0;
        if (radius > 30.0) radius = 30.0;
        
        // 保存设置
        [defaults setFloat:radius forKey:kInputTextCornerRadiusKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();
        [self refreshInputPreview];
        
        // 更新UI
        // 找到圆角设置组的索引
        for (NSUInteger i = 0; i < self.sections.count; i++) {
            CSSettingSection *section = self.sections[i];
            if ([section.header isEqualToString:@"圆角设置"]) {
                CSSettingItem *cornerRadiusItem = section.items[0];
                cornerRadiusItem.detail = [NSString stringWithFormat:@"%.1f", radius];
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:i] withRowAnimation:UITableViewRowAnimationNone];
                break;
            }
        }
    }]];
    
    [self presentViewController:alert animated:YES completion:nil];
}

// 添加边框宽度设置对话框
- (void)showBorderWidthInputAlert {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    CGFloat currentWidth = [defaults floatForKey:kInputTextBorderWidthKey];
    if (currentWidth <= 0) currentWidth = kDefaultBorderWidth;
    
    NSString *currentValue = [NSString stringWithFormat:@"%.1f", currentWidth];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"设置边框宽度"
                                                                   message:@"请输入边框宽度（建议范围：0.5-3.0）"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.keyboardType = UIKeyboardTypeDecimalPad;
        textField.text = currentValue;
        textField.placeholder = @"请输入数字";
    }];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *inputValue = alert.textFields.firstObject.text;
        CGFloat width = [inputValue floatValue];
        
        // 确保边框宽度在合理范围内
        if (width < 0.5) width = 0.5;
        if (width > 5.0) width = 5.0;
        
        // 保存设置
        [defaults setFloat:width forKey:kInputTextBorderWidthKey];
        [defaults synchronize];
        CSInputTextStylePreferencesChanged();
        [self refreshInputPreview];
        
        // 更新UI
        // 找到边框设置组的索引
        for (NSUInteger i = 0; i < self.sections.count; i++) {
            CSSettingSection *section = self.sections[i];
            if ([section.header isEqualToString:@"边框设置"]) {
                CSSettingItem *borderWidthItem = section.items[0];
                borderWidthItem.detail = [NSString stringWithFormat:@"%.1f", width];
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:i] withRowAnimation:UITableViewRowAnimationNone];
                break;
            }
        }
    }]];
    
    [self presentViewController:alert animated:YES completion:nil];
}

@end
