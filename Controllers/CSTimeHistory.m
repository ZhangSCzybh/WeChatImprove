#import "CSTimeHistory.h"
#import "CSTimeDesign.h"
#import "CSTimeHistoryIndex.h"
#import "CSTimeConversationReport.h"
#import "CSTimeBlindSamples.h"
#import "CSTimeRefreshPolicy.h"
#import "CSTimeHistoryArt.h"
#import "CSTimeHeatPalette.h"
#import "CSTimeMachineSession.h"
#import "CSTimeMachineOriginal.h"
#import "CSTimePortal.h"
#import "CSTimeJournal.h"
#import "CSCloseFriendBridge.h"
#import "CSBackupBootstrap.h"
#import "CSCalendarImageStore.h"
#import "CSMessageStatisticsNativeReader.h"
#import "CSSettingsTableViewController.h"

@class CSHistoryPage;
typedef void (^CSHistoryAction)(CSHistoryPage *);
@interface CSHistoryPage : CSSettingsTableViewController
@property(nonatomic,copy) NSDictionary *config;
@property(nonatomic,copy) NSString *mode,*keyword,*blindFilter,*selected,*status;
@property(nonatomic,strong) CSTimeMachineSession *session;
@property(nonatomic,strong) CSMessageStatisticsNativeReader *names;
@property(nonatomic,strong) NSMutableDictionary *labels;
@property(nonatomic,strong) CSTimeHistoryIndex *index;
@property(nonatomic,strong) NSDate *selectedDay;
@property(nonatomic,strong) NSDate *blindStart,*blindEnd;
@property(nonatomic,copy) id blindPick;
@property(nonatomic) NSUInteger blindCount;
@property(nonatomic,strong) NSMutableArray<NSMutableArray<NSDictionary *> *> *sections;
@property(nonatomic,strong) NSMutableArray<NSString *> *headers;
@property(nonatomic,strong) UIImage *photo,*art;
@property(nonatomic,strong) NSArray<NSDictionary *> *questions;
@property(nonatomic,strong) NSArray<NSString *> *options;
@property(nonatomic,strong) UIColor *tint;
@property(nonatomic,weak) UIScrollView *heatChart;
@property(nonatomic,weak) UILabel *heatSelectionLabel;
@property(nonatomic,copy) NSArray<UIButton *> *heatSwatches;
@property(nonatomic) BOOL retrying;
@property(nonatomic) NSInteger firstTab,reportTab,yearTab,quotePosition,comparePosition;
@property(nonatomic,copy) NSString *focusedWord;
@property(nonatomic,copy) NSArray<NSDictionary *> *quoteBatch,*comparisonRows;
- (NSString *)phraseDate:(NSDate *)date pattern:(NSString *)pattern;
- (void)linkPhrase:(NSDictionary *)item toCard:(UIView *)card heading:(NSString *)heading;
- (void)showComparison:(NSArray *)rows;
- (void)related:(NSString *)mode;
- (void)usePhoto;
@property(nonatomic) NSInteger year,length,filter,position;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic) BOOL group,showName,showImage,showCaption,hideNumbers,invalidated,restricted;
- (void)start;
- (void)render;
- (void)openDay:(NSDate *)date;
- (void)drawDay;
- (void)askWord;
- (void)compareDate;
- (void)pickAnswer:(NSString *)sender;
- (void)nextQuestion;
- (void)exportPoster;
@end

static NSString *When(NSDate *date,BOOL time) {
    return [NSDateFormatter localizedStringFromDate:date dateStyle:NSDateFormatterMediumStyle
        timeStyle:time ? NSDateFormatterShortStyle : NSDateFormatterNoStyle];
}
static NSString *Quantity(NSUInteger n,NSString *unit) {
    return [NSString stringWithFormat:@"%@ %@",[NSNumberFormatter localizedStringFromNumber:@(n) numberStyle:NSNumberFormatterDecimalStyle],unit];
}
static NSArray *Shuffled(NSArray *items) {
    NSMutableArray *copy=items.mutableCopy;
    for (NSUInteger n=copy.count;n>1;n--) [copy exchangeObjectAtIndex:n-1 withObjectAtIndex:arc4random_uniform((uint32_t)n)];
    return copy.copy;
}
static NSString *HistoryTitle(NSString *mode, BOOL group) {
    return @{@"blind":@"时光盲盒",@"compare":@"岁月对照",@"first":group ? @"群聊第一次" : @"我们的第一次",
        @"report":group ? @"群聊活跃报告" : @"聊天默契报告",@"words":@"专属暗号与口头禅",@"heat":@"聊天热力图",
        @"quotes":group ? @"群聊经典语录" : @"经典语录",@"guess":@"猜猜谁说的",@"year":@"年度回忆录",
        @"poster":@"生成纪念海报",@"day":@"这一天",@"match":@"查找暗号"}[mode];
}
UIViewController *CSTimeHistoryPage(NSDictionary *config, NSString *mode) {
    if (!CSTimeMachineConfigValid(config) || !config[@"conversation"] || !mode) return nil;
    CSHistoryPage *page=[[CSHistoryPage alloc] initWithStyle:UITableViewStyleInsetGrouped];
    page.config=config; page.mode=mode;
    page.group=[config[@"conversation"] hasSuffix:@"@chatroom"];
    page.title=HistoryTitle(mode,page.group);
    if (!page.title) return nil;
    page.length=[mode isEqual:@"first"] ? 0 : [mode isEqual:@"report"] ? 30 : [mode isEqual:@"heat"] ? 90 : 365;
    page.epoch=CSBackupAccountEpoch();
    page.tint=[mode isEqual:@"heat"] ? CSTimeHeatColor(CSTimeHeatSelection(config)) : UIColor.systemTealColor;
    return page;
}
@implementation CSHistoryPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor=CTPaper();
    self.tableView.sectionHeaderTopPadding=0;
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight=66;
    self.tableView.separatorInset=UIEdgeInsetsMake(0,54,0,0);
    self.sections=[NSMutableArray array]; self.headers=[NSMutableArray array];
    self.labels=[NSMutableDictionary dictionary];
    for (NSString *name in @[UIApplicationWillResignActiveNotification,UIApplicationDidEnterBackgroundNotification,
        UIApplicationDidBecomeActiveNotification,
        @"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,NSCalendarDayChangedNotification,
        NSSystemTimeZoneDidChangeNotification,@"CSPreferencesDidRestoreNotification"]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(environment:) name:name object:nil];
    }
    if ([self.mode isEqual:@"year"] || [self.mode isEqual:@"blind"]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(journalChanged:)
            name:CSTimeJournalDidChangeNotification object:nil];
    }
}
- (void)journalChanged:(NSNotification *)note {
    if (!NSThread.isMainThread) {dispatch_async(dispatch_get_main_queue(),^{[self journalChanged:note];});return;}
    if ([self.mode isEqual:@"blind"]) {
        if (self.valid && [self.blindFilter isEqual:@"珍藏"]) [self start];
        return;
    }
    if (self.valid && self.index) [self render];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.session.current && !self.restricted) [self start];
}
- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (!self.navigationController || ![self.navigationController.viewControllers containsObject:self]) self.session.cancelled=YES;
}
- (void)erase {
    self.session.cancelled=YES;
    self.index=nil; self.questions=nil; self.options=nil; self.selected=nil; self.blindPick=nil;
    self.focusedWord=nil;self.quoteBatch=nil;self.quotePosition=0;
    self.comparisonRows=nil;self.comparePosition=0;self.heatSwatches=nil;
    self.art=nil; self.photo=nil; self.names=nil;
    [self.labels removeAllObjects];
    [self clear]; [self.tableView reloadData];
}
- (void)environment:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{[self environment:note];});return; }
    if ([note.name isEqual:UIApplicationWillResignActiveNotification]) {
        // A system sheet or Control Center is often transient. Hide immediately
        // for snapshots, but only discard the page on an actual boundary.
        self.tableView.hidden=YES;
        self.presentedViewController.viewIfLoaded.hidden=YES;
        return;
    }
    if ([note.name isEqual:UIApplicationDidBecomeActiveNotification]) {
        if (self.restricted) { self.tableView.hidden=NO; return; }
        if (!self.invalidated && self.valid) {
            self.tableView.hidden=NO;
            self.presentedViewController.viewIfLoaded.hidden=NO;
            return;
        }
        if (self.view.window && self.navigationController.topViewController==self) [self start];
        return;
    }
    self.invalidated=YES;
    if ([self.mode isEqual:@"blind"] || [self.mode isEqual:@"compare"]) {
        self.selectedDay=nil; self.blindFilter=nil;
    }
    self.tableView.hidden=YES;
    [self erase];
    BOOL leaving=[note.name isEqual:UIApplicationDidEnterBackgroundNotification];
    if (leaving) {
        if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
        if (CSTimeOption(@"lock")) self.restricted=YES;
    } else if ([note.name isEqual:@"CSBackupAccountChanged"] || [note.name isEqual:CSCloseFriendPolicyDidChangeNotification] ||
               [note.name isEqual:@"CSPreferencesDidRestoreNotification"]) {
        self.restricted=YES;
    }
    if (self.restricted) {
        // Home shortcuts can push this page without a time-machine parent.
        // Invalidate its controls and any keyword/share sheet independently.
        self.presentedViewController.viewIfLoaded.hidden=YES;
        if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
        self.navigationItem.rightBarButtonItem=nil;
        self.title=@"时光机器";
        self.selectedDay=nil;
        self.keyword=nil;
        self.showCaption=self.showImage=self.showName=NO;
        self.tableView.hidden=NO;
        [self notice:@"会话或隐私状态已变化，请重新进入时光机器。" retry:NO];
    } else if (!leaving && self.view.window) {
        [self start];
    }
}
- (BOOL)valid {
    return !self.restricted && self.epoch==CSBackupAccountEpoch() && self.session.current && CSTimeMachineActive();
}
- (void)clear {
    [self.sections removeAllObjects];[self.headers removeAllObjects]; self.status=nil;
}
- (void)groupTitle:(NSString *)title {
    [self.headers addObject:title ?: @""];
    [self.sections addObject:[NSMutableArray array]];
}
- (void)add:(NSString *)title icon:(NSString *)icon detail:(NSString *)detail action:(CSHistoryAction)action {
    NSMutableDictionary *row=[@{@"title":title ?: @"",@"icon":icon ?: @"",@"detail":detail ?: @""} mutableCopy];
    if (action) row[@"action"]=[action copy];
    [self.sections.lastObject addObject:row];
}
- (void)addView:(UIView *)view {
    [self.sections.lastObject addObject:@{@"view":view}];
}
- (void)notice:(NSString *)text retry:(BOOL)retry {
    [self clear]; [self groupTitle:nil];
    [self add:text icon:@"clock.arrow.circlepath" detail:nil action:nil];
    if (retry) [self add:@"重新读取" icon:@"arrow.clockwise" detail:nil action:^(CSHistoryPage *page){
        page.retrying=YES;
        [page start];
        page.retrying=NO;
    }];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {return self.sections.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)n {return self.sections[n].count;}
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)n {
    return self.headers[n].length ? UITableViewAutomaticDimension : (n ? 1 : 8);
}
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)n {
    return n+1==(NSInteger)self.sections.count ? UITableViewAutomaticDimension : 1;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)n {return self.headers[n].length ? self.headers[n] : nil;}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)n {
    return n+1==(NSInteger)self.sections.count ? self.status : nil;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row=self.sections[ip.section][ip.row];
    UIView *custom=row[@"view"];
    UITableViewCell *cell=custom ? nil : [tableView dequeueReusableCellWithIdentifier:@"history"];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:custom?nil:@"history"];
    cell.backgroundColor=custom ? UIColor.clearColor : CTSurface();
    if (custom) cell.backgroundConfiguration=UIBackgroundConfiguration.clearConfiguration;
    cell.accessoryType=row[@"action"] ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
    cell.selectionStyle=row[@"action"] ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (custom) {
        custom.translatesAutoresizingMaskIntoConstraints=NO;
        [cell.contentView addSubview:custom];
        NSLayoutConstraint *bottom=[custom.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-6];
        bottom.priority=999;
        [NSLayoutConstraint activateConstraints:@[[custom.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:0],
            [custom.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:0],
            [custom.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:6],bottom]];
    } else {
        UIListContentConfiguration *content=UIListContentConfiguration.subtitleCellConfiguration;
        content.text=row[@"title"]; content.secondaryText=row[@"detail"];
        content.textProperties.numberOfLines=0;
        content.secondaryTextProperties.numberOfLines=0;
        content.secondaryTextProperties.color=UIColor.secondaryLabelColor;
        content.image=[UIImage systemImageNamed:row[@"icon"]];
        content.imageProperties.tintColor=self.tint;
        content.imageProperties.reservedLayoutSize=CGSizeMake(24,24);
        content.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(12,16,12,12);
        cell.contentConfiguration=content;
    }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)ip {
    [tableView deselectRowAtIndexPath:ip animated:YES];
    if (!self.valid || ip.section>=(NSInteger)self.sections.count || ip.row>=(NSInteger)self.sections[ip.section].count) return;
    CSHistoryAction action=self.sections[ip.section][ip.row][@"action"];
    if(action)action(self);
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)ip {
    if (!self.valid || ip.section>=(NSInteger)self.sections.count || ip.row>=(NSInteger)self.sections[ip.section].count) return nil;
    // The postcard itself pages horizontally and has its own visible save button.
    if ([self.mode isEqual:@"quotes"] && self.quoteBatch.count>1) return nil;
    NSDictionary *item=self.sections[ip.section][ip.row][@"memory"];
    if (!item) return nil;
    __weak typeof(self) weak=self;
    UIContextualAction *save=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"加入时光机"
        handler:^(__unused UIContextualAction *a,__unused UIView *view,void (^finish)(BOOL)){
            CSHistoryPage *page=weak;
            finish(page.valid);
            if (page.valid) CSTimeJournalAddMemory(page,page.config,item);
        }];
    save.backgroundColor=UIColor.systemTealColor;
    UISwipeActionsConfiguration *config=[UISwipeActionsConfiguration configurationWithActions:@[save]];
    config.performsFirstActionWithFullSwipe=NO;
    return config;
}
- (NSString *)name:(NSString *)user {
    if ([self.config[@"account"] isEqual:user]) return @"我";
    if (!self.labels[user]) {
        if (!self.names) self.names=[[CSMessageStatisticsNativeReader alloc] initWithConversationID:self.config[@"conversation"]
            accountID:self.config[@"account"] epoch:self.epoch startTimestamp:1 endTimestamp:(int64_t)NSDate.date.timeIntervalSince1970+1];
        NSString *name=[self.names displayNameForUserID:user prefersRemark:YES];
        self.labels[user]=name.length && ![name isEqual:user] ? name :
            self.group ? [NSString stringWithFormat:@"群成员 %lu",(unsigned long)self.labels.count+1] : @"对方";
    }
    return self.labels[user];
}
- (void)message:(NSDictionary *)item prefix:(NSString *)prefix {
    if (!item) return;
    NSString *sender=[self name:item[@"senderID"]];
    NSString *detail=[NSString stringWithFormat:@"%@  ·  %@",sender,When(item[@"date"],YES)];
    NSString *title=prefix.length ? [NSString stringWithFormat:@"%@\n%@",prefix,item[@"body"]] : item[@"body"];
    if ([item[@"text"] boolValue] || item[@"messageType"]) {
        NSMutableDictionary *memory=item.mutableCopy;memory[@"sender"]=sender;
        [self add:title icon:@"text.bubble.fill" detail:detail action:^(CSHistoryPage *page){
            CSTimeMachineOpenOriginal(page,page.session,memory);
        }];
        [self.sections.lastObject.lastObject setValue:memory forKey:@"memory"];
    } else [self add:title icon:@"clock.fill" detail:detail action:nil];
}
- (BOOL)annual {return [self.mode isEqual:@"year"] || [self.mode isEqual:@"poster"];}
- (void)setupRange {
    if ([self.mode isEqual:@"day"] || [self.mode isEqual:@"compare"]) return;
    NSMutableArray *choices=[NSMutableArray array];
    __weak typeof(self) weak=self;
    if (!self.annual) {
        NSArray *lengths=[self.mode isEqual:@"heat"] ? @[@30,@90,@180,@365] : @[@30,@90,@180,@365,@0];
        for(NSNumber *n in lengths){
            NSString *title=n.boolValue ? [NSString stringWithFormat:@"最近 %@ 天",n] : @"全部可读记录";
            UIAction *a=[UIAction actionWithTitle:title image:nil identifier:nil handler:^(__unused UIAction *sender){
                if(!weak.valid || (!weak.year && weak.length==n.integerValue))return;
                weak.year=0;weak.length=n.integerValue;weak.position=0;weak.selectedDay=nil;
                if ([weak.blindFilter isEqual:@"年份"]) weak.blindFilter=@"随机";
                [weak start];
            }];
            a.state=!self.year && n.integerValue==self.length ? UIMenuElementStateOn : UIMenuElementStateOff;
            [choices addObject:a];
        }
    }
    NSInteger y=[self.session.timeline.calendar component:NSCalendarUnitYear fromDate:self.session.timeline.today];
    NSMutableArray *years=[NSMutableArray array];
    for (NSInteger i=y;i>=2011;i--) {
        UIAction *a=[UIAction actionWithTitle:[NSString stringWithFormat:@"%ld 年",(long)i] image:nil identifier:nil handler:^(__unused UIAction *sender){
            if(!weak.valid || weak.year==i)return;
            weak.year=i;weak.position=0;weak.selectedDay=nil;[weak start];
        }];
        a.state=self.year==i ? UIMenuElementStateOn : UIMenuElementStateOff;
        [years addObject:a];
    }
    if (self.annual) [choices addObjectsFromArray:years];
    else [choices addObject:[UIMenu menuWithTitle:@"按年份" children:years]];
    NSString *title=self.year ? [NSString stringWithFormat:@"%ld 年",(long)self.year] :
        self.length ? [NSString stringWithFormat:@"%ld 天",(long)self.length] : @"全部";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:title menu:[UIMenu menuWithChildren:choices]];
}
- (void)start {
    if (self.restricted || self.epoch!=CSBackupAccountEpoch()) return;
    self.invalidated=NO; self.tableView.hidden=NO;
    [self erase];
    self.session=[[CSTimeMachineSession alloc] initWithConfig:self.config];
    if (!self.valid) { [self notice:@"当前会话暂时不可用，请返回后重试。" retry:NO];return; }
    NSCalendar *cal=self.session.timeline.calendar; NSDate *today=self.session.timeline.today;
    if (self.annual && !self.year) self.year=[cal component:NSCalendarUnitYear fromDate:today];
    [self setupRange];
    if ([self.mode isEqual:@"compare"]) { [self compareDate]; return; }
    NSDate *start=self.length ? [cal dateByAddingUnit:NSCalendarUnitDay value:1-self.length toDate:today options:0] : [NSDate dateWithTimeIntervalSince1970:1];
    NSDate *end=nil;
    if (self.year) {
        start=[cal dateWithEra:1 year:self.year month:1 day:1 hour:0 minute:0 second:0 nanosecond:0];
        end=[cal dateByAddingUnit:NSCalendarUnitYear value:1 toDate:start options:0];
    }
    CSTimeHistoryKind kind=CSTimeHistoryCounts;
    NSString *mode=self.mode;
    if ([mode isEqual:@"blind"]) {
        self.blindStart=start; self.blindEnd=end;
        if (!self.blindFilter) self.blindFilter=self.lastVisit[@"filter"] ?: @"随机";
        if ([self.blindFilter isEqual:@"珍藏"]) { [self drawDay]; return; }
        if ([@[@"深夜",@"旧消息"] containsObject:self.blindFilter]) kind=CSTimeHistoryBlind;
    } else if ([mode isEqual:@"report"]) kind=CSTimeHistoryReport;
    else if ([mode isEqual:@"day"]) {
        kind=CSTimeHistoryDay; start=self.selectedDay;
        end=[cal dateByAddingUnit:NSCalendarUnitDay value:1 toDate:start options:0];
    } else if ([mode isEqual:@"first"]) kind=CSTimeHistoryFirst;
    else if ([mode isEqual:@"words"]) kind=CSTimeHistoryPhrases;
    else if ([mode isEqual:@"match"]) kind=CSTimeHistoryMatch;
    else if ([mode isEqual:@"quotes"] || [mode isEqual:@"guess"]) kind=CSTimeHistoryQuotes;
    __weak typeof(self) weak=self;
    __block BOOL completed=NO;
    (self.retrying ? CSTimeHistoryRetry : CSTimeHistoryRead)(self.session,start,end,kind,self.keyword,^(NSUInteger count){
        [weak notice:[NSString stringWithFormat:@"已整理 %@，可返回停止。",Quantity(count,@"条消息")] retry:NO];
    },^(CSTimeHistoryIndex *index,NSString *error){
        completed=YES;
        CSHistoryPage *page=weak;
        if (!page.valid) return;
        if (!index) { [page notice:error retry:YES]; return; }
        page.index=index;
        if ([mode isEqual:@"blind"]) [page drawDay];
        else if ([mode isEqual:@"guess"] && index.messages.count) [page nextQuestion];
        else [page render];
    });
    if (!completed) [self notice:@"正在整理本机可读记录…" retry:NO];
}
- (void)openDay:(NSDate *)date {
    CSHistoryPage *day=(id)CSTimeHistoryPage(self.config,@"day");
    day.selectedDay=[self.session.timeline.calendar startOfDayForDate:date]; day.title=When(date,NO);
    [self.navigationController pushViewController:day animated:YES];
}
// Keep draws and compact comparisons separate from full day indexes. A
// comparison spans many years, but shows at most three excerpts per year.
static NSCache *RevisitCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once,^{
        cache=[NSCache new];
        cache.countLimit=16;
        for (NSString *name in @[UIApplicationDidEnterBackgroundNotification,UIApplicationDidReceiveMemoryWarningNotification,
            @"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,NSCalendarDayChangedNotification,
            NSSystemTimeZoneDidChangeNotification,@"CSPreferencesDidRestoreNotification",@"CSTimeHistoryCacheCleared"])
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note){[cache removeAllObjects];}];
    });
    return cache;
}
- (NSArray *)revisitKey {
    return @[self.config[@"account"],self.config[@"conversation"],@(self.epoch),@(CSCloseFriendCurrentSnapshot().revision),
             self.session.timeline.today,self.session.timeline.calendar.timeZone.name,self.mode,@(self.year),@(self.length)];
}
- (NSDictionary *)lastVisit {
    NSDictionary *record=[RevisitCache() objectForKey:self.revisitKey];
    return CSTimeFresh(record[@"at"],CSTimeHistoryTTL) ? record : nil;
}
- (void)rememberVisit:(NSDictionary *)record {
    NSArray *key=self.revisitKey;
    [RevisitCache() setObject:record forKey:key];
    __weak NSDictionary *weakRecord=record;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(CSTimeHistoryTTL*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if (weakRecord && [RevisitCache() objectForKey:key]==weakRecord) [RevisitCache() removeObjectForKey:key];
    });
}
- (NSArray *)blindCandidates {
    if ([self.blindFilter isEqual:@"深夜"]) return self.index.blind.nightChats;
    if ([self.blindFilter isEqual:@"旧消息"]) return self.index.blind.oldMessages;
    if ([self.blindFilter isEqual:@"珍藏"])
        return CSTimeJournalSavedSources(self.config[@"conversation"],self.blindStart,self.blindEnd);
    NSDictionary *days=self.index.days;
    if ([self.blindFilter isEqual:@"热闹"]) {
        NSArray *keys=[days.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSDate *a,NSDate *b){
            NSComparisonResult order=[days[b] compare:days[a]];
            return order ?: [a compare:b];
        }];
        return [keys subarrayWithRange:NSMakeRange(0,MIN(10,keys.count))];
    }
    return days.allKeys;
}
- (void)drawDay {
    if (!self.valid) return;
    NSArray *pool=[self blindCandidates];
    self.blindCount=pool.count;
    NSDictionary *last=self.lastVisit;
    BOOL reuse=!self.blindPick && [last[@"filter"] isEqual:self.blindFilter] &&
        last[@"pick"] && [pool containsObject:last[@"pick"]];
    if (reuse) self.blindPick=last[@"pick"];
    else if (pool.count) {
        NSUInteger previous=self.blindPick ? [pool indexOfObject:self.blindPick] : NSNotFound;
        BOOL exclude=previous!=NSNotFound && pool.count>1;
        NSUInteger n=arc4random_uniform((uint32_t)(pool.count-exclude));
        if (exclude && n>=previous) n++;
        self.blindPick=pool[n];
        [self rememberVisit:@{@"at":NSDate.date,@"filter":self.blindFilter ?: @"随机",@"pick":self.blindPick}];
    } else self.blindPick=nil;
    self.selectedDay=[self.blindPick isKindOfClass:NSDate.class] ? self.blindPick : nil;
    [self render];
}
- (void)selectBlindMode:(NSString *)filter {
    if (!self.valid) return;
    if ([filter isEqual:self.blindFilter]) { [self drawDay]; return; }
    self.blindFilter=filter;
    self.selectedDay=nil;
    [self start];
}
- (void)pickBlindYear {
    if (!self.valid || self.presentedViewController) return;
    UIAlertController *sheet=[UIAlertController alertControllerWithTitle:@"从哪一年抽取？"
        message:@"随机打开这一年有聊天记录的一天。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weak=self;
    NSInteger current=[self.session.timeline.calendar component:NSCalendarUnitYear fromDate:self.session.timeline.today];
    for (NSInteger year=current;year>=2011;year--) {
        [sheet addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%ld 年",(long)year]
            style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){
                if (!weak.valid) return;
                if (weak.year==year && [weak.blindFilter isEqual:@"年份"]) { [weak drawDay];return; }
                weak.year=year;weak.blindFilter=@"年份";weak.selectedDay=nil;[weak start];
            }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView=self.tableView;
    sheet.popoverPresentationController.sourceRect=CGRectMake(CGRectGetMidX(self.tableView.bounds),CGRectGetMidY(self.tableView.bounds),1,1);
    [self presentViewController:sheet animated:YES completion:nil];
}
#import "CSTimeDraw.inc"

#import "CSTimeCompare.inc"

- (void)loadComparison:(NSArray *)dates rows:(NSMutableArray *)rows retry:(BOOL)retry {
    if (!self.valid) return;
    if (!dates.count) {
        [self rememberVisit:@{@"at":NSDate.date,@"day":self.selectedDay,@"rows":rows.copy}];
        [self showComparison:rows];
        return;
    }
    NSDate *date=dates.firstObject;
    NSDate *end=[self.session.timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:date options:0];
    __weak typeof(self) weak=self;
    __weak CSTimeMachineSession *request=self.session;
    (retry ? CSTimeHistoryRetry : CSTimeHistoryRead)(self.session,date,end,CSTimeHistoryDay,nil,nil,^(CSTimeHistoryIndex *index,NSString *error){
        CSHistoryPage *p=weak;
        if (!p.valid || p.session!=request) return;
        if (!index) { [p notice:error retry:YES];return; }
        if (index.matches) {
            [rows addObject:@{@"day":date,@"count":@(index.total),
                @"messages":[index.messages subarrayWithRange:NSMakeRange(0,MIN(3,index.messages.count))]}];
        }
        [p loadComparison:[dates subarrayWithRange:NSMakeRange(1,dates.count-1)] rows:rows retry:retry];
    });
}
- (void)compareDate {
    NSCalendar *cal=self.session.timeline.calendar;
    NSDate *today=self.session.timeline.today;
    NSDictionary *last=self.lastVisit;
    self.selectedDay=self.selectedDay ?: last[@"day"] ?: today;
    NSDateComponents *parts=[cal components:NSCalendarUnitDay|NSCalendarUnitMonth fromDate:self.selectedDay];
    [self clear];[self groupTitle:nil];
    NSString *title=[NSString stringWithFormat:@"%ld 月 %ld 日",(long)parts.month,(long)parts.day];
    __weak typeof(self) weak=self;
    [self addView:CTButton([title stringByAppendingString:@"  ⌄"],@"calendar",NO,^{
        CSHistoryPage *page=weak;
        if (!page.valid || page.presentedViewController) return;
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"选择要对照的月日" message:@"例如 05-20 或 02-29。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field){field.placeholder=@"MM-DD";}];
        __weak UIAlertController *weakAlert=alert;
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"查看" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){
            if (!page.valid) return;
            NSString *s=[@"2000-" stringByAppendingString:weakAlert.textFields.firstObject.text ?: @""];
            if (!CSCalendarMemoValidDay(s)) {
                page.status=@"日期无效，请按 05-20 这样的格式输入。"; [page.tableView reloadData];return;
            }
            NSDate *choice=[cal dateWithEra:1 year:2000 month:[s substringWithRange:NSMakeRange(5,2)].integerValue
                day:[s substringFromIndex:8].integerValue hour:0 minute:0 second:0 nanosecond:0];
            NSDate *current=page.selectedDay ?: page.session.timeline.today;
            if ([cal component:NSCalendarUnitMonth fromDate:choice]==[cal component:NSCalendarUnitMonth fromDate:current] &&
                [cal component:NSCalendarUnitDay fromDate:choice]==[cal component:NSCalendarUnitDay fromDate:current]) return;
            page.selectedDay=choice;
            [page start];
        }]];
        [page presentViewController:alert animated:YES completion:nil];
    })];
    if ([last[@"day"] isEqual:self.selectedDay] && !self.retrying) {
        [self showComparison:last[@"rows"]];
        return;
    }
    NSMutableArray *valid=[NSMutableArray array];
    for (parts.year=[cal component:NSCalendarUnitYear fromDate:today];parts.year>=2011;parts.year--) {
        if (![parts isValidDateInCalendar:cal]) continue;
        NSDate *day=[cal dateFromComponents:parts];
        if ([day compare:today]!=NSOrderedDescending) [valid addObject:day];
    }
    NSString *loading=@"正在整理历年记录…";
    self.status=loading;
    [self loadComparison:valid rows:[NSMutableArray array] retry:self.retrying];
    if ([self.status isEqual:loading]) [self.tableView reloadData];
}
- (void)match:(NSString *)word {
    CSHistoryPage *p=(id)CSTimeHistoryPage(self.config,@"match");
    p.keyword=word;p.length=self.length;p.year=self.year;
    [self.navigationController pushViewController:p animated:YES];
}
- (void)askWord {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"自定义关键词" message:@"查找包含指定文字的本机消息，最多 32 个字符。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f){ f.placeholder=@"例如，一起去看海"; }];
    __weak UIAlertController *weak=alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"查找" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){
        NSString *word=[weak.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!self.valid) return;
        if (word.length && word.length<=32) [self match:word];
        else { self.status=@"请输入 1–32 个字符。";[self.tableView reloadData]; }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
#import "CSTimePhrases.inc"

- (void)dayOrMatch {
    CSTimeHistoryIndex *r=self.index;
    if (r.kind==CSTimeHistoryMatch) {
        [self groupTitle:[NSString stringWithFormat:@"「%@」 · 包含 %@",self.keyword,Quantity(r.matches,@"条文字消息")]];
        if (!r.matches) [self add:@"未找到匹配记录" icon:@"magnifyingglass" detail:nil action:nil];
        else {
            [self message:r.messages.firstObject prefix:@"首次出现"];
            if (r.matches>1) [self message:r.messages.lastObject prefix:@"最近一次"];
            if (r.matches>2) {
                [self groupTitle:r.matches>120 ? @"其他记录 · 最多 118 条" : @"其他记录"];
                for (NSUInteger i=1;i+1<r.messages.count;i++) [self message:r.messages[i] prefix:nil];
            }
        }
    } else {
        [self groupTitle:When(self.selectedDay,NO)];
        [self add:Quantity(r.total,@"条消息") icon:@"bubble.left.and.bubble.right.fill" detail:[NSString stringWithFormat:@"我发送了 %@，%@发送了 %@。",
            Quantity(r.sent,@"条"),self.group?@"其他成员":@"对方",Quantity(r.total-r.sent,@"条")] action:nil];
        if (r.matches) {
            [self groupTitle:r.matches>120 ? @"当天文字 · 前 120 条" : @"当天文字"];
            for(NSDictionary *item in r.messages) [self message:item prefix:nil];
        }
    }
}
#import "CSTimeReports.inc"

- (void)nextQuestion {
    if (!self.questions.count) {self.questions=Shuffled(self.index.messages);self.position=0;}
    else self.position=(self.position+1)%self.questions.count;
    self.selected=nil;
    NSString *answer=self.questions[self.position][@"senderID"];
    NSMutableArray *options=[NSMutableArray arrayWithObject:answer];
    NSMutableSet *used=[NSMutableSet setWithObject:[self name:answer]];
    NSUInteger tried=0;
    for (NSString *member in Shuffled(self.index.speakers.allKeys)) {
        if (++tried>16) break;
        NSString *name=[self name:member];
        if ([used containsObject:name]) continue;
        [options addObject:member];[used addObject:name];
        if (options.count==3) break;
    }
    self.options=Shuffled(options);
    [self render];
}
- (void)pickAnswer:(NSString *)sender {
    if (self.selected || ![self.options containsObject:sender]) return;
    self.selected=sender; [self render];
}
#import "CSTimeQuiz.inc"

- (void)related:(NSString *)mode {
    CSHistoryPage *other=(id)CSTimeHistoryPage(self.config,mode);
    other.year=self.year;
    [self.navigationController pushViewController:other animated:YES];
}
- (void)usePhoto {
    if (self.showImage) {self.showImage=NO;self.photo=nil;[self render];return;}
    NSString *file=CSTimeEntry(NSUserDefaults.standardUserDefaults,self.config[@"account"],self.config[@"conversation"])[@"photo"];
    if (!file.length) return;
    __weak typeof(self) weak=self;
    CSTimeMachineSession *session=self.session;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSData *data=[CSCalendarImageStore imageDataAtPath:file];
        UIImage *photo=data.length ? [[UIImage imageWithData:data] imageByPreparingForDisplay] : nil;
        dispatch_async(dispatch_get_main_queue(),^{
            CSHistoryPage *p=weak;
            if (!p.valid || session!=p.session || !p.view.window) return;
            if (photo) {p.photo=photo;p.showImage=YES;[p render];}
            else {p.status=@"暂时无法读取合照，请在时光机器设置中检查。";[p.tableView reloadData];}
        });
    });
}
- (void)exportPoster {
    if (!self.valid || !self.art || self.presentedViewController || !self.view.window) return;
    UIActivityViewController *sheet=[[UIActivityViewController alloc] initWithActivityItems:@[self.art] applicationActivities:nil];
    if (![NSBundle.mainBundle objectForInfoDictionaryKey:@"NSPhotoLibraryAddUsageDescription"] &&
        ![NSBundle.mainBundle objectForInfoDictionaryKey:@"NSPhotoLibraryUsageDescription"])
        sheet.excludedActivityTypes=@[UIActivityTypeSaveToCameraRoll];
    sheet.popoverPresentationController.sourceView=self.view;
    sheet.popoverPresentationController.sourceRect=CGRectMake(CGRectGetMidX(self.view.bounds),CGRectGetMidY(self.view.bounds),1,1);
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)render {
    if (!self.valid || (!self.index && ![self.blindFilter isEqual:@"珍藏"])) return;
    [self clear];
    CSTimeHistoryIndex *r=self.index;
    BOOL quotes=r.kind==CSTimeHistoryQuotes;
    self.status=@"仅统计当前账号在本机可读取的消息。";
    if (r && (r.kind==CSTimeHistoryDay || r.kind==CSTimeHistoryMatch)) self.status=[self.status stringByAppendingString:@" 文字最多预览 300 字。点按查看原文，左滑可加入时光机。"];
    if (r.unresolved) self.status=[self.status stringByAppendingFormat:@" 已排除 %lu 条无法确认发言者的记录。",(unsigned long)r.unresolved];
    if (r.limited && !self.annual) {
        [self groupTitle:@"记录较多"];
        [self add:@"本次只读取了前 1,024 页" icon:@"exclamationmark.circle" detail:@"为避免误报总数，请缩小时间范围。下面只展示已读取的内容。" action:nil];
    }
    if ([self.mode isEqual:@"blind"]) [self blind];
    else if (!r.total || (quotes && !r.matches)) {
        [self groupTitle:nil];
        [self add:quotes && r.total ? @"这段时间没有合适的短句" : @"这段时间没有可读取的消息" icon:@"clock"
            detail:[self.mode isEqual:@"day"]?nil:@"可点右上角切换时间范围。" action:nil];
        if ([self.mode isEqual:@"heat"]) [self heatPalette];
    } else if (r.kind==CSTimeHistoryFirst || r.kind==CSTimeHistoryPhrases) [self phrases];
    else if (r.kind==CSTimeHistoryDay || r.kind==CSTimeHistoryMatch) [self dayOrMatch];
    else if ([self.mode isEqual:@"guess"]) [self guess];
    else if (quotes) [self quotes];
    else if (self.annual) {
        if (r.limited) [self limitedYearReview];
        else if ([self.mode isEqual:@"year"]) [self yearReview];
        else [self poster];
    } else {
        if ([self.mode isEqual:@"heat"]) [self heat];
        [self activity];
    }
    [self.tableView reloadData];
}
@end
