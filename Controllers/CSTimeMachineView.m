#import "CSBackupBootstrap.h"
#import "CSTimeMachineView.h"
#import "CSTimeMachineSession.h"
#import "CSTimeRefreshPolicy.h"
#import "CSTimeHeatPalette.h"
#import "CSTimeMachineOriginal.h"
#import "CSTimePortal.h"
#import "CSTimeJournal.h"
#import "CSTimeHistory.h"
#import "CSCalendarImagePreferences.h"
#import "CSCalendarProfile.h"
#import "CSCalendarImageStore.h"
#import "CSManagedImageLoad.h"
#import "CSCalendarMemoStore.h"
#import "CSCloseFriendBridge.h"
#import "CSSettingsPresentation.h"
#import "CSSettingsTableViewController.h"

#import "CSTimeDesign.h"

// Keep text intrinsically sized for large type and long excerpts. The two
// horizontal arrangements share the same message and accessibility content.
@interface CSTimeMemoryCell : UITableViewCell
@property(nonatomic, strong) UIView *portrait,*bubble;
@property(nonatomic, strong) UILabel *message,*attribution;
@property(nonatomic, strong) UIStackView *labels;
@property(nonatomic, copy) NSArray<NSLayoutConstraint *> *incoming,*outgoing;
- (void)displayMessage:(NSString *)message attribution:(NSString *)attribution;
- (void)showAvatar:(UIView *)avatar outgoing:(BOOL)outgoing;
@end

@implementation CSTimeMemoryCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.separatorInset = UIEdgeInsetsMake(0,54,0,0);
        self.isAccessibilityElement = YES;
        _portrait = [UIView new];
        _portrait.layer.cornerRadius = 19;
        _portrait.clipsToBounds = YES;
        _portrait.userInteractionEnabled = NO;
        _message = [UILabel new];
        _message.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        _attribution = [UILabel new];
        _attribution.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        for (UILabel *label in @[_message,_attribution]) {
            label.numberOfLines = 0;
            label.adjustsFontForContentSizeCategory = YES;
            [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
        }
        _bubble = [UIView new];
        _bubble.layer.cornerRadius = 17;
        _message.translatesAutoresizingMaskIntoConstraints = NO;
        [_bubble addSubview:_message];
        _labels = [[UIStackView alloc] initWithArrangedSubviews:@[_attribution,_bubble]];
        _labels.axis = UILayoutConstraintAxisVertical;
        _labels.spacing = 9;
        UIView *content = self.contentView;
        for (UIView *view in @[_portrait,_labels]) {
            view.translatesAutoresizingMaskIntoConstraints = NO;
            [content addSubview:view];
        }
        NSLayoutConstraint *bottom = [_labels.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-15];
        bottom.priority = 999;
        [NSLayoutConstraint activateConstraints:@[
            [_portrait.topAnchor constraintEqualToAnchor:content.topAnchor constant:15],
            [_portrait.widthAnchor constraintEqualToConstant:38],
            [_portrait.heightAnchor constraintEqualToConstant:38],
            [_labels.topAnchor constraintEqualToAnchor:content.topAnchor constant:15],bottom,
            [_message.topAnchor constraintEqualToAnchor:_bubble.topAnchor constant:14],
            [_message.bottomAnchor constraintEqualToAnchor:_bubble.bottomAnchor constant:-14],
            [_message.leadingAnchor constraintEqualToAnchor:_bubble.leadingAnchor constant:16],
            [_message.trailingAnchor constraintEqualToAnchor:_bubble.trailingAnchor constant:-16]
        ]];
        _incoming = @[
            [_portrait.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:22],
            [_labels.leadingAnchor constraintEqualToAnchor:_portrait.trailingAnchor constant:12],
            [_labels.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-35]
        ];
        _outgoing = @[
            [_portrait.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-22],
            [_labels.trailingAnchor constraintEqualToAnchor:_portrait.leadingAnchor constant:-12],
            [_labels.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:35]
        ];
        [self showAvatar:nil outgoing:NO];
    }
    return self;
}
- (void)showAvatar:(UIView *)avatar outgoing:(BOOL)outgoing {
    [NSLayoutConstraint deactivateConstraints:outgoing ? self.incoming : self.outgoing];
    [NSLayoutConstraint activateConstraints:outgoing ? self.outgoing : self.incoming];
    self.labels.alignment = outgoing ? UIStackViewAlignmentTrailing : UIStackViewAlignmentLeading;
    self.attribution.textAlignment = outgoing ? NSTextAlignmentRight : NSTextAlignmentLeft;
    self.bubble.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner |
        (outgoing ? kCALayerMinXMinYCorner : kCALayerMaxXMinYCorner);
    for (UIView *old in self.portrait.subviews) [old removeFromSuperview];
    if (avatar) {
        avatar.frame = CGRectMake(0,0,38,38);
        [self.portrait addSubview:avatar];
    }
}
- (void)displayMessage:(NSString *)message attribution:(NSString *)attribution {
    BOOL empty = !attribution.length;
    self.accessibilityTraits = empty ? UIAccessibilityTraitStaticText : UIAccessibilityTraitButton;
    self.accessibilityHint = empty ? nil : @"在聊天中查看原消息";
    self.message.text = self.accessibilityLabel = message;
    self.attribution.text = self.accessibilityValue = attribution;
    self.attribution.hidden = empty;
}
@end

@interface CSTimeMemories : CSSettingsTableViewController
@property(nonatomic, strong) CSTimeMachineSession *session;
@property(nonatomic, copy) NSArray<NSArray<NSDictionary *> *> *sections;
@property(nonatomic, copy) NSString *emptyText;
@property(nonatomic) BOOL standalone;
@property(nonatomic) NSInteger selectedYear;
@property(nonatomic) CGFloat headerWidth;
@property(nonatomic,copy) NSString *chatName;
- (void)refreshMemories;
@end
@implementation CSTimeMemories
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"那年今日";
    if (self.standalone)
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(done)];
    self.tableView.backgroundColor = CTPaper();
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.sectionHeaderTopPadding = 0;
    self.tableView.sectionHeaderHeight = 0;
    self.tableView.sectionFooterHeight = 0;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 104;
    self.tableView.allowsSelection = YES;
    [self.tableView registerClass:CSTimeMemoryCell.class forCellReuseIdentifier:@"memory"];
    for (NSString *name in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification, UIApplicationDidBecomeActiveNotification,
                             @"CSBackupAccountChanged", @"CSPreferencesDidRestoreNotification",
                             CSCloseFriendPolicyDidChangeNotification, NSCalendarDayChangedNotification,
                             NSSystemTimeZoneDidChangeNotification, UIApplicationSignificantTimeChangeNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(invalidated:) name:name object:nil];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.session.current) [self invalidated:nil];
}
- (void)done {
    if (self.standalone) [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}
- (void)invalidated:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self invalidated:note]; }); return; }
    if ([note.name isEqual:UIApplicationWillResignActiveNotification]) {
        self.viewIfLoaded.hidden = YES;
        self.presentedViewController.viewIfLoaded.hidden = YES;
        return;
    }
    if ([note.name isEqual:UIApplicationDidBecomeActiveNotification] && self.session.current) {
        self.viewIfLoaded.hidden = NO;
        self.presentedViewController.viewIfLoaded.hidden = NO;
        return;
    }
    self.viewIfLoaded.hidden = YES;
    self.presentedViewController.viewIfLoaded.hidden = YES;
    if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
    self.session.cancelled = YES;
    self.sections = nil;
    self.chatName = nil;
    self.tableView.tableHeaderView = nil;
    self.tableView.tableFooterView = nil;
    self.session = nil;
    if (self.isViewLoaded) [self.tableView reloadData];
    UINavigationController *nav = self.navigationController;
    if (nav.transitionCoordinator || nav.topViewController != self || self.isMovingFromParentViewController) return;
    if (self.standalone) {
        if (nav.presentingViewController.presentedViewController == nav) [nav dismissViewControllerAnimated:NO completion:nil];
    } else [nav popViewControllerAnimated:NO];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.session.current && fabs(CGRectGetWidth(self.tableView.bounds)-self.headerWidth)>.5)
        [self layoutMemories];
}
- (NSArray<NSDictionary *> *)messages {
    return (NSUInteger)self.selectedYear<self.sections.count ? self.sections[self.selectedYear] : nil;
}
- (void)selectYear:(NSInteger)index {
    if (!self.session.current || (NSUInteger)index>=self.sections.count || index==self.selectedYear) return;
    [self.tableView setEditing:NO animated:NO];
    self.selectedYear=index;
    [self refreshMemories];
    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,nil);
}
- (void)turnYear:(UISwipeGestureRecognizer *)gesture {
    [self selectYear:self.selectedYear+(gesture.direction==UISwipeGestureRecognizerDirectionLeft ? 1 : -1)];
}
- (void)refreshMemories {
    [self layoutMemories];
    [self.tableView reloadData];
}
- (void)layoutMemories {
    if (!self.session.current || !self.session.timeline) return;
    CGFloat width=CGRectGetWidth(self.tableView.bounds);
    if (width<100) return;
    self.headerWidth=width;
    NSCalendar *cal=self.session.timeline.calendar;
    NSDateComponents *today=[cal components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay fromDate:self.session.timeline.today];
    CGFloat h=MIN(235,MAX(154,round(width*.445)));
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,h+(self.sections.count ? 121 : 0))];
    UIImageView *coast=[[UIImageView alloc] initWithImage:CTArt(@"coast")];
    coast.frame=CGRectMake(0,0,width,h);
    coast.clipsToBounds=YES;
    coast.contentMode=UIViewContentModeScaleAspectFill;
    // Crop the sky already occupied by the system navigation bar.
    coast.layer.contentsRect=CGRectMake(0,.33,1,.67);
    coast.backgroundColor=CTColor(0xeeeedd,0xeeeedd);
    coast.userInteractionEnabled=YES;
    [header addSubview:coast];
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft),@(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *gesture=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(turnYear:)];
        gesture.direction=direction.unsignedIntegerValue;
        [coast addGestureRecognizer:gesture];
    }
    UIColor *ink=CTColor(0x20433d,0x20433d);
    NSString *date=[NSString stringWithFormat:@"%02ld.%02ld",(long)today.month,(long)today.day];
    UILabel *stamp=CTLabel(date,50,UIFontWeightRegular,ink);
    stamp.font=[UIFont fontWithName:@"Georgia" size:MIN(50,h*.3)] ?: CTSerif(MIN(50,h*.3));
    stamp.numberOfLines=1;
    stamp.adjustsFontSizeToFitWidth=YES;
    stamp.frame=CGRectMake(24,h*.035,width*.52,h*.35);
    [coast addSubview:stamp];
    if (!self.chatName) self.chatName=self.session.displayName ?: @"你";
    UILabel *subtitle=CTLabel([NSString stringWithFormat:@"和%@的这一天",self.chatName],15,UIFontWeightMedium,ink);
    subtitle.numberOfLines=1;
    subtitle.lineBreakMode=NSLineBreakByTruncatingMiddle;
    subtitle.frame=CGRectMake(25,h*.36,width*.53,23);
    [coast addSubview:subtitle];
    if (self.sections.count) {
        UIScrollView *years=[[UIScrollView alloc] initWithFrame:CGRectMake(20,h,width-40,74)];
        years.showsHorizontalScrollIndicator=NO;
        years.scrollsToTop=NO;
        CGFloat slot=MAX(82,(width-40)/MIN(3,self.sections.count));
        years.contentSize=CGSizeMake(slot*self.sections.count,74);
        UIView *line=[[UIView alloc] initWithFrame:CGRectMake(0,61,years.contentSize.width,1)];
        line.backgroundColor=CTColor(0xd4dfd9,0x455852);
        [years addSubview:line];
        __weak typeof(self) weak=self;
        for (NSInteger i=0;i<(NSInteger)self.sections.count;i++) {
            BOOL picked=i==self.selectedYear;
            NSInteger year=[cal component:NSCalendarUnitYear fromDate:self.sections[i].firstObject[@"date"]];
            UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
            button.frame=CGRectMake(i*slot,0,slot,72);
            [button setTitle:[NSString stringWithFormat:@"%ld",(long)year] forState:UIControlStateNormal];
            [button setTitleColor:picked ? CTAccent() : CTMuted() forState:UIControlStateNormal];
            button.titleLabel.font=[UIFont fontWithName:picked ? @"Georgia-Bold" : @"Georgia" size:picked ? 22 : 19] ?: CTSerif(picked ? 23 : 19);
            if (picked) button.accessibilityTraits|=UIAccessibilityTraitSelected;
            [button addAction:[UIAction actionWithHandler:^(__unused UIAction *a){[weak selectYear:i];}]
                forControlEvents:UIControlEventTouchUpInside];
            UIView *dot=[[UIView alloc] initWithFrame:CGRectMake(slot/2-6,55,12,12)];
            dot.layer.cornerRadius=6;
            dot.backgroundColor=picked ? CTAccent() : CTColor(0xb0c4bd,0x65837a);
            dot.layer.borderWidth=2;
            dot.layer.borderColor=CTPaper().CGColor;
            dot.userInteractionEnabled=NO;
            [button addSubview:dot];[years addSubview:button];
        }
        CGFloat offset=slot*(self.selectedYear+.5)-years.bounds.size.width/2;
        years.contentOffset=CGPointMake(MAX(0,MIN(offset,years.contentSize.width-years.bounds.size.width)),0);
        [header addSubview:years];
        NSDateComponents *past=[cal components:NSCalendarUnitYear|NSCalendarUnitWeekday fromDate:self.messages.firstObject[@"date"]];
        NSString *weekday=@[@"日",@"一",@"二",@"三",@"四",@"五",@"六"][past.weekday-1];
        NSInteger ago=today.year-past.year;
        NSString *relative=ago==1 ? @"一年前" : [NSString stringWithFormat:@"%ld 年前",(long)ago];
        UILabel *note=CTLabel([NSString stringWithFormat:@"%@ · 星期%@",relative,weekday],15,UIFontWeightSemibold,CTInk());
        note.numberOfLines=1;note.adjustsFontSizeToFitWidth=YES;
        note.frame=CGRectMake(24,h+86,width-160,26);
        [header addSubview:note];
        UILabel *day=CTLabel([NSString stringWithFormat:@"%ld 月 %ld 日",(long)today.month,(long)today.day],13,UIFontWeightRegular,CTMuted());
        day.numberOfLines=1;day.adjustsFontSizeToFitWidth=YES;
        day.frame=CGRectMake(width-139,h+86,115,26);
        day.textAlignment=NSTextAlignmentRight;
        [header addSubview:day];
    }
    self.tableView.tableHeaderView=header;
    if (!self.sections.count) {self.tableView.tableFooterView=nil;return;}
    UIView *footer=[[UIView alloc] initWithFrame:CGRectMake(0,0,width,90)];
    UIView *rule=[[UIView alloc] initWithFrame:CGRectMake(24,24,width-48,1)];
    rule.backgroundColor=CTColor(0xdfe7e2,0x384b43);
    [footer addSubview:rule];
    NSString *hint=CSTimeMachineActive() ? @"点按消息查看原文，左滑加入时光机" : @"点按消息查看原文";
    UILabel *tip=CTLabel(hint,13,UIFontWeightRegular,CTMuted());
    tip.frame=CGRectMake(18,39,width-36,46);tip.textAlignment=NSTextAlignmentCenter;
    [footer addSubview:tip];self.tableView.tableFooterView=footer;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.session ? 1 : 0;
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX(1,self.messages.count);
}
- (NSIndexPath *)tableView:(UITableView *)tableView willSelectRowAtIndexPath:(NSIndexPath *)path {
    return self.session.current && (NSUInteger)path.row<self.messages.count ? path : nil;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (self.session.current && (NSUInteger)path.row<self.messages.count)
        CSTimeMachineOpenOriginal(self,self.session,self.messages[path.row]);
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (!CSTimeMachineActive() || !self.session.current || (NSUInteger)path.row>=self.messages.count) return nil;
    __weak typeof(self) weakSelf=self;
    NSDictionary *item=self.messages[path.row];
    UIContextualAction *save=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"加入时光机"
        handler:^(__unused UIContextualAction *action,__unused UIView *view,void (^done)(BOOL)) {
            CSTimeMemories *page=weakSelf;
            BOOL valid=CSTimeMachineActive() && page.session.current && page.viewIfLoaded.window && [page.messages containsObject:item];
            done(valid);
            if (valid) CSTimeJournalAddMemory(page,page.session.config,item);
        }];
    save.backgroundColor=CTAccent();
    UISwipeActionsConfiguration *actions=[UISwipeActionsConfiguration configurationWithActions:@[save]];
    actions.performsFirstActionWithFullSwipe=NO;
    return actions;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)index {
    CSTimeMemoryCell *cell=[tableView dequeueReusableCellWithIdentifier:@"memory" forIndexPath:index];
    cell.backgroundColor=UIColor.clearColor;
    cell.attribution.textColor=CTMuted();
    NSDictionary *item=(NSUInteger)index.row<self.messages.count ? self.messages[index.row] : nil;
    if (!item || !self.session.current) {
        [cell showAvatar:nil outgoing:NO];
        cell.bubble.backgroundColor=UIColor.clearColor;
        cell.message.textColor=CTMuted();
        [cell displayMessage:self.emptyText attribution:nil];
    } else {
        BOOL outgoing=[item[@"senderID"] isEqual:self.session.config[@"account"]];
        NSString *time=[NSDateFormatter localizedStringFromDate:item[@"date"] dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        NSString *sender=item[@"sender"] ?: @"对方";
        [cell showAvatar:CTUserAvatar(item[@"senderID"],sender,38) outgoing:outgoing];
        cell.bubble.backgroundColor=outgoing ? CTColor(0xdceee6,0x244c40) : CTColor(0xeff1ed,0x283331);
        cell.message.textColor=CTInk();
        [cell displayMessage:item[@"body"] attribution:outgoing ? [NSString stringWithFormat:@"%@   我",time] :
            [NSString stringWithFormat:@"%@   %@",sender,time]];
    }
    return cell;
}
@end

void CSTimePresentMemories(UIViewController *host, NSDictionary *config) {
    if (!config[@"conversation"] || !CSSettingsCanPresentFrom(host) || host.navigationController.transitionCoordinator) return;
    CSTimeMemories *page = [[CSTimeMemories alloc] initWithStyle:UITableViewStylePlain];
    // A manual request for that day works even when the home preview is disabled.
    NSMutableDictionary *request = config.mutableCopy;
    request[@"memory"] = @YES;
    page.session = [[CSTimeMachineSession alloc] initWithConfig:request];
    if (!page.session.current) return;
    page.emptyText = @"正在查找往年今日的消息…";
    if (host.navigationController) {
        [host.navigationController pushViewController:page animated:YES];
    } else {
        page.standalone = YES;
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:page];
        nav.modalPresentationStyle = UIModalPresentationFullScreen;
        [host presentViewController:nav animated:YES completion:nil];
    }
    __weak CSTimeMemories *weakPage = page;
    [page.session readMemories:^(NSArray *items) {
        CSTimeMemories *detail = weakPage;
        if (!detail.session.current) return;
        detail.sections = [detail.session.timeline memorySections:items];
        detail.emptyText = items ? @"没有找到往年同日的文字消息" : @"暂时无法读取聊天记录";
        if (detail.isViewLoaded) [detail refreshMemories];
    }];
}

static BOOL CSTimeCanPreview(NSDictionary *config, NSDictionary *options) {
    return CSTimeMachineShows(config, @"memory") && [config[@"previewText"] boolValue] &&
        ![options[@"lock"] boolValue] && ![options[@"hideText"] boolValue];
}

static NSString *CSTimePreferredCard(NSDictionary *config, NSDictionary *options,
                                     NSDictionary *milestone, NSDictionary *counts, NSString *preview) {
    if (![options[@"enabled"] boolValue]) return @"classic";
    if ([config[@"rotate"] boolValue]) {
        NSArray *order = options[@"priority"] ?: @[@"milestone", @"capsule", @"after", @"memory", @"blind"];
        for (NSString *mode in order) {
            if ([mode isEqual:@"milestone"] && milestone && [milestone[@"delta"] integerValue] == 0) return mode;
            if ([mode isEqual:@"capsule"] && [counts[@"due"] integerValue] > 0) return mode;
            if ([mode isEqual:@"after"] && [counts[@"pending"] integerValue] > 0) return mode;
            if ([mode isEqual:@"memory"] && preview.length && CSTimeCanPreview(config, options)) return mode;
            if ([mode isEqual:@"blind"]) return mode;
        }
    }
    return config[@"style"] ?: options[@"style"] ?: @"classic";
}

@interface CSTimeMachineView () <UIGestureRecognizerDelegate>
@property(nonatomic, strong) NSUserDefaults *preferences;
@property(nonatomic, strong) CSTimeMachineSession *session;
@property(nonatomic, strong) UIImageView *photo;
@property(nonatomic, strong) CAGradientLayer *shade;
@property(nonatomic, strong) UILabel *name, *days, *caption, *streakTitle;
@property(nonatomic, strong) UIStackView *metrics;
@property(nonatomic, strong) UIButton *memories;
@property(nonatomic, strong) UIStackView *heat;
@property(nonatomic, strong) UILabel *heatLabel;
@property(nonatomic, copy) NSArray<NSNumber *> *heatValues;
@property(nonatomic, copy) NSDictionary *options, *summary, *journal;
@property(nonatomic, copy) NSString *manualStyle, *style, *previewBody, *chatName, *action;
@property(nonatomic, copy) NSArray<UILabel *> *values;
@property(nonatomic, copy) NSString *photoPath;
@property(nonatomic, strong) NSDate *nextRefresh;
@property(nonatomic, strong) NSTimer *timer;
@property(nonatomic) BOOL preview, previewRequested, heatRequested, summaryReady;
@end

@implementation CSTimeMachineView
static NSCache<NSArray *,UIImage *> *photoCache;
static NSMutableDictionary<NSArray *,NSHashTable<CSTimeMachineView *> *> *photoReaders;

+ (void)initialize {
    if (self != CSTimeMachineView.class) return;
    photoCache = [NSCache new];
    photoCache.countLimit = 8;
    photoCache.totalCostLimit = 16 * 1024 * 1024;
    photoReaders = [NSMutableDictionary dictionary];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                   usingBlock:^(__unused NSNotification *note) {
        CSCloseFriendSnapshot *policy = CSCloseFriendCurrentSnapshot();
        if (!policy || policy.blocked || policy.revealed) [photoCache removeAllObjects];
        [photoReaders removeAllObjects];
    }];
}

- (void)reloadWithPreferences:(NSUserDefaults *)preferences {
    // Two groups may bind the same conversation and have equal saved values.
    // A temporary swipe still belongs to just one of those groups.
    if (self.preferences != preferences && self.manualStyle &&
        [self.preferences isKindOfClass:CSCalendarProfile.class] &&
        [preferences isKindOfClass:CSCalendarProfile.class] &&
        ![((CSCalendarProfile *)self.preferences).tab isEqual:((CSCalendarProfile *)preferences).tab]) {
        self.manualStyle = nil;
        self.options = nil;
    }
    self.preferences = preferences;
    [self reloadPreferences];
}
- (UILabel *)heroLabel:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:size weight:size >= 16 ? UIFontWeightSemibold : UIFontWeightRegular];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.8;
    [self addSubview:label];
    return label;
}
- (instancetype)initWithPreferences:(NSUserDefaults *)preferences preview:(BOOL)preview {
    if ((self = [super initWithFrame:CGRectZero])) {
        _preferences = preferences;
        _preview = preview;
        self.userInteractionEnabled = !preview;
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        _photo = [UIImageView new];
        _photo.clipsToBounds = YES;
        _photo.contentMode = UIViewContentModeScaleAspectFill;
        _photo.backgroundColor = [UIColor colorWithRed:0.32 green:0.52 blue:0.55 alpha:1];
        [self addSubview:_photo];
        _shade = [CAGradientLayer layer];
        _shade.startPoint = CGPointMake(0.85,0);
        _shade.endPoint = CGPointMake(0.1,1);
        _shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:0.15].CGColor, (id)[UIColor colorWithWhite:0 alpha:0.65].CGColor];
        [_photo.layer addSublayer:_shade];
        _name = [self heroLabel:16];
        _days = [self heroLabel:24];
        _caption = [self heroLabel:13];
        _metrics = [UIStackView new];
        _metrics.distribution = UIStackViewDistributionFillEqually;
        NSMutableArray *values = [NSMutableArray array];
        for (NSString *caption in @[@"最早聊天", @"本月消息", @"连续聊天"]) {
            UILabel *title = [UILabel new], *value = [UILabel new];
            title.text = caption;
            if ([caption isEqual:@"连续聊天"]) _streakTitle = title;
            title.font = [UIFont systemFontOfSize:11.5];
            title.textColor = UIColor.secondaryLabelColor;
            value.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightSemibold];
            for (UILabel *label in @[title,value]) {
                label.textAlignment = NSTextAlignmentCenter;
                label.adjustsFontSizeToFitWidth = YES;
                label.minimumScaleFactor = 0.7;
            }
            UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[value,title]];
            column.axis = UILayoutConstraintAxisVertical;
            column.distribution = UIStackViewDistributionFillEqually;
            [_metrics addArrangedSubview:column];
            [values addObject:value];
        }
        _values = values.copy;
        [self addSubview:_metrics];
        _memories = [UIButton buttonWithType:UIButtonTypeSystem];
        _memories.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        _memories.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        _memories.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [_memories setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
        [_memories setImage:[UIImage systemImageNamed:@"clock.arrow.circlepath"] forState:UIControlStateNormal];
        _memories.tintColor = UIColor.systemTealColor;
        [_memories addTarget:self action:@selector(openMemories) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_memories];
        if (!preview) {
            UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openPortal)];
            tap.delegate = self;
            [self addGestureRecognizer:tap];
            for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
                UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(changeStyle:)];
                swipe.direction = direction.unsignedIntegerValue;
                swipe.delegate = self;
                [self addGestureRecognizer:swipe];
            }
        }
        for (NSString *name in @[UIApplicationWillResignActiveNotification, UIApplicationDidBecomeActiveNotification, UIApplicationDidEnterBackgroundNotification,
            NSCalendarDayChangedNotification, NSSystemTimeZoneDidChangeNotification, UIApplicationSignificantTimeChangeNotification,
            CSCloseFriendPolicyDidChangeNotification, @"CSBackupAccountChanged", CSTimeJournalDidChangeNotification,
            CSTimeHeatColorChanged, @"com.wechat.tweak.settings_changed"]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh:) name:name object:nil];
        }
        [self reloadPreferences];
    }
    return self;
}
- (void)dealloc { _session.cancelled = YES; [_timer invalidate]; }
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self reloadPreferences];
    else [self clear];
}
- (void)refresh:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self refresh:note]; }); return; }
    if ([note.name isEqual:CSTimeHeatColorChanged]) {
        NSDictionary *config=self.session.config;
        if (self.session.current && [self.style isEqual:@"heat"] &&
            [note.userInfo[@"account"] isEqual:config[@"account"]] &&
            [note.userInfo[@"conversation"] isEqual:config[@"conversation"]])
            [self colorHeatTiles:CSTimeHeatColor(note.userInfo[@"heatColor"])];
        return;
    }
    if ([note.name isEqual:UIApplicationWillResignActiveNotification]) {
        self.hidden = YES;
        return;
    }
    if ([note.name isEqual:UIApplicationDidEnterBackgroundNotification]) {
        self.hidden = YES;
        [self clear];
        return;
    }
    if ([note.name isEqual:CSTimeJournalDidChangeNotification]) {
        if (!self.preview && self.session.current && self.window && [self.options[@"enabled"] boolValue]) {
            self.journal = nil;
            [self render:self.summary];
        }
        return;
    }
    if ([note.name isEqual:@"com.wechat.tweak.settings_changed"] &&
        [self.preferences isKindOfClass:CSCalendarProfile.class]) {
        CSCalendarProfile *profile=(CSCalendarProfile *)self.preferences;
        [profile refresh];
        NSString *tab=profile.following ? CSCalendarDefaultTab : profile.tab;
        if (self.manualStyle && [profile.account isEqual:note.userInfo[@"timeStyleAccount"]] &&
            [tab isEqual:note.userInfo[@"timeStyleTab"]]) {
            self.manualStyle=nil;
            self.options=nil;
        }
    }
    if ([note.name isEqual:@"CSBackupAccountChanged"] || [note.name isEqual:CSCloseFriendPolicyDidChangeNotification] ||
        [note.name isEqual:NSSystemTimeZoneDidChangeNotification] ||
        [note.name isEqual:NSCalendarDayChangedNotification]) [self clear];
    [self reloadPreferences];
}
- (void)clear {
    self.session.cancelled = YES;
    self.session = nil;
    [self.timer invalidate];
    self.timer = nil;
    self.nextRefresh = nil;
    self.previewRequested = self.heatRequested = self.summaryReady = NO;
    self.previewBody = self.manualStyle = self.style = self.chatName = self.action = nil;
    self.options = self.summary = self.journal = nil;
    self.heatValues = nil;
    self.heat.hidden = YES;
    self.heatLabel.hidden = YES;
    self.memories.accessibilityLabel = nil;
    self.photo.image = nil;
    self.photoPath = nil;
    self.name.text = @"时光机器";
    self.days.text = self.caption.text = nil;
    for (UILabel *value in self.values) value.text = @"—";
    self.streakTitle.text = @"连续聊天";
    [self.memories setTitle:@"  那年今日" forState:UIControlStateNormal];
    self.memories.userInteractionEnabled = NO;
}
- (NSArray *)photoKey {
    return @[self.session.config[@"account"], self.session.config[@"conversation"] ?: @"",
             @(CSBackupAccountEpoch()), @(CSCloseFriendCurrentSnapshot().revision), self.photoPath];
}
- (void)loadPhoto:(NSString *)path {
    if (!path.length || [path isEqual:self.photoPath]) return;
    self.photoPath = path;
    NSArray *key = self.photoKey;
    UIImage *cached = [photoCache objectForKey:key];
    if (cached) { self.photo.image = cached; return; }
    NSHashTable *readers = photoReaders[key];
    if (readers) { [readers addObject:self]; return; }
    readers = [NSHashTable weakObjectsHashTable];
    [readers addObject:self];
    photoReaders[key] = readers;
    // Retries share the original set of readers. Don't restart conversation
    // queries or keep reading a photo after a group/account/privacy switch.
    CSManagedImageLoad(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^BOOL{
        if (photoReaders[key] != readers) return NO;
        for (CSTimeMachineView *card in readers)
            if (card.session.current && card.photoPath && [card.photoKey isEqual:key]) return YES;
        [photoReaders removeObjectForKey:key];
        return NO;
    }, ^UIImage *{
        NSData *data = [CSCalendarImageStore imageDataAtPath:path];
        return data.length ? [[UIImage imageWithData:data] imageByPreparingForDisplay] : nil;
    }, ^(UIImage *image) {
        [photoReaders removeObjectForKey:key];
        if (image) [photoCache setObject:image forKey:key cost:CGImageGetBytesPerRow(image.CGImage)*CGImageGetHeight(image.CGImage)];
        for (CSTimeMachineView *card in readers) {
            if (!card.session.current || !card.photoPath || ![card.photoKey isEqual:key]) continue;
            card.photo.image = image;
            if (card.onImageRead) card.onImageRead(path, image != nil);
        }
    });
}
- (void)reloadPreferences {
    NSDictionary *config = [self.preferences dictionaryForKey:CSTimeMachineConfigKey];
    if (!CSTimeMachineConfigValid(config)) config = nil;
    NSDictionary *options = CSTimeOptions();
    NSString *path = [self.preferences stringForKey:CSCalendarImagePathKey];
    BOOL same = self.session.current && [self.session.config isEqual:config] &&
        [self.options isEqual:options] && [(path ?: @"") isEqual:(self.photoPath ?: @"")];
    BOOL active = self.window && UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
    if (active) self.hidden = NO;
    if (same && (self.preview || !self.nextRefresh || self.nextRefresh.timeIntervalSinceNow > 0)) return;
    NSArray *keys = @[@"first", @"month", @"streak"];
    BOOL any = NO;
    for (NSUInteger i = 0; i < keys.count; ++i) {
        BOOL show = CSTimeMachineShows(config, keys[i]);
        self.metrics.arrangedSubviews[i].hidden = !show;
        any |= show;
    }
    self.metrics.hidden = !any;
    self.memories.hidden = ![options[@"enabled"] boolValue] && !CSTimeMachineShows(config, @"memory");
    [self setNeedsLayout];
    if (!active) return;
    if (!same) [self clear];
    else {
        // Keep the current photo and numbers in place while renewing the snapshot.
        self.session.cancelled = YES;
        [self.timer invalidate];
        self.nextRefresh = nil;
        self.summaryReady = self.previewRequested = self.heatRequested = NO;
    }
    self.options = options;
    self.days.hidden = !CSTimeMachineShows(config, @"days");
    if (!config) { self.caption.text = @"请在时光机设置中选择好友或群聊"; return; }
    self.session = [[CSTimeMachineSession alloc] initWithConfig:config];
    if (!self.session.current) { self.caption.text = @"当前不可用"; return; }
    [self loadPhoto:path];
    if (!same) self.caption.text = config[@"caption"];
    if (!config[@"conversation"]) { self.caption.text = @"请在时光机设置中选择好友或群聊"; return; }
    if (self.preview) {
        self.chatName = @"时光机器 · 示例";
        self.journal = @{@"due":@1, @"capsule":@2, @"pending":@3, @"wish":@5, @"done":@2};
        self.heatValues = @[@1,@2,@3,@0,@6,@10,@14,@0,@0,@1,@3,@6,@2,@0,@8,@9,@2,@0,@6,@12,@7,@4,@0,@2,@6,@7,@8,@10];
        if (CSTimeCanPreview(config, options)) self.previewBody = @"今天也一起散步吧";
        NSDate *sample = [self.session.timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:-365 toDate:NSDate.date options:0];
        [self render:@{@"first":sample, @"month":@128, @"streak":@9}];
        return;
    }
    self.chatName = self.session.displayName;
    self.memories.userInteractionEnabled = YES;
    if (!same) [self render:self.session.recentSummary];
    __weak typeof(self) weakSelf = self;
    __weak CSTimeMachineSession *request = self.session;
    [self.session readSummary:^(NSDictionary *summary) {
        CSTimeMachineView *card = weakSelf;
        if (!request.current || request != card.session) return;
        card.nextRefresh = CSTimeSummaryDeadline(summary);
        card.timer = [NSTimer scheduledTimerWithTimeInterval:MAX(1,card.nextRefresh.timeIntervalSinceNow)
            repeats:NO block:^(__unused NSTimer *timer) { [weakSelf reloadPreferences]; }];
        card.timer.tolerance = 5;
        card.summaryReady = YES;
        [card render:summary];
    }];
}
- (void)loadPreviewIfNeeded {
    NSDictionary *config = self.session.config;
    if (self.preview || self.previewRequested || !self.summaryReady || !CSTimeCanPreview(config, self.options)) return;
    if (![self.style isEqual:@"classic"] && ![self.style isEqual:@"memory"] &&
        (self.manualStyle || ![config[@"rotate"] boolValue])) return;
    self.previewRequested = YES;
    __weak typeof(self) weakSelf = self;
    __weak CSTimeMachineSession *request = self.session;
    [self.session readPreview:^(NSString *body) {
        CSTimeMachineView *card = weakSelf;
        if (!request.current || request != card.session || !CSTimeCanPreview(config, CSTimeOptions())) return;
        card.previewBody = body ?: @"";
        [card render:card.summary];
    }];
}
- (NSInteger)colorHeatTiles:(UIColor *)tint {
    NSInteger days=0;
    for (NSUInteger i=0;i<28;i++) {
        UIStackView *row=(UIStackView *)self.heat.arrangedSubviews[i/14];
        NSInteger n=self.heatValues.count==28 ? self.heatValues[i].integerValue : 0;
        if (n) days++;
        row.arrangedSubviews[i%14].backgroundColor=n ?
            [tint colorWithAlphaComponent:MIN(1,0.36+log2(n+1)*0.12)] : UIColor.tertiarySystemFillColor;
    }
    self.memories.tintColor=tint;
    return days;
}
- (void)showHeat {
    if (!self.heat) {
        self.heatLabel = [UILabel new];
        self.heatLabel.textColor = UIColor.labelColor;
        self.heatLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        self.heatLabel.adjustsFontSizeToFitWidth = YES;
        self.heatLabel.minimumScaleFactor = .75;
        self.heatLabel.isAccessibilityElement = NO;
        [self addSubview:self.heatLabel];
        self.heat = [UIStackView new];
        self.heat.userInteractionEnabled = NO;
        self.heat.axis = UILayoutConstraintAxisVertical;
        self.heat.distribution = UIStackViewDistributionFillEqually;
        self.heat.spacing = 3;
        for (NSInteger i = 0; i < 2; i++) {
            UIStackView *row = [UIStackView new];
            row.distribution = UIStackViewDistributionFillEqually;
            row.spacing = 3;
            for (NSInteger j = 0; j < 14; j++) {
                UIView *cell = [UIView new];
                cell.layer.cornerRadius = 3;
                [row addArrangedSubview:cell];
            }
            [self.heat addArrangedSubview:row];
        }
        [self addSubview:self.heat];
    }
    self.heat.hidden = NO;
    self.heatLabel.hidden = NO;
    NSInteger days=[self colorHeatTiles:CSTimeHeatColor(CSTimeHeatSelection(self.session.config))];
    self.heatLabel.text = self.heatValues.count == 28 ? [NSString stringWithFormat:@"近 28 天聊了 %ld 天", (long)days] :
        (self.heatValues ? @"暂不可用" : @"正在统计近 28 天…");
    self.memories.accessibilityLabel = [@"聊天热力图，" stringByAppendingString:self.heatLabel.text];
    if (!self.heatRequested && !self.preview) {
        self.heatRequested = YES;
        __weak typeof(self) weakSelf = self;
        __weak CSTimeMachineSession *request = self.session;
        CSTimeHistoryHeat28(self.session, ^(NSArray<NSNumber *> *counts) {
            CSTimeMachineView *card = weakSelf;
            if (!request.current || request != card.session) return;
            card.heatValues = counts ?: @[];
            if ([card.style isEqual:@"heat"]) [card showHeat];
        });
    }
}
- (void)render:(NSDictionary *)summary {
    if (!self.session.current) return;
    self.summary = summary;
    NSDictionary *config = self.session.config;
    NSDate *start = CSCalendarMemoDateFromKey(config[@"start"]) ?: summary[@"first"];
    NSString *missing = summary[@"unavailable"] ? @"暂不可用" : (summary ? @"暂无记录" : @"…");
    NSString *days = missing;
    if (start) {
        NSString *label = config[@"start"] ? ([config[@"conversation"] hasSuffix:@"@chatroom"] ? @"相伴" : @"认识") : @"从最早聊天算起";
        days = [NSString stringWithFormat:@"%@ %ld 天", label, (long)MAX(0,[self.session.timeline daysSince:start])];
    }
    self.values[0].text = summary[@"first"] ? CSCalendarMemoDateKey(summary[@"first"]) : missing;
    self.values[1].text = summary[@"month"] ? [NSString stringWithFormat:@"%@ 条",summary[@"month"]] : missing;
    self.values[2].text = summary[@"streak"] ? [NSString stringWithFormat:@"%@ 天",summary[@"streak"]] : missing;
    self.streakTitle.text = [summary[@"streakThroughYesterday"] boolValue] ? @"连续聊天 · 截至昨天" : @"连续聊天";
    BOOL enabled = [self.options[@"enabled"] boolValue];
    NSString *fixed = self.manualStyle ?: config[@"style"] ?: self.options[@"style"] ?: @"classic";
    BOOL autoSelect = !self.manualStyle && [config[@"rotate"] boolValue];
    if (enabled && !self.journal && !self.preview && (autoSelect || [@[@"wish", @"capsule"] containsObject:fixed]))
        self.journal = CSTimeJournalCounts(config[@"conversation"]);
    NSDictionary *next = nil;
    if (enabled && start && (autoSelect || [fixed isEqual:@"milestone"])) {
        NSDictionary *entry = self.preview ? nil : CSTimeEntry(NSUserDefaults.standardUserDefaults, config[@"account"], config[@"conversation"]);
        for (NSDictionary *row in CSTimeMilestones(start,self.session.timeline.today,entry)) {
            if ([row[@"delta"] integerValue] >= 0) { next = row; break; }
        }
    }
    NSString *body = CSTimeCanPreview(config, self.options) ? self.previewBody : nil;
    self.style = enabled && self.manualStyle ? self.manualStyle : CSTimePreferredCard(config, self.options, next, self.journal, body);
    NSString *mode = self.style;
    BOOL simple = [mode isEqual:@"simple"], standard = [mode isEqual:@"classic"] || simple;
    BOOL showCover = standard || [mode isEqual:@"heat"];
    if (![mode isEqual:@"heat"]) self.memories.tintColor=UIColor.systemTealColor;
    self.heat.hidden = YES;
    self.heatLabel.hidden = YES;
    self.memories.accessibilityLabel = nil;
    self.name.text = showCover ? self.chatName : [NSString stringWithFormat:@"%@   ·   %@", self.chatName, CSTimeStyleName(mode)];
    self.days.hidden = showCover && !CSTimeMachineShows(config, @"days");
    self.days.text = days;
    self.caption.text = config[@"caption"];
    for (UILabel *label in @[self.name,self.days,self.caption]) label.textAlignment = simple ? NSTextAlignmentCenter : NSTextAlignmentLeft;
    self.action = standard ? (CSTimeMachineShows(config, @"memory") ? @"memory" : @"portal") : mode;
    NSString *button = [NSString stringWithFormat:@"%@   ·   点击查看  ›", CSTimeStyleName(mode)];
    if ([self.action isEqual:@"memory"]) {
        NSString *prompt = body.length ? body : (body ? @"没有找到往年同日的文字消息" : @"点击查看  ›");
        button = [@"那年今日   ·   " stringByAppendingString:prompt];
    } else if ([self.action isEqual:@"portal"]) button = @"打开时光机器  ›";
    if ([mode isEqual:@"memory"]) {
        self.days.text = body.length ? body : @"那年今日";
        self.caption.text = body && !body.length ? @"没有找到往年同日的文字消息" : @"回到过去的今天";
        button = @"查看那年今日  ›";
    } else if ([mode isEqual:@"heat"]) {
        button = @"";
        [self showHeat];
    } else if ([mode isEqual:@"milestone"]) {
        NSInteger delta = [next[@"delta"] integerValue];
        self.days.text = !next ? @"待设置纪念日" : (delta ? [NSString stringWithFormat:@"还有 %ld 天", (long)delta] : @"就是今天");
        self.caption.text = next ? [NSString stringWithFormat:@"%@  ·  %@", next[@"title"], CSCalendarMemoDateKey(next[@"date"])] : @"设置起始日期或读取最早聊天";
    } else if ([mode isEqual:@"capsule"]) {
        self.days.text = [self.journal[@"due"] integerValue] ? [NSString stringWithFormat:@"%@ 封信可以拆开了",self.journal[@"due"]] : @"给未来写一封信";
        self.caption.text = [NSString stringWithFormat:@"共 %@ 封时间胶囊", self.journal[@"capsule"] ?: @0];
    } else if ([mode isEqual:@"wish"]) {
        self.days.text = [NSString stringWithFormat:@"已实现 %@ / %@ 个愿望", self.journal[@"done"] ?: @0, self.journal[@"wish"] ?: @0];
        self.caption.text = @"下一件想一起做的事";
    } else if ([mode isEqual:@"quotes"]) {
        self.days.text = @"那些说过的话";
        self.caption.text = @"点开查看聊天里的经典语录";
    } else if ([mode isEqual:@"after"]) {
        self.days.text = [NSString stringWithFormat:@"%@ 条回忆等待续写", self.journal[@"pending"]];
        self.caption.text = @"为过去的故事补上后来";
    } else if ([mode isEqual:@"blind"]) {
        self.days.text = @"随机打开一段回忆";
        self.caption.text = @"点开后才会读取消息";
    }
    NSString *icon = @{@"heat":@"square.grid.3x3.fill", @"capsule":@"envelope.fill", @"milestone":@"flag.fill",
        @"wish":@"heart.fill", @"quotes":@"quote.bubble.fill", @"blind":@"dice", @"after":@"pencil.circle.fill"}[mode];
    [self.memories setImage:[UIImage systemImageNamed:icon ?: @"clock.arrow.circlepath"] forState:UIControlStateNormal];
    [self.memories setTitle:[@"  " stringByAppendingString:button] forState:UIControlStateNormal];
    [self setNeedsLayout];
    [self loadPreviewIfNeeded];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    if (!self.session.current || !self.session.config[@"conversation"]) return NO;
    if ([gesture isKindOfClass:UISwipeGestureRecognizer.class]) return [self.options[@"enabled"] boolValue];
    return ![touch.view isDescendantOfView:self.memories];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return [gesture isKindOfClass:UISwipeGestureRecognizer.class] && [other.view isKindOfClass:UIScrollView.class] &&
        other == ((UIScrollView *)other.view).panGestureRecognizer;
}
- (void)changeStyle:(UISwipeGestureRecognizer *)gesture {
    if (self.preview || !self.session.current || ![self.options[@"enabled"] boolValue]) return;
    NSArray *styles = CSTimeStyles();
    NSUInteger index = [styles indexOfObject:self.style];
    BOOL left = gesture.direction == UISwipeGestureRecognizerDirectionLeft;
    if (index == NSNotFound) index = left ? styles.count-1 : 0;
    NSString *next = styles[(index + (left ? 1 : styles.count-1)) % styles.count];
    NSDictionary *config = self.session.config;
    __weak typeof(self) weakSelf = self;
    void (^apply)(void) = ^{
        CSTimeMachineView *card = weakSelf;
        if (!card.session.current || ![config isEqual:card.session.config] || ![card.options[@"enabled"] boolValue]) return;
        card.manualStyle = next;
        [card render:card.summary];
    };
    if ([self.options[@"lock"] boolValue] || CSTimeOption(@"lock")) {
        UIViewController *host = self.presenter;
        if (host) CSTimeAuthenticate(host, apply);
    } else apply();
}
- (UIViewController *)presenter {
    if (self.preview || !self.window || !self.session.current || !self.session.config[@"conversation"]) return nil;
    UIResponder *owner = self;
    while (owner && ![owner isKindOfClass:UIViewController.class]) owner = owner.nextResponder;
    UIViewController *host = (UIViewController *)owner;
    UINavigationController *navigation = host.navigationController;
    while (host && navigation && host != navigation.topViewController) host = host.parentViewController;
    return CSSettingsCanPresentFrom(host) && !navigation.transitionCoordinator ? host : nil;
}
- (void)openPortal {
    UIViewController *host = self.presenter;
    if (host) CSTimeShowProfilePortal(host, self.session.config[@"conversation"], self.preferences);
}
- (void)openMemories {
    if ([self.action isEqual:@"portal"]) { [self openPortal]; return; }
    UIViewController *host = self.presenter;
    if (!host || !self.action) return;
    NSDictionary *config = self.session.config;
    NSString *mode = self.action;
    __weak typeof(self) weakSelf = self;
    CSTimeAuthenticate(host, ^{
        CSTimeMachineView *card = weakSelf;
        if (!card.window || ![config isEqual:[card.preferences dictionaryForKey:CSTimeMachineConfigKey]]) return;
        if (CSTimeMachineActive() || [mode isEqual:@"memory"]) CSTimeOpenFeature(host, config, mode);
    });
}
- (CGFloat)heroHeight:(CGFloat)width { return MAX(104, MIN(154, round(width * 0.36))); }
- (CGFloat)heightForWidth:(CGFloat)width {
    return [self heroHeight:width] + (self.metrics.hidden ? 0 : 58) + (self.memories.hidden ? 0 : 44);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = [self heroHeight:w], textW = MAX(0,w-32);
    self.photo.frame = CGRectMake(0,0,w,h);
    self.shade.frame = self.photo.bounds;
    CGFloat y = (h - 22 - (self.days.hidden ? 0 : 34) - (self.caption.text.length ? 22 : 0))/2;
    self.name.frame = CGRectMake(16,y,textW,22);
    self.days.frame = CGRectMake(16,y+22,textW,34);
    self.caption.frame = CGRectMake(16,y+22+(self.days.hidden ? 0 : 34),textW,22);
    self.metrics.frame = CGRectMake(8,h+9,MAX(0,w-16),40);
    self.memories.frame = CGRectMake(16,h+(self.metrics.hidden ? 0 : 58),textW,44);
    // The chart shares the full-width detail button below the statistics.
    // Its non-interactive labels and cells leave the same 44pt tap target.
    if (self.heat && !self.heat.hidden) {
        CGFloat rowY = CGRectGetMinY(self.memories.frame);
        CGFloat chartWidth = MIN(190, floor(textW * .49));
        self.heatLabel.frame = CGRectMake(40,rowY,MAX(0,textW-chartWidth-32),44);
        self.heat.frame = CGRectMake(w-16-chartWidth,rowY+10,chartWidth,24);
    }
}
@end
