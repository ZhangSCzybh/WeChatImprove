// No real chats, accounts, photos, services, files or network.
#import "CSTimeHistory.m"
#import "CSTimeRefreshPolicy.h"
#import <objc/runtime.h>
static NSUInteger epoch=1, pages, bodyPages;
static BOOL simulateFailure;
static CSCloseFriendSnapshot *privacy;
NSNotificationName const CSTimeJournalDidChangeNotification=@"testJournal";
NSNotificationName const CSCloseFriendPolicyDidChangeNotification=@"testPrivacy";
BOOL CSBackupIsReady(void){return YES;}
BOOL CSBackupAccountIsSuspended(void){return NO;}
NSUInteger CSBackupAccountEpoch(void){return epoch;}
NSString *CSGroupCurrentAccountID(void){return @"self";}
CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void){return privacy;}
BOOL CSTimeMachineActive(void){return YES;}
static NSDictionary *openedQuote,*savedQuote;
void CSTimeMachineOpenOriginal(UIViewController *source,CSTimeMachineSession *session,NSDictionary *item){ openedQuote=item; }
static NSArray *savedSamples;
NSArray *CSTimeJournalSavedSources(NSString *chat,NSDate *start,NSDate *end){return savedSamples ?: @[];}
NSString *CSTimeMachineReadOriginalText(CSTimeMachineSession *session,NSDictionary *item){return @"珍藏的原文";}
void CSTimeJournalAddMemory(UIViewController *host, NSDictionary *config,NSDictionary *item){ savedQuote=item; }
NSDictionary *CSTimeJournalYear(NSString *conversation,NSInteger year){return @{@"notes":@[@"demo note"]};}
UIViewController *CSTimeJournalPage(NSString *conversation,NSString *mode){return nil;}
BOOL CSBackupPerformAtAccountEpoch(NSUInteger e,void (^work)(void)){ if(e!=epoch)return NO;work();return YES; }
@implementation CSSettingsTableViewController @end
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation CSQuickPanelBackgroundImageStore @end
@implementation CSCalendarImageStore @end
#pragma clang diagnostic pop

static CSMessageStatisticsRecord *Row(NSString *sender,NSDate *date,NSUInteger i,NSUInteger server,NSUInteger kind) {
    return [[CSMessageStatisticsRecord alloc] initWithSenderID:sender timestamp:(int64_t)date.timeIntervalSince1970 localID:i serverID:server category:kind];
}
@implementation CSMessageStatisticsNativeReader {
    int64_t _start,_end;
    NSUInteger _page;
}
- (instancetype)initWithConversationID:(NSString *)chat accountID:(NSString *)owner epoch:(NSUInteger)e startTimestamp:(int64_t)start endTimestamp:(int64_t)end {
    if ((self=[super init])) {
        assert(e==epoch && [owner isEqual:@"self"] && chat.length);
        _start=start;_end=end;
    }
    return self;
}
- (BOOL)isFinished{return _page>=2;}
- (BOOL)isCurrent{return YES;}
- (NSString *)displayNameForUserID:(NSString *)user prefersRemark:(BOOL)remark{return [@"User-" stringByAppendingString:user];}
- (NSString *)conversationDisplayNamePreferringRemark:(BOOL)remark{return @"Synthetic room";}
- (NSUInteger)unresolvedRecordCount{return 0;}
- (NSDictionary *)currentRosterWithError:(NSError **)error{return @{};}
- (NSArray *)readNextPageWithError:(NSError **)error{return [self readNextPageWithTextBodies:NULL error:error];}
- (NSArray *)readNextPageWithTextBodies:(NSDictionary<NSNumber *, NSString *> **)text error:(NSError **)error {
    assert(NSThread.isMainThread);
    pages++; if(text)bodyPages++;
    if (simulateFailure) return nil;
    if (++_page==1) return @[];
    if(text)*text=@{@1:@"unavailable",@2:@"说晚安",@3:@"说晚安",@4:@"duplicate"};
    NSDate *now=[NSDate dateWithTimeIntervalSince1970:_end-1];
    return @[Row(@"hidden",now,1,1,0),Row(@"buddy",now,2,2,0),Row(@"self",now,3,3,0),Row(@"buddy",now,4,3,0)];
}
@end
static void Wait(BOOL (^ready)(void)){
    NSDate *limit=[NSDate dateWithTimeIntervalSinceNow:4];
    while (!ready() && limit.timeIntervalSinceNow>0) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.015]];
    assert(ready());
}

static void CheckQuoteColors(CSHistoryPage *page) {
    NSDictionary *row=page.sections.lastObject.lastObject;
    NSArray<UIView *> *cards=row[@"cards"],*edges=row[@"edges"];
    NSUInteger i=page.quotePosition,n=cards.count;
    assert(n==page.quoteBatch.count && i<n);
    if (n==1) { assert(!edges.count);return; }
    assert(edges.count==2);
    for (NSNumber *style in @[@(UIUserInterfaceStyleLight),@(UIUserInterfaceStyleDark)]) {
        UITraitCollection *traits=[UITraitCollection traitCollectionWithUserInterfaceStyle:style.integerValue];
        UIColor *left=[edges.firstObject.backgroundColor resolvedColorWithTraitCollection:traits];
        UIColor *right=[edges.lastObject.backgroundColor resolvedColorWithTraitCollection:traits];
        UIColor *current=[cards[i].backgroundColor resolvedColorWithTraitCollection:traits];
        assert([left isEqual:[cards[(i+n-1)%n].backgroundColor resolvedColorWithTraitCollection:traits]]);
        assert([right isEqual:[cards[(i+1)%n].backgroundColor resolvedColorWithTraitCollection:traits]]);
        assert(![left isEqual:current] && ![right isEqual:current]);
        assert([left isEqual:right]==(n==2));
    }
}

// Hold a turn open so a second tap/swipe really lands during the first one.
// A final-state assertion alone missed the two sheets overlapping in beta15.
static void CheckQuoteFlight(CSHistoryPage *page) {
    NSDictionary *row=page.sections.lastObject.lastObject;
    UIStackView *stack=row[@"view"];
    UIView *stage=stack.arrangedSubviews[1];
    NSArray<UIView *> *cards=row[@"cards"];
    UIStackView *pager=(id)stack.arrangedSubviews[2],*actions=(id)stack.arrangedSubviews.lastObject;
    UIButton *next=(id)pager.arrangedSubviews.lastObject,*save=(id)actions.arrangedSubviews.lastObject;
    stack.frame=CGRectMake(0,0,355,700);
    [stack layoutIfNeeded];
    __block dispatch_block_t done=nil;
    __block NSUInteger starts=0;
    Method slide=class_getInstanceMethod(CSHistoryPage.class,@selector(slideQuoteStrip:by:completion:));
    IMP sample=imp_implementationWithBlock(^(CSHistoryPage *owner,UIView *strip,CGFloat travel,dispatch_block_t finish){
        assert(!done && owner==page && strip.superview==stage);
        starts++;done=[finish copy];
        NSInteger i=owner.quotePosition,n=cards.count;
        UIView *a=cards[i],*b=cards[(i+(travel>0?1:-1)+n)%n];
        assert(a.superview==strip && b.superview==strip && a.alpha==1 && b.alpha==1);
        assert(CGRectGetWidth(a.bounds)>200 && !a.userInteractionEnabled && !b.userInteractionEnabled);
        for (unsigned frame=0;frame<=16;frame++) {
            strip.transform=CGAffineTransformMakeTranslation(-travel*frame/16.,0);
            CGRect out=[a convertRect:a.bounds toView:stage],in=[b convertRect:b.bounds toView:stage];
            CGRect left=travel>0 ? out : in,right=travel>0 ? in : out;
            assert(fabs(CGRectGetMinX(right)-CGRectGetMaxX(left)-CTQuoteGap)<.01);
            assert(CGRectGetMinX(left)<=CTQuoteInset+.01);
            assert(CGRectGetMaxX(right)>=CGRectGetWidth(stage.bounds)-CTQuoteInset-.01);
            if (frame==16) assert(fabs(CGRectGetMinX(in)-CTQuoteInset)<.01);
        }
    });
    IMP original=method_setImplementation(slide,sample);
    dispatch_block_t settle=^{
        dispatch_block_t finish=done;done=nil;assert(finish);finish();
        if (!done) CheckQuoteColors(page);
    };
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(done && starts==1 && row[@"turning"]);
    savedQuote=nil;openedQuote=nil;
    [save sendActionsForControlEvents:UIControlEventTouchUpInside];
    dispatch_block_t tap=[cards[0].gestureRecognizers.firstObject valueForKey:@"tap"];
    tap();assert(!savedQuote && !openedQuote);
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    [page turnPostcard:(id)stage.gestureRecognizers.firstObject]; // right cancels the queued next
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(starts==1);
    settle();assert(starts==2 && page.quotePosition==1);
    settle();assert(!done && page.quotePosition==2);
    for (NSInteger i=0;i<27;i++) {
        [page turnPostcard:(id)stage.gestureRecognizers[i<14 ? 0 : 1]];
        settle();
    }
    assert(page.quotePosition==1 && row[@"memory"]==page.quoteBatch[1]);
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    [page render]; // old completion must not advance a new batch or change its selection
    settle();assert(!done && page.quotePosition==1 && row!=page.sections.lastObject.lastObject);
    method_setImplementation(slide,original);
    imp_removeBlock(sample);
    puts("PASS quote motion: arrows, swipes, opposite inputs, re-entry, 17 positions per turn, stable gutters and no stale actions.");
}

static void CheckQuoteTurns(CSHistoryPage *page) {
    NSUInteger initial=pages;
    NSArray *batch=page.quoteBatch;
    NSDictionary *row=page.sections.lastObject.lastObject;
    UIStackView *stack=row[@"view"];
    NSArray<UIView *> *cards=row[@"cards"];
    assert(cards.count==2 && batch.count==2);
    UIStackView *pager=(id)stack.arrangedSubviews[2],*actions=(id)stack.arrangedSubviews.lastObject;
    UIButton *previous=(id)pager.arrangedSubviews.firstObject,*next=(id)pager.arrangedSubviews.lastObject;
    UIButton *save=(id)actions.arrangedSubviews.lastObject;
    UIView *stage=stack.arrangedSubviews[1];
    assert(stage.gestureRecognizers.count==2);
    assert(CTQuoteTravel(1,315,NO)==315+CTQuoteGap && CTQuoteTravel(-1,315,NO)==-315-CTQuoteGap && CTQuoteTravel(1,315,YES)==0);
    CheckQuoteColors(page);
    assert(![page tableView:page.tableView trailingSwipeActionsConfigurationForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]]);
    [previous sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(page.quotePosition==1 && row[@"memory"]==batch[1]);
    [next sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(page.quotePosition==0 && row[@"memory"]==batch[0]);
    for (NSUInteger i=0;i<31;i++) {
        [page turnPostcard:(id)stage.gestureRecognizers[i%2]];
        assert(page.quotePosition==(i+1)%2 && page.sections.lastObject.lastObject==row);
        assert(row[@"memory"]==batch[page.quotePosition] && row[@"view"]==stack);
        UIView *shown=cards[page.quotePosition],*hidden=cards[1-page.quotePosition];
        assert(shown.userInteractionEnabled && !shown.accessibilityElementsHidden && shown.alpha==1);
        assert(!hidden.userInteractionEnabled && hidden.accessibilityElementsHidden && hidden.alpha==0);
        assert(CGAffineTransformIsIdentity(shown.transform));
        CheckQuoteColors(page);
    }
    // The fixture deliberately has two identical texts with different IDs.
    // A stale card tap must not resolve or save the old sender's message.
    dispatch_block_t oldTap=[cards[0].gestureRecognizers.firstObject valueForKey:@"tap"];
    dispatch_block_t tap=[cards[1].gestureRecognizers.firstObject valueForKey:@"tap"];
    openedQuote=nil;oldTap();assert(!openedQuote);
    tap();[save sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(openedQuote==batch[1] && savedQuote==batch[1]);
    assert([[(UILabel *)row[@"caption"] text] containsString:@"02 / 02"]);
    assert(batch==page.quoteBatch && pages==initial);
    NSMutableArray *samples=[NSMutableArray array];
    for (NSUInteger i=0;i<12;i++) {
        NSMutableDictionary *sample=[batch[i%2] mutableCopy];sample[@"localID"]=@(i+1);
        [samples addObject:sample];
    }
    page.quoteBatch=samples;page.quotePosition=0;[page render];
    for (NSNumber *step in @[@1,@(-1)]) {
        for (NSUInteger i=0;i<samples.count;i++) {
            CheckQuoteColors(page);
            [page quoteTurn:step.integerValue];
        }
        assert(page.quotePosition==0 && pages==initial);
    }
    CheckQuoteFlight(page);
    page.quoteBatch=@[batch[0]];page.quotePosition=0;[page render];
    CheckQuoteColors(page);
    [page quoteTurn:-1];assert(page.quotePosition==0 && page.sections.lastObject.lastObject[@"memory"]==batch[0]);
    openedQuote=nil;savedQuote=nil;tap();[save sendActionsForControlEvents:UIControlEventTouchUpInside];
    assert(!openedQuote && !savedQuote && pages==initial);
    puts("PASS quote arrows, 31 consecutive swipes, light/dark neighbour previews, bidirectional wraparound, original/save ownership and single-item boundary.");
}

static void Aggregate(void) {
    NSCalendar *cal=[[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    cal.timeZone=[NSTimeZone timeZoneWithName:@"America/New_York"];
    NSDate *start=[cal dateWithEra:1 year:2024 month:3 day:9 hour:0 minute:0 second:0 nanosecond:0];
    NSDate *end=[cal dateByAddingUnit:NSCalendarUnitDay value:3 toDate:start options:0];
    CSTimeHistoryIndex *allFirsts=[[CSTimeHistoryIndex alloc] initWithCalendar:cal account:@"self" start:start end:end kind:CSTimeHistoryFirst keyword:nil];
    NSUInteger n=0;
    for (NSArray *group in CSTimeFirstCategories()) for (NSUInteger j=1;j<group.count;j++) {
        n++;
        NSString *phrase=group[j];
        [allFirsts addRecord:Row(@"buddy",start,n,n,CSMessageStatisticsCategoryText) body:phrase];
        [allFirsts addRecord:Row(@"buddy",[start dateByAddingTimeInterval:1],n+100,n+100,CSMessageStatisticsCategoryText) body:phrase];
        assert([allFirsts.firsts[phrase][@"date"] isEqual:start]);
    }
    assert(n==12 && allFirsts.firsts[@"爱你"] && allFirsts.firsts[@"出发了"]);
    assert([end timeIntervalSinceDate:start]==71*3600);
    for (NSUInteger kind=0;kind<=CSTimeHistoryMatch;kind++){
        CSTimeHistoryIndex *r=[[CSTimeHistoryIndex alloc] initWithCalendar:cal account:@"self" start:start end:end kind:kind keyword:@"晚安"];
        for (NSUInteger day=0;day<3;day++){
            NSDate *date=[cal dateByAddingUnit:NSCalendarUnitDay value:day toDate:start options:0];
            [r addRecord:Row(@"buddy",date,day+1,day+10,0) body:@"说晚安"];
            [r addRecord:Row(@"self",date,day+1,day+99,0) body:@"duplicate"];
            [r addRecord:Row(@"self",date,day+77,day+10,0) body:@"duplicate"];
            [r addRecord:Row(@"self",date,day+7,day+20,CSMessageStatisticsCategoryImage) body:nil];
        }
        [r addRecord:Row(@"buddy",end,90,90,0) body:@"out of range"];
        [r finish];
        assert(r.total==6 && r.sent==3 && r.days.count==3 && r.longest==3 && r.lateDays.count==3);
        assert([r.openers[@"buddy"] integerValue]==3);
        assert(([ [r countsEnding:[cal dateByAddingUnit:NSCalendarUnitDay value:-1 toDate:end options:0] length:3] isEqual:@[@2,@2,@2]]));
        if (kind==CSTimeHistoryCounts) assert(!r.messages.count && !r.words.count && !r.firsts.count);
        if (kind==CSTimeHistoryFirst) assert([r.firsts[@"晚安"][@"date"] isEqual:start] && r.firsts[@"第一张图片"]);
        if (kind==CSTimeHistoryPhrases) assert([r.words[@"晚安"] intValue]==3 && [r.words[@"说晚安"] intValue]==3);
        if (kind>=CSTimeHistoryQuotes) assert(r.matches==3 && r.messages.count==3);
    }
}
static void Reopen(NSDictionary *config) {
    CSTimeHistoryClearCache();
    CSTimeMachineSession *session=[[CSTimeMachineSession alloc] initWithConfig:config];
    NSDate *today=session.timeline.today;
    NSDate *start=[session.timeline.calendar dateByAddingUnit:NSCalendarUnitDay value:-89 toDate:today options:0];
    __block int calls=0;
    NSUInteger initial=pages;
    for (NSUInteger k=CSTimeHistoryCounts;k<=CSTimeHistoryBlind;k++) {
        int base=calls;
        __block CSTimeHistoryIndex *first=nil;
        for(int i=0;i<101;i++) {
            CSTimeHistoryRead(session,start,nil,k,@"晚安",nil,^(CSTimeHistoryIndex *index,NSString *error) {
                assert(index && !error && (!first || first==index));
                first=index; calls++;
            });
            if (!i) Wait(^BOOL{return calls==base+1;});
        }
        assert(calls==base+101 && pages==initial+2*(k+1));
    }
    // The detail's 90-day result includes the compact home card's 28-day window.
    initial=pages;
    int base=calls;
    CSTimeHistoryHeat28(session,^(NSArray *counts){assert(counts.count==28 && [counts.lastObject intValue]==2); calls++;});
    assert(calls==base+1 && pages==initial);
    CSTimeHistoryRead(session,start,nil,CSTimeHistoryMatch,@"新词",nil,^(CSTimeHistoryIndex *index,NSString *error){
        assert(index && !index.matches && !error);calls++;
    });
    Wait(^BOOL{return calls==base+2;});
    assert(pages==initial+2);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    CSTimeHistoryRead(session,start,nil,CSTimeHistoryMatch,@"晚安",nil,^(CSTimeHistoryIndex *index,NSString *error){
        assert(index && index.matches==2 && !error);calls++;
    });
    Wait(^BOOL{return calls==base+3;});
    assert(pages==initial+4);
    // A failure must not make automatic page re-entry busy-loop. Retry is explicit.
    simulateFailure=YES;
    CSTimeHistoryRead(session,start,nil,CSTimeHistoryCounts,nil,nil,^(CSTimeHistoryIndex *r,NSString *e){assert(!r && e);calls++;});
    Wait(^BOOL{return calls==base+4;});
    simulateFailure=NO;
    for(int i=0;i<20;i++)
        CSTimeHistoryRead(session,start,nil,CSTimeHistoryCounts,nil,nil,^(CSTimeHistoryIndex *r,NSString *e){assert(!r && e);calls++;});
    assert(calls==base+24 && pages==initial+5);
    CSTimeHistoryRetry(session,start,nil,CSTimeHistoryCounts,nil,nil,^(CSTimeHistoryIndex *r,NSString *e){assert(r && !e);calls++;});
    Wait(^BOOL{return calls==base+25;});
    assert(pages==initial+7);
    puts("PASS 8 kinds x 100 repeat reads and 90-to-28-day projection: 0 extra native pages; keyword, memory warning and explicit retry checked.");
}
#import "TimeHistoryRevisitChecks.h"
int main(int argc,char **argv){@autoreleasepool{
    NSString *suite=[@"TimeHistoryTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    Method standard=class_getClassMethod(NSUserDefaults.class,@selector(standardUserDefaults));
    IMP original=method_setImplementation(standard,imp_implementationWithBlock(^id(id cls){return defaults;}));
    Aggregate();
    for (NSString *asset in @[@"summer",@"autumn",@"cat",@"field",@"coast",@"train",@"hills",@"night",@"envelope",@"stamp0",@"stamp1",@"stamp2"]) {
        UIImage *image=CTArt(asset);
        assert(image && image.size.width>0 && image==CTArt(asset));
    }
    privacy=[[CSCloseFriendSnapshot alloc] initWithAccountID:@"self" profile:@{@"enabled":@YES,@"friends":@[@"hidden"],@"groups":@[],@"options":@{}} revealed:NO revision:1 blocked:NO];
    NSDictionary *config=@{@"account":@"self",@"conversation":@"team@chatroom"};
    CSTimeMachineSession *session=[[CSTimeMachineSession alloc] initWithConfig:config];
    __block int hits=0;
    for (int i=0;i<50;i++) CSTimeHistoryHeat28(session,^(NSArray *counts){
        assert(counts.count==28 && [counts.lastObject integerValue]==2);hits++;
    });
    Wait(^BOOL{return hits==50;});
    assert(pages==2 && !bodyPages);
    CSTimeHistoryHeat28(session,^(NSArray *counts){hits++;});
    assert(pages==2 && hits==51);
    CSTimeHistoryTotal(session,^(NSNumber *total){assert(total.intValue==2);hits++;});
    Wait(^BOOL{return hits==52;});
    assert(pages==4 && !bodyPages);
    assert(CSTimeFresh([NSDate dateWithTimeIntervalSinceNow:-899],CSTimeSummaryTTL));
    assert(!CSTimeFresh([NSDate dateWithTimeIntervalSinceNow:-901],CSTimeSummaryTTL));
    assert(CSTimeFresh([NSDate dateWithTimeIntervalSinceNow:-1799],CSTimeHistoryTTL));
    assert(!CSTimeFresh([NSDate dateWithTimeIntervalSinceNow:-1801],CSTimeHistoryTTL));
    assert(!CSTimeFresh([NSDate dateWithTimeIntervalSinceNow:1],CSTimeHistoryTTL));
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    for (int i=0;i<100;i++) CSTimeHistoryTotal(session,^(NSNumber *total){assert(total.intValue==2);hits++;});
    assert(pages==4 && hits==152);
    CSTimeHistoryClearCache();
    simulateFailure=YES;
    CSTimeHistoryHeat28(session,^(NSArray *counts){assert(!counts);hits++;});
    Wait(^BOOL{return hits==153;});
    for (int i=0;i<50;i++) CSTimeHistoryHeat28(session,^(NSArray *counts){assert(!counts);hits++;});
    assert(pages==5 && hits==203);
    simulateFailure=NO;
    CSTimeHistoryClearCache();
    CSTimeHistoryHeat28(session,^(NSArray *counts){assert(counts.count==28);hits++;});
    Wait(^BOOL{return hits==204;});
    assert(pages==7);
    // A real background transition invalidates the reader and cancels its
    // callbacks. A fresh session can still reuse completed aggregate data.
    CSTimeHistoryTotal(session,^(NSNumber *total){abort();});
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    assert(!session.current);
    session=[[CSTimeMachineSession alloc] initWithConfig:config];
    CSTimeHistoryHeat28(session,^(NSArray *counts){assert(counts.count==28);hits++;});
    assert(hits==205 && pages==7);
    // Both concurrent and consecutive visits share text only in the foreground.
    for (int i=0;i<20;i++) CSTimeHistoryRead(session,session.timeline.today,nil,CSTimeHistoryMatch,@"晚安",nil,
        ^(CSTimeHistoryIndex *result,NSString *error){assert(result.messages.count==2);hits++;});
    Wait(^BOOL{return hits==225;});
    assert(bodyPages==2);
    CSTimeHistoryRead(session,session.timeline.today,nil,CSTimeHistoryMatch,@"晚安",nil,
        ^(CSTimeHistoryIndex *result,NSString *error){assert(result.messages.count==2);hits++;});
    Wait(^BOOL{return hits==226;});
    assert(bodyPages==2);
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    session=[[CSTimeMachineSession alloc] initWithConfig:config];
    CSTimeHistoryRead(session,session.timeline.today,nil,CSTimeHistoryMatch,@"晚安",nil,
        ^(CSTimeHistoryIndex *result,NSString *error){assert(result.messages.count==2);hits++;});
    Wait(^BOOL{return hits==227;});
    assert(bodyPages==4);
    Reopen(config);
    CSTimeHistoryClearCache();
    for (NSString *mode in @[@"heat",@"first",@"blind",@"compare",@"report",@"words",@"quotes",@"guess",@"year",@"poster"]) {
        CSHistoryPage *p=(id)CSTimeHistoryPage(config,mode);
        [p loadViewIfNeeded]; [p start];
        Wait(^BOOL{return p.index || ([mode isEqual:@"compare"] && p.headers.count>1 && [p.status hasPrefix:@"按当前"]);});
        assert(p.sections.count>0 && ![p.sections.description containsString:@"unavailable"]);
        NSUInteger before=pages;
        CSTimeHistoryIndex *visible=p.index;
        [p environment:[NSNotification notificationWithName:UIApplicationWillResignActiveNotification object:nil]];
        assert(p.tableView.hidden);
        [p environment:[NSNotification notificationWithName:UIApplicationDidBecomeActiveNotification object:nil]];
        assert(!p.tableView.hidden && visible==p.index && pages==before);
        if ([mode isEqual:@"year"]) {
            for (NSInteger tab=0;tab<4;tab++) {
                p.yearTab=tab; [p render];
                assert(p.sections.lastObject.firstObject[@"view"] && p.index==visible && pages==before);
            }
            [NSNotificationCenter.defaultCenter postNotificationName:CSTimeJournalDidChangeNotification object:nil];
            assert(p.index==visible && pages==before);
        }
        if ([mode isEqual:@"guess"]) { assert(p.options.count==2);[p pickAnswer:p.options[0]];[p nextQuestion]; }
        if ([mode isEqual:@"poster"]) assert(p.art && p.art.size.width==400 && CGImageGetHeight(p.art.CGImage)==1740);
        if ([mode isEqual:@"heat"]) {
            assert(p.index.days.count==1 && p.index.total==2);
            UIScrollView *chart=p.heatChart;
            assert(chart && p.heatSwatches.count==12 && [p.tint isEqual:CSTimeHeatColor(@"teal")]);
            for(NSString *key in [CSTimeHeatKeys() arrayByAddingObject:@"pink"]) {
                [p selectHeatColor:key];
                assert(p.index==visible && p.heatChart==chart && pages==before);
                assert([CSTimeHeatSelection(config) isEqual:key] && [p.tint isEqual:CSTimeHeatColor(key)]);
                assert([CSTimeHeatSelection(@{@"account":@"self",@"conversation":@"other"}) isEqual:@"teal"]);
            }
            [p selectHeatColor:@"invalid"];
            assert([CSTimeHeatSelection(config) isEqual:@"pink"]);
            [p erase];
            CSHistoryPage *again=(id)CSTimeHistoryPage(config,mode);
            [again loadViewIfNeeded];[again start];
            assert(again.index==visible && pages==before && [again.tint isEqual:CSTimeHeatColor(@"pink")]);
            [again erase];
            puts("PASS 12 colors, room persistence, independent peer, chart identity, and re-entry with 0 additional reads.");
        }
        if ([mode isEqual:@"report"]) {
            assert(p.index.report);
            for (NSInteger tab=1;tab<4;tab++) {
                p.reportTab=tab;
                [p render];
                assert(p.index==visible && pages==before);
                if (tab==3) assert([p.headers containsObject:@"常用词与口头禅"]);
            }
            p.reportTab=2; [p render];
            assert([p.headers containsObject:@"聊天趋势"]);
            assert([p.index.report.goodNights[@"buddy"] intValue]==1 && [p.index.report.goodNights[@"self"] intValue]==1);
            UIStackView *chart=p.sections[[p.headers indexOfObject:@"聊天趋势"]][0][@"view"];
            UIStackView *bars=chart.arrangedSubviews[1];
            assert(bars.arrangedSubviews.count==p.index.report.trendCounts.count);
            UIButton *button=bars.arrangedSubviews.firstObject;
            [button sendActionsForControlEvents:UIControlEventTouchUpInside];
            assert(button.selected && [[(UILabel *)chart.arrangedSubviews.firstObject text] isEqual:button.accessibilityLabel]);
        }
        if ([mode isEqual:@"first"]) {
            UIStackView *stack=p.sections.lastObject.firstObject[@"view"];
            UIStackView *tabs=(id)stack.arrangedSubviews[1];
            assert(tabs.arrangedSubviews.count==5);
            NSArray *groups=CSTimeFirstCategories();
            for (NSUInteger i=0;i<groups.count;i++) {
                UIButton *btn=(id)tabs.arrangedSubviews[i];
                assert([[btn titleForState:UIControlStateNormal] isEqual:groups[i][0]]);
                [btn sendActionsForControlEvents:UIControlEventTouchUpInside];
                assert(p.firstTab==i && p.index==visible && pages==before);
            }
        }
        if ([mode isEqual:@"words"]) {
            assert(!p.focusedWord);
            UIStackView *stack=p.sections.lastObject.firstObject[@"view"];
            UIStackView *row=(id)stack.arrangedSubviews[1];
            UIButton *btn=(id)row.arrangedSubviews[0].subviews.lastObject;
            [btn sendActionsForControlEvents:UIControlEventTouchUpInside];
            assert(p.focusedWord.length);
            UIStackView *target=(id)stack.arrangedSubviews.lastObject.subviews.firstObject;
            Wait(^BOOL{return target.arrangedSubviews.count>1;});
            assert(target.arrangedSubviews.count>2);
        }
        if ([mode isEqual:@"compare"] && p.comparisonRows.count>2) {
            [p moveComparison:1]; assert(p.comparePosition==1 && pages==before);
            [p moveComparison:-1]; assert(p.comparePosition==0 && pages==before);
        }
        if ([mode isEqual:@"quotes"]) CheckQuoteTurns(p);
        if ([mode isEqual:@"blind"]) {
            UIStackView *choices=p.sections.lastObject.lastObject[@"view"];
            assert(p.selectedDay && choices.arrangedSubviews.count==4);
            for (NSInteger i=1;i<=2;i++) {
                UIStackView *buttons=(id)choices.arrangedSubviews[i];
                assert(buttons.arrangedSubviews.count==3);
            }
            [p selectBlindMode:@"热闹"];assert(p.selectedDay);
            [p selectBlindMode:@"深夜"];
            Wait(^BOOL{return p.index.kind==CSTimeHistoryBlind;});
            NSUInteger reads=pages;
            [p selectBlindMode:@"旧消息"];assert(pages==reads);
            [p selectBlindMode:@"珍藏"];assert(!p.blindPick && p.sections.lastObject.lastObject[@"view"]);
            savedSamples=@[@{@"messageType":@1,@"date":NSDate.date,@"senderID":@"buddy",@"body":@"[文字消息]",@"text":@YES}];
            [p drawDay];
            NSDictionary *row=p.sections.firstObject.firstObject;
            assert([row[@"memory"][@"body"] isEqual:@"珍藏的原文"]);
            assert([row[@"title"] hasSuffix:@"珍藏的原文"] && row[@"view"] && pages==reads);
            savedSamples=nil;
            p.year=2021;[p selectBlindMode:@"年份"];
            Wait(^BOOL{return p.selectedDay!=nil;});
            assert([p.session.timeline.calendar component:NSCalendarUnitYear fromDate:p.selectedDay]==2021);
            [p selectBlindMode:@"旧消息"];
            Wait(^BOOL{return p.blindPick!=nil;});
            assert([p.blindPick[@"body"] isEqual:@"说晚安"]);
        }
        [p erase];
    }
    CSTimeHistoryClearCache();
    RevisitChecks(config);
    // Register only process-local defaults. A direct home shortcut has no portal parent.
    [defaults setObject:@{@"lock":@YES} forKey:CSTimeOptionsKey];
    CSHistoryPage *direct=(id)CSTimeHistoryPage(config,@"quotes");
    [direct loadViewIfNeeded]; [direct start];
    Wait(^BOOL{return direct.index!=nil;});
    assert([direct.sections.lastObject.lastObject[@"memory"][@"body"] isEqual:@"说晚安"]);
    direct.keyword=@"private";
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];
    [direct start];
    assert(direct.restricted && !direct.valid && !direct.index && !direct.keyword);
    assert(direct.sections.count==1 && direct.sections.firstObject.count==1 &&
           !direct.sections.firstObject.firstObject[@"memory"] && !direct.navigationItem.rightBarButtonItem);
    session=[[CSTimeMachineSession alloc] initWithConfig:config];
    CSTimeHistoryTotal(session,^(NSNumber *total){abort();});
    epoch++;
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
    assert(!session.current && bodyPages>0);
    method_setImplementation(standard,original);
    [defaults removePersistentDomainForName:suite];
    puts("PASS 10 time-machine pages, 28-day query reuse, metadata-only totals, DST, privacy, message excerpts, annual poster and cancellation.");
    return 0;
}}
