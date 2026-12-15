// Offscreen Catalyst. Only the image bytes and unrelated services are doubles.
#import "CSCalendarImageView.m"
#import "CSTimeMachineView.m"
#import <stdatomic.h>

static _Atomic int reads, failures;
static int textReads, heatReads;
static NSData *png;
@implementation CSCalendarImageStore
+ (NSData *)imageDataAtPath:(NSString *)path {
    assert(!NSThread.isMainThread);
    return ++reads <= failures ? nil : png;
}
@end

// These services stay unused in image-only mode.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation CSQuickPanelBackgroundImageStore @end
@implementation CSCalendarMemoStore @end
@implementation CSSettingsTableViewController @end
@implementation CSWeatherAccess @end
@implementation CSWeatherCardView @end
@implementation CSWeatherHomeView @end
@implementation CSListCornerConfiguration
+ (instancetype)sharedConfiguration { return nil; }
@end
@implementation CSTimeMachineSession
- (instancetype)initWithConfig:(NSDictionary *)config {
    if ((self = [super init])) _config = config;
    return self;
}
- (BOOL)current { return !self.cancelled; }
- (void)readPreview:(void (^)(NSString *body))completion { ++textReads; completion(@"示例原文"); }
@end
#pragma clang diagnostic pop

BOOL CSBackupIsReady(void) { return YES; }
BOOL CSBackupAccountIsSuspended(void) { return NO; }
NSUInteger CSBackupAccountEpoch(void) { return 1; }
CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void) { return nil; }
NSNotificationName const CSCalendarMemosDidChangeNotification = @"memos";
NSNotificationName const CSWeatherAccessChanged = @"events";
NSNotificationName const CSCloseFriendPolicyDidChangeNotification = @"privacy";
NSDate *CSCalendarMemoDateFromKey(NSString *key) { return nil; }
NSString *CSCalendarMemoDateKey(NSDate *date) { return @""; }
void CSTimeMachineOpenOriginal(UIViewController *vc, CSTimeMachineSession *session, NSDictionary *item) { abort(); }
NSNotificationName const CSTimeJournalDidChangeNotification = @"timeChanged";
BOOL CSTimeMachineActive(void) { return YES; }
void CSTimeOpenFeature(UIViewController *host, NSDictionary *config, NSString *mode) { abort(); }
void CSTimeShowPortal(UIViewController *host, NSString *conversation) { abort(); }
void CSTimeShowProfilePortal(UIViewController *host, NSString *conversation, NSUserDefaults *preferences) { abort(); }
void CSTimeAuthenticate(UIViewController *host, void (^allowed)(void)) { abort(); }
void CSTimeJournalAddMemory(UIViewController *host, NSDictionary *config, NSDictionary *item) { abort(); }
NSDictionary *CSTimeEntry(NSUserDefaults *defaults, NSString *account, NSString *chat) { return @{}; }
NSArray *CSTimeMilestones(NSDate *start,NSDate *today,NSDictionary *entry) { return @[]; }
NSDictionary *CSTimeJournalCounts(NSString *conversation) { return @{@"due":@1, @"capsule":@2, @"pending":@1}; }
void CSTimeHistoryHeat28(CSTimeMachineSession *session,void (^completion)(NSArray<NSNumber *> *counts)) {
    heatReads++;
    completion(@[@1,@1,@0,@0,@1,@2,@0,@0,@1,@0,@0,@0,@0,@0,@1,@0,@0,@0,@0,@0,@0,@0,@0,@0,@0,@0,@0,@0]);
}

@interface ImagePreferences : NSUserDefaults
@property (nonatomic, copy) NSString *path;
@end
@implementation ImagePreferences
- (BOOL)boolForKey:(NSString *)key { return [key isEqual:CSCalendarImageEnabledKey]; }
- (NSString *)stringForKey:(NSString *)key { return [key isEqual:CSCalendarImagePathKey] ? self.path : nil; }
- (NSDictionary *)dictionaryForKey:(NSString *)key { return nil; }
@end

static void Wait(BOOL (^ready)(void)) {
    NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:4];
    while (!ready() && limit.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    assert(ready());
}
static void Activate(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
}
static CSTimeMachineView *Machine(NSString *path) {
    CSTimeMachineView *view = [[CSTimeMachineView alloc] initWithPreferences:[ImagePreferences new] preview:YES];
    view.session = [[CSTimeMachineSession alloc] initWithConfig:@{@"account":@"test", @"conversation":@"friend"}];
    [view loadPhoto:path];
    return view;
}

int main(void) { @autoreleasepool {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(12, 4)];
    png = [renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx) {
        [UIColor.redColor setFill];
        [ctx fillRect:CGRectMake(0, 0, 12, 4)];
    }];
    CSCalendarImageView *card = [CSCalendarImageView new];
    ImagePreferences *preferences = [ImagePreferences new];
    card.preferences = preferences;
    __block int resizes = 0;
    card.onHeightChanged = ^{ ++resizes; };
    __block int notices = 0;
    card.onImageRead = ^(NSString *path, BOOL ok){
        assert([path isEqual:@"missing"] && ok == (notices == 1));
        notices++;
    };
    preferences.path = @"missing";
    failures = 3;
    [card reloadPreferences];
    assert([card heightForWidth:360] == 86);
    Wait(^BOOL{ return card.bannerFailed; });
    for (int i = 0; i < 50; ++i) [card reloadPreferences];
    assert(reads == 3 && resizes == 1 && [card heightForWidth:360] == 0);
    Activate();
    Activate();
    assert([card heightForWidth:360] == 0);
    Wait(^BOOL{ return card.banner.image != nil; });
    assert(reads == 4 && resizes == 2 && [card heightForWidth:360] == 86);
    Activate();
    assert(notices == 2 && reads == 4 && !card.bannerFailed);

    failures = 5;
    preferences.path = @"stale";
    [card reloadPreferences];
    Wait(^BOOL{ return reads == 5; });
    preferences.path = @"missing";
    [card reloadPreferences];
    assert(card.banner.image && !card.awaitingBanner);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
    assert(reads == 5 && resizes == 2);

    failures = 6;
    CSTimeMachineView *first = Machine(@"album"), *other = Machine(@"album");
    Wait(^BOOL{ return first.photo.image && other.photo.image; });
    assert(reads == 7 && photoReaders.count == 0 && Machine(@"album").photo.image);
    failures = 8;
    CSTimeMachineView *cancelled = Machine(@"private");
    Wait(^BOOL{ return reads == 8; });
    cancelled.session.cancelled = YES;
    Wait(^BOOL{ return photoReaders.count == 0; });
    assert(!cancelled.photo.image && reads == 8);
    failures = 11;
    CSTimeMachineView *broken = Machine(@"broken");
    broken.onImageRead = ^(NSString *path, BOOL ok){
        assert(!ok && [path isEqual:@"broken"]);
        notices++;
    };
    Wait(^BOOL{ return notices == 3; });
    assert(!broken.photo.image && reads == 11 && !photoReaders.count);
    puts("PASS banner retries, collapsed foreground recovery, cached group switch and shared time-machine photo privacy");
    NSDictionary *rotate = @{@"rotate":@YES, @"previewText":@YES};
    NSDictionary *enabled = @{@"enabled":@YES};
    NSDictionary *today = @{@"delta":@0};
    NSDictionary *counts = CSTimeJournalCounts(@"friend");
    assert([CSTimePreferredCard(rotate,@{},today,counts,@"test") isEqual:@"classic"]);
    assert([CSTimePreferredCard(rotate,enabled,today,counts,@"test") isEqual:@"milestone"]);
    assert([CSTimePreferredCard(rotate,enabled,nil,counts,@"test") isEqual:@"capsule"]);
    assert([CSTimePreferredCard(rotate,enabled,nil,@{@"pending":@1},@"test") isEqual:@"after"]);
    assert([CSTimePreferredCard(rotate,enabled,nil,nil,@"test") isEqual:@"memory"]);
    assert([CSTimePreferredCard(rotate,enabled,nil,nil,nil) isEqual:@"blind"]);
    NSDictionary *reordered = @{@"enabled":@YES, @"priority":@[@"after",@"capsule",@"memory",@"milestone",@"blind"]};
    assert([CSTimePreferredCard(rotate,reordered,today,counts,@"test") isEqual:@"after"]);
    CSTimeMachineView *home = [[CSTimeMachineView alloc] initWithPreferences:[ImagePreferences new] preview:NO];
    home.session = [[CSTimeMachineSession alloc] initWithConfig:@{@"account":@"test",@"conversation":@"friend",@"caption":@"一起走过"}];
    home.chatName = @"朋友";
    home.options = enabled;
    home.summaryReady = YES;
    [home render:@{@"month":@7}];
    CGFloat height = [home heightForWidth:320];
    UISwipeGestureRecognizer *swipe = [UISwipeGestureRecognizer new];
    swipe.direction = UISwipeGestureRecognizerDirectionLeft;
    for (NSUInteger idx = 0; idx < 16; idx++) {
        assert([home.style isEqual:CSTimeStyles()[idx%8]]);
        assert([home heightForWidth:320] == height);
        if ([home.style isEqual:@"heat"]) {
            NSUInteger before=heatReads;
            NSArray *previous=home.heatValues;
            for (NSString *key in CSTimeHeatKeys()) {
                [NSNotificationCenter.defaultCenter postNotificationName:CSTimeHeatColorChanged object:nil
                    userInfo:@{@"account":@"test",@"conversation":@"friend",@"heatColor":key}];
                assert([home.memories.tintColor isEqual:CSTimeHeatColor(key)]);
                assert(heatReads==before && home.heatValues==previous);
            }
            [NSNotificationCenter.defaultCenter postNotificationName:CSTimeHeatColorChanged object:nil
                userInfo:@{@"account":@"other",@"conversation":@"friend",@"heatColor":@"red"}];
            [NSNotificationCenter.defaultCenter postNotificationName:CSTimeHeatColorChanged object:nil
                userInfo:@{@"account":@"test",@"conversation":@"other",@"heatColor":@"red"}];
            assert([home.memories.tintColor isEqual:CSTimeHeatColor(CSTimeHeatKeys().lastObject)]);
            assert(!home.heat.hidden && [home.heatLabel.text containsString:@"聊了 6 天"]);
            assert([home.name.text isEqual:@"朋友"] && [home.caption.text isEqual:@"一起走过"]);
            for (NSNumber *width in @[@280,@320,@390,@430]) for (NSNumber *compact in @[@YES,@NO]) {
                home.metrics.hidden = compact.boolValue;
                home.frame = CGRectMake(0,0,width.doubleValue,[home heightForWidth:width.doubleValue]);
                [home layoutIfNeeded];
                assert(CGRectGetMinY(home.heat.frame)>=CGRectGetMaxY(home.photo.frame));
                assert(CGRectContainsRect(home.memories.frame,home.heat.frame));
                assert(!CGRectIntersectsRect(home.heatLabel.frame,home.heat.frame));
                assert(!home.heat.userInteractionEnabled && !home.heatLabel.userInteractionEnabled);
            }
        } else if (home.heat) assert(home.heat.hidden && home.heatLabel.hidden);
        [home changeStyle:swipe];
    }
    swipe.direction = UISwipeGestureRecognizerDirectionRight;
    [home changeStyle:swipe];
    assert([home.style isEqual:@"wish"] && textReads == 0 && heatReads == 1);
    home.manualStyle = @"memory";
    home.session = [[CSTimeMachineSession alloc] initWithConfig:@{@"account":@"test",@"conversation":@"friend",@"previewText":@YES}];
    home.previewBody = @"secret";
    for (NSString *key in @[@"hideText",@"lock"]) {
        home.options = @{@"enabled":@YES, key:@YES};
        [home render:home.summary];
        assert(![home.days.text containsString:@"secret"] && textReads == 0);
    }
    // An offscreen locked card has no authentication presenter. Swiping must fail closed.
    [home changeStyle:swipe];
    assert([home.style isEqual:@"memory"] && textReads == 0);
    home.options = enabled;
    [home render:home.summary];
    assert(textReads == 1 && [home.days.text isEqual:@"示例原文"]);
    [home clear];
    assert(!home.previewBody && !home.days.text && home.heat.hidden);
    // The settings editor and the on-screen card hold different profile snapshots.
    NSString *suite=[@"test.time.style." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *isolated=[[NSUserDefaults alloc] initWithSuiteName:suite];
    NSDictionary *binding=@{CSTimeMachineEnabledKey:@YES,CSTimeMachineConfigKey:
        @{@"account":@"test",@"conversation":@"friend",@"style":@"heat"}};
    [isolated setObject:@{@"group_a":binding,@"group_b":binding} forKey:CSCalendarProfileKey(@"test")];
    CSCalendarProfile *display=[[CSCalendarProfile alloc] initWithDefaults:isolated account:@"test" tab:@"group_a"];
    CSCalendarProfile *editor=[[CSCalendarProfile alloc] initWithDefaults:isolated account:@"test" tab:@"group_a"];
    CSCalendarProfile *second=[[CSCalendarProfile alloc] initWithDefaults:isolated account:@"test" tab:@"group_b"];
    [home reloadWithPreferences:display];
    home.manualStyle=@"quotes";
    CSTimePostStyleSelection(second);
    assert([home.manualStyle isEqual:@"quotes"]);
    assert([editor saveTimeMachineStyle:@"heat" conversation:@"friend"]);
    CSTimePostStyleSelection(editor);
    assert(!home.manualStyle);
    assert([editor saveTimeMachineStyle:@"wish" conversation:@"friend"]);
    assert([[display dictionaryForKey:CSTimeMachineConfigKey][@"style"] isEqual:@"heat"]);
    CSTimePostStyleSelection(editor);
    assert([[display dictionaryForKey:CSTimeMachineConfigKey][@"style"] isEqual:@"wish"]);
    assert([[second dictionaryForKey:CSTimeMachineConfigKey][@"style"] isEqual:@"heat"]);
    home.manualStyle=@"capsule";
    [home reloadWithPreferences:second];
    assert(!home.manualStyle);
    [isolated removePersistentDomainForName:suite];
    puts("PASS independent profile snapshots, same-value reselection and swipe reset on group change");
    CSTimeMemories *memories = [[CSTimeMemories alloc] initWithStyle:UITableViewStyleInsetGrouped];
    memories.session = [[CSTimeMachineSession alloc] initWithConfig:@{@"account":@"test",@"conversation":@"friend"}];
    [memories loadViewIfNeeded];
    memories.sections = @[@[@{@"body":@"secret"}]];
    [memories invalidated:[NSNotification notificationWithName:UIApplicationWillResignActiveNotification object:nil]];
    assert(memories.sections.count==1 && memories.view.hidden);
    [memories invalidated:[NSNotification notificationWithName:UIApplicationDidBecomeActiveNotification object:nil]];
    assert(memories.sections.count==1 && !memories.view.hidden);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    assert(!memories.session && !memories.sections && memories.view.hidden);
    puts("PASS 8 home styles, bidirectional swipe, priority order, heat reuse and locked preview policy");
    return 0;
} }
