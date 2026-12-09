// Execute the production history page and parent entry against in-memory UI/store doubles.
// No WeChat process, user database, defaults, task execution or message sending.
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>

@interface NSIndexPath (TableRows)
@property(nonatomic,readonly) NSInteger section,row;
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section;
@end
@implementation NSIndexPath (TableRows)
+ (instancetype)indexPathForRow:(NSInteger)row inSection:(NSInteger)section {
    NSUInteger indexes[]={(NSUInteger)section,(NSUInteger)row};return [self indexPathWithIndexes:indexes length:2];
}
- (NSInteger)section {return [self indexAtPosition:0];}
- (NSInteger)row {return [self indexAtPosition:1];}
@end
@interface UIColor : NSObject
+ (instancetype)systemGrayColor;
+ (instancetype)systemOrangeColor;
+ (instancetype)systemGreenColor;
+ (instancetype)systemBlueColor;
@end
@implementation UIColor
+ (instancetype)systemGrayColor {return [self new];}
+ (instancetype)systemOrangeColor {return [self new];}
+ (instancetype)systemGreenColor {return [self new];}
+ (instancetype)systemBlueColor {return [self new];}
@end
@interface CSSettingItem : NSObject
@property(nonatomic,copy) NSString *title,*detail;
@property(nonatomic,copy) void (^actionBlock)(void);
+ (instancetype)itemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color detail:(NSString *)detail;
+ (instancetype)actionItemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color;
+ (instancetype)switchItemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color switchValue:(BOOL)value valueChangedBlock:(void(^)(BOOL))block;
@end
@implementation CSSettingItem
+ (instancetype)itemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color detail:(NSString *)detail {CSSettingItem *item=[self new];item.title=title;item.detail=detail;return item;}
+ (instancetype)actionItemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color {return [self itemWithTitle:title iconName:icon iconColor:color detail:nil];}
+ (instancetype)switchItemWithTitle:(NSString *)title iconName:(NSString *)icon iconColor:(UIColor *)color switchValue:(BOOL)value valueChangedBlock:(void(^)(BOOL))block {return [self itemWithTitle:title iconName:icon iconColor:color detail:nil];}
@end
@interface CSSettingSection : NSObject
@property(nonatomic,copy) NSString *header;
@property(nonatomic,copy) NSArray<CSSettingItem *> *items;
+ (instancetype)sectionWithHeader:(NSString *)header items:(NSArray *)items;
@end
@implementation CSSettingSection
+ (instancetype)sectionWithHeader:(NSString *)header items:(NSArray *)items {CSSettingSection *section=[self new];section.header=header;section.items=items;return section;}
@end
@interface UITableViewCell : NSObject @end
@implementation UITableViewCell @end
@interface CSScheduledTaskSettingsCell : UITableViewCell
+ (NSString *)reuseIdentifier;
- (void)configureWithItem:(CSSettingItem *)item;
@end
@implementation CSScheduledTaskSettingsCell
+ (NSString *)reuseIdentifier {return @"CSScheduledTaskSettingsCell";}
- (void)configureWithItem:(CSSettingItem *)item {}
@end
@interface UITableView : NSObject
@property(nonatomic) NSUInteger reloads,deselections,configurations;
- (void)reloadData;
- (void)deselectRowAtIndexPath:(NSIndexPath *)path animated:(BOOL)animated;
- (id)dequeueReusableCellWithIdentifier:(NSString *)identifier forIndexPath:(NSIndexPath *)path;
@end
@implementation UITableView
- (void)reloadData {self.reloads++;}
- (void)deselectRowAtIndexPath:(NSIndexPath *)path animated:(BOOL)animated {self.deselections++;}
- (id)dequeueReusableCellWithIdentifier:(NSString *)identifier forIndexPath:(NSIndexPath *)path {return [CSScheduledTaskSettingsCell new];}
@end
typedef NS_ENUM(NSInteger,UITableViewStyle) {UITableViewStylePlain,UITableViewStyleGrouped,UITableViewStyleInsetGrouped};
@interface UIBarButtonItem : NSObject
@property(nonatomic) BOOL enabled;
@end
@implementation UIBarButtonItem @end
@interface UINavigationItem : NSObject
@property(nonatomic,strong) UIBarButtonItem *rightBarButtonItem;
@end
@implementation UINavigationItem @end
@class UINavigationController;
@interface CSSettingsTableViewController : NSObject
@property(nonatomic,strong) UITableView *tableView;
@property(nonatomic,strong) UINavigationItem *navigationItem;
@property(nonatomic,copy) NSString *title;
@property(nonatomic,weak) UINavigationController *navigationController;
@property(nonatomic,strong) CSSettingsTableViewController *presentedViewController;
@property(nonatomic) UITableViewStyle style;
@property(nonatomic) NSUInteger dismissals;
- (instancetype)initWithStyle:(UITableViewStyle)style;
- (void)viewDidLoad;
- (void)viewWillAppear:(BOOL)animated;
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void(^)(void))completion;
@end
@implementation CSSettingsTableViewController
- (instancetype)initWithStyle:(UITableViewStyle)style {if((self=[super init])) {_style=style;_tableView=[UITableView new];_navigationItem=[UINavigationItem new];_navigationItem.rightBarButtonItem=[UIBarButtonItem new];}return self;}
- (void)viewDidLoad {}
- (void)viewWillAppear:(BOOL)animated {}
- (void)dismissViewControllerAnimated:(BOOL)animated completion:(void(^)(void))completion {self.dismissals++;if(completion)completion();}
@end
@interface UINavigationController : NSObject
@property(nonatomic,strong) CSSettingsTableViewController *topViewController;
- (void)pushViewController:(CSSettingsTableViewController *)page animated:(BOOL)animated;
@end
@implementation UINavigationController
- (void)pushViewController:(CSSettingsTableViewController *)page animated:(BOOL)animated {self.topViewController=page;page.navigationController=self;[page viewDidLoad];}
@end
@interface CSScheduledTaskStore : NSObject
@property(nonatomic,copy) NSString *account;
@property(nonatomic) BOOL ready,enabled;
@property(nonatomic,copy) NSArray<NSDictionary *> *history,*tasks;
@end
@implementation CSScheduledTaskStore @end
@interface CSScheduledTaskManager : NSObject
@property(nonatomic,strong) CSScheduledTaskStore *store;
@property(nonatomic) BOOL savingConfiguration;
@property(nonatomic) NSUInteger refreshes;
@property(nonatomic,copy) NSString *statusText;
+ (instancetype)sharedManager;
- (NSString *)displayNameForTarget:(NSString *)target;
- (void)refresh;
- (void)setEnabled:(BOOL)enabled account:(NSString *)account completion:(void(^)(BOOL,NSError *))completion;
@end
@implementation CSScheduledTaskManager
+ (instancetype)sharedManager {static CSScheduledTaskManager *manager;static dispatch_once_t once;dispatch_once(&once,^{manager=[self new];});return manager;}
- (NSString *)displayNameForTarget:(NSString *)target {return target;}
- (void)refresh {self.refreshes++;}
- (void)setEnabled:(BOOL)enabled account:(NSString *)account completion:(void(^)(BOOL,NSError *))completion {if(completion)completion(YES,nil);}
@end
static NSUInteger epoch=1,checks,alerts;
static BOOL backupReady=YES,suspended;
static NSString *lastAlert;
static NSNotificationName const CSScheduledTasksDidChange=@"CSScheduledTasksDidChange";
static NSUInteger CSBackupAccountEpoch(void) {return epoch;}
static BOOL CSBackupIsReady(void) {return backupReady;}
static BOOL CSBackupAccountIsSuspended(void) {return suspended;}
static void CSTaskConfigureTable(UITableView *table) {table.configurations++;}
static void CSTaskAlert(CSSettingsTableViewController *page,NSString *message) {alerts++;lastAlert=message;page.presentedViewController=[[CSSettingsTableViewController alloc] initWithStyle:UITableViewStylePlain];}
static id CSCloseFriendCurrentSnapshot(void) {return nil;}
static NSArray *CSCloseFriendVisibleScheduledTasks(NSArray *tasks,NSString *account,id snapshot) {return tasks;}
static NSString *CSScheduledTaskRuleDescription(NSDictionary *task) {return @"单次";}
#include "ScheduledHistoryHelpersUnderTest.h"
#include "ScheduledHistoryUnderTest.h"
@interface CSScheduledTaskSettingsViewController : CSSettingsTableViewController
@property(nonatomic,copy) NSArray<CSSettingSection *> *sections;
@property(nonatomic,copy) NSArray<NSDictionary *> *displayedTasks;
@property(nonatomic,copy) NSString *displayedAccount;
@property(nonatomic) NSUInteger displayedEpoch;
@end
@implementation CSScheduledTaskSettingsViewController
- (void)add {}
- (void)edit:(NSDictionary *)task account:(NSString *)account {}
#include "ScheduledHistoryEntryUnderTest.h"
@end
static void Check(BOOL ok,NSString *message) {checks++;if(!ok){fprintf(stderr,"FAIL: %s\n",message.UTF8String);exit(1);}}
static NSDictionary *Entry(NSUInteger number) {return @{@"id":[NSString stringWithFormat:@"%lu",(unsigned long)number],@"title":[NSString stringWithFormat:@"任务 %lu",(unsigned long)number],@"date":[NSDate dateWithTimeIntervalSince1970:1700000000-number*60],@"detail":[NSString stringWithFormat:@"结果 %lu",(unsigned long)number]};}
int main(void) {@autoreleasepool {
    CSScheduledTaskStore *store=[CSScheduledTaskStore new];store.account=@"account-A";store.ready=YES;store.history=@[];store.tasks=@[];CSScheduledTaskManager.sharedManager.store=store;
    CSScheduledTaskSettingsViewController *parent=[[CSScheduledTaskSettingsViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *navigation=[UINavigationController new];parent.navigationController=navigation;navigation.topViewController=parent;[parent reload];
    Check(parent.sections.count==3 && parent.sections[2].items.count==1 && [parent.sections[2].items[0].title isEqual:@"最近执行"],@"parent replaces inline records with one recent-execution entry");
    [parent tableView:parent.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2]];
    CSScheduledTaskHistoryViewController *page=(id)navigation.topViewController;
    Check([page isKindOfClass:CSScheduledTaskHistoryViewController.class] && page.style==UITableViewStyleInsetGrouped && page.tableView.configurations==1 && CSScheduledTaskManager.sharedManager.refreshes==1,@"entry refreshes the manager and pushes a grouped history settings page using the shared table configuration");
    Check([page.title isEqual:@"最近执行"] && page.items.count==1 && [page.items[0].title isEqual:@"暂无执行记录"] && !page.items[0].actionBlock,@"empty history presents a noninteractive empty row");
    NSMutableArray *history=[NSMutableArray array];for(NSUInteger i=0;i<12;i++)[history addObject:Entry(i)];store.history=history;
    [NSNotificationCenter.defaultCenter postNotificationName:CSScheduledTasksDidChange object:nil];
    Check(page.items.count==10 && [page.items.firstObject.title isEqual:@"任务 0"] && [page.items.lastObject.title isEqual:@"任务 9"],@"history updates via notification and preserves the newest ten entries in store order");
    [page tableView:page.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:0]];
    Check(alerts==1 && [lastAlert containsString:@"任务 3"] && [lastAlert containsString:CSDateText(history[3][@"date"],nil)] && [lastAlert containsString:@"结果 3"],@"record selection displays its title, timestamp and result details");
    void (^staleAccountAction)(void)=page.items[0].actionBlock;CSSettingsTableViewController *oldAlert=page.presentedViewController;
    CSScheduledTaskStore *other=[CSScheduledTaskStore new];other.account=@"account-B";other.ready=YES;other.history=@[Entry(20)];other.tasks=@[];CSScheduledTaskManager.sharedManager.store=other;
    staleAccountAction();
    Check(alerts==1 && oldAlert.dismissals==1 && !page.items[0].actionBlock && [page.displayedAccount isEqual:@"account-A"],@"stale account action dismisses the old detail and clears records without rebinding the old page");
    [parent reload];parent.sections[2].items[0].actionBlock();page=(id)navigation.topViewController;
    Check([page.items[0].title isEqual:@"任务 20"] && [page.displayedAccount isEqual:@"account-B"],@"reopening history binds the new page to the current account");
    void (^staleEpochAction)(void)=page.items[0].actionBlock;NSUInteger priorEpoch=epoch;epoch++;
    [NSNotificationCenter.defaultCenter postNotificationName:@"CSBackupAccountChanged" object:nil];
    Check(!page.items[0].actionBlock && page.displayedEpoch==priorEpoch,@"account epoch change clears rows even while the old store remains ready and keeps the page's original binding");
    staleEpochAction();Check(alerts==1 && !page.items[0].actionBlock,@"stale account epoch blocks record details");
    [parent reload];parent.sections[2].items[0].actionBlock();page=(id)navigation.topViewController;
    other.ready=NO;[page reload];Check(!page.items[0].actionBlock && [page.items[0].title isEqual:@"暂无执行记录"],@"unavailable store does not expose records");
    other.ready=YES;backupReady=NO;[page reload];Check(!page.items[0].actionBlock,@"backup not ready hides record rows");
    backupReady=YES;suspended=YES;[page reload];Check(!page.items[0].actionBlock,@"account suspension hides record rows");
    suspended=NO;[page viewWillAppear:NO];Check([page.items[0].title isEqual:@"任务 20"],@"returning to history reloads current records");
    void (^suspendedAction)(void)=page.items[0].actionBlock;suspended=YES;suspendedAction();Check(alerts==1 && !page.items[0].actionBlock,@"a suspension between rendering and selection blocks details");
    suspended=NO;epoch++;other.history=@[];[NSNotificationCenter.defaultCenter postNotificationName:@"CSBackupAccountChanged" object:nil];
    Check(page.displayedEpoch==epoch-1 && [page.items[0].title isEqual:@"暂无执行记录"],@"account-change notification clears the old history binding");
    Check([parent tableView:parent.tableView titleForFooterInSection:2]==nil && [[page tableView:page.tableView titleForFooterInSection:0] containsString:@"10"],@"record instructions live on the child page");
    printf("Scheduled task history: %lu checks passed\n",(unsigned long)checks);return 0;
}}
