#import <Foundation/Foundation.h>

static BOOL homeUsesGlass;
static BOOL CSTabBarWeChatGlassIsHomeActive(void) { return homeUsesGlass; }
static const CGFloat UITableViewAutomaticDimension = -1;
enum { UITableViewCellSeparatorStyleSingleLine, UITableViewCellStyleDefault };
enum { CSSettingItemTypeInput, CSTabBarStructureSeparated, CSTabBarStructureCentered };
typedef struct { CGFloat top, left, bottom, right; } UIEdgeInsets;
static UIEdgeInsets UIEdgeInsetsMake(CGFloat top, CGFloat left, CGFloat bottom, CGFloat right) {
    return (UIEdgeInsets){top, left, bottom, right};
}

@interface NSIndexPath (TableCoordinates)
@property (nonatomic, readonly) NSInteger section;
@property (nonatomic, readonly) NSInteger row;
@end
@implementation NSIndexPath (TableCoordinates)
- (NSInteger)section { return (NSInteger)[self indexAtPosition:0]; }
- (NSInteger)row { return (NSInteger)[self indexAtPosition:1]; }
@end

@interface UIColor : NSObject
+ (UIColor *)systemGroupedBackgroundColor;
@end
@implementation UIColor
+ (UIColor *)systemGroupedBackgroundColor { return [UIColor new]; }
@end

@interface UITableViewCell : NSObject
@property (nonatomic) BOOL userInteractionEnabled;
- (instancetype)initWithStyle:(NSInteger)style reuseIdentifier:(NSString *)identifier;
@end
@implementation UITableViewCell
- (instancetype)initWithStyle:(NSInteger)style reuseIdentifier:(NSString *)identifier { return [super init]; }
@end

@interface UITableView : NSObject
@property (nonatomic, strong) UIColor *backgroundColor;
@property (nonatomic) NSInteger separatorStyle;
@property (nonatomic) UIEdgeInsets separatorInset;
@property (nonatomic, copy) void (^onReload)(void);
@property (nonatomic) NSUInteger reloadCount;
- (void)reloadData;
- (id)dequeueReusableCellWithIdentifier:(NSString *)identifier forIndexPath:(NSIndexPath *)indexPath;
- (void)deselectRowAtIndexPath:(NSIndexPath *)indexPath animated:(BOOL)animated;
@end
@implementation UITableView
- (void)reloadData { self.reloadCount++; if (self.onReload) self.onReload(); }
- (id)dequeueReusableCellWithIdentifier:(NSString *)identifier forIndexPath:(NSIndexPath *)indexPath { return nil; }
- (void)deselectRowAtIndexPath:(NSIndexPath *)indexPath animated:(BOOL)animated {}
@end

@interface CSSettingItem : NSObject
@property (nonatomic) NSInteger itemType;
@property (nonatomic, copy) void (^actionBlock)(void);
@end
@implementation CSSettingItem
@end

@interface CSSettingSection : NSObject
@property (nonatomic, copy) NSString *header;
@property (nonatomic, copy) NSArray<CSSettingItem *> *items;
@end
@implementation CSSettingSection
@end

@interface CSSettingTableViewCell : UITableViewCell
+ (void)registerToTableView:(UITableView *)tableView;
+ (NSString *)reuseIdentifier;
- (void)configureWithItem:(CSSettingItem *)item;
@end
@implementation CSSettingTableViewCell
+ (void)registerToTableView:(UITableView *)tableView {}
+ (NSString *)reuseIdentifier { return @"setting"; }
- (void)configureWithItem:(CSSettingItem *)item {}
@end

@interface CSSettingsTableViewController : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UITableView *tableView;
- (void)viewDidLoad;
- (void)viewDidAppear:(BOOL)animated;
@end
@implementation CSSettingsTableViewController
- (void)viewDidLoad {}
- (void)viewDidAppear:(BOOL)animated {}
@end

@interface TabBarSettingsProbe : CSSettingsTableViewController
@property (nonatomic) BOOL weChatGlassActive;
@property (nonatomic) NSInteger structure;
@property (nonatomic, strong) CSSettingItem *previewItem, *structureItem;
@property (nonatomic, copy) NSArray<CSSettingSection *> *sections;
- (void)rebuildSections;
- (void)refreshStylePreview;
@end
@implementation TabBarSettingsProbe
- (void)loadCurrentSettings {}
- (void)setupData { [self rebuildSections]; }
- (void)refreshStylePreview {}
- (void)rebuildSections {
    NSUInteger count = self.weChatGlassActive ? 8 : 11;
    NSMutableArray<CSSettingSection *> *sections = [NSMutableArray array];
    for (NSUInteger index = 0; index < count; index++) {
        CSSettingSection *section = [CSSettingSection new];
        section.header = index == 0 ? @"主设置" : [NSString stringWithFormat:@"Section %lu", (unsigned long)index];
        section.items = @[self.structureItem];
        [sections addObject:section];
    }
    self.sections = sections;
}
- (UITableViewCell *)previewCellForTableView:(UITableView *)tableView { return [UITableViewCell new]; }
- (UITableViewCell *)structureCellForTableView:(UITableView *)tableView { return [UITableViewCell new]; }
- (void)applyIndicatorAvailabilityToCell:(CSSettingTableViewCell *)cell item:(CSSettingItem *)item {}
- (BOOL)isItemUnavailable:(CSSettingItem *)item { return NO; }
- (void)showInputDialogForItem:(CSSettingItem *)item { abort(); }
#include "TabBarSettingsMethods.inc"
@end

static NSIndexPath *Path(NSUInteger section, NSUInteger row) {
    NSUInteger indexes[] = {section, row};
    return [NSIndexPath indexPathWithIndexes:indexes length:2];
}

static void CheckStaleRequests(TabBarSettingsProbe *probe) {
    UITableView *table = probe.tableView;
    assert([probe tableView:table titleForHeaderInSection:10] == nil);
    assert([probe tableView:table titleForFooterInSection:10] == nil);
    assert([probe tableView:table numberOfRowsInSection:10] == 0);
    assert([probe tableView:table heightForRowAtIndexPath:Path(10,0)] == UITableViewAutomaticDimension);
    assert([probe tableView:table heightForRowAtIndexPath:Path(0,1)] == UITableViewAutomaticDimension);
    assert([probe tableView:table cellForRowAtIndexPath:Path(10,0)] != nil);
    [probe tableView:table didSelectRowAtIndexPath:Path(10,0)];
}

int main(void) {
    @autoreleasepool {
        TabBarSettingsProbe *probe = [TabBarSettingsProbe new];
        probe.tableView = [UITableView new];
        probe.structureItem = [CSSettingItem new];
        homeUsesGlass = YES;
        [probe viewDidLoad];
        assert(probe.weChatGlassActive && probe.sections.count == 8);
        assert(probe.tableView.reloadCount == 0);
        [probe viewDidAppear:YES];
        assert(probe.tableView.reloadCount == 0);
        assert([[probe tableView:probe.tableView titleForHeaderInSection:0] isEqualToString:@"主设置"]);
        assert([probe tableView:probe.tableView heightForRowAtIndexPath:Path(0,0)] == 64);

        homeUsesGlass = NO;
        [probe viewDidAppear:YES];
        assert(!probe.weChatGlassActive && probe.sections.count == 11 && probe.tableView.reloadCount == 1);
        __weak TabBarSettingsProbe *weakProbe = probe;
        probe.tableView.onReload = ^{ CheckStaleRequests(weakProbe); };
        homeUsesGlass = YES;
        [probe viewDidAppear:YES];
        assert(probe.weChatGlassActive && probe.sections.count == 8 && probe.tableView.reloadCount == 2);
        puts("Tab bar settings crash regression passed");
    }
}
