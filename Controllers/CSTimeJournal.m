#import "CSTimeJournalInternal.h"
#import "CSTimeRefreshPolicy.h"
#import "CSTimeMachineOriginal.h"
#import "CSCalendarImageStore.h"
#import "CSCalendarMemoListViewController.h"
#import "CSCalendarMemoRecognition.h"
#import "CSManagedImageLoad.h"
#import "CSSettingsPresentation.h"
#import "CSSettingsTableViewController.h"
#import "CSSettingTableViewCell.h"
#import <PhotosUI/PhotosUI.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSString *Today(void) { return CSCalendarMemoDateKey(NSDate.date); }
static NSString *Trim(NSString *text) { return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet]; }
static NSArray *States(void) { return @[@"waiting",@"done",@"memory"]; }
static NSArray *StateLabels(void) { return @[@"仍在期待",@"已实现",@"留作回忆"]; }
static NSString *JournalName(NSString *account,NSString *chat) {
    CSTimeMachineSession *s=CSTimeJournalSession(account,chat);
    return s.current && s.displayName.length ? s.displayName : ([chat hasSuffix:@"@chatroom"] ? @"群聊" : @"微信聊天");
}
static void JournalAlert(UIViewController *page,NSString *message) {
    if (!CSSettingsCanPresentFrom(page)) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"时光机器" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

@interface CSTimeJournalScreen : CSSettingsTableViewController
@property(nonatomic,copy) NSString *account,*chat,*kind;
@property(nonatomic) NSUInteger epoch;
@property(nonatomic,copy) NSDictionary *source;
@property(nonatomic) BOOL expired;
- (BOOL)current;
- (void)activated;
@end

@implementation CSTimeJournalScreen
- (instancetype)initWithStyle:(UITableViewStyle)style {
    if ((self=[super initWithStyle:style])) {
        _account=[CSGroupCurrentAccountID() copy]; _epoch=CSBackupAccountEpoch();
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.tableView.keyboardDismissMode=UIScrollViewKeyboardDismissModeInteractive;
    [CSSettingTableViewCell registerToTableView:self.tableView];
    for (NSString *name in @[@"CSBackupAccountChanged",CSCloseFriendPolicyDidChangeNotification,UIApplicationWillResignActiveNotification,UIApplicationDidEnterBackgroundNotification,
                              UIApplicationDidBecomeActiveNotification,NSCalendarDayChangedNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(check:) name:name object:nil];
}
- (BOOL)current { return !self.expired && CSTimeJournalVisible(self.account,self.epoch,self.chat,self.source); }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self check:nil]; }
- (void)closeIfExpired {
    // A home card or the message menu can open the journal without a portal.
    // Pop only contiguous expired journal pages. Never close a chat above them.
    UINavigationController *nav=self.navigationController;
    if (!self.expired || !nav || nav.topViewController!=self) return;
    NSArray *pages=nav.viewControllers;
    NSUInteger i=pages.count;
    while (i && [pages[i-1] isKindOfClass:CSTimeJournalScreen.class] && [(CSTimeJournalScreen *)pages[i-1] expired]) i--;
    if (i) [nav popToViewController:pages[i-1] animated:NO];
    else if (nav.presentingViewController) [nav dismissViewControllerAnimated:NO completion:nil];
}
- (void)check:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{ [self check:note]; }); return; }
    BOOL background=[note.name isEqual:UIApplicationDidEnterBackgroundNotification];
    if (background && CSTimeOption(@"lock")) self.expired=YES;
    BOOL active=!background && UIApplication.sharedApplication.applicationState==UIApplicationStateActive && ![note.name isEqual:UIApplicationWillResignActiveNotification];
    BOOL valid=self.current;
    self.viewIfLoaded.hidden=!valid || !active;
    if (!valid) {
        self.expired=YES;
        [self.view endEditing:YES];
        if (self.presentedViewController) [self dismissViewControllerAnimated:NO completion:nil];
        if (self.navigationController.topViewController==self)
            dispatch_async(dispatch_get_main_queue(),^{ [self closeIfExpired]; });
    } else if (active && (!note || !self.navigationController || self.navigationController.topViewController==self)) {
        // Hidden lists refresh on return. Always enforce account and lock checks above.
        [self activated];
    }
}
- (void)activated {}
@end

#import "CSTimeJournalCards.h"

@interface CSTimeJournalList : CSTimeJournalScreen
@property(nonatomic,copy) NSArray *records, *displayVersion, *blocks, *buckets;
@property(nonatomic,strong) NSMutableDictionary *names;
@property(nonatomic,copy) NSDictionary *counts;
@property(nonatomic) NSInteger tab, page;
@property(nonatomic) CGFloat width;
@property(nonatomic,strong) NSCache *photos;
@property(nonatomic,copy) NSString *quoteID,*quote;
@property(nonatomic,strong) NSDate *quoteChecked;
- (void)selectRecord:(NSDictionary *)record;
- (void)confirmDelete:(NSDictionary *)record;
@end

@implementation CSTimeJournalList
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=CSTimeJournalTitle(self.kind);
    self.tableView.tintColor=CTAccent();
    self.tableView.separatorStyle=UITableViewCellSeparatorStyleNone;
    self.tableView.backgroundColor=CTPaper();
    self.tableView.estimatedRowHeight=200;
    self.tableView.sectionHeaderTopPadding=0;
    self.navigationItem.rightBarButtonItem=self.chat.length ?
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(add)] : nil;
    self.photos=[NSCache new]; self.photos.countLimit=20; self.photos.totalCostLimit=16*1024*1024;
    self.tab=-1;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(check:) name:CSTimeJournalDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(check:) name:NSSystemTimeZoneDidChangeNotification object:nil];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width=CGRectGetWidth(self.tableView.bounds);
    if (width>0 && width!=self.width) {
        self.width=width;
        [self.tableView reloadData];
    }
}
- (void)check:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{[self check:note];}); return; }
    if ([note.name isEqual:UIApplicationDidEnterBackgroundNotification] || [note.name isEqual:@"CSBackupAccountChanged"] ||
        [note.name isEqual:CSCloseFriendPolicyDidChangeNotification] || [note.name isEqual:NSSystemTimeZoneDidChangeNotification]) {
        self.quote=nil; self.quoteID=nil; self.quoteChecked=nil;
        [self.photos removeAllObjects];
        self.displayVersion=nil;
        self.blocks=nil; self.records=nil; self.buckets=nil; self.names=nil;
        [self.tableView reloadData];
    }
    [super check:note];
}
- (void)activated {
    NSString *day=Today();
    NSArray *version=@[@(CSTimeJournalRevision()),@(CSCloseFriendCurrentSnapshot().revision),day];
    if ([self.displayVersion isEqual:version]) {
        if ([self.kind isEqual:@"after"] && self.quoteID && !CSTimeFresh(self.quoteChecked,self.quote ? CSTimeSummaryTTL : CSTimeRetryTTL))
            [self.tableView reloadData];
        return;
    }
    NSString *anchor=self.page<self.records.count ? self.records[self.page][@"entry"][@"id"] : nil;
    self.displayVersion=version;
    self.records=CSTimeJournalRecords(self.account,self.chat,self.kind);
    self.names=[NSMutableDictionary dictionary];
    self.quote=nil; self.quoteID=nil;
    BOOL wish=[self.kind isEqual:@"wish"], capsule=[self.kind isEqual:@"capsule"];
    if (wish || capsule) {
        self.counts=CSTimeJournalSummary([self.records valueForKey:@"entry"],day,0);
        NSArray *groups=@[[NSMutableArray new],[NSMutableArray new],[NSMutableArray new]];
        for (NSDictionary *record in self.records) {
            NSDictionary *row=record[@"entry"];
            NSUInteger group=wish ? [States() indexOfObject:row[@"status"] ?: @"waiting"] :
                (row[@"opened"] ? 1 : CSTimeJournalDue(row,day) ? 2 : 0);
            [groups[group] addObject:record];
        }
        self.buckets=groups;
        if (self.tab<0 || ![groups[self.tab] count]) self.tab=[groups[0] count] ? 0 : [groups[1] count] ? 1 : wish && [groups[2] count] ? 2 : 0;
    } else if (anchor && [self.kind isEqual:@"after"]) {
        NSInteger i=0;
        for (NSDictionary *record in self.records) {
            if ([record[@"entry"][@"id"] isEqual:anchor]) { self.page=i; break; }
            i++;
        }
    }
    self.page=MAX(0,MIN(self.page,(NSInteger)self.records.count-1));
    self.navigationItem.rightBarButtonItem.enabled=self.records!=nil;
    [self reloadBlocks];
}
- (void)add {
    if (self.current) CSTimeJournalEdit(self,self.chat,self.kind,nil,nil);
}
- (NSString *)name:(NSString *)chat {
    if (!self.names[chat]) self.names[chat]=JournalName(self.account,chat);
    return self.names[chat];
}
- (void)reloadBlocks {
    NSMutableArray *blocks=[NSMutableArray new];
    if (!self.records.count) {
        NSString *message=self.records ? [NSString stringWithFormat:@"还没有%@\n%@",self.title,self.chat.length ?
            @"轻点右上角的 ＋，或长按聊天消息加入时光机。" : @"在好友或群聊的时光机里添加。"] : @"当前记录无法读取，原有数据已保留。";
        [blocks addObject:@{@"type":@"empty",@"height":@320,@"title":message}];
    } else if ([self.kind isEqual:@"after"]) {
        NSDictionary *record=self.records[self.page];
        [blocks addObject:@{@"type":@"after",@"height":record[@"entry"][@"photo"] ? @706 : @560,@"record":record}];
    } else if ([self.kind isEqual:@"saved"]) {
        // Batch two staggered rows per reusable cell, keeping the year boundaries intact.
        NSMutableDictionary *years=[NSMutableDictionary dictionary];
        for (NSDictionary *record in self.records) {
            NSString *year=[record[@"entry"][@"date"] substringToIndex:4];
            if (!years[year]) years[year]=[NSMutableArray new];
            [years[year] addObject:record];
        }
        for (NSString *year in [[years.allKeys sortedArrayUsingSelector:@selector(compare:)] reverseObjectEnumerator]) {
            NSArray *rows=years[year];
            [blocks addObject:@{@"type":@"year",@"height":@68,@"year":year,@"count":@(rows.count)}];
            for (NSUInteger i=0;i<rows.count;i+=4) {
                NSArray *part=[rows subarrayWithRange:NSMakeRange(i,MIN(4,rows.count-i))];
                [blocks addObject:@{@"type":@"saved",@"height":part.count>2 ? @436 : @225,@"items":part,@"index":@(i)}];
            }
        }
    } else {
        BOOL wish=[self.kind isEqual:@"wish"];
        NSArray *rows=self.buckets[self.tab], *due=self.buckets[2];
        if (wish) [blocks addObject:@{@"type":@"progress",@"height":@237}];
        else {
            NSDictionary *hero=due.firstObject ?: [self.buckets[0] firstObject];
            if (hero) [blocks addObject:@{@"type":@"envelope",@"record":hero,@"height":@434}];
            for (NSUInteger i=1;i<due.count;i+=2) {
                NSArray *part=[due subarrayWithRange:NSMakeRange(i,MIN(2,due.count-i))];
                [blocks addObject:@{@"type":@"due",@"height":@146,@"items":part,@"index":@(i)}];
            }
            [blocks addObject:@{@"type":@"tabs",@"height":@62}];
        }
        for (NSUInteger i=0;i<rows.count;i+=2) {
            NSArray *part=[rows subarrayWithRange:NSMakeRange(i,MIN(2,rows.count-i))];
            [blocks addObject:@{@"type":self.kind,@"height":wish ? @198 : @146,@"items":part,@"index":@(i)}];
        }
        NSString *hint=wish ? @"点开愿望，更新进度或写下后记。" : @"到期后由你亲自拆信，不会发给对方。";
        if (!rows.count) hint=wish ? @"这个分类里还没有愿望。" : self.tab ? @"还没有拆开的信。" : @"没有等待中的信。";
        [blocks addObject:@{@"type":@"hint",@"height":@68,@"title":hint}];
    }
    self.blocks=blocks;
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return self.blocks.count; }
- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return [self.blocks[path.row][@"height"] doubleValue];
}
- (void)loadPhoto:(NSString *)path into:(UIImageView *)image record:(NSDictionary *)record {
    if (!path.length) return;
    image.image=[self.photos objectForKey:path];
    if (image.image) return;
    __weak UIImageView *target=image;
    __weak typeof(self) weak=self;
    NSArray *version=self.displayVersion;
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{queue=dispatch_queue_create("com.wechat.time.journal.thumbnails",DISPATCH_QUEUE_SERIAL);});
    CSManagedImageLoad(queue,^BOOL{
        return target.superview && version==weak.displayVersion && weak.current &&
            CSTimeJournalVisible(weak.account,weak.epoch,record[@"chat"],record[@"entry"][@"source"]);
    },^UIImage *{
        if (!target) return nil;
        NSData *data=[CSCalendarImageStore imageDataAtPath:path];
        return data ? [[UIImage imageWithData:data] imageByPreparingThumbnailOfSize:CGSizeMake(720,480)] : nil;
    },^(UIImage *loaded){
        if (!loaded) return;
        target.image=loaded;
        [weak.photos setObject:loaded forKey:path cost:CGImageGetBytesPerRow(loaded.CGImage)*CGImageGetHeight(loaded.CGImage)];
    });
}
- (void)attachActions:(UIView *)card record:(NSDictionary *)record label:(NSString *)label {
    __weak typeof(self) weak=self;
    UIButton *hit=JournalAction(card,card.bounds,nil,^{ [weak selectRecord:record]; });
    hit.accessibilityLabel=label;
    hit.accessibilityHint=@"轻点查看，长按可删除";
    UIAction *remove=[UIAction actionWithTitle:@"删除" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(__unused UIAction *a){
        [weak confirmDelete:record];
    }];
    remove.attributes=UIMenuElementAttributesDestructive;
    hit.menu=[UIMenu menuWithTitle:@"" children:@[remove]];
}
- (void)renderGrid:(NSDictionary *)block inView:(UIView *)view {
    NSArray *rows=block[@"items"];
    CGFloat w=floor((view.bounds.size.width-12)/2), height=view.bounds.size.height;
    BOOL saved=[self.kind isEqual:@"saved"], wish=[self.kind isEqual:@"wish"];
    for (NSUInteger i=0;i<rows.count;i++) {
        NSDictionary *record=rows[i], *entry=record[@"entry"];
        NSUInteger index=[block[@"index"] unsignedIntegerValue]+i;
        CGFloat x=(w+12)*(i%2), y=0,h=height-12;
        BOOL photo=saved && [entry[@"photo"] length];
        if (saved && rows.count>2) {
            BOOL tall=[rows[i%2][@"entry"][@"photo"] length] || (!(i%2) && ![rows[2][@"entry"][@"photo"] length]);
            CGFloat split=tall ? 234 : 202;
            y=i>=2 ? split : 0;
            h=(i<2 ? split : height-split)-12;
        }
        UIView *card=JournalPanel(view,CGRectMake(x,y,w,h),CTSurface(),18);
        NSString *name=[self name:record[@"chat"]], *label;
        if (saved || wish) {
            NSString *text=entry[@"text"];
            if (!text.length) {
                NSNumber *type=entry[@"source"][@"messageType"];
                text=@{@1:@"一条文字消息",@3:@"一张图片",@34:@"一条语音",@43:@"一段视频",@47:@"一个表情"}[type] ?: @"我的记录";
            }
            label=[NSString stringWithFormat:@"%@，%@，%@",name,entry[@"date"],text];
            if (wish) JournalWish(card,entry,self.chat ? nil : name,text,index);
            else {
                NSString *meta=self.chat && [entry[@"note"] length] ? @"有后记" : name;
                if (photo) {
                    UIImageView *image=JournalImage(card,CGRectMake(9,9,w-18,h-116),[UIImage systemImageNamed:@"photo"],12);
                    image.tintColor=CTMuted(); image.backgroundColor=JournalMint();
                    [self loadPhoto:entry[@"photo"] into:image record:record];
                    JournalText(card,CGRectMake(14,h-95,w-28,53),text,16,5,CTInk());
                    JournalLabel(card,CGRectMake(14,h-37,w-28,22),[NSString stringWithFormat:@"%@   ·   %@",[JournalDay(entry[@"date"]) substringFromIndex:5],meta],12,CTMuted());
                } else JournalSaved(card,entry,meta,text,index);
            }
        } else {
            JournalSealed(card,entry,self.chat ? nil : name,[block[@"type"] isEqual:@"due"]);
            label=[NSString stringWithFormat:@"%@，%@ %@",name,entry[@"opened"] ? @"已拆信" : @"开启日期",entry[@"opened"] ?: entry[@"unlock"]];
        }
        [self attachActions:card record:record label:label];
    }
}
- (void)showPage:(NSInteger)index {
    if (!self.current || index<0 || index>=self.records.count || index==self.page) return;
    self.page=index;
    [self reloadBlocks];
    [self.tableView setContentOffset:CGPointMake(0,-self.tableView.adjustedContentInset.top) animated:NO];
}
- (void)swiped:(UISwipeGestureRecognizer *)sender {
    [self showPage:self.page+(sender.direction==UISwipeGestureRecognizerDirectionLeft ? 1 : -1)];
}
- (void)renderAfter:(NSDictionary *)record inView:(UIView *)view {
    NSDictionary *entry=record[@"entry"], *source=entry[@"source"];
    NSString *chat=record[@"chat"];
    if (!CSTimeJournalVisible(self.account,self.epoch,chat,source)) return;
    NSString *name=[self name:chat], *start=entry[@"date"], *end=entry[@"noteDate"] ?: Today();
    CGFloat w=view.bounds.size.width, h=view.bounds.size.height;
    __weak typeof(self) weak=self;
    UIView *top=JournalPanel(view,CGRectMake(0,14,w,182),JournalMint(),20);
    UIView *avatar=CTUserAvatar(chat,name,30);
    avatar.translatesAutoresizingMaskIntoConstraints=YES;
    avatar.frame=CGRectMake(18,16,30,30);
    [top addSubview:avatar];
    if (source) {
        start=CSCalendarMemoDateKey([NSDate dateWithTimeIntervalSince1970:[source[@"sent"] doubleValue]]);
        if (![self.quoteID isEqual:entry[@"id"]] || !CSTimeFresh(self.quoteChecked,self.quote ? CSTimeSummaryTTL : CSTimeRetryTTL)) {
            self.quote=CSTimeMachineReadOriginalText(CSTimeJournalSession(self.account,chat),CSTimeJournalOriginal(source));
            self.quoteID=entry[@"id"]; self.quoteChecked=NSDate.date;
        }
    } else { self.quote=nil; self.quoteID=nil; }
    JournalLabel(top,CGRectMake(58,18,w-77,27),[NSString stringWithFormat:@"%@   ·   %@",name,JournalDay(start)],14,CTMuted());
    BOOL missing=source && !self.quote.length;
    NSString *original=source ? self.quote : entry[@"text"];
    JournalText(top,CGRectMake(20,58,w-40,73),missing ? @"本机暂时无法读取原消息" :
                [NSString stringWithFormat:@"“%@”",original],18,6,missing ? CTMuted() : CTInk());
    if (source && !missing) {
        JournalAction(top,CGRectMake(16,126,116,42),@"回到聊天原文  →",^{
            if (weak.current && CSTimeJournalVisible(weak.account,weak.epoch,chat,source))
                CSTimeMachineOpenOriginal(weak,CSTimeJournalSession(weak.account,chat),CSTimeJournalOriginal(source));
        });
    } else JournalLabel(top,CGRectMake(20,133,w-40,30),missing ? @"你的记录和后记仍保留在这里" : @"我的记录",13,CTMuted());
    NSCalendar *calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSInteger days=[calendar components:NSCalendarUnitDay fromDate:CSCalendarMemoDateFromKey(start) toDate:CSCalendarMemoDateFromKey(end) options:0].day;
    NSString *period=days<0 ? @"我的时光" : days ? [NSString stringWithFormat:@"过了 %ld 天",(long)days] : @"同一天";
    JournalCenter(view,CGRectMake(54,197,w-108,39),period,13,CTMuted());
    UIView *paper=JournalPanel(view,CGRectMake(0,237,w,h-350),CTColor(0xFFFCF3,0x302D26),20);
    for (NSUInteger i=0;i<2;i++)
        JournalPanel(view,CGRectMake(i ? w-34 : 28,184,6,65),CTColor(0x92AA9C,0x618375),3);
    BOOL noted=[entry[@"note"] length]>0;
    NSString *note=noted ? entry[@"note"] : source && [entry[@"text"] length] ? entry[@"text"] : @"后来发生了什么？写一段后记吧。";
    JournalLabel(paper,CGRectMake(20,18,w-158,29),noted ? @"我的后记" : @"我的记录",17,JournalBrown()).font=[UIFont boldSystemFontOfSize:17];
    JournalLabel(paper,CGRectMake(w-135,20,114,25),JournalDay(entry[@"noteDate"] ?: entry[@"date"]),14,CTMuted()).textAlignment=NSTextAlignmentRight;
    for (NSUInteger i=0;i<3;i++) JournalPanel(paper,CGRectMake(20,95+i*33,w-40,.6),[CTMuted() colorWithAlphaComponent:.22],0);
    JournalText(paper,CGRectMake(20,67,w-40,94),note,17,12,JournalBrown());
    if (entry[@"photo"]) {
        UIImageView *photo=JournalImage(paper,CGRectMake(20,183,w-40,144),[UIImage systemImageNamed:@"photo"],12);
        photo.tintColor=CTMuted();
        [self loadPhoto:entry[@"photo"] into:photo record:record];
        UIView *tape=JournalPanel(paper,CGRectMake(w/2-36,176,72,16),CTColor(0xEFE3BF,0x756347),0);
        tape.transform=CGAffineTransformMakeRotation(-.065);
        tape.alpha=.85;
    }
    [self attachActions:paper record:record label:note];
    NSUInteger state=[States() indexOfObject:entry[@"status"] ?: @"waiting"];
    NSString *status=[NSString stringWithFormat:@"%@ %@",state==1 ? @"✓" : @"",StateLabels()[state]];
    JournalLabel(view,CGRectMake(6,h-103,w-146,43),status,14,CTAccent());
    JournalAction(view,CGRectMake(w-133,h-102,132,44),@"编辑这条记录  ✎",^{ [weak selectRecord:record]; });
    if (self.records.count<2) return;
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft),@(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *swipe=[[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
        swipe.direction=direction.integerValue;
        [view addGestureRecognizer:swipe];
    }
    if (self.page) JournalAction(view,CGRectMake(0,h-55,50,44),@"‹",^{ [weak showPage:weak.page-1]; }).titleLabel.font=[UIFont systemFontOfSize:25];
    if (self.page+1<self.records.count) JournalAction(view,CGRectMake(w-50,h-55,50,44),@"›",^{ [weak showPage:weak.page+1]; }).titleLabel.font=[UIFont systemFontOfSize:25];
    if (self.records.count<=10) {
        UIPageControl *pages=[[UIPageControl alloc] initWithFrame:CGRectMake(50,h-55,w-100,44)];
        pages.numberOfPages=self.records.count;
        pages.currentPage=self.page;
        pages.currentPageIndicatorTintColor=CTAccent();
        pages.pageIndicatorTintColor=[CTMuted() colorWithAlphaComponent:.25];
        [pages addAction:[UIAction actionWithHandler:^(UIAction *a){ [weak showPage:[(UIPageControl *)a.sender currentPage]]; }] forControlEvents:UIControlEventValueChanged];
        [view addSubview:pages];
    } else {
        NSString *progress=[NSString stringWithFormat:@"%ld / %lu",(long)self.page+1,(unsigned long)self.records.count];
        JournalAction(view,CGRectMake(50,h-55,w-100,44),progress,^{ [weak jumpToPage]; });
    }
}
- (void)jumpToPage {
    if (!self.current || !CSSettingsCanPresentFrom(self)) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"跳转到第几条？" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field){
        field.keyboardType=UIKeyboardTypeNumberPad;
        field.placeholder=[NSString stringWithFormat:@"1 – %lu",(unsigned long)self.records.count];
    }];
    __weak UIAlertController *weak=alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"跳转" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action){
        NSInteger index=weak.textFields.firstObject.text.integerValue;
        if (index>0) [self showPage:index-1];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell=[table dequeueReusableCellWithIdentifier:@"timeJournal"];
    if (!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"timeJournal"];
    for (UIView *v in cell.contentView.subviews) [v removeFromSuperview];
    cell.backgroundColor=UIColor.clearColor;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    if (path.row>=self.blocks.count || !self.current) return cell;
    NSDictionary *block=self.blocks[path.row];
    NSString *type=block[@"type"];
    CGFloat width=MAX(260,MIN(610,table.bounds.size.width-36)), height=[block[@"height"] doubleValue];
    UIView *view=JournalPanel(cell.contentView,CGRectMake((table.bounds.size.width-width)/2,0,width,height),UIColor.clearColor,0);
    __weak typeof(self) weak=self;
    void (^switchTab)(NSUInteger)=^(NSUInteger i){
        if (weak.current && weak.tab!=i) { weak.tab=i; [weak reloadBlocks]; }
    };
    if ([type isEqual:@"progress"]) {
        NSString *title=self.chat ? [NSString stringWithFormat:@"和%@的愿望",[self name:self.chat]] : @"我的全部愿望";
        JournalProgress(view,self.counts,[self.buckets[0] count],[self.buckets[2] count],title);
        JournalTabs(view,180,StateLabels(),self.tab,switchTab);
    } else if ([type isEqual:@"tabs"]) {
        NSArray *tabs=@[[NSString stringWithFormat:@"还在等待 %lu",(unsigned long)[self.buckets[0] count]],
            [NSString stringWithFormat:@"已拆信 %lu",(unsigned long)[self.buckets[1] count]]];
        JournalTabs(view,0,tabs,self.tab,switchTab);
    } else if ([type isEqual:@"envelope"]) {
        NSDictionary *record=block[@"record"];
        JournalEnvelope(view,record[@"entry"],self.counts,self.chat ? nil : [self name:record[@"chat"]],^{[weak selectRecord:record];});
        UIButton *more=JournalAction(view,CGRectMake(width-48,14,44,44),@"•••",^{[weak confirmDelete:record];});
        more.accessibilityLabel=@"删除这封信";
    } else if ([type isEqual:@"after"]) {
        [self renderAfter:block[@"record"] inView:view];
    } else if ([type isEqual:@"year"]) {
        JournalLabel(view,CGRectMake(0,9,103,44),[block[@"year"] stringByAppendingString:@" 年"],24,CTInk()).font=CTSerif(24);
        NSString *name=self.chat ? [NSString stringWithFormat:@"和%@",[self name:self.chat]] : @"全部会话";
        NSString *meta=[NSString stringWithFormat:@"%@   ·   共 %@ 条", name,block[@"count"]];
        JournalLabel(view,CGRectMake(104,17,width-108,32),meta,14,CTMuted()).textAlignment=NSTextAlignmentRight;
    } else if (block[@"items"]) [self renderGrid:block inView:view];
    else {
        UILabel *message=JournalCenter(view,CGRectMake(6,0,width-12,height),block[@"title"],[type isEqual:@"hint"] ? 13 : 15,CTMuted());
        message.numberOfLines=0;
    }
    return cell;
}
- (void)removeRecord:(NSDictionary *)record {
    if (!self.current) return;
    NSString *error=CSTimeJournalSave(self.account,self.epoch,record[@"chat"],record[@"entry"],nil);
    if (error) JournalAlert(self,error);
}
- (void)confirmDelete:(NSDictionary *)record {
    if (!self.current || !CSSettingsCanPresentFrom(self) ||
        !CSTimeJournalVisible(self.account,self.epoch,record[@"chat"],record[@"entry"][@"source"])) return;
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"删除这条记录？" message:@"只删除时光机中的内容，原聊天消息会保留。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a){ [self removeRecord:record]; }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)selectRecord:(NSDictionary *)record {
    if (!self.current || !CSSettingsCanPresentFrom(self)) return;
    NSDictionary *row=record[@"entry"];
    NSString *chat=record[@"chat"];
    if (!CSTimeJournalVisible(self.account,self.epoch,chat,row[@"source"])) return;
    if ([row[@"kind"] isEqual:@"capsule"] && !row[@"opened"]) {
        BOOL due=CSTimeJournalDue(row,Today());
        NSString *message=[NSString stringWithFormat:@"%@ 封存，%@ 开启。\n只有你能在这里查看，不会自动发给对方。",row[@"date"],row[@"unlock"]];
        UIAlertController *sheet=[UIAlertController alertControllerWithTitle:due ? @"一封写给你的信" : @"还没到开启日" message:message preferredStyle:UIAlertControllerStyleAlert];
        __weak UIAlertController *weak=sheet;
        if (due) [sheet addAction:[UIAlertAction actionWithTitle:@"拆开胶囊" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            CSSettingsAfterDismissingSheet(weak,^{
                if (!self.current || !CSSettingsCanPresentFrom(self)) return;
                NSMutableDictionary *opened=row.mutableCopy; opened[@"opened"]=Today();
                NSString *error=CSTimeJournalSave(self.account,self.epoch,chat,row,opened);
                if (error) JournalAlert(self,error);
                else CSTimeJournalEdit(self,chat,@"capsule",opened,row[@"source"]);
            });
        }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:sheet animated:YES completion:nil];
        return;
    }
    CSTimeJournalEdit(self,chat,row[@"kind"],row,row[@"source"]);
}
@end

UIViewController *CSTimeJournalPage(NSString *conversation,NSString *mode) {
    CSTimeJournalList *list=[[CSTimeJournalList alloc] initWithStyle:UITableViewStylePlain];
    list.chat=conversation; list.kind=mode;
    return list;
}

@interface CSTimeJournalEditor : CSTimeJournalScreen <PHPickerViewControllerDelegate>
@property(nonatomic,copy) NSDictionary *entry;
@property(nonatomic,copy) NSString *photo,*imported,*quote;
@property(nonatomic,strong) UITextView *body,*note;
@property(nonatomic,strong) UISegmentedControl *state;
@property(nonatomic,strong) UIDatePicker *date,*noteDate;
@property(nonatomic,strong) UIImageView *picture;
@property(nonatomic,copy) NSArray<NSString *> *rows;
@property(nonatomic) BOOL importing,loadedPhoto;
@property(nonatomic,strong) NSDate *quoteChecked,*photoFailed;
@property(nonatomic) NSUInteger quotePrivacy;
@property(nonatomic) CGFloat letterWidth;
@end

static UITextView *JournalField(NSString *value,NSString *label) {
    UITextView *view=[UITextView new];
    view.text=value;
    view.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    view.adjustsFontForContentSizeCategory=YES;
    view.backgroundColor=UIColor.clearColor;
    view.accessibilityLabel=label;
    return view;
}
static NSDate *JournalYearDate(NSInteger years) {
    NSCalendar *c=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    return [c dateByAddingUnit:NSCalendarUnitYear value:years toDate:NSDate.date options:0];
}
static UIDatePicker *JournalPicker(NSDate *value,BOOL future) {
    UIDatePicker *picker=[UIDatePicker new];
    picker.datePickerMode=UIDatePickerModeDate;
    picker.preferredDatePickerStyle=UIDatePickerStyleCompact;
    picker.locale=[NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    picker.calendar=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    if (future) picker.minimumDate=[picker.calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:NSDate.date options:0];
    else picker.maximumDate=NSDate.date;
    picker.date=value ?: NSDate.date;
    return picker;
}
static void DropDraftImage(NSString *file) {
    if (!file.length) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{ [CSCalendarImageStore removeImageAtPath:file error:NULL]; });
}

@implementation CSTimeJournalEditor
- (void)dealloc { DropDraftImage(_imported); }
- (BOOL)capsule { return [self.kind isEqual:@"capsule"]; }
- (BOOL)opened { return self.capsule && self.entry[@"opened"]!=nil; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title=CSTimeJournalTitle(self.kind);
    self.photo=self.entry[@"photo"];
    self.picture=[UIImageView new]; self.picture.contentMode=UIViewContentModeScaleAspectFit;
    self.picture.clipsToBounds=YES;
    self.body=JournalField(self.entry[@"text"],@"我的记录");
    self.body.editable=!self.opened;
    self.tableView.backgroundColor=CTPaper();
    self.tableView.tintColor=CTAccent();
    if (self.opened) {
        self.tableView.separatorStyle=UITableViewCellSeparatorStyleNone;
        self.tableView.sectionHeaderTopPadding=0;
        self.tableView.rowHeight=UITableViewAutomaticDimension;
        self.tableView.estimatedRowHeight=704;
        self.rows=@[@"letter"];
        return;
    }
    self.note=JournalField(self.entry[@"note"],@"我的后记");
    self.date=JournalPicker(self.capsule ? JournalYearDate(1) : CSCalendarMemoDateFromKey(self.entry[@"date"]),self.capsule);
    self.noteDate=JournalPicker(CSCalendarMemoDateFromKey(self.entry[@"noteDate"]),NO);
    self.state=[[UISegmentedControl alloc] initWithItems:StateLabels()];
    self.state.selectedSegmentIndex=[States() indexOfObject:self.entry[@"status"] ?: @"waiting"];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:self.capsule ? @"封存" : @"保存"
        style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    [self build];
}
- (void)check:(NSNotification *)note {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(),^{[self check:note];}); return; }
    BOOL clear=[note.name isEqual:UIApplicationDidEnterBackgroundNotification] || [note.name isEqual:@"CSBackupAccountChanged"] ||
        [note.name isEqual:CSCloseFriendPolicyDidChangeNotification];
    if (clear && self.source) {
        self.quote=nil;
        self.quoteChecked=nil;
        [self.tableView reloadData];
    }
    [super check:note];
}
- (void)activated {
    if (self.source && self.current) {
        NSUInteger privacy=CSCloseFriendCurrentSnapshot().revision;
        if (privacy!=self.quotePrivacy || !CSTimeFresh(self.quoteChecked,self.quote ? CSTimeSummaryTTL : CSTimeRetryTTL) ||
            ![NSCalendar.currentCalendar isDateInToday:self.quoteChecked]) {
            NSString *previous=self.quote;
            self.quote=CSTimeMachineReadOriginalText(CSTimeJournalSession(self.account,self.chat),CSTimeJournalOriginal(self.source));
            self.quoteChecked=NSDate.date;
            self.quotePrivacy=privacy;
            if (self.rows.count && previous!=self.quote && ![previous isEqual:self.quote])
                [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
        }
    }
    if (self.photo.length && !self.loadedPhoto && !self.picture.image && !CSTimeFresh(self.photoFailed,CSTimeRetryTTL))
        [self loadPhoto];
}
- (void)build {
    NSMutableArray *rows=[NSMutableArray new];
    if (self.source) [rows addObject:@"source"];
    [rows addObject:@"body"];
    [rows addObject:@"date"];
    if (self.capsule) [rows addObject:@"years"];
    else [rows addObjectsFromArray:@[@"state",@"note",@"noteDate"]];
    if (self.photo.length) [rows addObject:@"picture"];
    [rows addObject:@"choose"];
    if (self.photo.length) [rows addObject:@"remove"];
    if (self.entry && !self.capsule) [rows addObject:@"memo"];
    self.rows=rows;
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)table { return self.rows.count; }
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section { return 1; }
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    NSString *key=self.rows[section];
    if ([key isEqual:@"source"]) {
        NSString *day=CSCalendarMemoDateKey([NSDate dateWithTimeIntervalSince1970:[self.source[@"sent"] doubleValue]]);
        return [NSString stringWithFormat:@"%@ · %@ · 查看原文",JournalName(self.account,self.chat),day];
    }
    if ([key isEqual:@"body"]) {
        return self.capsule ? @"写给未来的自己" : (self.source ? @"我的记录（可留空）" : self.title);
    }
    if ([key isEqual:@"note"]) return @"后来发生了什么？（选填）";
    if ([key isEqual:@"state"]) return @"当前状态";
    return nil;
}
- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (self.opened || section!=self.rows.count-1) return nil;
    if (self.capsule) return @"仅自己可见，不向对方发送。封存后到期才能从时光机拆信。时间锁仅限制页面展示，包含私密内容的备份未加密。";
    return @"记录和后记仅自己可见。聊天消息只保存位置，删除原消息后可能无法定位。";
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (self.opened) return [self letterCell:table];
    NSString *key=self.rows[path.section];
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    if ([key isEqual:@"source"]) {
        cell.textLabel.text=self.quote ?: @"本机暂时无法读取原消息";
        cell.textLabel.numberOfLines=5;
        cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
        cell.selectionStyle=UITableViewCellSelectionStyleDefault;
    } else if ([key isEqual:@"date"] || [key isEqual:@"noteDate"]) {
        BOOL note=[key isEqual:@"noteDate"];
        cell.textLabel.text=note ? @"后记日期" : (self.capsule ? @"开启日期" : @"纪念日期");
        cell.accessoryView=note ? self.noteDate : self.date;
    } else if ([key isEqual:@"choose"] || [key isEqual:@"remove"] || [key isEqual:@"memo"]) {
        NSDictionary *labels=@{@"choose":self.importing ? @"正在处理照片…" : (self.photo.length ? @"更换照片" : @"添加照片"),
                               @"remove":@"移除照片",@"memo":@"添加到备忘录"};
        NSDictionary *symbols=@{@"choose":@"photo",@"remove":@"trash",@"memo":@"calendar.badge.plus"};
        CSSettingTableViewCell *action=[table dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
        [action configureWithItem:[CSSettingItem actionItemWithTitle:labels[key] iconName:symbols[key]
            iconColor:[key isEqual:@"remove"] ? UIColor.systemRedColor : UIColor.systemBlueColor]];
        action.userInteractionEnabled=!self.importing;
        return action;
    } else {
        UIView *content=nil; CGFloat height=122;
        if ([key isEqual:@"body"]) content=self.body;
        if ([key isEqual:@"note"]) content=self.note;
        if ([key isEqual:@"state"]) { content=self.state; height=32; }
        if ([key isEqual:@"picture"]) {
            if (self.picture.image) { content=self.picture; height=200; }
            else cell.textLabel.text=self.loadedPhoto ? @"正在读取照片…" : @"暂时无法读取照片";
        }
        if ([key isEqual:@"years"]) {
            UISegmentedControl *years=[[UISegmentedControl alloc] initWithItems:@[@"一年后",@"三年后",@"五年后"]];
            years.momentary=YES;
            [years addTarget:self action:@selector(years:) forControlEvents:UIControlEventValueChanged];
            content=years; height=32;
        }
        if (content) {
            content.translatesAutoresizingMaskIntoConstraints=NO;
            [cell.contentView addSubview:content];
            UILayoutGuide *g=cell.contentView.layoutMarginsGuide;
            [NSLayoutConstraint activateConstraints:@[[content.leadingAnchor constraintEqualToAnchor:g.leadingAnchor],
                [content.trailingAnchor constraintEqualToAnchor:g.trailingAnchor],[content.topAnchor constraintEqualToAnchor:g.topAnchor],
                [content.bottomAnchor constraintEqualToAnchor:g.bottomAnchor],[content.heightAnchor constraintEqualToConstant:height]]];
        } else if (!cell.textLabel.text.length) cell.textLabel.text=@"暂无内容";
    }
    return cell;
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width=CGRectGetWidth(self.tableView.bounds);
    if (self.opened && width>0 && self.letterWidth!=width) {
        self.letterWidth=width;
        [self.tableView reloadData];
    }
}
- (UITableViewCell *)letterCell:(UITableView *)table {
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor=UIColor.clearColor;
    cell.selectionStyle=UITableViewCellSelectionStyleNone;
    if (!self.current) return cell;
    CGFloat w=MAX(250,MIN(560,table.bounds.size.width-46));
    UIView *sheet=JournalPanel(cell.contentView,CGRectMake((table.bounds.size.width-w)/2,24,w,520),CTColor(0xFFEFD8,0x392C24),18);
    sheet.clipsToBounds=YES;
    JournalLabel(sheet,CGRectMake(23,26,w-117,22),[JournalDay(self.entry[@"date"]) stringByAppendingString:@"    封存"],14,CTMuted());
    JournalLabel(sheet,CGRectMake(23,54,w-117,22),[JournalDay(self.entry[@"opened"]) stringByAppendingString:@"    拆信"],14,CTMuted());
    UIImageView *stamp=JournalImage(sheet,CGRectMake(w-83,20,60,62),CTArt(@"stamp0"),0);
    stamp.contentMode=UIViewContentModeScaleAspectFit;
    stamp.transform=CGAffineTransformMakeRotation(.10);
    JournalPanel(sheet,CGRectMake(23,100,w-46,1),[JournalBrown() colorWithAlphaComponent:.20],0);
    CGFloat y=127;
    __weak typeof(self) weak=self;
    if (self.source) {
        UILabel *quote=JournalText(sheet,CGRectMake(23,y,w-46,96),self.quote ?: @"本机暂时无法读取原消息",16,6,CTMuted());
        y=CGRectGetMaxY(quote.frame)+6;
        if (self.quote.length) {
            JournalAction(sheet,CGRectMake(17,y,130,40),@"回到聊天原文  →",^{
                if (weak.current) CSTimeMachineOpenOriginal(weak,CSTimeJournalSession(weak.account,weak.chat),CSTimeJournalOriginal(weak.source));
            });
            y+=42;
        }
        y+=15;
    }
    if ([self.entry[@"text"] length]) {
        // Keep extremely long letters selectable and readable without creating a giant backing layer.
        NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];
        paragraph.lineSpacing=10;
        self.body.attributedText=[[NSAttributedString alloc] initWithString:self.entry[@"text"] attributes:@{
            NSFontAttributeName:CTSerif(17),NSForegroundColorAttributeName:JournalBrown(),NSParagraphStyleAttributeName:paragraph}];
        self.body.textContainer.lineFragmentPadding=0;
        self.body.textContainerInset=UIEdgeInsetsZero;
        CGFloat full=ceil([self.body sizeThatFits:CGSizeMake(w-46,CGFLOAT_MAX)].height)+3;
        self.body.frame=CGRectMake(23,y,w-46,MIN(720,full));
        self.body.scrollEnabled=full>720;
        [sheet addSubview:self.body];
        y=CGRectGetMaxY(self.body.frame)+24;
    }
    if (self.photo.length) {
        if (self.picture.image) {
            self.picture.frame=CGRectMake(22,y,w-44,212);
            self.picture.layer.cornerRadius=12;
            [sheet addSubview:self.picture];
            y+=226;
        } else {
            JournalCenter(sheet,CGRectMake(22,y,w-44,28),self.photoFailed ? @"暂时无法读取照片" : @"正在读取照片…",14,CTMuted());
            y+=42;
        }
    }
    y=MAX(300,y);
    CGFloat artHeight=w*.59;
    sheet.frame=CGRectMake((table.bounds.size.width-w)/2,24,w,y+artHeight);
    JournalImage(sheet,CGRectMake(0,y,w,artHeight),CTArt(@"coast"),0);
    CGFloat ctaTop=CGRectGetMaxY(sheet.frame)+36;
    JournalCTA(cell.contentView,CGRectMake((table.bounds.size.width-224)/2,ctaTop,224,46),@"再写一封给未来的信",@"pencil.line",
               CTColor(0x12775F,0x217660),^{ if (weak.current) CSTimeJournalEdit(weak,weak.chat,@"capsule",nil,nil); });
    JournalCenter(cell.contentView,CGRectMake(20,ctaTop+66,table.bounds.size.width-40,24),@"已拆开的信仅供阅读。",13,CTMuted());
    NSLayoutConstraint *height=[cell.contentView.heightAnchor constraintEqualToConstant:ctaTop+119];
    height.priority=999;
    height.active=YES;
    return cell;
}
- (void)years:(UISegmentedControl *)sender {
    NSInteger index=sender.selectedSegmentIndex;
    if (index>=0 && index<3) self.date.date=JournalYearDate([@[@1,@3,@5][index] integerValue]);
}
- (void)loadPhoto {
    NSString *file=self.photo;
    if (!file.length) return;
    self.loadedPhoto=YES;
    __weak typeof(self) weak=self;
    CSManagedImageLoad(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^BOOL{
        return weak.current && [weak.photo isEqual:file];
    },^UIImage *{
        NSData *bytes=[CSCalendarImageStore imageDataAtPath:file];
        return bytes ? [[UIImage imageWithData:bytes] imageByPreparingForDisplay] : nil;
    },^(UIImage *image){
        weak.loadedPhoto=NO;
        weak.photoFailed=image ? nil : NSDate.date;
        weak.picture.image=image;
        NSUInteger i=[weak.rows indexOfObject:weak.opened ? @"letter" : @"picture"];
        if (i!=NSNotFound) [weak.tableView reloadSections:[NSIndexSet indexSetWithIndex:i] withRowAnimation:UITableViewRowAnimationNone];
    });
}
- (void)changeImage:(NSString *)image {
    DropDraftImage(self.imported);
    self.photo=image; self.imported=image;
    self.picture.image=nil; self.loadedPhoto=NO; self.photoFailed=nil;
    [self loadPhoto]; [self build];
}
- (void)choose {
    PHPickerConfiguration *config=[PHPickerConfiguration new];
    config.selectionLimit=1; config.filter=PHPickerFilter.imagesFilter;
    PHPickerViewController *picker=[[PHPickerViewController alloc] initWithConfiguration:config];
    picker.delegate=self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    NSItemProvider *provider=results.firstObject.itemProvider;
    if (!provider || !self.current || self.opened || self.importing) return;
    self.importing=YES;
    self.navigationItem.rightBarButtonItem.enabled=NO;
    [self build];
    __weak typeof(self) weak=self;
    [provider loadFileRepresentationForTypeIdentifier:UTTypeImage.identifier completionHandler:^(NSURL *url,NSError *failure){
        NSError *error=failure;
        NSString *file=url && !error ? [CSCalendarImageStore storeImageAtURL:url error:&error].lastPathComponent : nil;
        dispatch_async(dispatch_get_main_queue(),^{
            typeof(self) editor=weak;
            if (!editor.current || editor.navigationController.topViewController!=editor) { DropDraftImage(file); return; }
            editor.importing=NO;
            editor.navigationItem.rightBarButtonItem.enabled=YES;
            if (file) [editor changeImage:file];
            else { [editor build]; JournalAlert(editor,error.localizedDescription ?: @"无法保存这张照片。"); }
        });
    }];
}
- (void)memo {
    NSString *text=Trim(self.body.text);
    if (!text.length) text=self.quote;
    if (!text.length) { JournalAlert(self,@"请先写一段记录。"); return; }
    NSDate *sent=self.source ? [NSDate dateWithTimeIntervalSince1970:[self.source[@"sent"] doubleValue]] : NSDate.date;
    NSArray *suggestions=CSCalendarMemoSuggestions(text,sent);
    NSMutableDictionary *draft=[@{@"content":text,@"date":Today()} mutableCopy];
    if (suggestions.count) [draft addEntriesFromDictionary:suggestions.firstObject];
    if (self.source) {
        NSNumber *server=self.source[@"serverID"];
        draft[@"sourceID"]=server.unsignedLongLongValue ? [NSString stringWithFormat:@"s:%@",server] :
            [NSString stringWithFormat:@"l:%@:%@",self.source[@"localID"],self.source[@"sent"]];
        draft[@"sourceName"]=JournalName(self.account,self.chat);
        draft[@"sourceSession"]=self.chat;
        draft[@"sourceTimestamp"]=self.source[@"sent"];
    }
    CSCalendarPresentMessageMemo(self,draft,suggestions);
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (!self.current || self.importing) return;
    [self.view endEditing:YES];
    NSString *key=self.rows[path.section];
    if ([key isEqual:@"source"]) CSTimeMachineOpenOriginal(self,CSTimeJournalSession(self.account,self.chat),CSTimeJournalOriginal(self.source));
    if ([key isEqual:@"choose"]) [self choose];
    if ([key isEqual:@"remove"]) [self changeImage:nil];
    if ([key isEqual:@"memo"]) [self memo];
}
- (void)save {
    if (self.importing || self.opened || !self.current) return;
    [self.view endEditing:YES];
    NSString *text=Trim(self.body.text);
    if (!text.length && !self.source) { JournalAlert(self,@"请先写下想保存的内容。"); return; }
    NSMutableDictionary *entry=[@{@"id":self.entry[@"id"] ?: NSUUID.UUID.UUIDString,@"kind":self.kind,@"text":text,
        @"date":self.capsule ? Today() : CSCalendarMemoDateKey(self.date.date)} mutableCopy];
    entry[@"source"]=self.source; entry[@"photo"]=self.photo;
    if (self.capsule) entry[@"unlock"]=CSCalendarMemoDateKey(self.date.date);
    else {
        entry[@"status"]=States()[self.state.selectedSegmentIndex];
        NSString *note=Trim(self.note.text);
        if (note.length) { entry[@"note"]=note; entry[@"noteDate"]=CSCalendarMemoDateKey(self.noteDate.date); }
    }
    NSString *error=CSTimeJournalSave(self.account,self.epoch,self.chat,self.entry,entry);
    if (error) { JournalAlert(self,error); return; }
    self.imported=nil;
    [self.navigationController popViewControllerAnimated:YES];
}
@end

void CSTimeJournalEdit(UIViewController *host,NSString *chat,NSString *kind,NSDictionary *entry,NSDictionary *source) {
    if (!CSSettingsCanPresentFrom(host) || !CSTimeJournalTitle(kind) || !chat.length ||
        !CSTimeJournalVisible(CSGroupCurrentAccountID(),CSBackupAccountEpoch(),chat,source) ||
        ([kind isEqual:@"capsule"] && entry && !entry[@"opened"])) return;
    CSTimeJournalEditor *editor=[[CSTimeJournalEditor alloc] initWithStyle:entry[@"opened"] ? UITableViewStylePlain : UITableViewStyleInsetGrouped];
    editor.chat=chat; editor.kind=kind; editor.entry=entry; editor.source=source;
    [host.navigationController pushViewController:editor animated:YES];
}
