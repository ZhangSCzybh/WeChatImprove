#import "CSBackupPreviewViewController.h"
#import "CSBackupManager.h"
#import "CSTimePortal.h"
#import "CSBackupRegistry.h"
#import "CSBackupSettingsCell.h"
@interface CSBackupPreviewViewController ()
@property(nonatomic) NSDictionary *snapshot;
@property(nonatomic) NSDictionary *preview;
@property(nonatomic) NSArray *modules;
@property(nonatomic) NSArray *accounts;
@property(nonatomic) NSMutableSet *selectedModules;
@property(nonatomic) NSMutableSet *selectedAccounts;
@property(nonatomic) NSString *message;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) BOOL busy;
@property(nonatomic) BOOL resetting;
@end
@implementation CSBackupPreviewViewController
- (instancetype)initWithSnapshot:(NSDictionary *)snapshot {if((self=[super initWithStyle:UITableViewStyleInsetGrouped]))_snapshot=snapshot;return self;}
- (void)viewDidLoad {
    [super viewDidLoad];self.resetting=[self.snapshot[@"operation"] isEqual:@"reset"];
    self.title=self.resetting?@"预览重置":@"预览恢复";self.message=@"正在检查当前配置…";
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,54,0,0);
    [CSBackupSettingsCell registerToTableView:self.tableView];
    NSMutableSet *modules=[NSMutableSet set],*accounts=[NSMutableSet set];
    for (NSDictionary *field in self.snapshot[@"fields"]) {
        NSString *module = [CSBackupRegistry entryForDomain:field[@"domain"] key:field[@"key"]][@"module"];
        if (module.length) [modules addObject:module];
        if ([field[@"key"] isEqual:@"com.wechat.enhance.chat_group.account_profiles"] &&
            [field[@"value"] isKindOfClass:NSDictionary.class]) {
            [accounts addObjectsFromArray:[field[@"value"] allKeys]];
        }
    }
    if([self.snapshot[@"source"][@"accounts"] isKindOfClass:NSArray.class])[accounts addObjectsFromArray:self.snapshot[@"source"][@"accounts"]];
    NSString *current=[CSBackupManager.sharedManager currentContext][@"account"];
    if(current.length)[accounts addObject:current];self.modules=[modules.allObjects sortedArrayUsingSelector:@selector(compare:)];self.accounts=[accounts.allObjects sortedArrayUsingSelector:@selector(compare:)];
    self.selectedModules=[modules mutableCopy];self.selectedAccounts=[NSMutableSet set];if(current.length)[self.selectedAccounts addObject:current];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithTitle:self.resetting?@"准备重置":@"准备恢复" style:UIBarButtonItemStyleDone target:self action:@selector(confirm)];[self refreshPreview];
}
- (void)refreshPreview {
    NSUInteger generation=++self.generation;self.busy=YES;self.preview=nil;self.message=@"正在检查当前配置…";self.navigationItem.rightBarButtonItem.enabled=NO;[self.tableView reloadData];
    [CSBackupManager.sharedManager preview:self.snapshot modules:self.selectedModules.copy accounts:self.selectedAccounts.copy completion:^(NSDictionary *preview,NSError *error){
        if(generation!=self.generation)return;self.busy=NO;self.preview=preview;self.message=error.localizedDescription?:[preview[@"warnings"] componentsJoinedByString:@"\n\n"];if(error){UIAlertController *failure=[UIAlertController alertControllerWithTitle:self.resetting?@"无法预览重置":@"无法预览恢复" message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];[failure addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];if(!self.presentedViewController)[self presentViewController:failure animated:YES completion:nil];}self.navigationItem.rightBarButtonItem.enabled=preview!=nil&&[preview[@"changes"] count]>0;[self.tableView reloadData];
    }];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {(void)tableView;return 4;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {(void)tableView;return section==0?(self.resetting?3:6):(section==1?self.modules.count:(section==2?MAX(1,self.accounts.count):MAX(1,[self.preview[@"changes"] count])));}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    if(section==1)return [NSString stringWithFormat:@"选择模块 · 已选 %lu 项",(unsigned long)self.selectedModules.count];
    if(section==2)return [NSString stringWithFormat:@"选择原所属账号 · 已选 %lu 个",(unsigned long)self.selectedAccounts.count];
    return section==0?(self.resetting?@"重置概览":@"恢复概览"):@"变更明细";
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    if(section==0)return self.message.length?self.message:@"未选中的模块和账号保持当前配置。";
    if(section==1 && [self.modules containsObject:@"time_journal"])return @"时光机私人记录仅限原账号恢复，选中后将替换该账号现有的私人记录。身份验证设置保留本机状态。";
    if(section==1 && [self.modules containsObject:@"time_machine"])return @"时光机按原账号处理会话配置和合照。私人记录与本机身份验证设置保持不变。";
    if(section==2)return @"默认选择当前账号。其他账号的分组始终归属原账号；定时任务仅恢复到原所属的当前账号，恢复后总开关关闭。群聊功能仅恢复原账号配置，重新建立成员基线，不补发历史事件。自动功能仅恢复原所属当前账号的规则，恢复后四个模块均关闭，不补发历史事件。联系人和群关系仅支持同一本机、同一当前账号操作。";
    if(section==3)return self.resetting?@"如需保留当前完整配置，请先手动创建备份。已丢失图片无法找回；重启前配置变化会使计划失效。":@"如需保留当前完整配置，请先手动创建备份。重新打开微信时应用；期间配置变化会使计划失效。";
    return nil;
}
- (NSString *)changeDescription:(NSDictionary *)change {
    if([change[@"module"] isEqual:@"time_journal"])
        return @"用备份中的私人记录替换当前账号的记录，包含手写内容、照片、消息定位信息和时间胶囊。不会导入聊天消息。";
    if([change[@"module"] isEqual:@"time_machine"]) {
        BOOL reset=self.resetting || [change[@"reset"] boolValue];
        if ([change[@"key"] isEqual:CSTimeOptionsKey])
            return reset ? @"重置时光机入口及展示偏好，保留本机身份验证设置。" : @"恢复时光机入口及展示偏好，保留本机身份验证设置。";
        return reset ? @"清除选中账号的会话配置和合照设置，保留私人记录。" : @"恢复选中账号的纪念日期、文案及合照。";
    }
    if([change[@"module"] isEqual:@"automation"])return [change[@"reset"] boolValue]?@"清除当前账号的自动功能规则；运行去重记录、其他账号配置和聊天记录保持不变。":@"恢复当前账号的生效会话、延迟、回复内容和关键词规则；四个模块开关均关闭，不导入待执行动作或运行记录，请检查后手动开启。";
    if([change[@"module"] isEqual:@"group_chat_tools"])return [change[@"reset"] boolValue]?@"清除当前账号的群聊功能配置；其他账号配置、群资料和聊天记录保持不变。":@"恢复当前账号的群聊选择、欢迎与退群文案、发送延迟及群聊功能开关；重新建立成员基线，不恢复待发送欢迎或批量退群任务。";
    if([change[@"module"] isEqual:@"ai_reply"])return [change[@"reset"] boolValue]?@"清除当前账号的 AI 回复配置与运行记录；其他账号保持不变。":@"恢复当前账号的模型地址、预设和会话规则；总开关关闭，需重新输入 API Key 并测试连接。";
    if([change[@"module"] isEqual:@"scheduled_tasks"]){
        if([change[@"reset"] boolValue])return @"清除当前账号的定时任务和执行记录；其他账号保持不变。";
        return [NSString stringWithFormat:@"恢复 %lu 个任务的名称、会话、消息内容、开关和时间规则；总开关保持关闭，不导入执行记录或待发送状态。请检查后手动开启。",(unsigned long)[change[@"after"][@"value"][@"tasks"] count]];
    }
    NSString *key=change[@"key"];
    if ([change[@"module"] isEqual:@"message_statistics"]) {
        NSString *label=@"消息统计开关";
        if ([key hasPrefix:@"com.wechat.enhance.message_statistics.ai.prompt."]) label=@"AI 总结提示词";
        else if ([key hasPrefix:@"com.wechat.enhance.message_statistics.ai.connection."]) label=@"AI 总结模型选择";
        else if ([key hasPrefix:@"com.wechat.enhance.message_statistics.ai.enabled."]) label=@"AI 总结开关";
        else if ([key hasPrefix:@"com.wechat.enhance.message_statistics.top10_remark."]) label=@"排行显示备注";
        else if ([key hasPrefix:@"com.wechat.enhance.message_statistics.incoming."]) label=@"会话命令授权及群成员名单";
        return [([change[@"reset"] boolValue] ? @"重置" : @"恢复") stringByAppendingString:label];
    }
    if ([change[@"module"] isEqual:@"friend_check"])
        return [change[@"reset"] boolValue] ? @"重置好友检测浮窗位置" : @"恢复好友检测浮窗位置";
    if ([change[@"module"] isEqual:@"home_theme"]) {
        NSString *label=@{@"com.wechat.enhance.home.icon_background":@"图标底色",
                          @"com.wechat.enhance.home.disclosure_arrow":@"右侧箭头"}[key];
        if (label) return [label stringByAppendingString:[change[@"after"][@"value"] boolValue] ? @"将开启" : @"将关闭"];
    }
    NSDictionary *labels=@{@"com.wechat.enhance.redenvelop.autoReceive":@"自动领取红包",@"com.wechat.enhance.redenvelop.autoReplyEnable":@"红包自动回复",@"kReceiveTransferAutoEnableKey":@"自动收款",@"kReceiveTransferAutoReplyEnableKey":@"收款自动回复",@"com.wechat.enhance.chat_group.account_profiles":@"账号分组和成员"};
    NSString *label=labels[key]?:@"配置项";id before=change[@"before"][@"value"],after=change[@"after"][@"value"];
    if([change[@"reset"] boolValue])return [label stringByAppendingString:@"：恢复未设置状态，使用插件默认值。"];
    if([after isKindOfClass:NSNumber.class])return [NSString stringWithFormat:@"%@：%@ → %@",label,before?:@"未设置",after];
    if([key isEqual:@"com.wechat.enhance.chat_group.account_profiles"]){
        NSMutableArray *removed=[NSMutableArray array];for(NSString *account in before){NSMutableSet *ids=[NSMutableSet set];for(NSDictionary *tab in after[account][@"customTabs"])[ids addObject:tab[@"id"]];for(NSDictionary *tab in before[account][@"customTabs"])if(![ids containsObject:tab[@"id"]])[removed addObject:tab[@"name"]];}
        return removed.count?[NSString stringWithFormat:@"账号分组将更新；移除分组：%@",[removed componentsJoinedByString:@"、"]]:@"更新所选账号的分组、成员和排序";
    }
    if([after isKindOfClass:NSString.class]&&![after hasPrefix:@"csbackup:"])return [NSString stringWithFormat:@"%@：%@",label,[after length]>160?[[after substringToIndex:160]stringByAppendingString:@"…"]:after];
    return [label stringByAppendingString:@"：替换为备份中的值"];
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    CSSettingItem *item=nil;BOOL checked=NO,selectable=NO;
    if(path.section==0){
        NSString *title=nil,*detail=nil,*icon=nil;
        NSInteger selectionRow=self.resetting?path.row:path.row-3;
        if(!self.resetting&&path.row==0){title=@"备份名称";detail=self.snapshot[@"name"];icon=@"archivebox";selectable=YES;}
        else if(!self.resetting&&path.row==1){NSDateFormatter *date=[NSDateFormatter new];date.dateFormat=@"MM-dd HH:mm";title=@"创建时间";detail=[date stringFromDate:self.snapshot[@"createdAt"]];icon=@"calendar";selectable=YES;}
        else if(!self.resetting&&path.row==2){title=@"自定义图片";detail=[NSString stringWithFormat:@"%lu 张",(unsigned long)[self.snapshot[@"assets"] count]];icon=@"photo";}
        else if(selectionRow==0){title=@"已选模块";detail=[NSString stringWithFormat:@"%lu 项",(unsigned long)self.selectedModules.count];icon=@"square.stack.3d.up";}
        else if(selectionRow==1){title=@"已选账号";detail=[NSString stringWithFormat:@"%lu 个",(unsigned long)self.selectedAccounts.count];icon=@"person.crop.circle";}
        else{title=@"变更数量";detail=self.busy?@"检查中":(self.preview?[NSString stringWithFormat:@"%lu 项",(unsigned long)[self.preview[@"changes"] count]]:@"检查失败");icon=@"slider.horizontal.3";}
        item=[CSSettingItem itemWithTitle:title iconName:icon iconColor:UIColor.systemBlueColor detail:detail];
    }else if(path.section==1){
        NSString *module=self.modules[path.row];checked=[self.selectedModules containsObject:module];selectable=YES;
        item=[CSSettingItem itemWithTitle:CSBackupRegistry.moduleTitles[module]?:module iconName:@"slider.horizontal.3" iconColor:UIColor.systemBlueColor detail:nil];
    }else if(path.section==2){
        if(self.accounts.count){NSString *account=self.accounts[path.row];checked=[self.selectedAccounts containsObject:account];selectable=YES;
            item=[CSSettingItem itemWithTitle:account iconName:@"person.crop.circle" iconColor:UIColor.systemGreenColor detail:[account isEqual:[CSBackupManager.sharedManager currentContext][@"account"]]?@"当前账号":nil];
        }else item=[CSSettingItem itemWithTitle:@"账号尚未就绪" iconName:@"person.crop.circle" iconColor:UIColor.systemGrayColor detail:nil];
    }else{
        NSArray *changes=self.preview[@"changes"];
        if(changes.count){NSDictionary *change=changes[path.row];selectable=YES;item=[CSSettingItem itemWithTitle:CSBackupRegistry.moduleTitles[change[@"module"]] iconName:@"arrow.triangle.2.circlepath" iconColor:UIColor.systemOrangeColor detail:[change[@"reset"] boolValue]?@"恢复默认":@"更新配置"];}
        else item=[CSSettingItem itemWithTitle:self.busy?@"正在检查…":(self.preview?@"所选范围没有差异":@"暂时无法预览") iconName:@"info.circle" iconColor:UIColor.systemGrayColor detail:nil];
    }
    CSBackupSettingsCell *cell=[tableView dequeueReusableCellWithIdentifier:CSBackupSettingsCell.reuseIdentifier];[cell configureWithItem:item];
    cell.selectionStyle=selectable?UITableViewCellSelectionStyleDefault:UITableViewCellSelectionStyleNone;
    if((path.section==0||path.section==3)&&selectable)cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    if(path.section==1||path.section==2){cell.accessoryType=checked?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;cell.accessibilityTraits=(selectable?UIAccessibilityTraitButton:UIAccessibilityTraitNone)|(checked?UIAccessibilityTraitSelected:0);}
    else cell.accessibilityTraits=selectable?UIAccessibilityTraitButton:UIAccessibilityTraitNone;
    if(path.section==2)cell.textLabel.lineBreakMode=NSLineBreakByTruncatingMiddle;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if(path.section==0&&!self.resetting&&path.row<2){
        NSDateFormatter *date=[NSDateFormatter new];date.dateStyle=NSDateFormatterLongStyle;date.timeStyle=NSDateFormatterMediumStyle;
        NSString *detail=path.row==0?self.snapshot[@"name"]:[date stringFromDate:self.snapshot[@"createdAt"]];
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:path.row==0?@"备份名称":@"创建时间" message:detail preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];[self presentViewController:alert animated:YES completion:nil];return;
    }
    if(path.section==3&&[self.preview[@"changes"] count]){NSDictionary *change=self.preview[@"changes"][path.row];UIAlertController *alert=[UIAlertController alertControllerWithTitle:CSBackupRegistry.moduleTitles[change[@"module"]] message:[self changeDescription:change] preferredStyle:UIAlertControllerStyleAlert];[alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];[self presentViewController:alert animated:YES completion:nil];return;}
    if((path.section!=1&&path.section!=2)||(path.section==2&&!self.accounts.count))return;NSMutableSet *selected=path.section==1?self.selectedModules:self.selectedAccounts;NSString *value=(path.section==1?self.modules:self.accounts)[path.row];if([selected containsObject:value])[selected removeObject:value];else [selected addObject:value];[tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];[self refreshPreview];
}
- (void)confirm {
    if(self.busy||!self.preview||![self.preview[@"changes"] count])return;
    NSString *verb=self.resetting?@"重置":@"恢复";
    NSString *message=self.resetting?@"将生成重置计划。如需保留当前完整配置，请先取消并手动创建备份。已丢失的图片无法找回。准备后请手动退出并重新打开微信。":@"将生成恢复计划。如需保留当前完整配置，请先取消并手动创建备份。准备后请手动退出并重新打开微信。";
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"准备%@所选配置",verb] message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:[@"准备" stringByAppendingString:verb] style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action){
        NSDictionary *preview=self.preview;
        void (^prepare)(void)=^{
            if(self.busy || self.preview!=preview)return;
            self.busy=YES;self.tableView.userInteractionEnabled=NO;self.navigationItem.rightBarButtonItem.enabled=NO;
            [CSBackupManager.sharedManager prepare:preview completion:^(__unused id result,NSError *error){
                self.busy=NO;self.tableView.userInteractionEnabled=YES;
                UIAlertController *resultAlert=[UIAlertController alertControllerWithTitle:error?[@"未能准备" stringByAppendingString:verb]:[verb stringByAppendingString:@"已准备"] message:error.localizedDescription?:@"计划已保存，尚未应用。请完全退出微信进程后重新打开；切换前后台不会执行。执行前可在备份页取消计划。" preferredStyle:UIAlertControllerStyleAlert];
                [resultAlert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){if(!error)[self.navigationController popViewControllerAnimated:YES];else [self refreshPreview];}]];[self presentViewController:resultAlert animated:YES completion:nil];
            }];
        };
        if ([self.selectedModules containsObject:@"time_machine"] || [self.selectedModules containsObject:@"time_journal"])
            CSTimeAuthenticate(self,prepare);
        else prepare();
    }]];[self presentViewController:alert animated:YES completion:nil];
}
@end
