#import "CSListCornerRadiusSettingsViewController.h"
#import <UIKit/UIKit.h>
#import <math.h>
#import "CSSettingTableViewCell.h"

#import "CSListCornerConfiguration.h"
#import "CSListCornerPreviewView.h"
#import "CSSettingsPreviewCell.h"

@interface ListColorPreviewView : UIView
@property (nonatomic, strong) UIColor *previewColor;
@end

@implementation ListColorPreviewView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.layer.cornerRadius = frame.size.height / 2;
        self.layer.borderWidth = 1.0;
        self.layer.borderColor = [UIColor lightGrayColor].CGColor;
        self.previewColor = [UIColor whiteColor];
    }
    return self;
}

- (void)setPreviewColor:(UIColor *)previewColor {
    _previewColor = previewColor;
    self.backgroundColor = previewColor;
}

@end

@interface CSListCornerRadiusSettingsViewController () <UIColorPickerViewControllerDelegate>

@property (nonatomic, strong) NSArray<CSSettingSection *> *sections;
@property (nonatomic, strong) CSSettingItem *cornerRadiusItem;
@property (nonatomic, strong) CSSettingItem *leftMarginItem;
@property (nonatomic, strong) CSSettingItem *rightMarginItem;
@property (nonatomic, strong) CSSettingItem *topSessionTopMarginItem;
@property (nonatomic, strong) CSSettingItem *normalSessionTopMarginItem;
@property (nonatomic, strong) CSSettingItem *topSessionTopMarginBgColorItem;
@property (nonatomic, strong) CSSettingItem *normalSessionTopMarginBgColorItem;
@property (nonatomic, strong) CSSettingItem *lightModeBgColorItem;
@property (nonatomic, strong) CSSettingItem *darkModeBgColorItem;
@property (nonatomic, strong) CSSettingItem *previewItem;
@property (nonatomic, strong) CSListCornerPreviewView *stylePreview;

@property (nonatomic, strong) ListColorPreviewView *lightModeBgColorPreview;
@property (nonatomic, strong) ListColorPreviewView *darkModeBgColorPreview;
@property (nonatomic, strong) ListColorPreviewView *topSessionTopMarginBgColorPreview;
@property (nonatomic, strong) ListColorPreviewView *normalSessionTopMarginBgColorPreview;

@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) CGFloat leftMargin;
@property (nonatomic, assign) CGFloat rightMargin;
@property (nonatomic, assign) CGFloat topSessionTopMargin;
@property (nonatomic, assign) CGFloat normalSessionTopMargin;
@property (nonatomic, strong) UIColor *lightModeBgColor;
@property (nonatomic, strong) UIColor *darkModeBgColor;
@property (nonatomic, strong) UIColor *topSessionTopMarginBgColor;
@property (nonatomic, strong) UIColor *normalSessionTopMarginBgColor;

@property (nonatomic) CSListCornerColorRole currentColorRole;
@property (nonatomic) UIUserInterfaceStyle currentColorStyle;

@end

@implementation CSListCornerRadiusSettingsViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"列表圆角";
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);

    [CSSettingTableViewCell registerToTableView:self.tableView];
    [self.tableView registerClass:CSSettingsPreviewCell.class forCellReuseIdentifier:CSSettingsPreviewCell.reuseIdentifier];

    self.lightModeBgColorPreview = [[ListColorPreviewView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    self.darkModeBgColorPreview = [[ListColorPreviewView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    self.topSessionTopMarginBgColorPreview = [[ListColorPreviewView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    self.normalSessionTopMarginBgColorPreview = [[ListColorPreviewView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];

    [self loadCurrentSettings];
    [self setupData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!self.isViewLoaded || previousTraitCollection.userInterfaceStyle==self.traitCollection.userInterfaceStyle) return;
    [self reloadAppearanceSettings];
}

- (void)loadCurrentSettings {
    CSListCornerSnapshot *configuration=[[CSListCornerConfiguration sharedConfiguration] snapshot];
    self.cornerRadius=configuration.radius;
    self.leftMargin=configuration.leftMargin;
    self.rightMargin=configuration.rightMargin;
    self.topSessionTopMargin=configuration.pinnedGap;
    self.normalSessionTopMargin=configuration.normalGap;
    self.lightModeBgColor=[configuration backgroundForStyle:UIUserInterfaceStyleLight];
    self.darkModeBgColor=[configuration backgroundForStyle:UIUserInterfaceStyleDark];
    UIUserInterfaceStyle style=self.traitCollection.userInterfaceStyle;
    self.topSessionTopMarginBgColor=[configuration pinnedColorForStyle:style];
    self.normalSessionTopMarginBgColor=[configuration normalColorForStyle:style];
    self.lightModeBgColorPreview.previewColor = self.lightModeBgColor;
    self.darkModeBgColorPreview.previewColor = self.darkModeBgColor;
    self.topSessionTopMarginBgColorPreview.previewColor = self.topSessionTopMarginBgColor;
    self.normalSessionTopMarginBgColorPreview.previewColor = self.normalSessionTopMarginBgColor;
}

- (void)setupData {
    __weak typeof(self) weakSelf = self;

    CSSettingItem *listEnabledItem = [CSSettingItem switchItemWithTitle:@"启用列表圆角"
                                                              iconName:@"rectangle.on.rectangle"
                                                             iconColor:[UIColor systemIndigoColor]
                                                           switchValue:[[CSListCornerConfiguration sharedConfiguration] snapshot].enabled
                                                     valueChangedBlock:^(BOOL isOn) {
        [[CSListCornerConfiguration sharedConfiguration] saveEnabled:isOn];
        [weakSelf refreshStylePreview];
    }];

    NSString *radiusDetail = [NSString stringWithFormat:@"%g", self.cornerRadius];
    self.cornerRadiusItem = [CSSettingItem itemWithTitle:@"圆角半径大小"
                                               iconName:@"slider.horizontal.3"
                                              iconColor:[UIColor systemOrangeColor]
                                                detail:radiusDetail];

    self.cornerRadiusItem.actionBlock = ^{
        [weakSelf showNumberPickerForKey:kListCornerRadiusKey title:@"圆角半径" currentValue:weakSelf.cornerRadius];
    };

    NSString *leftMarginDetail = [NSString stringWithFormat:@"%g", self.leftMargin];
    self.leftMarginItem = [CSSettingItem itemWithTitle:@"距离左侧边距"
                                             iconName:@"arrow.left.to.line"
                                            iconColor:[UIColor systemBlueColor]
                                              detail:leftMarginDetail];
    self.leftMarginItem.actionBlock = ^{
        [weakSelf showNumberPickerForKey:kListLeftMarginKey title:@"左边距" currentValue:weakSelf.leftMargin];
    };

    NSString *rightMarginDetail = [NSString stringWithFormat:@"%g", self.rightMargin];
    self.rightMarginItem = [CSSettingItem itemWithTitle:@"距离右侧边距"
                                              iconName:@"arrow.right.to.line"
                                             iconColor:[UIColor systemBlueColor]
                                               detail:rightMarginDetail];
    self.rightMarginItem.actionBlock = ^{
        [weakSelf showNumberPickerForKey:kListRightMarginKey title:@"右边距" currentValue:weakSelf.rightMargin];
    };

    NSString *topSessionTopMarginDetail = [NSString stringWithFormat:@"%g", self.topSessionTopMargin];
    self.topSessionTopMarginItem = [CSSettingItem itemWithTitle:@"置顶会话距离"
                                                      iconName:@"arrow.up.to.line"
                                                     iconColor:[UIColor systemPurpleColor]
                                                       detail:topSessionTopMarginDetail];
    self.topSessionTopMarginItem.actionBlock = ^{
        [weakSelf showNumberPickerForKey:kListTopSessionTopMarginKey title:@"置顶会话上方间距" currentValue:weakSelf.topSessionTopMargin];
    };

    NSString *normalSessionTopMarginDetail = [NSString stringWithFormat:@"%g", self.normalSessionTopMargin];
    self.normalSessionTopMarginItem = [CSSettingItem itemWithTitle:@"普通会话距离"
                                                         iconName:@"arrow.up.to.line.compact"
                                                        iconColor:[UIColor systemTealColor]
                                                          detail:normalSessionTopMarginDetail];
    self.normalSessionTopMarginItem.actionBlock = ^{
        [weakSelf showNumberPickerForKey:kListNormalSessionTopMarginKey title:@"普通会话上方间距" currentValue:weakSelf.normalSessionTopMargin];
    };

    self.topSessionTopMarginBgColorItem = [CSSettingItem itemWithTitle:@"置顶间距背景色"
                                                             iconName:@"paintbrush.fill"
                                                            iconColor:[UIColor systemPinkColor]
                                                              detail:@""];
    self.topSessionTopMarginBgColorItem.actionBlock = ^{
        [weakSelf showColorPickerForRole:CSListCornerColorPinnedGap style:weakSelf.traitCollection.userInterfaceStyle];
    };

    self.normalSessionTopMarginBgColorItem = [CSSettingItem itemWithTitle:@"普通间距背景色"
                                                               iconName:@"paintbrush.fill"
                                                              iconColor:[UIColor systemCyanColor]
                                                                detail:@""];
    self.normalSessionTopMarginBgColorItem.actionBlock = ^{
        [weakSelf showColorPickerForRole:CSListCornerColorNormalGap style:weakSelf.traitCollection.userInterfaceStyle];
    };

    self.lightModeBgColorItem = [CSSettingItem itemWithTitle:@"浅色模式背景"
                                                   iconName:@"paintbrush.fill"
                                                  iconColor:[UIColor systemGrayColor]
                                                    detail:@""];
    self.lightModeBgColorItem.actionBlock = ^{
        [weakSelf showColorPickerForRole:CSListCornerColorCard style:UIUserInterfaceStyleLight];
    };

    self.darkModeBgColorItem = [CSSettingItem itemWithTitle:@"深色模式背景"
                                                  iconName:@"paintbrush.fill"
                                                 iconColor:[UIColor systemGrayColor]
                                                   detail:@""];
    self.darkModeBgColorItem.actionBlock = ^{
        [weakSelf showColorPickerForRole:CSListCornerColorCard style:UIUserInterfaceStyleDark];
    };

    CSSettingItem *resetItem = [CSSettingItem itemWithTitle:@"重置默认设置"
                                                  iconName:@"arrow.counterclockwise"
                                                 iconColor:[UIColor systemRedColor]
                                                   detail:@""];
    resetItem.actionBlock = ^{
        [weakSelf resetToDefaultSettings];
    };

    self.previewItem=[CSSettingItem itemWithTitle:@"样式预览" iconName:nil iconColor:nil detail:nil];
    CSSettingSection *mainSection=[CSSettingSection sectionWithHeader:@"功能开关" items:@[listEnabledItem]];
    CSSettingSection *previewSection=[CSSettingSection sectionWithHeader:@"样式预览" items:@[self.previewItem]];
    CSSettingSection *shapeSection=[CSSettingSection sectionWithHeader:@"圆角与边距"
        items:@[self.cornerRadiusItem,self.leftMarginItem,self.rightMarginItem]];
    CSSettingSection *spacingSection=[CSSettingSection sectionWithHeader:@"会话间距与颜色"
        items:@[self.topSessionTopMarginItem,self.topSessionTopMarginBgColorItem,
                self.normalSessionTopMarginItem,self.normalSessionTopMarginBgColorItem]];

    CSSettingSection *bgColorSection = [CSSettingSection sectionWithHeader:@"列表背景"
                                                                     items:@[self.lightModeBgColorItem, self.darkModeBgColorItem]];

    CSSettingSection *resetSection = [CSSettingSection sectionWithHeader:@"重置设置"
                                                                  items:@[resetItem]];

    self.sections = @[mainSection, previewSection, shapeSection, spacingSection, bgColorSection, resetSection];
    [self refreshStylePreview];
}

- (void)refreshStylePreview {
    if (!self.stylePreview) self.stylePreview=[[CSListCornerPreviewView alloc] initWithFrame:CGRectZero];
    [self.stylePreview configureWithSnapshot:[[CSListCornerConfiguration sharedConfiguration] snapshot]];
}

#pragma mark - Table view data source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[section].items.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSSettingItem *item = self.sections[indexPath.section].items[indexPath.row];
    if (item==self.previewItem) {
        CSSettingsPreviewCell *cell=[tableView dequeueReusableCellWithIdentifier:CSSettingsPreviewCell.reuseIdentifier forIndexPath:indexPath];
        [cell configureWithPreview:self.stylePreview caption:@"示例会话 · 预览启用后的样式"];
        return cell;
    }
    CSSettingTableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:[CSSettingTableViewCell reuseIdentifier] forIndexPath:indexPath];
    [cell configureWithItem:item];

    if (item == self.lightModeBgColorItem) {
        cell.accessoryView = self.lightModeBgColorPreview;
    } else if (item == self.darkModeBgColorItem) {
        cell.accessoryView = self.darkModeBgColorPreview;
    } else if (item == self.topSessionTopMarginBgColorItem) {
        cell.accessoryView = self.topSessionTopMarginBgColorPreview;
    } else if (item == self.normalSessionTopMarginBgColorItem) {
        cell.accessoryView = self.normalSessionTopMarginBgColorPreview;
    }

    return cell;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section].header;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *header=self.sections[section].header;
    if ([header isEqualToString:@"功能开关"]) return @"返回微信、通讯录、发现或“我”的主列表可查看当前样式。";
    if ([header isEqualToString:@"会话间距与颜色"]) return @"置顶和普通会话的间距可分别设置，浅色与深色各自保存背景色。使用旧分组模式时，若间距尚未更新，请重新打开微信。";
    if ([header isEqualToString:@"列表背景"]) return @"列表卡片随系统外观使用对应颜色，支持自定义透明度。";
    if ([header isEqualToString:@"重置设置"]) return @"恢复默认的圆角、边距和颜色设置。";
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.sections[indexPath.section].items[indexPath.row]==self.previewItem ? 220 : tableView.rowHeight;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    CSSettingItem *item = self.sections[indexPath.section].items[indexPath.row];
    if (item.actionBlock) {
        item.actionBlock();
    }
}

#pragma mark - Appearance Editing

- (void)reloadAppearanceSettings {
    [self loadCurrentSettings];
    [self setupData];
    [self.tableView reloadData];
}

- (void)showNumberPickerForKey:(NSString *)key title:(NSString *)title currentValue:(CGFloat)currentValue {
    NSRange range = CSListCornerNumberRange(key);
    NSString *message = [NSString stringWithFormat:@"可输入 %lu–%lu 点。", (unsigned long)range.location, (unsigned long)NSMaxRange(range)];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.text = [NSString stringWithFormat:@"%g", currentValue];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *text = weakAlert.textFields.firstObject.text ?: @"";
        NSScanner *scanner = [NSScanner scannerWithString:[text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]];
        double value;
        if ([scanner scanDouble:&value] && scanner.isAtEnd && isfinite(value)) {
            [CSListCornerConfiguration.sharedConfiguration saveNumber:value forKey:key];
        }
        [weakSelf reloadAppearanceSettings];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetToDefaultSettings {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"重置默认设置"
        message:@"确定要恢复默认的圆角、边距和颜色设置吗？" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"确定" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [CSListCornerConfiguration.sharedConfiguration resetAppearance];
        [weakSelf reloadAppearanceSettings];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (ListColorPreviewView *)colorSwatchForRole:(CSListCornerColorRole)role style:(UIUserInterfaceStyle)style {
    if (role == CSListCornerColorPinnedGap) return self.topSessionTopMarginBgColorPreview;
    if (role == CSListCornerColorNormalGap) return self.normalSessionTopMarginBgColorPreview;
    return style == UIUserInterfaceStyleDark ? self.darkModeBgColorPreview : self.lightModeBgColorPreview;
}

- (void)showColorPickerForRole:(CSListCornerColorRole)role style:(UIUserInterfaceStyle)style {
    self.currentColorRole = role;
    self.currentColorStyle = style == UIUserInterfaceStyleDark ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
    UIColorPickerViewController *picker = [UIColorPickerViewController new];
    picker.delegate = self;
    picker.selectedColor = [self colorSwatchForRole:role style:self.currentColorStyle].previewColor;
    picker.supportsAlpha = YES;
    [self.stylePreview previewColor:picker.selectedColor role:role style:self.currentColorStyle];
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    [CSListCornerConfiguration.sharedConfiguration saveColor:picker.selectedColor forRole:self.currentColorRole style:self.currentColorStyle];
    [self reloadAppearanceSettings];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
    UIColor *color = picker.selectedColor;
    [self.stylePreview previewColor:color role:self.currentColorRole style:self.currentColorStyle];
    [self colorSwatchForRole:self.currentColorRole style:self.currentColorStyle].previewColor = color;
}

@end
