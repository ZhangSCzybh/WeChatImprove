#import <Foundation/Foundation.h>
#import "CSGroupAppearance.h"
#import "WESessionTabItem.h"

@interface NSIndexPath (TableRows)
@property(nonatomic,readonly) NSInteger section,row;
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section;
@end
@implementation NSIndexPath (TableRows)
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section {
    NSUInteger indexes[]={(NSUInteger)section,(NSUInteger)row};
    return [self indexPathWithIndexes:indexes length:2];
}
- (NSInteger)section { return (NSInteger)[self indexAtPosition:0]; }
- (NSInteger)row { return (NSInteger)[self indexAtPosition:1]; }
@end

@interface UITableView : NSObject
@property(nonatomic) NSUInteger deselections;
- (void)deselectRowAtIndexPath:(NSIndexPath *)path animated:(BOOL)animated;
@end
@implementation UITableView
- (void)deselectRowAtIndexPath:(NSIndexPath *)path animated:(BOOL)animated { (void)path;(void)animated;self.deselections++; }
@end
@interface UISwipeActionsConfiguration : NSObject @end
@implementation UISwipeActionsConfiguration @end
@interface UIColor : NSObject
+ (instancetype)systemBlueColor;
@end
@implementation UIColor
+ (instancetype)systemBlueColor { return [self new]; }
@end
@interface CSSettingItem : NSObject
@property(nonatomic,copy) void (^actionBlock)(void);
@property(nonatomic,copy) NSString *title;
@property(nonatomic) BOOL switchValue;
@property(nonatomic,copy) void (^valueChangedBlock)(BOOL);
+ (instancetype)switchItemWithTitle:(NSString *)title iconName:(NSString *)iconName
                          iconColor:(UIColor *)iconColor switchValue:(BOOL)switchValue
                  valueChangedBlock:(void (^)(BOOL))valueChangedBlock;
@end
@implementation CSSettingItem
+ (instancetype)switchItemWithTitle:(NSString *)title iconName:(NSString *)iconName
                          iconColor:(UIColor *)iconColor switchValue:(BOOL)switchValue
                  valueChangedBlock:(void (^)(BOOL))valueChangedBlock {
    CSSettingItem *item = [self new];
    item.title = title;
    item.switchValue = switchValue;
    item.valueChangedBlock = valueChangedBlock;
    return item;
}
@end
@interface CSSettingSection : NSObject
@property(nonatomic,strong) NSArray<CSSettingItem *> *items;
@end
@implementation CSSettingSection @end
@interface TestGroupPreferences : NSObject
@property(nonatomic,copy) NSString *accountID;
@end
@implementation TestGroupPreferences @end

@interface CSChatGroupSettingsViewController : NSObject
@property(nonatomic,strong) NSArray<CSSettingSection *> *sections;
@property(nonatomic,strong) CSSettingSection *groupSection;
@property(nonatomic,strong) TestGroupPreferences *groupPreferences;
@property(nonatomic,strong) NSMutableArray<NSString *> *tabOrder;
@property(nonatomic,strong) NSArray<WESessionTabItem *> *customTabs;
@property(nonatomic) BOOL accountChanged;
@property(nonatomic) NSUInteger setups,memberPicks,settingsReloads;
@property(nonatomic,strong) WESessionTabItem *pickedTab;
- (BOOL)refreshAccountIfNeeded;
- (void)setupData;
- (void)showContactSelectForTab:(WESessionTabItem *)tab;
- (void)reloadChatGroupSettings;
- (NSArray<CSSettingItem *> *)searchItemsWithDefaults:(NSUserDefaults *)defaults;
@end
@implementation CSChatGroupSettingsViewController
- (BOOL)refreshAccountIfNeeded { return self.accountChanged; }
- (void)setupData { self.setups++; }
- (void)showContactSelectForTab:(WESessionTabItem *)tab { self.memberPicks++;self.pickedTab=tab; }
- (void)reloadChatGroupSettings { self.settingsReloads++; }
- (NSArray<CSSettingItem *> *)searchItemsWithDefaults:(NSUserDefaults *)defaults {
    __weak typeof(self) weakSelf = self;
#include "GroupSearchSwitchBody.h"
}
#include "GroupSettingsSectionBodies.h"
@end

static NSUInteger checks;
static void Check(BOOL ok,NSString *message) {
    checks++;
    if (!ok) { fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1); }
}
static NSIndexPath *Path(NSInteger section,NSInteger row) { return [NSIndexPath indexPathForRow:row inSection:section]; }

int main(void) { @autoreleasepool {
    CSChatGroupSettingsViewController *vc=[CSChatGroupSettingsViewController new];
    NSString *suite = [@"com.wechat.improve.tests.group-search-switch." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    NSArray<CSSettingItem *> *searchItems = [vc searchItemsWithDefaults:defaults];
    CSSettingItem *searchButton = searchItems[0], *hideSearchIcon = searchItems[1];
    Check([searchButton.title isEqual:@"分组搜索按钮"] && searchButton.switchValue &&
          [hideSearchIcon.title isEqual:@"隐藏搜索图标"] && !hideSearchIcon.switchValue,
          @"the original search button defaults on and the adjacent hide-icon switch defaults off");
    hideSearchIcon.valueChangedBlock(YES);
    Check(CSGroupSearchButtonVisible(defaults) && CSGroupSearchIconHidden(defaults) &&
          !CSGroupSearchIconVisible(defaults) && CSGroupNativeSearchHeaderHidden(defaults) &&
          ![defaults objectForKey:CSGroupSearchButtonVisibleKey] && vc.settingsReloads == 1,
          @"the hide switch saves its preference and leaves the original switch unset");
    searchItems = [vc searchItemsWithDefaults:defaults];
    Check(searchItems[0].switchValue && searchItems[1].switchValue,
          @"the two search switches reload their distinct states");
    searchButton.valueChangedBlock(NO);
    Check(!CSGroupSearchButtonVisible(defaults) && CSGroupSearchIconHidden(defaults) &&
          !CSGroupSearchIconVisible(defaults) && CSGroupNativeSearchHeaderHidden(defaults) && vc.settingsReloads == 2,
          @"disabling the original switch preserves the saved hide preference");
    hideSearchIcon.valueChangedBlock(NO);
    Check(!CSGroupSearchButtonVisible(defaults) && !CSGroupSearchIconHidden(defaults) &&
          !CSGroupSearchIconVisible(defaults) && !CSGroupNativeSearchHeaderHidden(defaults) && vc.settingsReloads == 3,
          @"clearing the hide switch preserves the disabled original switch");
    searchButton.valueChangedBlock(YES);
    Check(CSGroupSearchIconVisible(defaults) && CSGroupNativeSearchHeaderHidden(defaults) && vc.settingsReloads == 4,
          @"switching back to the group search header restores the icon");
    [defaults removePersistentDomainForName:suite];

    vc.groupPreferences=[TestGroupPreferences new]; vc.groupPreferences.accountID=@"account-A";
    WESessionTabItem *custom=[WESessionTabItem customTabWithName:@"测试分组" sessionUserNames:@[@"member"]];
    custom.tabId=@"custom-A";vc.customTabs=@[custom];
    UITableView *table=[UITableView new];
    __block NSUInteger actions=0;
    for (NSNumber *position in @[@2,@4]) {
        NSInteger groupIndex=position.integerValue;
        vc.tabOrder=[@[@"preset_0",@"custom-A",@"preset_1"] mutableCopy];
        vc.groupSection=[CSSettingSection new];
        NSMutableArray *items=[NSMutableArray array];
        for (NSUInteger i=0;i<4;i++) { CSSettingItem *item=[CSSettingItem new];item.actionBlock=^{actions++;};[items addObject:item]; }
        vc.groupSection.items=items;
        NSMutableArray *sections=[NSMutableArray array];
        for (NSInteger i=0;i<7;i++) {
            CSSettingSection *section=[CSSettingSection new];section.items=@[[CSSettingItem new]];
            [sections addObject:i==groupIndex ? vc.groupSection : section];
        }
        vc.sections=sections;
        Check(![vc isGroupSectionAtIndex:-1] && ![vc isGroupSectionAtIndex:7],@"invalid sections are rejected");
        for (NSInteger i=0;i<7;i++) {
            BOOL group=i==groupIndex;
            Check([vc tableView:table canMoveRowAtIndexPath:Path(i,0)]==group,@"only actual group section permits sorting");
            Check([vc tableView:table canEditRowAtIndexPath:Path(i,0)]==group,@"only actual group section permits editing");
            Check(([vc tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:Path(i,0)]!=nil)==group,@"preview and setting sections cannot expose group swipe actions");
        }
        Check(![vc tableView:table canMoveRowAtIndexPath:Path(groupIndex,3)] && ![vc tableView:table canEditRowAtIndexPath:Path(groupIndex,3)],@"add/import rows cannot be sorted or edited");
        Check(![vc tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:Path(groupIndex,3)],@"add row has no member swipe actions");
        NSIndexPath *origin=Path(groupIndex,0);
        Check([vc tableView:table targetIndexPathForMoveFromRowAtIndexPath:origin toProposedIndexPath:Path(1,0)]==origin,@"drag to preview returns original row");
        NSIndexPath *target=[vc tableView:table targetIndexPathForMoveFromRowAtIndexPath:origin toProposedIndexPath:Path(groupIndex,3)];
        Check(target.section==groupIndex && target.row==2,@"drag onto add row clamps within dynamic group section");
        [vc tableView:table moveRowAtIndexPath:Path(1,0) toIndexPath:Path(groupIndex,1)];
        Check([vc.tabOrder isEqual:@[@"preset_0",@"custom-A",@"preset_1"]],@"preview cannot mutate group order");
        [vc tableView:table moveRowAtIndexPath:origin toIndexPath:Path(groupIndex,2)];
        Check([vc.tabOrder isEqual:@[@"custom-A",@"preset_1",@"preset_0"]],@"actual group drag changes stable ID order");
        NSUInteger picked=vc.memberPicks;
        [vc tableView:table didSelectRowAtIndexPath:Path(1,0)];
        Check(vc.memberPicks==picked,@"selecting preview does not open member picker");
        [vc tableView:table didSelectRowAtIndexPath:Path(groupIndex,0)];
        Check(vc.memberPicks==picked+1 && vc.pickedTab==custom,@"custom group still opens its member picker after move");
        NSUInteger priorActions=actions;
        [vc tableView:table didSelectRowAtIndexPath:Path(groupIndex,3)];
        Check(actions==priorActions+1,@"add/import action row remains usable");
        vc.groupPreferences.accountID=nil;
        Check(![vc tableView:table canMoveRowAtIndexPath:Path(groupIndex,0)] && ![vc tableView:table canEditRowAtIndexPath:Path(groupIndex,0)],@"unknown account retains edit protection");
        Check(![vc tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:Path(groupIndex,0)],@"unknown account retains swipe protection");
        vc.groupPreferences.accountID=@"account-A";vc.accountChanged=YES;
        NSArray *before=[vc.tabOrder copy];picked=vc.memberPicks;
        [vc tableView:table moveRowAtIndexPath:Path(groupIndex,0) toIndexPath:Path(groupIndex,1)];
        [vc tableView:table didSelectRowAtIndexPath:Path(groupIndex,0)];
        Check([vc.tabOrder isEqual:before] && vc.memberPicks==picked,@"account switch rejects stale move and picker selection");
        Check(![vc tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:Path(groupIndex,0)],@"account switch rejects stale swipe");
        vc.accountChanged=NO;vc.tabOrder=[NSMutableArray array];
        Check([vc tableView:table targetIndexPathForMoveFromRowAtIndexPath:origin toProposedIndexPath:Path(groupIndex,1)]==origin,@"empty group cannot produce a negative row");
    }
    printf("Group settings section routing: %lu checks passed\n",(unsigned long)checks);
    return 0;
} }
