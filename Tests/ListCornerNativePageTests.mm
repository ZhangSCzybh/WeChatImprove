// Host regression. Native methods below model the branches found in 8.0.81.35.
// Logos, page lifecycle, section policy, configuration and the cell core are production code.
#import "Fixture.h"
#import "substrate.h"
#import "CSListCornerNativeCells.h"
#import "CSListCornerNativePages.h"
#import "CSGroupListAdapter.h"

static NSUInteger checks, failures, attempts, nativeEnds, nativeViews, groupReads, binds, finishes, resets, repairs;
static BOOL installed, unsupportedHost, groupActive, groupValid, projectedFirst, projectedLast, redesign = YES, expectBound = YES;
static BOOL groupLayoutHeld;
static void (^startup)(void), (^endAction)(void), (^makeRow)(UITableViewCell *), (^insideNative)(void);
static NSMutableArray<NSString *> *events;
static UITableViewCell *nextCell;
static id profileInfo;
static CSListCornerConfiguration *config;
#import <math.h>
static char roleKey;
// Counting wrappers forward to the unmodified production core, compiled with link aliases.
extern "C" void CSNativeListTestCoreBind(UITableViewCell *, UITableView *, CSListCornerPage, BOOL, BOOL);
extern "C" void CSNativeListTestCoreFinish(UITableViewCell *);
extern "C" void CSNativeListTestCoreRepair(UITableViewCell *);
extern "C" void CSNativeListTestCoreReset(UITableViewCell *);
extern "C" BOOL CSNativeListTestCoreGate(void);
static void Check(BOOL ok, const char *message) { checks++; if (!ok) { ++failures; fprintf(stderr, "FAIL: %s\n", message); } }
static NSIndexPath *P(NSInteger section, NSInteger row) { return [NSIndexPath indexPathForRow:row inSection:section]; }
static NSArray *Role(UITableViewCell *cell) { return objc_getAssociatedObject(cell, &roleKey); }
static UIColor *Color(CGFloat v) { return [UIColor colorWithRed:v green:v blue:v alpha:1]; }
static UIView *View(CGFloat width, CGFloat height) { return [[UIView alloc] initWithFrame:CGRectMake(0,0,width,height)]; }
static void DrainMainQueue(void) {
    __block BOOL done = NO;
    dispatch_async(dispatch_get_main_queue(), ^{ done = YES; });
    while (!done) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.001]];
}

@interface MMTableViewCell : UITableViewCell
@property(nonatomic) UIEdgeInsets contentViewInsets, selectedBackgroundViewInsets;
@property(nonatomic, strong) UIView *redesignCardView;
@property(nonatomic) BOOL hasRedesignCardConfiguration, redesignShowsSeparator, usesContentViewAccessoryLayout;
@property(nonatomic) CGFloat redesignCardHorizontalInset, redesignSeparatorLeadingInset;
@property(nonatomic) NSUInteger redesignCardCorners;
@end
@implementation MMTableViewCell
- (void)configureRedesignCardWithHorizontalInset:(CGFloat)inset isFirstRow:(BOOL)first isLastRow:(BOOL)last
    showsSeparator:(BOOL)separator separatorLeadingInset:(CGFloat)leading backgroundColor:(UIColor *)color {
    self.hasRedesignCardConfiguration = YES;
    self.redesignCardHorizontalInset = inset;
    self.redesignSeparatorLeadingInset = leading;
    self.redesignShowsSeparator = separator;
    self.redesignCardCorners = (first ? UIRectCornerTopLeft | UIRectCornerTopRight : 0) |
        (last ? UIRectCornerBottomLeft | UIRectCornerBottomRight : 0);
    if (!self.backgroundView) self.backgroundView = View(self.bounds.size.width, self.bounds.size.height);
    if (!self.redesignCardView) {
        self.redesignCardView = View(self.bounds.size.width, self.bounds.size.height);
        [self.backgroundView addSubview:self.redesignCardView];
    }
    self.redesignCardView.backgroundColor = color;
}
- (void)layoutContentViewPreservingSystemInsets {}
- (void)layoutRedesignCardSubviews {}
- (void)layoutRedesignSelectionBackground {}
@end

static UITableViewCell *Cell(UITableView *table, NSIndexPath *path) {
    UITableViewCell *cell = [[MMTableViewCell alloc] initWithFrame:CGRectMake(0,0,390,50)];
    cell.contentView.frame = cell.bounds; cell.path = path; [table addSubview:cell]; return cell;
}
void CSBackupWhenReady(void (^block)(void)) { @autoreleasepool { startup = [block copy]; } }
void MSHookMessageEx(Class cls, SEL sel, IMP replacement, IMP *original) {
    ++attempts;
    unsigned count = 0; Method *list = class_copyMethodList(cls,&count); *original = NULL;
    for (unsigned i = 0; i < count; i++) if (method_getName(list[i]) == sel) { *original = method_setImplementation(list[i],replacement); break; }
    free(list);
    if (!*original) { fprintf(stderr,"Missing hook slot: %s %s\n",class_getName(cls),sel_getName(sel)); ++failures; }
    Check(installed, "page hooks installed after cell hooks");
}
BOOL CSListCornerNativeSupportsHost(void) { return !unsupportedHost && CSNativeListTestCoreGate(); }
void CSListCornerNativeInstallCellHooks(void) { Check(!installed,"one cell group"); installed = YES; }
void CSListCornerNativeBindCell(UITableViewCell *cell, UITableView *table, CSListCornerPage page, BOOL first, BOOL last) {
    binds++; [events addObject:@"bind"]; CSNativeListTestCoreBind(cell, table, page, first, last);
    objc_setAssociatedObject(cell,&roleKey,@[@(page), @(first), @(last)], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
void CSListCornerNativeFinishCell(UITableViewCell *cell) {
    finishes++; [events addObject:@"finish"]; Check(Role(cell) != nil,"finish has current role");
    CSNativeListTestCoreFinish(cell);
    Check(CSListCornerNativeCardSurface(cell) != nil, "production cell core finished the native row");
}
void CSListCornerNativeRepairCell(UITableViewCell *cell) {
    repairs++; Check(Role(cell) != nil,"repair uses a live role"); CSNativeListTestCoreRepair(cell);
}
void CSListCornerNativeResetCell(UITableViewCell *cell) {
    resets++; [events addObject:@"reset"]; CSNativeListTestCoreReset(cell);
    Check(!CSListCornerNativeCardSurface(cell), "production cell core released the native row surface");
    objc_setAssociatedObject(cell,&roleKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@implementation CSGroupListAdapter
+ (instancetype)adapterForTable:(id)table { return [table groupAdapter]; }
- (BOOL)isActive { return groupActive; }
- (BOOL)sessionLayoutHeld { return groupLayoutHeld; }
- (BOOL)usesNativeSessionModel { return NO; }
- (NSUInteger)changeDepth { return 0; }
@end
BOOL CSGroupCardPosition(UITableView *table, NSIndexPath *path, BOOL *first, BOOL *last) {
    groupReads++; if (!table.groupAdapter || !groupActive || !groupValid) return NO;
    *first = projectedFirst; *last = projectedLast; return YES;
}
@interface MMTableView : UITableView
- (void)didMoveToWindow;
@end
@implementation MMTableView
- (BOOL)isHideExtraFooterLine { return !self.footerLineVisible; }
- (void)layoutSubviews { [super layoutSubviews]; }
- (void)didMoveToWindow {}
@end
@interface MainFrameTableView : MMTableView
@property(nonatomic) NSUInteger groupedLayouts;
@end
@implementation MainFrameTableView
- (void)layoutSubviews {
    self.groupedLayouts++;
    CSGroupWithDisplayIndices(self, ^{ [super layoutSubviews]; });
}
@end
static MMTableView *TableWithClass(id owner, Class type) {
    MMTableView *table = [[type alloc] initWithFrame:CGRectMake(0,0,390,700)];
    table.responder = owner; table.window = [UIWindow new]; table.window.windowScene = [NSObject new];
    table.rows = @[@2,@0,@0,@1,@3]; table.showsVerticalScrollIndicator = YES; table.footerLineVisible = YES;
    table.separatorStyle = (UITableViewCellSeparatorStyle)1; table.traitCollection.userInterfaceStyle = UIUserInterfaceStyleLight;
    return table;
}
static MMTableView *Table(id owner) { return TableWithClass(owner, MMTableView.class); }
@interface NSObject (CSNativeListFixtureSelectors)
- (void)initTableView;
- (void)initView;
- (void)viewWillAppear:(BOOL)animated;
- (void)viewDidLayoutSubviews;
- (void)traitCollectionDidChange:(id)old;
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path;
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path;
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table;
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section;
- (CGFloat)tableView:(id)table heightForFooterInSection:(NSInteger)section;
- (UIView *)tableView:(id)table viewForFooterInSection:(NSInteger)section;
@end
static UIView *nativeSection;
@implementation MMUIViewController
- (void)traitCollectionDidChange:(id)old {}
- (CGFloat)tableView:(id)table heightForHeaderInSection:(NSInteger)section { return 7; }
- (CGFloat)tableView:(id)table heightForFooterInSection:(NSInteger)section { return 4; }
- (UIView *)tableView:(id)table viewForHeaderInSection:(NSInteger)section { return nativeSection; }
- (UIView *)tableView:(id)table viewForFooterInSection:(NSInteger)section { return nativeSection; }
@end
@implementation MMTabBarBaseViewController @end
@implementation NewMainFrameViewController
- (void)initTableView {}
- (void)viewWillAppear:(BOOL)animated {}
- (void)viewDidLayoutSubviews {}
- (void)traitCollectionDidChange:(id)previous {}
- (UIView *)tableView:(id)table viewForFooterInSection:(NSInteger)section { return nativeSection; }
- (CGFloat)tableView:(id)table heightForFooterInSection:(NSInteger)section { return 4; }
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path { [events addObject:@"native-display"]; }
- (void)tableView:(UITableView *)table didEndDisplayingCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    nativeEnds++; [events addObject:@"native-end"]; if (endAction) endAction();
}
@end
@interface ContactsViewController : MMTabBarBaseViewController { @public UITableView *m_tableView; UILabel *m_countLabel; }
- (void)initCountLabel:(id)table;
@end
@implementation ContactsViewController
- (void)initTableView {}
- (void)viewWillAppear:(BOOL)animated {}
- (void)viewDidLayoutSubviews {}
- (void)initCountLabel:(id)table {}
- (CGFloat)tableView:(id)table heightForHeaderInSection:(NSInteger)section { return 7; }
- (UIView *)tableView:(id)table viewForHeaderInSection:(NSInteger)section { return nativeSection; }
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path { [events addObject:@"native-display"]; }
@end
@interface FindFriendEntryViewController : MMTabBarBaseViewController { @public UITableView *m_tableView; }
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell indexPath:(NSIndexPath *)path;
@end
static void NativeConfigure(UITableViewCell *cell) {
    [events addObject:@"native-configure"];
    Check((Role(cell) != nil) == expectBound, "native configure sees the expected binding at entry");
}
@implementation FindFriendEntryViewController
- (void)initTableView {}
- (void)viewWillAppear:(BOOL)animated {}
- (void)viewDidLayoutSubviews {}
- (CGFloat)tableView:(id)table heightForHeaderInSection:(NSInteger)section { return 7; }
- (CGFloat)tableView:(id)table heightForFooterInSection:(NSInteger)section { return 4; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return table.rows.count; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return table.rows[section].integerValue; }
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (redesign) [self configureRedesignAppearanceForCell:nextCell indexPath:path];
    return nextCell;
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    if (redesign) [self configureRedesignAppearanceForCell:cell indexPath:path];
    if (insideNative) insideNative(); [events addObject:@"native-display"];
}
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell indexPath:(NSIndexPath *)path { NativeConfigure(cell); }
@end
@interface WCTableViewManager : NSObject { @public UITableView *_tableView; }
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell cellManager:(id)info indexPath:(NSIndexPath *)path;
@end
@implementation WCTableViewManager
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return table.rows.count; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return table.rows[section].integerValue; }
- (CGFloat)tableView:(id)table heightForHeaderInSection:(NSInteger)section { return 7; }
- (CGFloat)tableView:(id)table heightForFooterInSection:(NSInteger)section { return 4; }
- (UIView *)tableView:(id)table viewForHeaderInSection:(NSInteger)section { return nativeSection; }
- (UIView *)tableView:(id)table viewForFooterInSection:(NSInteger)section { return nativeSection; }
- (id)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (makeRow) makeRow(nextCell);
    if (redesign) [self configureRedesignAppearanceForCell:nextCell cellManager:profileInfo indexPath:path];
    return nextCell;
}
- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    if (redesign) [self configureRedesignAppearanceForCell:cell cellManager:profileInfo indexPath:path];
    [events addObject:@"native-display"];
}
- (void)configureRedesignAppearanceForCell:(UITableViewCell *)cell cellManager:(id)info indexPath:(NSIndexPath *)path { NativeConfigure(cell); }
@end
@interface CSNativeListInfo : NSObject
@property(nonatomic,strong) id userInfo;
@end
@implementation CSNativeListInfo @end
@interface MoreViewController : MMTabBarBaseViewController { @public WCTableViewManager *m_tableViewMgr; UITableView *_frontTableView; __weak UILabel *_nickNameLabel; }
@property(nonatomic) BOOL wrap;
@property(nonatomic, weak) UIView *profileHeaderInteractionButton;
@property(nonatomic, strong) UIView *nextInlineHeader;
@property(nonatomic, copy) void (^statusLayout)(void);
- (void)setFrontTableView:(UITableView *)table;
- (void)makeHeaderView;
- (void)updateProfileStatusHeaderDragGeometry;
- (CGFloat)layoutProfileCardMainContentWithAvatar:(UIView *)avatar nickname:(UIView *)nickname account:(UIView *)account
    qrCode:(UIView *)qrCode arrow:(UIView *)arrow;
- (void)installProfileHeaderView:(UIView *)header;
- (void)makeProfileCardCell:(UITableViewCell *)cell cellInfo:(CSNativeListInfo *)info;
@end
@implementation MoreViewController
- (void)initView {}
- (void)viewWillAppear:(BOOL)animated {}
- (void)viewDidLayoutSubviews {}
- (void)setFrontTableView:(UITableView *)table { _frontTableView = table; }
- (void)makeHeaderView {
    nativeViews++;
    if (self.nextInlineHeader) {
        self.profileHeaderInteractionButton = self.nextInlineHeader;
        [self installProfileHeaderView:self.nextInlineHeader];
    }
}
- (void)updateProfileStatusHeaderDragGeometry {
    if (self.statusLayout) self.statusLayout();
}
- (CGFloat)layoutProfileCardMainContentWithAvatar:(UIView *)avatar nickname:(UIView *)nickname account:(UIView *)account
    qrCode:(UIView *)qrCode arrow:(UIView *)arrow {
    return CGRectGetMaxY(avatar.frame);
}
- (void)installProfileHeaderView:(UIView *)header {
    if (!header) { m_tableViewMgr->_tableView.tableHeaderView = nil; return; }
    UIView *container = self.wrap ? View(390,100) : header;
    if (self.wrap) [container addSubview:header];
    m_tableViewMgr->_tableView.tableHeaderView = container; [m_tableViewMgr->_tableView addSubview:container];
}
- (void)makeProfileCardCell:(UITableViewCell *)cell cellInfo:(CSNativeListInfo *)info {
    UIView *profile = info.userInfo; profile.frame = cell.contentView.bounds; [cell.contentView addSubview:profile];
}
@end

static void TestSession(NSUserDefaults *defaults) {
    NewMainFrameViewController *owner = [NewMainFrameViewController new]; MMTableView *table = Table(owner); owner->m_tableView=table;
    UIColor *nativeCanvas=Color(.43), *nativeBacking=Color(.36);
    table.backgroundColor=nativeCanvas; table.backgroundView=View(390,100); table.backgroundView.backgroundColor=nativeBacking;
    Check([owner tableView:table heightForHeaderInSection:1] == 7+config.snapshot.pinnedGap,"synchronous native header during init can register its exact main table");
    [owner initTableView]; [owner viewWillAppear:YES]; table.rows=@[@1,@2,@3];
    Check(table.begins==0,"initial visit leaves spacing alone");
    UITableViewCell *cell=Cell(table,P(1,1)); [events removeAllObjects];
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([Role(cell) isEqual:@[@(CSListCornerPageSession),@NO,@YES]] && [events isEqual:@[@"bind",@"native-display",@"finish"]],"session ordinary row delivery");
    NSUInteger priorRepairs = repairs, priorReloads = table.reloads;
    [defaults setBool:YES forKey:@"unrelated.fixture.preference"];
    [NSNotificationCenter.defaultCenter postNotificationName:NSUserDefaultsDidChangeNotification object:defaults];
    [owner viewDidLayoutSubviews];
    Check(repairs==priorRepairs && table.reloads==priorReloads, "unrelated defaults leave the displayed session row alone");
    CGFloat previousRadius = config.snapshot.radius;
    [config saveNumber:previousRadius+1 forKey:kListCornerRadiusKey];
    [owner viewDidLayoutSubviews]; [owner viewDidLayoutSubviews];
    Check(repairs==priorRepairs+1 && CSListCornerNativeCardSurface(cell).layer.cornerRadius==previousRadius+1,
          "one effective radius change repairs the displayed row once");
    [config saveNumber:previousRadius forKey:kListCornerRadiusKey]; [owner viewDidLayoutSubviews];
    table.groupAdapter=[CSGroupListAdapter new]; groupActive=groupValid=projectedFirst=YES; projectedLast=NO;
    table.throwsOnQuery=YES; NSUInteger before=groupReads;
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:P(7,40)];
    Check([Role(cell) isEqual:@[@(CSListCornerPageSession),@YES,@NO]] && groupReads==before+1,"active group role before table coordinates");
    groupValid=NO; before=resets;
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:P(7,42)];
    Check(!Role(cell) && resets==before+1,"invalid projection resets plain cell and skips native counts");
    groupActive=NO; table.throwsOnQuery=NO; cell.path=P(1,0);
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path]; before=resets; [events removeAllObjects];
    [owner tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path];
    Check(!Role(cell) && resets==before+1 && nativeEnds==1 && [events isEqual:@[@"native-end",@"reset"]],"session native didEnd and one reset after original");
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path]; before=resets;
    endAction=^{ [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path]; };
    [owner tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path]; endAction=nil;
    Check(Role(cell) && resets==before,"nested redisplay survives its previous didEnd");
    table.throwsOnQuery=YES; NSUInteger reads=table.visibleCellReads; before=repairs;
    UIView *gap=[owner tableView:table viewForHeaderInSection:1]; [table addSubview:gap];
    Check(gap!=nativeSection && [owner tableView:table heightForHeaderInSection:1]==7+config.snapshot.pinnedGap && [owner tableView:table heightForFooterInSection:1]==0.01,"session inherited headers and native footers share legacy policy");
    UIView *footer=[owner tableView:table viewForFooterInSection:1]; [table addSubview:footer];
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleDark; [owner traitCollectionDidChange:nil]; before=repairs;
    Check([footer.backgroundColor isEqual:table.backgroundColor],"session footer uses its table's dark canvas");
    UIView *oldBacking=table.backgroundView;
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    table.backgroundView=View(390,100); [NSNotificationCenter.defaultCenter postNotificationName:UISceneDidActivateNotification object:[NSObject new]];
    Check(!table.backgroundView.backgroundColor && repairs==before,"other scene does not reactivate this page");
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    DrainMainQueue();
    Check([table.backgroundView.backgroundColor isEqual:table.backgroundColor] && repairs==before+1 && table.visibleCellReads==reads,"foreground repairs only registered cells and changed backing");
    Check([oldBacking.backgroundColor isEqual:nativeBacking],"removed backing relinquishes the plugin's tint");
    [config saveNumber:18 forKey:kListTopSessionTopMarginKey]; [owner viewDidLayoutSubviews];
    Check(table.begins==0,"layout never starts spacing transaction");
    groupActive=YES; [owner viewWillAppear:YES]; Check(table.begins==0,"compatibility projection holds spacing update");
    groupActive=NO; [owner viewWillAppear:YES]; [owner viewWillAppear:YES]; DrainMainQueue();
    Check(table.begins==1 && table.ends==1,"one safe remeasurement after spacing change");
    table.throwsOnQuery=NO;
    table.hasUncommittedUpdates=YES;
    [config saveNumber:19 forKey:kListTopSessionTopMarginKey]; [owner viewWillAppear:YES];
    [table layoutSubviews]; DrainMainQueue();
    Check(table.begins==1 && table.ends==1,"spacing while a native transaction is open waits off-stack");
    table.hasUncommittedUpdates=NO; [table endUpdates];
    Check(table.begins==1 && table.ends==2,"native commit leaves measurement to the main queue");
    DrainMainQueue();
    Check(table.begins==2 && table.ends==3,"native commit retries one spacing measurement without another appearance");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews];
    Check(!Role(cell) && [table.backgroundColor isEqual:nativeCanvas] && !table.backgroundView.backgroundColor &&
        table.showsVerticalScrollIndicator,"disable returns the row, canvas, current backing, and scroll indicator to native");
    Check([owner tableView:table viewForHeaderInSection:1]==nativeSection && [owner tableView:table heightForHeaderInSection:1]==7,"disabled native section identity and height");
    [config saveEnabled:YES];
    table.responder=nil; owner->m_tableView=nil;
}

static void TestColdBackgroundSession(void) {
    UIApplication.sharedApplication.applicationState = UIApplicationStateBackground;
    NewMainFrameViewController *owner = [NewMainFrameViewController new];
    MainFrameTableView *table = (MainFrameTableView *)TableWithClass(owner, MainFrameTableView.class);
    owner->m_tableView = table;
    table.rows = @[@1, @2];
    UITableViewCell *cell = Cell(table, P(1, 1));
    NSUInteger before = binds;
    [owner initTableView];
    [owner viewWillAppear:NO];
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    [table layoutSubviews];
    DrainMainQueue();
    Check(!Role(cell) && binds == before && table.begins == 0 && table.visibleCellReads == 0 && table.groupedLayouts == 1,
        "cold background launch leaves native session delivery and spacing alone");
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillEnterForegroundNotification object:nil];
    DrainMainQueue();
    Check(!Role(cell) && table.begins == 0, "will-enter-foreground leaves session repairs pending");
    UIApplication.sharedApplication.applicationState = UIApplicationStateActive;
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    Check(!Role(cell) && table.begins == 0, "activation does not synchronously reenter table layout");
    DrainMainQueue();
    Check([Role(cell) isEqual:@[@(CSListCornerPageSession), @NO, @YES]] && binds == before+1,
        "active session styles the mounted cell once");
    Check(table.begins == 1 && table.visibleCellReads == 0,
        "active session remeasures once without querying UIKit visible cells");
    table.responder=nil; owner->m_tableView=nil;
}

static void TestSessionTabReturn(void) {
    NewMainFrameViewController *owner = [NewMainFrameViewController new];
    MMTableView *table = Table(owner); owner->m_tableView = table;
    UIWindow *window = table.window;
    table.window = nil;
    table.rows = @[@1, @2];
    [owner initTableView];
    UITableViewCell *pinned = Cell(table, P(1, 0));
    UITableViewCell *retained = Cell(table, P(1, 1));
    [owner tableView:table willDisplayCell:pinned forRowAtIndexPath:pinned.path];
    UIView *card = CSListCornerNativeCardSurface(pinned);
    UIColor *paint = [config.snapshot backgroundForStyle:table.traitCollection.userInterfaceStyle];
    Check(card && [card.backgroundColor isEqual:paint], "foreground card is prepared even before table attachment");
    card.backgroundColor = Color(.72);
    [owner viewWillAppear:YES];
    Check(!Role(retained) && table.visibleCellReads == 0, "off-window appearance leaves the mounted-row pass pending");
    table.window = window;
    table.groupAdapter = [CSGroupListAdapter new];
    groupLayoutHeld = YES;
    NSUInteger readsBeforeAdmission = table.queries;
    [table didMoveToWindow];
    Check(!Role(retained) && table.queries == readsBeforeAdmission, "held group projection leaves the mounted-row scan pending");
    groupLayoutHeld = NO;
    [table didMoveToWindow];
    Check([card.backgroundColor isEqual:paint] && CSListCornerNativeCardSurface(retained),
        "first table attachment repairs retained and newly mounted cards synchronously");
    NSUInteger repaired = repairs;
    [table layoutSubviews];
    DrainMainQueue();
    Check(repairs == repaired && table.visibleCellReads == 0 && table.reloads == 0 && table.begins == 0,
        "return consumes one mounted-row pass without reload, measurement or a second repair");
    table.responder = nil; owner->m_tableView = nil;
}

static void TestContacts(void) {
    ContactsViewController *owner=[ContactsViewController new]; MMTableView *table=Table(owner); owner->m_tableView=table;
    UIColor *nativeIndex=Color(.3); table.sectionIndexBackgroundColor=nativeIndex;
    [owner initTableView]; UITableViewCell *cell=Cell(table,P(0,0));
    UITableViewHeaderFooterView *section=[[UITableViewHeaderFooterView alloc] initWithFrame:CGRectMake(0,0,390,28)];
    UIImageView *background=[[UIImageView alloc] initWithFrame:section.bounds]; NSObject *image=[NSObject new];
    background.image=image; section.backgroundView=background; [section addSubview:background];
    section.backgroundColor=Color(.64); [table addSubview:section]; nativeSection=section;
    for (NSArray *c in @[@[@0,@0,@YES,@NO], @[@0,@1,@NO,@NO], @[@3,@0,@NO,@YES], @[@4,@2,@NO,@YES]]) {
        [owner tableView:table willDisplayCell:cell forRowAtIndexPath:P([c[0] integerValue],[c[1] integerValue])];
        Check([Role(cell) isEqual:@[@(CSListCornerPageContacts),c[2],c[3]]],"contact leading/trailing nonempty section in 0–3");
    }
    table.rows=@[@0,@0,@1]; cell.path=P(2,0);
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([Role(cell) isEqual:@[@(CSListCornerPageContacts),@YES,@YES]],"filtered contact list with one nonempty shortcut section");
    [owner tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path];
    Check(!Role(cell),"optional end-display handles a plain contacts cell");
    Check(![owner tableView:table viewForHeaderInSection:3] && [owner tableView:table heightForHeaderInSection:3]==0 &&
          [owner tableView:table viewForHeaderInSection:4]==nativeSection && [owner tableView:table heightForFooterInSection:4]==0,"contacts native letters, hidden shortcut separators, footer policy");
    UIView *footer=View(390,40); UILabel *label=[UILabel new]; label.text=@"236 个朋友"; [footer addSubview:label];
    footer.backgroundColor=Color(.52); label.backgroundColor=Color(.23);
    table.tableFooterView=footer; [table addSubview:footer]; owner->m_countLabel=label; [owner initCountLabel:table];
    Check([label.text isEqual:@"236 个朋友"] && [footer.backgroundColor isEqual:table.backgroundColor] && [table.sectionIndexBackgroundColor isEqual:UIColor.clearColor],"contacts count and index");
    Check(table.separatorStyle == (UITableViewCellSeparatorStyle)1, "table separator style stays native for unsupported rows");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews];
    Check([table.sectionIndexBackgroundColor isEqual:nativeIndex] && table.showsVerticalScrollIndicator && table.footerLineVisible && table.separatorStyle==(UITableViewCellSeparatorStyle)1,"restore native table chrome when disabled");
    Check(background.image==image && [section.backgroundColor isEqual:Color(.64)] && [footer.backgroundColor isEqual:Color(.52)] && [label.backgroundColor isEqual:Color(.23)],"disabled contacts restore the registered header image and native count surfaces");
    [config saveEnabled:YES]; [owner viewDidLayoutSubviews]; [owner tableView:table viewForHeaderInSection:4];
    Check(!background.image && [footer.backgroundColor isEqual:table.backgroundColor],"contacts surfaces decorated again");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews];
    Check(background.image==image && [footer.backgroundColor isEqual:Color(.52)],"second disable restores newly tracked contacts paint");
    [config saveEnabled:YES]; [owner viewDidLayoutSubviews]; [owner tableView:table viewForHeaderInSection:4];
    owner->m_tableView=Table(owner); [owner initTableView];
    Check(background.image==image && [footer.backgroundColor isEqual:Color(.52)] && [label.backgroundColor isEqual:Color(.23)],"detach restores the old table even after the controller switched its ivar");
    nativeSection=View(390,6);
}

static void TestDiscover(void) {
    FindFriendEntryViewController *owner=[FindFriendEntryViewController new]; MMTableView *table=Table(owner); owner->m_tableView=table;
    [owner initTableView]; [owner viewWillAppear:YES];
    UITableViewCell *cell=Cell(table,P(0,1)); nextCell=cell; [events removeAllObjects]; NSUInteger before=binds, reads=table.queries;
    Check([owner tableView:table cellForRowAtIndexPath:cell.path]==cell,"return native instance");
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check(binds==before+1 && table.queries==reads+2 && [events isEqual:@[@"bind",@"native-configure",@"native-configure",@"native-display",@"finish"]],"two native redesign branches bind/resolve one role and finish once");
    UITableViewCell *unsupported=[[UITableViewCell alloc] initWithFrame:CGRectMake(0,0,390,50)];
    [table addSubview:unsupported]; unsupported.path=P(0,0); expectBound=NO; nextCell=unsupported;
    before=binds; reads=table.queries;
    [owner tableView:table cellForRowAtIndexPath:unsupported.path]; [owner tableView:table willDisplayCell:unsupported forRowAtIndexPath:unsupported.path];
    Check(!Role(unsupported) && !unsupported.backgroundView && binds==before && table.queries==reads,"unsupported cell keeps native surfaces without a role query");
    [unsupported removeFromSuperview]; expectBound=YES; nextCell=cell;
    [owner tableView:table cellForRowAtIndexPath:cell.path]; table.rows=@[@3];
    [owner tableView:table numberOfRowsInSection:0]; [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([Role(cell) isEqual:@[@(CSListCornerPageDiscover),@NO,@NO]],"changed count invalidates pending last role at same path");
    redesign=NO; [events removeAllObjects]; cell.path=P(0,2); [owner tableView:table cellForRowAtIndexPath:cell.path];
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([events isEqual:@[@"native-display",@"bind",@"finish"]] && [Role(cell)[2] boolValue],"plain rows that skip native redesign still finish");
    table.rows=@[@1]; cell.path=P(0,0); [owner tableView:table numberOfRowsInSection:0];
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([Role(cell) isEqual:@[@(CSListCornerPageDiscover),@YES,@YES]],"filter uses the actual table after moving a row");
    table.rows=@[@3]; cell.path=P(0,2);
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:P(3,1)]; Check(!Role(cell),"invalid native path resets without leaving old role");
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    MMTableView *other=Table(nil); [other addSubview:cell]; before=resets;
    [owner tableView:other willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check(!Role(cell) && resets==before+1 && other.queries==0,"plain row moving to unowned secondary table is cleaned");
    redesign=YES; expectBound=NO; UITableViewCell *foreign=Cell(other,P(0,0)); nextCell=foreign;
    [owner tableView:other cellForRowAtIndexPath:foreign.path]; [owner tableView:other willDisplayCell:foreign forRowAtIndexPath:foreign.path];
    Check(!Role(foreign) && other.queries==0,"foreign controller table bypasses nested configure"); expectBound=YES;
    [table addSubview:cell]; nextCell=cell;
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    insideNative=^{ [config saveEnabled:NO]; };
    [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path]; insideNative=nil;
    Check(!Role(cell), "switching off inside native display resets the pending role");
    [config saveEnabled:YES]; [owner tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path]; before=resets;
    owner->m_tableView=other; [owner initTableView];
    Check(!Role(cell) && resets==before+1 && table.reloads==0 && other.reloads==0,"replacing the registered main table retires bindings");
    [other addSubview:cell]; cell.path=P(0,1); [owner tableView:other willDisplayCell:cell forRowAtIndexPath:cell.path];
    [owner tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path];
    Check(Role(cell)!=nil,"late old-table didEnd preserves the new table's binding");
    [owner tableView:other didEndDisplayingCell:cell forRowAtIndexPath:cell.path]; Check(!Role(cell),"new table completes cleanup");
    [owner tableView:other willDisplayCell:cell forRowAtIndexPath:cell.path];
    cell.path=P(3,0); [owner tableView:other willDisplayCell:cell forRowAtIndexPath:cell.path];
    [owner tableView:other didEndDisplayingCell:cell forRowAtIndexPath:P(0,1)]; Check(Role(cell)!=nil,"late old-path didEnd preserves the reused row");
    [owner tableView:other didEndDisplayingCell:cell forRowAtIndexPath:cell.path];
}

static void TestMountedRolesAfterUpdates(void) {
    FindFriendEntryViewController *owner=[FindFriendEntryViewController new];
    MMTableView *table=Table(owner); owner->m_tableView=table; table.rows=@[@2];
    [owner initTableView]; [owner viewWillAppear:YES];
    UITableViewCell *leading=Cell(table,P(0,0)), *trailing=Cell(table,P(0,1));
    [owner tableView:table willDisplayCell:leading forRowAtIndexPath:leading.path];
    [owner tableView:table willDisplayCell:trailing forRowAtIndexPath:trailing.path];
    NSUInteger previousBinds=binds, previousReads=table.visibleCellReads;
    [table performBatchUpdates:^{ table.rows=@[@3]; } completion:nil];
    Check([Role(trailing)[2] boolValue],"native update does not restyle while its completion is unwinding");
    DrainMainQueue();
    Check([Role(leading)[1] boolValue] && ![Role(trailing)[2] boolValue] && binds==previousBinds+1 &&
        table.visibleCellReads==previousReads,"mounted boundary repair changes only the row with a new role");
    previousBinds=binds;
    [table performBatchUpdates:^{ table.rows=@[@2]; } completion:nil];
    DrainMainQueue();
    Check([Role(trailing)[2] boolValue] && binds==previousBinds+1,"deleting the last row restores the prior row's bottom corners");
}

@interface ProfileQRButton : UIView
@property(nonatomic,weak) id target;
@end
@implementation ProfileQRButton
- (NSArray<NSString *> *)actionsForTarget:(id)target forControlEvent:(NSUInteger)event {
    return target == self.target && event == UIControlEventTouchUpInside ? @[@"onShowMyQrCode"] : @[];
}
@end

@interface MMUIButton : UIView @end
@implementation MMUIButton @end
@interface MMCPLabel : UILabel @end
@implementation MMCPLabel @end
@interface MMUILabel : UILabel @end
@implementation MMUILabel @end
@interface MMHeadImageView : UIView @end
@implementation MMHeadImageView @end
@interface TextStatePublishEntryButton : MMUIButton @end
@implementation TextStatePublishEntryButton @end

static NSString *const ProfileFullName = @"微信资料页中的完整长昵称用于验证多行显示文本";
static NSString *const ProfileFullIdentifier = @"profile_test_account";
@interface CContactMgr : NSObject
- (instancetype)getSelfContact;
- (NSString *)m_nsNickName;
- (NSString *)getContactDisplayUsrName;
@end
@implementation CContactMgr
- (instancetype)getSelfContact { return self; }
- (NSString *)m_nsNickName { return ProfileFullName; }
- (NSString *)getContactDisplayUsrName { return ProfileFullIdentifier; }
@end
extern "C" id CSGetService(Class serviceClass) {
    return serviceClass == CContactMgr.class ? [CContactMgr new] : nil;
}

static NSArray<UIView *> *NativeProfileContent(MoreViewController *owner, UIView *profile, BOOL dedicatedLayout) {
    MMHeadImageView *avatar=[[MMHeadImageView alloc] initWithFrame:CGRectMake(16,12,48,48)];
    UILabel *name=[[MMCPLabel alloc] initWithFrame:CGRectMake(83,12,28,22)];
    name.text=@"微信资…";
    UILabel *identifier=[[MMUILabel alloc] initWithFrame:CGRectMake(83,35,36,19)];
    identifier.text=@"微信号：pro…";
    ProfileQRButton *qr=[[ProfileQRButton alloc] initWithFrame:CGRectMake(382,35,18,22)];
    qr.target=owner;
    UIView *arrow=[[UIImageView alloc] initWithFrame:CGRectMake(321,40,8,12)];
    NSArray *views=@[avatar,name,identifier,qr,arrow];
    for (UIView *item in views) [profile addSubview:item];
    if (dedicatedLayout) {
        Check([owner layoutProfileCardMainContentWithAvatar:avatar nickname:name account:identifier qrCode:qr arrow:arrow]==60,
              "observing the native layout keeps its content height");
    } else {
        owner->_nickNameLabel=name;
    }
    return views;
}

static BOOL ProfileContentFits(NSArray<UIView *> *views, UIView *profile) {
    UIView *avatar=views[0], *name=views[1], *identifier=views[2], *qr=views[3], *arrow=views[4];
    UILabel *shownName=nil, *shownIdentifier=nil;
    for (UIView *child in profile.subviews) {
        if (![child isKindOfClass:UILabel.class]) continue;
        UILabel *label=(UILabel *)child;
        if ([label.text isEqualToString:ProfileFullName]) shownName=label;
        if ([label.text isEqualToString:[@"微信号： " stringByAppendingString:ProfileFullIdentifier]]) shownIdentifier=label;
    }
    return CGRectEqualToRect(avatar.frame,CGRectMake(16,12,48,48)) && !avatar.hidden &&
        [qr isDescendantOfView:profile] && qr.hidden && name.hidden && identifier.hidden && !arrow.hidden &&
        shownName && shownIdentifier && !shownName.userInteractionEnabled && !shownIdentifier.userInteractionEnabled &&
        shownName.numberOfLines==0 && shownName.lineBreakMode==NSLineBreakByCharWrapping &&
        shownName.frame.size.width>28 && shownName.frame.size.height>shownName.font.pointSize*1.2 &&
        CGRectContainsRect(profile.bounds,shownName.frame) && CGRectContainsRect(profile.bounds,shownIdentifier.frame) &&
        CGRectGetMaxY(shownName.frame)<CGRectGetMinY(shownIdentifier.frame);
}

static NSArray<UIView *> *InlineTextStateContent(MoreViewController *owner, UIView *profile) {
    MMHeadImageView *avatar = [[MMHeadImageView alloc] initWithFrame:CGRectMake(16,12,48,48)];
    MMCPLabel *nickname = [[MMCPLabel alloc] initWithFrame:CGRectMake(83,12,28,22)];
    nickname.text = @"微信资…";
    MMUILabel *identifier = [[MMUILabel alloc] initWithFrame:CGRectMake(83,35,36,19)];
    identifier.text = @"微信号：pro…";
    ProfileQRButton *qr = [[ProfileQRButton alloc] initWithFrame:CGRectMake(382,35,18,22)];
    qr.target = owner;
    UIImageView *arrow = [[UIImageView alloc] initWithFrame:CGRectMake(321,40,8,12)];
    TextStatePublishEntryButton *status = [[TextStatePublishEntryButton alloc] initWithFrame:CGRectMake(83,71,84,22)];
    CGRect statusTextFrame = CGRectMake(8,2,68,18);
    MMUILabel *statusText = [[MMUILabel alloc] initWithFrame:statusTextFrame];
    statusText.text = @"状态";
    [status addSubview:statusText];
    NSArray *fields = @[avatar,nickname,identifier,qr,arrow,status];
    for (UIView *field in fields) [profile addSubview:field];
    return fields;
}

static void TestInlineTextStateHeader(void) {
    MoreViewController *owner = [MoreViewController new];
    MMTableView *table = Table(owner);
    WCTableViewManager *manager = [WCTableViewManager new];
    manager->_tableView = table;
    owner->m_tableViewMgr = manager;
    MMUIButton *header = [[MMUIButton alloc] initWithFrame:CGRectMake(0,0,390,110)];
    NSArray<UIView *> *fields = InlineTextStateContent(owner,header);
    UIView *status = fields.lastObject;
    CGRect statusFrame = status.frame;
    owner.nextInlineHeader = header;
    [owner makeHeaderView];
    Check(owner->_frontTableView == nil && owner->_nickNameLabel == nil && table.tableHeaderView == header &&
          header.layer.cornerRadius == config.snapshot.radius && ProfileContentFits(fields,header),
          "native TextState profile is styled through the manager before front-table publication");
    Check(!status.hidden && CGRectEqualToRect(status.frame,statusFrame) &&
          !status.subviews.firstObject.hidden, "inline styling leaves the native status area interactive and in place");
    [owner setFrontTableView:table];
    owner.statusLayout = ^{
        fields[1].hidden = NO;
        fields[2].hidden = NO;
        fields[3].hidden = NO;
    };
    [owner updateProfileStatusHeaderDragGeometry];
    Check(ProfileContentFits(fields,header), "same-size native status layout reapplies profile content");
    owner.statusLayout = nil;
    MMUIButton *replacement = [[MMUIButton alloc] initWithFrame:CGRectMake(0,0,390,110)];
    NSArray<UIView *> *reopenedFields = InlineTextStateContent(owner,replacement);
    owner.nextInlineHeader = replacement;
    [owner makeHeaderView];
    Check(table.tableHeaderView == replacement && ProfileContentFits(reopenedFields,replacement) &&
          !fields[1].hidden && !fields[2].hidden && !fields[3].hidden && header.layer.cornerRadius == 0,
          "reopening styles the replacement and restores the detached native TextState header");
    [config saveEnabled:NO];
    [owner viewDidLayoutSubviews];
    Check(!reopenedFields[1].hidden && !reopenedFields[2].hidden && !reopenedFields[3].hidden &&
          replacement.frame.size.width == 390 && replacement.layer.cornerRadius == 0 &&
          !reopenedFields[5].hidden && CGRectEqualToRect(reopenedFields[5].frame,statusFrame),
          "disabling restores the actual inline controls, geometry, and native status");
    [config saveEnabled:YES];
    table.responder = nil;
    owner->m_tableViewMgr = nil;
}

static void TestMore(void) {
    MoreViewController *owner=[MoreViewController new]; MMTableView *table=Table(owner);
    WCTableViewManager *manager=[WCTableViewManager new]; manager->_tableView=table; owner->m_tableViewMgr=manager;
    [owner initView]; [owner makeHeaderView]; Check(nativeViews==1,"void native makeHeaderView called once");
    UITableViewCell *cell=Cell(table,P(0,0)); nextCell=cell; [events removeAllObjects]; NSUInteger before=binds;
    [manager tableView:table cellForRowAtIndexPath:cell.path]; [manager tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check([Role(cell) isEqual:@[@(CSListCornerPageMore),@YES,@NO]] && binds==before+1,"manager main table is known before frontTableView publication");
    [owner setFrontTableView:table]; [owner viewWillAppear:YES];
    Check([manager tableView:table heightForHeaderInSection:0]==17 && [manager tableView:table heightForFooterInSection:0]==0.01 &&
          [manager tableView:table viewForFooterInSection:0]!=nativeSection,"More section policy through actual manager delegate");
    WCTableViewManager *foreign=[WCTableViewManager new]; foreign->_tableView=table; UITableViewCell *other=Cell(table,P(0,0));
    expectBound=NO; nextCell=other; before=table.queries; NSUInteger previousFinishes=finishes;
    [foreign tableView:table cellForRowAtIndexPath:other.path]; [foreign tableView:table willDisplayCell:other forRowAtIndexPath:other.path];
    Check(!Role(other) && table.queries==before && finishes==previousFinishes && [foreign tableView:table heightForHeaderInSection:0]==7,"other manager ignored even with an identical table argument");
    expectBound=YES; [manager tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path];

    UIView *header=View(390,100); UIColor *light=Color(.93), *dark=Color(.08); header.backgroundColor=light; header.layer.cornerRadius=12;
    NSArray<UIView *> *headerContent=NativeProfileContent(owner,header,YES);
    owner.wrap=YES; [owner installProfileHeaderView:header]; UIView *wrapper=table.tableHeaderView;
    Check(header.superview==wrapper && wrapper!=header && [header.backgroundColor isEqual:light] && header.frame.origin.x==config.snapshot.leftMargin,"wrapper keeps native profile color and inset on the actual inner profile");
    Check(ProfileContentFits(headerContent,header),"wrapped profile keeps QR, arrow, nickname and account in the inset card");
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleDark; [owner traitCollectionDidChange:nil];
    Check([header.backgroundColor isEqual:[config.snapshot backgroundForStyle:UIUserInterfaceStyleDark]],"new theme falls back until native dark paint arrives");
    header.backgroundColor=dark; [owner viewDidLayoutSubviews]; Check([header.backgroundColor isEqual:dark],"late native dark paint wins");
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight; [owner traitCollectionDidChange:nil];
    Check([header.backgroundColor isEqual:light],"return restores cached native light paint");
    UIView *back=View(header.bounds.size.width,100); back.userInteractionEnabled=NO; back.backgroundColor=Color(.81); [header addSubview:back];
    UIView *action=View(40,40); action.backgroundColor=Color(.41); [header addSubview:action]; [owner viewDidLayoutSubviews];
    Check([header.backgroundColor isEqual:Color(.81)] && [back.backgroundColor isEqual:UIColor.clearColor] && !header.layer.masksToBounds && action.userInteractionEnabled && [action.backgroundColor isEqual:Color(.41)],"only empty native backing moves to rounded paint, hit targets stay intact");
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleDark; [owner traitCollectionDidChange:nil];
    back.backgroundColor=Color(.12); [table layoutSubviews];
    Check([header.backgroundColor isEqual:Color(.12)] && [back.backgroundColor isEqual:UIColor.clearColor],"late dark backing picked up after table layout");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews];
    Check([header.backgroundColor isEqual:dark] && [back.backgroundColor isEqual:Color(.12)] && header.layer.cornerRadius==12 && header.frame.size.width==390,"disable restores native dark button, backing and geometry");
    Check(CGRectEqualToRect(headerContent[3].frame,CGRectMake(382,35,18,22)) && headerContent[1].frame.size.width==28 && !headerContent[1].hidden && !headerContent[3].hidden,
          "disable restores original native profile content frames");
    [config saveEnabled:YES]; owner.wrap=NO; UIView *direct=View(390,80); direct.backgroundColor=light;
    NSArray<UIView *> *directContent=NativeProfileContent(owner,direct,NO);
    [owner installProfileHeaderView:direct]; Check(table.tableHeaderView==direct && direct.frame.origin.x==config.snapshot.leftMargin && [direct.backgroundColor isEqual:light],"direct native profile header");
    Check(ProfileContentFits(directContent,direct),"inline native profile layout recognizes its own QR action and preserves text space");

    CSNativeListInfo *info=[CSNativeListInfo new]; info.userInfo=View(390,84); profileInfo=info; ((UIView *)info.userInfo).backgroundColor=dark;
    NSArray<UIView *> *rowContent=NativeProfileContent(owner,info.userInfo,YES);
    cell.frame=CGRectMake(0,0,390,84); cell.contentView.frame=cell.bounds;
    [owner installProfileHeaderView:nil]; nextCell=cell; cell.path=P(0,0); makeRow=^(UITableViewCell *row){[owner makeProfileCardCell:row cellInfo:info];};
    [manager tableView:table cellForRowAtIndexPath:cell.path]; [manager tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    UIView *profile=info.userInfo, *card=CSListCornerNativeCardSurface(cell);
    CGRect nativeProfileFrame=CGRectMake(0,0,390,84);
    Check(profile.superview==cell.contentView && CGRectEqualToRect(profile.frame,[card convertRect:card.bounds toView:cell.contentView]) && [profile.backgroundColor isEqual:dark],"verified native row payload occupies its card");
    Check(ProfileContentFits(rowContent,profile),"native profile row keeps its controls and more than the truncated text widths");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews]; Check(!Role(cell) && CGRectEqualToRect(profile.frame,cell.contentView.bounds),"disable restores native reusable row geometry");
    [config saveEnabled:YES]; [owner viewDidLayoutSubviews]; card=CSListCornerNativeCardSurface(cell);
    Check(Role(cell) && CGRectEqualToRect(profile.frame,[card convertRect:card.bounds toView:cell.contentView]) &&
          fabs([profile convertRect:profile.bounds toView:cell].origin.x-config.snapshot.leftMargin)<.001 && ProfileContentFits(rowContent,profile),
          "enable aligns the retained row exactly once across nested content insets");
    makeRow=nil; profileInfo=nil; nextCell=cell; cell.path=P(0,1); redesign=NO;
    [manager tableView:table cellForRowAtIndexPath:cell.path]; [manager tableView:table willDisplayCell:cell forRowAtIndexPath:cell.path];
    Check(CGRectEqualToRect(profile.frame,nativeProfileFrame) && [Role(cell)[2] boolValue],"reused ordinary row drops stale profile role even with identical container");
    Check(CGRectEqualToRect(rowContent[3].frame,CGRectMake(382,35,18,22)) && rowContent[2].frame.size.width==36 && !rowContent[2].hidden && !rowContent[3].hidden,
          "reuse restores the native profile foreground with the container");
    [manager tableView:table didEndDisplayingCell:cell forRowAtIndexPath:cell.path]; redesign=YES;
    UIView *retained=View(390,80), *lightBacking=View(390,80);
    retained.backgroundColor=light; lightBacking.userInteractionEnabled=NO; lightBacking.backgroundColor=Color(.86); [retained addSubview:lightBacking];
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight; [owner installProfileHeaderView:retained];
    table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleDark; [owner traitCollectionDidChange:nil];
    Check([retained.backgroundColor isEqual:[config.snapshot backgroundForStyle:UIUserInterfaceStyleDark]],"profile waits for native paint for the new style");
    [config saveEnabled:NO]; [owner viewDidLayoutSubviews];
    Check([retained.backgroundColor isEqual:light] && [lightBacking.backgroundColor isEqual:Color(.86)],"disable during theme handoff restores last actual native surfaces");
    [config saveEnabled:YES];
}

int main(void) { @autoreleasepool {
    unsupportedHost = [NSProcessInfo.processInfo.arguments containsObject:@"unsupported"];
    events=[NSMutableArray array]; nativeSection=View(390,6);
    NSString *suite=[@"wx-list-corner-81-pages-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    config=[[CSListCornerConfiguration alloc] initWithDefaults:(id)defaults];
    method_setImplementation(class_getClassMethod(CSListCornerConfiguration.class,@selector(sharedConfiguration)),imp_implementationWithBlock(^id(id obj){return config;}));
    [config saveEnabled:YES]; [config saveNumber:18 forKey:kListLeftMarginKey]; [config saveNumber:26 forKey:kListRightMarginKey];
    Check(startup && attempts==0 && !installed,"all installers deferred behind backup"); startup();
    if (unsupportedHost) {
        Check(!installed && attempts==0,"a host lacking native capability installs no hook");
    } else {
        NSUInteger once=attempts;
        Check(installed && once>30,"native capabilities install cell and page hooks");
        if (installed) {
            CSListCornerNativeInstallPageHooks();
            Check(once==attempts,"native page hooks installed once");
            TestSession(defaults); TestColdBackgroundSession(); TestSessionTabReturn(); TestContacts(); TestDiscover(); TestMountedRolesAfterUpdates(); TestMore();
            TestInlineTextStateHeader();
        }
    }
    [defaults removePersistentDomainForName:suite];
    fprintf(stdout,"List page callbacks (%s): %lu checks, %lu failures (real Logos + ObjC dispatch, production core, modeled UIKit/WeChat)\n",
            unsupportedHost ? "unsupported" : "native",(unsigned long)checks,(unsigned long)failures);
    return failures ? 1 : 0;
} }
