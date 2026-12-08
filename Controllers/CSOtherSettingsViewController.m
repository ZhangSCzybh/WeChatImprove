#import "CSOtherSettingsViewController.h"
#import "CSAIModelSettingsViewController.h"
#import "CSSettingTableViewCell.h"
#import "CSSettingsHomeAppearance.h"

@interface CSOtherSettingsViewController ()
@property(nonatomic, copy) NSArray<CSSettingSection *> *sections;
@end

@implementation CSOtherSettingsViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=@"其他设置";
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,54,0,0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSArray *appearanceItems=@[
        [CSSettingItem switchItemWithTitle:@"图标底色" iconName:@"square.fill"
            iconColor:UIColor.systemBlueColor switchValue:CSSettingsHomeAppearance.iconBackgroundEnabled
            valueChangedBlock:^(BOOL enabled) {
                [CSSettingsHomeAppearance setIconBackgroundEnabled:enabled];
            }],
        [CSSettingItem switchItemWithTitle:@"右侧箭头" iconName:@"chevron.right"
            iconColor:UIColor.systemBlueColor switchValue:CSSettingsHomeAppearance.disclosureArrowEnabled
            valueChangedBlock:^(BOOL enabled) {
                [CSSettingsHomeAppearance setDisclosureArrowEnabled:enabled];
            }]
    ];
    CSSettingItem *models=[CSSettingItem actionItemWithTitle:@"模型连接配置" iconName:@"cpu" iconColor:UIColor.systemBlueColor];
    self.sections=@[
        [CSSettingSection sectionWithHeader:@"首页样式" items:appearanceItems],
        [CSSettingSection sectionWithHeader:@"人工智能" items:@[models]]
    ];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.sections[section].items.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.sections[section].header; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section==0 ? @"仅调整插件首页功能行的样式，两个开关默认关闭。" : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    CSSettingTableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier];
    [cell configureWithItem:self.sections[indexPath.section].items[indexPath.row]];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section==1) {
        CSAIModelSettingsViewController *models=[[CSAIModelSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        [self.navigationController pushViewController:models animated:YES];
    }
}
@end
