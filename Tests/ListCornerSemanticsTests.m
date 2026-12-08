#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
#import "CSListCornerPageContext.h"
#import "CSListCornerRenderer.h"
#import "CSListCornerSessionAdapter.h"
#import "CSListCornerSessionRestore.h"
#import "CSListCornerContactsAdapter.h"
#import "CSListCornerDiscoverAdapter.h"
#import "CSListCornerMoreAdapter.h"
#import "CSGroupListAdapter.h"
#import <math.h>
#import "CSGroupProjection.h"
#import "WESessionTabItem.h"
#import "CSCloseFriendPolicy.h"
@interface MemoryDefaults : NSObject <CSListCornerDefaults>
@property(nonatomic,strong) NSMutableDictionary *values;
@property(nonatomic) NSUInteger reads,writes,syncs;
@property(nonatomic,copy) void (^readProbe)(void);
@end
@implementation MemoryDefaults
- (instancetype)init { if((self=[super init]))_values=[NSMutableDictionary dictionary];return self; }
- (id)objectForKey:(NSString *)key { if (self.readProbe) self.readProbe(); self.reads++;return self.values[key]; }
- (float)floatForKey:(NSString *)key { return [[self objectForKey:key] floatValue]; }
- (BOOL)boolForKey:(NSString *)key { return [[self objectForKey:key] boolValue]; }
- (void)setFloat:(float)value forKey:(NSString *)key { self.writes++;self.values[key]=@(value); }
- (void)setBool:(BOOL)value forKey:(NSString *)key { self.writes++;self.values[key]=@(value); }
- (BOOL)synchronize { self.syncs++;return YES; }
@end
#define OWNER_CLASS(name,ivarName) \
@interface name : UIViewController { @public UITableView *ivarName; } @end \
@implementation name @end
OWNER_CLASS(NewMainFrameViewController,m_tableView)
@interface ContactsViewController : UIViewController { @public UITableView *m_tableView; UILabel *m_countLabel; } @end
@implementation ContactsViewController @end
OWNER_CLASS(FindFriendEntryViewController,m_tableView)
OWNER_CLASS(MoreViewController,_frontTableView)
#define VIEW_CLASS(name,base) @interface name : base @end @implementation name @end
@interface MainFrameItemView : UIView {
@public UIView *m_frameHeadView,*m_unreadCountView; UILabel *m_nameLabel,*m_messageLabel,*m_timeLabel;
}
@end
@implementation MainFrameItemView @end
#include "FoldedNativeRendererFixture.h"
@interface NewMainFrameCell : UITableViewCell { @public MainFrameItemView *m_itemView; }
@end
@implementation NewMainFrameCell @end
VIEW_CLASS(FakeMainFrameItemView,UIView)
VIEW_CLASS(MFBannerBtn,UIView)
VIEW_CLASS(MFWebMMBtn,UIView)
VIEW_CLASS(ContactsItemView,UIView)
VIEW_CLASS(MMUIView,UIView)
VIEW_CLASS(MMBadgeView,UIImageView)
VIEW_CLASS(RichTextView,UIView)
VIEW_CLASS(MMHeadImageView,UIImageView)
VIEW_CLASS(MMCPLabel,UILabel)
VIEW_CLASS(MMUILabel,UILabel)
VIEW_CLASS(MMUIButton,UIView)
VIEW_CLASS(TextStatePublishEntryButton,UIView)
VIEW_CLASS(TextStateFriendTopicButton,UIView)
VIEW_CLASS(TextStateProfileCardContentView,UIView)
@interface MMTableSectionHeaderView : UITableViewHeaderFooterView
@property(nonatomic,strong) UIImageView *backgroundImageView,*starImageView;
@property(nonatomic,strong) UIView *topLineView,*bottomLineView;
@property(nonatomic,strong) UILabel *titleLabel;
@end
@implementation MMTableSectionHeaderView @end
@interface _UITableViewCellSeparatorView : UIView
@property(nonatomic) NSUInteger visibilityWrites;
@end
@implementation _UITableViewCellSeparatorView
- (void)setHidden:(BOOL)hidden { self.visibilityWrites++; [super setHidden:hidden]; }
- (void)setAlpha:(CGFloat)alpha { self.visibilityWrites++; [super setAlpha:alpha]; }
@end
@interface ReentrantContentCell : UITableViewCell
@property(nonatomic,copy) void (^onContent)(void);
@end
@implementation ReentrantContentCell
- (UIView *)contentView { if(self.onContent)self.onContent();return [super contentView]; }
@end
@interface ProjectionFixture : NSObject
@property(nonatomic,copy) NSArray *sections;
@end
@implementation ProjectionFixture @end
@interface CSGroupListAdapter ()
@property(nonatomic,readwrite,getter=isActive) BOOL active;
@property(nonatomic,readwrite) BOOL usesNativeSessionModel;
@property(atomic,readwrite) NSUInteger changeDepth;
@property(nonatomic,strong) ProjectionFixture *projection;
@property(nonatomic,copy) NSDictionary *nativeToDisplay;
@end
@implementation CSGroupListAdapter
+ (instancetype)adapterForTable:(UITableView *)table { return table.groupAdapter; }
- (NSIndexPath *)displayPath:(NSIndexPath *)path { return self.nativeToDisplay[path]; }
@end
@interface CountingListCornerConfiguration : CSListCornerConfiguration
@property(nonatomic) NSUInteger snapshotCalls;
@end
@implementation CountingListCornerConfiguration
- (CSListCornerSnapshot *)snapshot {
    self.snapshotCalls++;
    return [super snapshot];
}
@end
static MemoryDefaults *FixtureDefaults;
static CountingListCornerConfiguration *FixtureConfiguration;
static id SharedConfiguration(id self,SEL command) { return FixtureConfiguration; }
@interface SettingsFixture : NSObject
@property(nonatomic) CGFloat cornerRadius,leftMargin,rightMargin,topSessionTopMargin,normalSessionTopMargin;
- (void)saveColor:(UIColor *)color redKey:(NSString *)red greenKey:(NSString *)green blueKey:(NSString *)blue alphaKey:(NSString *)alpha;
@end
@implementation SettingsFixture
- (void)saveColor:(UIColor *)color redKey:(NSString *)red greenKey:(NSString *)green blueKey:(NSString *)blue alphaKey:(NSString *)alpha { [FixtureConfiguration saveColor:color redKey:red greenKey:green blueKey:blue alphaKey:alpha]; }
@end
static CSCloseFriendSnapshot *CSCloseFriendCurrentSnapshot(void) {
    return [[CSCloseFriendSnapshot alloc] initWithAccountID:@"cards" profile:@{@"enabled":@NO,@"friends":@[],@"groups":@[],@"options":@{}} revealed:YES revision:1 blocked:NO];
}
#include "ListCornerFoldedPresentation.h"
#include "ListCornerBodies.h"
static NSUInteger checks,failures;
static void Check(BOOL pass,NSString *message) { checks++;if(!pass) {failures++;fprintf(stderr,"FAIL: %s\n",message.UTF8String);} }
static BOOL Near(double a,double b) { return fabs(a-b)<0.001; }
static UIView *View(Class cls,CGRect frame) { return [[cls alloc] initWithFrame:frame]; }
static NSIndexPath *Path(NSInteger row,NSInteger section) { return [NSIndexPath indexPathForRow:row inSection:section]; }
static id Owner(CSListCornerPage page,UITableView *table) {
    id owner;
    switch(page) {
        case CSListCornerPageSession: {NewMainFrameViewController *o=[NewMainFrameViewController new];o->m_tableView=table;owner=o;break;}
        case CSListCornerPageContacts: {ContactsViewController *o=[ContactsViewController new];o->m_tableView=table;owner=o;break;}
        case CSListCornerPageDiscover: {FindFriendEntryViewController *o=[FindFriendEntryViewController new];o->m_tableView=table;owner=o;break;}
        case CSListCornerPageMore: {MoreViewController *o=[MoreViewController new];o->_frontTableView=table;owner=o;break;}
    }
    table.responder=owner;return owner;
}
static UITableView *Table(void) { UITableView *t=[[UITableView alloc] initWithFrame:CGRectMake(0,0,390,700)];t.rows=@[@3,@1,@0,@1,@2];return t; }
static UITableViewCell *Cell(UITableView *table,NSInteger row,NSInteger section) {
    UITableViewCell *c=[[UITableViewCell alloc] initWithFrame:CGRectMake(0,0,390,60)];c.contentView.frame=c.bounds;c.path=Path(row,section);[table addSubview:c];return c;
}
static void Configure(void) {
    [FixtureConfiguration saveEnabled:YES];[FixtureConfiguration saveNumber:15 forKey:kListLeftMarginKey];[FixtureConfiguration saveNumber:23 forKey:kListRightMarginKey];
}
static UIView *Background(UITableViewCell *cell) { return CSListCornerOwnedBackground(cell.contentView); }
static BOOL Rounded(UIView *background,CGPoint point) { return CGPathContainsPoint(((CAShapeLayer *)background.layer.mask).path,NULL,point,NO); }
static void ConfigurationTests(NSDictionary *baseline) {
    __block BOOL invalidationReturned=NO;
    FixtureDefaults.readProbe=^{
        FixtureDefaults.readProbe=nil;
        dispatch_semaphore_t completed=dispatch_semaphore_create(0);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0), ^{ [FixtureConfiguration invalidate]; dispatch_semaphore_signal(completed); });
        invalidationReturned=dispatch_semaphore_wait(completed,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0;
    };
    (void)FixtureConfiguration.snapshot;
    Check(invalidationReturned,@"background Defaults invalidation never waits for a lock held across a settings read");
    CSListCornerSnapshot *defaults=FixtureConfiguration.snapshot;
    Check(!defaults.enabled && Near(defaults.radius,10) && Near(defaults.leftMargin,15) && Near(defaults.rightMargin,15) && Near(defaults.pinnedGap,10) && Near(defaults.normalGap,10),@"frozen numeric defaults and disabled switch");
    for(NSArray *entry in ProductionKeys()) Check([baseline[@"keys"][entry[0]] isEqual:entry[1]],@"all 30 persisted keys match 1.7-17");
    NSUInteger reads=FixtureDefaults.reads;Check(FixtureConfiguration.snapshot==defaults && FixtureDefaults.reads==reads,@"immutable configuration snapshot is cached");
    [FixtureConfiguration saveNumber:0 forKey:kListTopSessionTopMarginKey];Check(FixtureConfiguration.snapshot.pinnedGap==0 && defaults.pinnedGap==10,@"explicit zero gap and immutable old snapshot");
    [FixtureConfiguration saveNumber:0 forKey:kListCornerRadiusKey];Check(FixtureConfiguration.snapshot.radius==10,@"zero radius retains fallback semantics");
    FixtureDefaults.values[kListCornerRadiusKey]=@24;
    NSUInteger notificationWrites=FixtureDefaults.writes, notificationSyncs=FixtureDefaults.syncs;
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:FixtureDefaults];
    Check(FixtureDefaults.writes==notificationWrites && FixtureDefaults.syncs==notificationSyncs,@"defaults notification invalidates without writes or synchronization");
    Check(FixtureConfiguration.snapshot.radius==24,@"defaults notification invalidates cache");
    for(UIUserInterfaceStyle style=UIUserInterfaceStyleLight;style<=UIUserInterfaceStyleDark;style++) {
        UIColor *bg=[defaults backgroundForStyle:style];Check(Near(bg.alpha,1) && Near(bg.red,style==UIUserInterfaceStyleDark?0.11:1),@"all-zero background sentinel keeps opaque defaults per style");
        Check([defaults pinnedColorForStyle:style].alpha==0 && [defaults normalColorForStyle:style].alpha==0,@"all-zero gap sentinel remains clear in both styles");
    }
    NSArray *prefixes=@[@"light_bg_color",@"dark_bg_color",@"top_session_top_margin_light_bg_color",@"top_session_top_margin_dark_bg_color",@"normal_session_top_margin_light_bg_color",@"normal_session_top_margin_dark_bg_color"];
    for(NSString *prefix in prefixes) {
        NSString *base=[@"com.wechat.enhance.list_corner_radius." stringByAppendingString:prefix];
        [FixtureConfiguration saveColor:[UIColor colorWithRed:.2 green:.3 blue:.4 alpha:.5] redKey:[base stringByAppendingString:@".red"] greenKey:[base stringByAppendingString:@".green"] blueKey:[base stringByAppendingString:@".blue"] alphaKey:[base stringByAppendingString:@".alpha"]];
    }
    CSListCornerSnapshot *custom=FixtureConfiguration.snapshot;
    for(UIUserInterfaceStyle style=UIUserInterfaceStyleLight;style<=UIUserInterfaceStyleDark;style++) {
        for(UIColor *c in @[[custom backgroundForStyle:style],[custom pinnedColorForStyle:style],[custom normalColorForStyle:style]]) Check(Near(c.red,.2) && Near(c.green,.3) && Near(c.blue,.4) && Near(c.alpha,.5),@"six RGBA values preserve channels and opacity");
    }
    Check(FixtureDefaults.syncs==FixtureDefaults.writes-18,@"color saves synchronize as one complete RGBA operation");
    [FixtureConfiguration saveEnabled:YES];NSDictionary *before=FixtureDefaults.values.copy;
    ProductionReset([SettingsFixture new]);CSListCornerSnapshot *reset=FixtureConfiguration.snapshot;
    Check(reset.enabled && reset.radius==10 && reset.leftMargin==15 && reset.rightMargin==15 && reset.pinnedGap==10 && reset.normalGap==10,@"production reset preserves switch and numeric defaults");
    for(NSString *key in before) if([key containsString:@"margin_"] && [key containsString:@"bg_color"]) Check([before[key] isEqual:FixtureDefaults.values[key]],@"production reset retains existing gap colors");
    CGFloat (*validators[5])(CGFloat)={ProductionValidateRadius,ProductionValidateLeft,ProductionValidateRight,ProductionValidatePinned,ProductionValidateNormal};
    for(NSUInteger n=0;n<5;n++) {
        CGFloat minimum=[baseline[@"numericRanges"][n][0] doubleValue],maximum=[baseline[@"numericRanges"][n][1] doubleValue];
        for(NSInteger value=-1;value<=55;value++) Check(validators[n](value)==MIN(maximum,MAX(minimum,value)),@"production picker validation preserves exact frozen numeric ranges");
    }
    Configure();
}
// Preserve valid persisted-data cases from the retired helper API test.
static void ConfigurationBoundaryTests(void) {
    MemoryDefaults *memory=[MemoryDefaults new];
    CSListCornerConfiguration *configuration=[[CSListCornerConfiguration alloc] initWithDefaults:memory];
    NSArray *keys=@[kListCornerRadiusKey,kListLeftMarginKey,kListRightMarginKey,kListTopSessionTopMarginKey,kListNormalSessionTopMarginKey];
    const CGFloat defaults[]={10,15,15,10,10};
    NSArray *inputs=@[@0,@1,@5,@10.25,@15,@30,@50,@(-4)];
    const CGFloat expected[][5]={
        {10,15,15,0,0},{1,1,1,1,1},{5,5,5,5,5},{10.25,10.25,10.25,10.25,10.25},
        {15,15,15,15,15},{30,30,30,30,30},{50,50,50,50,50},{10,15,15,-4,-4}
    };
    for(NSUInteger field=0;field<keys.count;field++) {
        [memory.values removeAllObjects];
        for(NSUInteger input=0;input<inputs.count;input++) {
            memory.values[keys[field]]=inputs[input];
            NSDictionary *before=memory.values.copy;
            [configuration invalidate];CSListCornerSnapshot *snapshot=configuration.snapshot;
            const CGFloat actual[]={snapshot.radius,snapshot.leftMargin,snapshot.rightMargin,snapshot.pinnedGap,snapshot.normalGap};
            for(NSUInteger other=0;other<keys.count;other++) {
                Check(Near(actual[other],other==field ? expected[input][field] : defaults[other]),@"persisted numeric boundaries preserve each field and leave missing fields at their defaults");
            }
            Check([before isEqual:memory.values],@"numeric snapshot reads preserve persisted values, including fallback inputs");
        }
    }
    NSArray *colorKeys=@[
        @[kListLightModeBgColorRedKey,kListLightModeBgColorGreenKey,kListLightModeBgColorBlueKey,kListLightModeBgColorAlphaKey],
        @[kListDarkModeBgColorRedKey,kListDarkModeBgColorGreenKey,kListDarkModeBgColorBlueKey,kListDarkModeBgColorAlphaKey],
        @[kTopSessionTopMarginLightBgColorRedKey,kTopSessionTopMarginLightBgColorGreenKey,kTopSessionTopMarginLightBgColorBlueKey,kTopSessionTopMarginLightBgColorAlphaKey],
        @[kTopSessionTopMarginDarkBgColorRedKey,kTopSessionTopMarginDarkBgColorGreenKey,kTopSessionTopMarginDarkBgColorBlueKey,kTopSessionTopMarginDarkBgColorAlphaKey],
        @[kNormalSessionTopMarginLightBgColorRedKey,kNormalSessionTopMarginLightBgColorGreenKey,kNormalSessionTopMarginLightBgColorBlueKey,kNormalSessionTopMarginLightBgColorAlphaKey],
        @[kNormalSessionTopMarginDarkBgColorRedKey,kNormalSessionTopMarginDarkBgColorGreenKey,kNormalSessionTopMarginDarkBgColorBlueKey,kNormalSessionTopMarginDarkBgColorAlphaKey]
    ];
    for(NSUInteger role=0;role<colorKeys.count;role++) {
        NSArray *rgbaKeys=colorKeys[role];
        for(NSUInteger alphaOnly=0;alphaOnly<2;alphaOnly++) {
            [memory.values removeAllObjects];
            if(!alphaOnly) {
                memory.values[rgbaKeys[0]]=@0.2;memory.values[rgbaKeys[1]]=@0.4;memory.values[rgbaKeys[2]]=@0.8;
            }
            memory.values[rgbaKeys[3]]=alphaOnly ? @0.5 : @0;
            NSDictionary *before=memory.values.copy;
            [configuration invalidate];CSListCornerSnapshot *snapshot=configuration.snapshot;
            NSArray *colors=@[[snapshot backgroundForStyle:UIUserInterfaceStyleLight],[snapshot backgroundForStyle:UIUserInterfaceStyleDark],
                [snapshot pinnedColorForStyle:UIUserInterfaceStyleLight],[snapshot pinnedColorForStyle:UIUserInterfaceStyleDark],
                [snapshot normalColorForStyle:UIUserInterfaceStyleLight],[snapshot normalColorForStyle:UIUserInterfaceStyleDark]];
            UIColor *color=colors[role];
            Check(Near(color.red,alphaOnly ? 0 : .2) && Near(color.green,alphaOnly ? 0 : .4) && Near(color.blue,alphaOnly ? 0 : .8) && Near(color.alpha,alphaOnly ? .5 : 0),
                alphaOnly ? @"alpha-only persisted palettes retain zero missing RGB channels" : @"nonzero RGB with zero alpha remains transparent in all six palettes");
            Check([before isEqual:memory.values],@"color snapshot reads retain partial and transparent persisted palettes");
        }
    }
    [memory.values removeAllObjects];[configuration invalidate];CSListCornerSnapshot *snapshot=configuration.snapshot;
    UIColor *light=[snapshot backgroundForStyle:UIUserInterfaceStyleLight],*dark=[snapshot backgroundForStyle:UIUserInterfaceStyleDark];
    UIColor *lightAgain=[snapshot backgroundForStyle:UIUserInterfaceStyleLight];
    Check(Near(light.red,1) && Near(light.green,1) && Near(light.blue,1) && Near(light.alpha,1) &&
        Near(dark.red,.11) && Near(dark.green,.11) && Near(dark.blue,.12) && Near(dark.alpha,1) && [lightAgain isEqual:light],
        @"light-dark-light palette reads preserve distinct complete defaults without theme bleed");
    Check(memory.values.count==0 && memory.writes==0 && memory.syncs==0,@"snapshot reads and invalidation never write, synchronize or populate missing persisted settings");
}
static void HeightTests(NSDictionary *baseline) {
    CGFloat (*hooks[4][2])(id,id,NSInteger)={{HookSessionHeader,HookSessionFooter},{HookContactsHeader,HookContactsFooter},{HookDiscoverHeader,HookDiscoverFooter},{HookMoreHeader,HookMoreFooter}};
    NSArray *names=@[@"Session",@"Contacts",@"Discover",@"More"];
    for(NSInteger page=0;page<4;page++) {
        CGFloat (*headerHook)(id,id,NSInteger)=hooks[page][0],(*footerHook)(id,id,NSInteger)=hooks[page][1];
        UITableView *t=Table();id owner=Owner(page,t);t.throwsOnQuery=YES;
        for(NSNumber *enabled in @[@NO,@YES]) {
            [FixtureConfiguration saveEnabled:enabled.boolValue];
            for(NSUInteger n=0;n<[baseline[@"headerSections"] count];n++) {
                NSInteger section=[baseline[@"headerSections"][n] integerValue];
                for(NSInteger domain=0;domain<2;domain++) {
                    void (^run)(void)=^{
                        CGFloat header=headerHook(owner,t,section),footer=footerHook(owner,t,section);
                        double expected=enabled.boolValue ? [baseline[@"headers"][names[page]][n] doubleValue] : 7;
                        Check(Near(header,expected),@"production height hook matches legal-value frozen header fixture");
                        Check(Near(footer,enabled.boolValue ? [baseline[@"footers"][names[page]] doubleValue] : 7),@"production footer hook matches frozen fixture");
                        Check(CSGroupUsesNativeIndices(t)==(domain==0),@"height hook preserves actual group scope");
                    };
                    if(domain==0)CSGroupWithNativeIndices(t,run);else CSGroupWithDisplayIndices(t,run);
                }
            }
        }
        Check(t.queries==0 && t.reloads==0 && t.originalCalls==56,@"all height callbacks invoke original exactly once and never query/reload");
        UITableView *other=Table();other.throwsOnQuery=YES;
        Check(hooks[page][0](owner,other,0)==7 && hooks[page][1](owner,other,0)==7,@"height hooks preserve non-owner table unchanged without queries");
    }
    Configure();
}
static void RendererTests(void) {
    UIView *view=View(UIView.class,CGRectZero);UIColor *color=UIColor.whiteColor;
    for(NSUInteger role=0;role<4;role++) {
        BOOL first=role==0 || role==3,last=role==2 || role==3;
        CSListApplyCardBackground(view,CGRectMake(15,0,352,60),10,first,last,color);
        Check(Rounded(view,CGPointMake(1,1))==!first && Rounded(view,CGPointMake(1,59))==!last,@"single/first/middle/last corner paths");
        CAShapeLayer *mask=(id)view.layer.mask;CGPathRef path=mask.path;
        CSListApplyCardBackground(view,view.frame,10,first,last,color);
        Check(view.layer.mask==mask && mask.path==path,@"same shape reuses mask and path");
        view.layer.mask=nil;view.layer.cornerRadius=0;view.layer.masksToBounds=NO;view.backgroundColor=UIColor.clearColor;mask.frame=CGRectZero;view.userInteractionEnabled=YES;
        CSListApplyCardBackground(view,CGRectMake(15,0,352,60),10,first,last,color);
        Check(view.layer.mask==mask && CGRectEqualToRect(mask.frame,CGRectMake(0,0,352,60)) && view.layer.masksToBounds && [view.backgroundColor isEqual:color] && !view.userInteractionEnabled,@"actual mask/frame/radius/color/interaction resets repaired");
    }
    CAShapeLayer *mask=(id)view.layer.mask;mask.frame=CGRectZero;
    CSListApplyCardBackground(view,view.frame,10,YES,YES,color);Check(mask.frame.size.width==352,@"mask frame alone is repaired without other changes");
    CSListApplyCardBackground(view,CGRectMake(15,0,400,60),12,YES,YES,color);Check(((CAShapeLayer *)view.layer.mask).path!=NULL && view.frame.size.width==400,@"width and radius changes repair geometry");
    CGRect old=view.frame;CSListApplyCardBackground(view,CGRectMake(0,0,NAN,0),10,YES,YES,color);Check(CGRectEqualToRect(old,view.frame),@"invalid geometry is ignored");
}
static void GroupRegionBackgroundTests(void) {
    CSListCornerConfiguration *configuration=[[CSListCornerConfiguration alloc] initWithDefaults:[MemoryDefaults new]];
    UIView *region=View(UIView.class,CGRectMake(0,0,390,52));
    UIView *background=View(UIView.class,CGRectZero);
    CGRect tabFrame=CGRectMake(4,3,55,46);
    UIView *tab=View(UIView.class,tabFrame);
    [region addSubview:background];
    [region addSubview:tab];
    UIColor *color=[UIColor colorWithRed:.2 green:.3 blue:.4 alpha:.5];
    CGRect regionBounds=CGRectMake(2,3,390,52);

    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && [background.backgroundColor isEqual:color] &&
          !background.hidden && !background.layer.mask && !background.userInteractionEnabled,
          @"group background fills its existing bounds when list corners are disabled");
    [configuration saveEnabled:YES];
    [configuration saveNumber:12 forKey:kListCornerRadiusKey];
    [configuration saveNumber:18 forKey:kListLeftMarginKey];
    [configuration saveNumber:26 forKey:kListRightMarginKey];
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) &&
          Near(background.layer.cornerRadius,12) && !Rounded(background,CGPointMake(1,1)) &&
          !Rounded(background,CGPointMake(345,51)),
          @"group background follows the configured left and right insets and rounds all corners");

    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@50,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) && Near(background.layer.cornerRadius,13),
          @"the custom ratio overrides only the list radius and retains the card margins");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@0,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) && !background.layer.mask && Near(background.layer.cornerRadius,0),
          @"zero percent uses a rectangular group background inside the card margins");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,color);
    Check(Near(background.layer.cornerRadius,12), @"clearing the override restores the list radius");
    CAShapeLayer *mask=(id)background.layer.mask;
    CGPathRef path=mask.path;
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,UIColor.whiteColor);
    Check(background.layer.mask==mask && mask.path==path && [background.backgroundColor isEqual:UIColor.whiteColor],
          @"color changes reuse the existing mask and path");
    [configuration saveNumber:30 forKey:kListCornerRadiusKey];
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,48,16),configuration.snapshot,nil,color);
    Check(!background.hidden && Near(background.frame.size.width,4) && Near(background.layer.cornerRadius,2),
          @"narrow group backgrounds clamp the radius to the physical content");
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,30,16),configuration.snapshot,nil,color);
    Check(background.hidden,@"group background is hidden when insets consume all the width");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil);
    Check(background.hidden,@"clearing the group background color hides only its background");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,color);
    Check(!background.hidden && Near(background.layer.cornerRadius,26) && background.layer.mask==mask,
          @"valid bounds and color restore the rounded background");

    [configuration saveEnabled:NO];
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && !background.layer.mask &&
          !background.layer.masksToBounds && Near(background.layer.cornerRadius,0),
          @"disabling list corners restores the rectangular group background");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@100,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && Near(background.layer.cornerRadius,26),
          @"custom rounding works at full width when list corners are off");
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,11,52),configuration.snapshot,@100,color);
    Check(Near(background.layer.cornerRadius,5.5), @"the shortest side determines the maximum in narrow bounds");
    Check(CGRectEqualToRect(tab.frame,tabFrame) && tab.userInteractionEnabled &&
          !tab.layer.mask && !region.layer.mask && region.subviews.firstObject==background,
          @"background changes leave the group container and interactive content untouched");
}
static CSGroupRow *CardRow(NSUInteger row,NSString *name) {
    return [[CSGroupRow alloc] initWithNativePath:Path(row,0) userName:name kind:CSGroupRowKindSession category:CSGroupRowCategoryGroup top:NO unreadCount:0 redDot:NO];
}
static void OwnershipAndSessionTests(void) {
    UITableView *t=Table();id owner=Owner(CSListCornerPageSession,t);UITableViewCell *c=Cell(t,0,0);
    t.window=[UIWindow new];
    UIView *item=View(MainFrameItemView.class,c.bounds);item.backgroundColor=UIColor.whiteColor;[c.contentView addSubview:item];
    UIView *banner=View(MFBannerBtn.class,CGRectMake(0,0,390,44));[c.contentView addSubview:banner];
    UIView *unrelated=View(UIView.class,CGRectMake(4,3,10,10));unrelated.backgroundColor=UIColor.whiteColor;[c.contentView addSubview:unrelated];
    CSListCornerSessionDecorate(c,t,c.path,owner);UIView *bg=Background(c);
    Check(bg.frame.origin.x==15 && bg.frame.size.width==352 && banner.frame.size.width==352 && item.backgroundColor.alpha==0,@"session card/banner geometry and known native background preserved");
    Check(unrelated.backgroundColor.alpha==1 && !unrelated.layer.mask && !c.layer.mask && !c.contentView.layer.mask,@"unrelated subviews and menu-bearing containers stay intact");
    NSUInteger reads=FixtureDefaults.reads;CSListCornerSessionDecorate(c,t,c.path,owner);Check(reads==FixtureDefaults.reads && Background(c)==bg,@"one operation uses immutable cached configuration and owned background");
    CGRect native=CGRectMake(15,0,999,60);CGRect adjusted=CSListCornerSessionItemFrame(item,native);
    Check(adjusted.origin.x==15 && adjusted.size.width==352,@"MainFrame width repaired even when left margin already correct");
    UIView *fake=View(FakeMainFrameItemView.class,native);[c.contentView addSubview:fake];Check(CSListCornerSessionItemFrame(fake,native).size.width==352,@"Fake item uses same native nominal width");
    c.contentView.frame=CGRectMake(-80,0,390,60);CSListCornerSessionDecorate(c,t,c.path,owner);Check(bg.frame.origin.x==15,@"swipe translation remains native while card moves locally with content");
    UIView *replacement=View(UIView.class,CGRectMake(0,0,450,70));c.contentView=replacement;[c addSubview:replacement];CSListCornerSessionDecorate(c,t,c.path,owner);
    Check(Background(c)!=bg && bg.superview==nil && Background(c).superview==replacement && Background(c).frame.size.width==412,@"replacement actual content gets fresh owned background and new width");
    UITableView *search=Table();search.responder=owner;UITableViewCell *sc=Cell(search,0,0);search.throwsOnQuery=YES;
    CSListCornerSessionDecorate(sc,search,sc.path,owner);Check(search.queries==0 && sc.contentView.subviews.count==0,@"same owner/class search table is excluded");
    CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.active=YES;adapter.projection=[ProjectionFixture new];adapter.projection.sections=@[@[CardRow(1,@"B"),CardRow(3,@"D")]];adapter.nativeToDisplay=@{Path(1,0):Path(0,0),Path(3,0):Path(1,0)};t.groupAdapter=adapter;t.throwsOnQuery=YES;
    CSGroupWithNativeIndices(t,^{CSListCornerSessionDecorate(c,t,Path(3,0),owner);Check(Rounded(Background(c),CGPointMake(1,1)) && !Rounded(Background(c),CGPointMake(1,69)),@"real group role lookup maps native D to display last role");});
    CSGroupWithDisplayIndices(t,^{CSListCornerSessionDecorate(c,t,Path(0,0),owner);Check(!Rounded(Background(c),CGPointMake(1,1)) && Rounded(Background(c),CGPointMake(1,69)),@"real group lookup respects display index scope");});
    NSUInteger queries=t.queries;CGRect before=Background(c).frame;
    CSGroupWithNativeIndices(t,^{CSListCornerSessionDecorate(c,t,Path(2,0),owner);});
    Check(t.queries==queries && CGRectEqualToRect(Background(c).frame,before),@"active-invalid group path cannot fall through to native row guessing");
    t.throwsOnQuery=NO;adapter.active=NO;
    ReentrantContentCell *reentrant=[[ReentrantContentCell alloc] initWithFrame:CGRectMake(0,0,390,60)];reentrant.contentView.frame=reentrant.bounds;[t addSubview:reentrant];
    __weak ReentrantContentCell *weakCell=reentrant;
    __block NSUInteger visits=0;reentrant.onContent=^{visits++;CSListCornerSessionDecorate(weakCell,t,Path(0,0),owner);};
    CSListCornerSessionDecorate(reentrant,t,Path(0,0),owner);Check(visits==1,@"per-cell guard blocks contentView-triggered decoration recursion");reentrant.onContent=nil;
    Check(!CSListCornerBeginOperation(nil),@"nil guard is safe");Check(CSListCornerBeginOperation(c) && !CSListCornerBeginOperation(c),@"reentry guard is per object");CSListCornerEndOperation(c);Check(CSListCornerBeginOperation(c),@"guard releases after operation");CSListCornerEndOperation(c);
}
static void ContactsDiscoverMoreTests(void) {
    UITableView *contacts=Table();Owner(CSListCornerPageContacts,contacts);contacts.rows=@[@0,@1];UITableViewCell *c=Cell(contacts,0,1);
    UIView *wrapper=View(UIView.class,CGRectMake(15,0,352,60)),*item=View(ContactsItemView.class,CGRectMake(0,0,352,60));[wrapper addSubview:item];[c.contentView addSubview:wrapper];
    HookNewContactsItemCellLayout(c);Check(item.frame.origin.x==0 && item.frame.size.width==352 && !Rounded(Background(c),CGPointMake(1,1)) && !Rounded(Background(c),CGPointMake(1,59)),@"contacts first-four merge bounds to actual two sections and nested content avoids double inset");
    __block NSUInteger queryReentries=0;
    __weak UITableViewCell *weakContactsCell=c;
    contacts.onQuery=^{ queryReentries++;HookNewContactsItemCellLayout(weakContactsCell); };
    HookNewContactsItemCellLayout(c);contacts.onQuery=nil;
    Check(queryReentries>0 && queryReentries<8,@"layout guard covers indexPath and row queries that synchronously reenter layout");
    NSUInteger q=contacts.queries;HookNewContactsItemCellLayout(c);Check(item.frame.origin.x==0 && contacts.queries>q,@"contacts repeated layout is stable");
    UITableView *discover=Table();id discoverOwner=Owner(CSListCornerPageDiscover,discover);UITableViewCell *d=Cell(discover,1,0);
    UILabel *label=(id)View(UILabel.class,CGRectMake(68,20,100,20));UIView *badge=View(MMBadgeView.class,CGRectMake(180,22,9,9));MMUIView *native=(id)View(MMUIView.class,d.bounds);native.backgroundColor=UIColor.whiteColor;d->m_subContentView=native;
    [d.contentView addSubview:native];[d.contentView addSubview:label];[d.contentView addSubview:badge];
    HookMMTableViewCellLayout(d);Check(badge.frame.origin.x==195 && label.frame.origin.x==83 && native.backgroundColor.alpha==0,@"discover direct badge native spacing and owned opaque content role");
    CGRect badgeFrame=badge.frame;for(NSUInteger n=0;n<20;n++)HookMMTableViewCellLayout(d);Check(CGRectEqualToRect(badge.frame,badgeFrame),@"discovery badge never drifts across repeated decoration");
    d.contentView.frame=CGRectMake(0,0,450,60);CSListCornerDiscoverDecorate(d,discover,d.path,discoverOwner);Check(label.frame.size.width==100 && badge.frame.origin.x==195,@"discover width change preserves native title size and attached badge spacing");
    UITableViewCell *nestedCell=Cell(discover,0,1);
    MMUIView *nested=(id)View(MMUIView.class,nestedCell.bounds);nestedCell->m_subContentView=nested;
    UIView *nestedIcon=View(UIImageView.class,CGRectMake(16,10,24,24)),*nestedTitle=View(UILabel.class,CGRectMake(52,10,150,20)),*rich=View(RichTextView.class,CGRectMake(300,10,40,20));
    for(UIView *v in @[nestedIcon,nestedTitle,rich])[nested addSubview:v];[nestedCell.contentView addSubview:nested];
    HookMMTableViewCellLayout(nestedCell);CGRect nestedFrame=nested.frame,richFrame=rich.frame;
    HookMMTableViewCellLayout(nestedCell);
    Check(nested.frame.origin.x==0 && nested.frame.size.width==390 && nestedIcon.frame.origin.x==31 && nestedTitle.frame.origin.x==67 && rich.frame.origin.x==277,@"discover wrapper keeps its coordinate system while content respects both card edges");
    Check(CGRectEqualToRect(nested.frame,nestedFrame) && CGRectEqualToRect(rich.frame,richFrame),@"nested discovery content remains idempotent");
    // Screenshot regression: a left title plus long unread text, avatar and its dot.
    UITableViewCell *unread=Cell(discover,0,1);
    UIView *leftIcon=View(UIImageView.class,CGRectMake(16,18,24,24));
    UILabel *leftTitle=(id)View(UILabel.class,CGRectMake(56,20,54,20));leftTitle.tag=1011;
    UIView *hint=View(UIView.class,CGRectMake(130,14,220,32));hint.autoresizesSubviews=YES;
    UIView *hintText=View(UILabel.class,CGRectMake(0,6,178,20));
    UIView *avatarHint=View(UIImageView.class,CGRectMake(188,0,32,32));
    UIView *avatarDot=View(MMBadgeView.class,CGRectMake(214,-3,8,8));avatarDot.tag=4011;
    for(UIView *v in @[hintText,avatarHint,avatarDot])[hint addSubview:v];
    UIView *arrow=View(UIImageView.class,CGRectMake(366,24,8,12));
    for(UIView *v in @[hint,leftTitle,arrow,leftIcon])[unread.contentView addSubview:v];
    HookMMTableViewCellLayout(unread);
    Check(CGRectGetMinX(hint.frame)>=CGRectGetMaxX(leftTitle.frame)+8,@"long unread composite stays outside title even when its native origin is in left half");
    Check(Near(hint.frame.origin.x+CGRectGetMaxX(avatarHint.frame),327) && Near(arrow.frame.origin.x,343),@"unread avatar and accessory preserve native right spacing with asymmetric insets");
    Check(Near(avatarDot.frame.origin.x-avatarHint.frame.origin.x,26) && avatarDot.frame.origin.y==-3 && avatarDot.backgroundColor==nil,@"avatar dot preserves its native attachment, vertical position and paint");
    Check(hintText.frame.size.width<178 && hintText.frame.origin.x==0 && leftTitle.frame.size.width==54,@"only colliding unread text yields space; title and images retain native size");
    CGRect hf=hint.frame,tf=hintText.frame,af=avatarHint.frame,df=avatarDot.frame;
    NSUInteger hintInvalidations=hint.layoutInvalidations;
    for(NSUInteger n=0;n<20;n++)HookMMTableViewCellLayout(unread);
    Check(CGRectEqualToRect(hint.frame,hf) && CGRectEqualToRect(hintText.frame,tf) && CGRectEqualToRect(avatarHint.frame,af) && CGRectEqualToRect(avatarDot.frame,df) && hint.layoutInvalidations==hintInvalidations && hint.autoresizesSubviews,@"composite unread layout is idempotent without repeated layout invalidation");
    // Native relayout/reuse replaces a long hint with a shorter, wider-screen result.
    unread.contentView.frame=CGRectMake(0,0,450,60);hint.frame=CGRectMake(260,14,150,32);
    hintText.frame=CGRectMake(0,6,108,20);avatarHint.frame=CGRectMake(118,0,32,32);avatarDot.frame=CGRectMake(144,-3,8,8);arrow.frame=CGRectMake(426,24,8,12);
    HookMMTableViewCellLayout(unread);
    Check(hint.frame.origin.x==237 && hint.frame.size.width==150 && hintText.frame.size.width==108 && avatarHint.frame.origin.x==118 && arrow.frame.origin.x==403,@"native width and content updates replace the old unread baseline");
    UITableViewCell *flat=Cell(discover,0,1);
    UILabel *flatTitle=(id)View(UILabel.class,CGRectMake(56,20,54,20));flatTitle.tag=1012;
    UIView *flatText=View(RichTextView.class,CGRectMake(130,20,160,20));
    UIView *flatAvatar=View(UIImageView.class,CGRectMake(300,14,32,32));
    UIView *flatDot=View(MMBadgeView.class,CGRectMake(328,11,8,8));flatDot.tag=4012;
    for(UIView *v in @[flatText,flatAvatar,flatDot,flatTitle])[flat.contentView addSubview:v];
    HookMMTableViewCellLayout(flat);
    Check(CGRectGetMinX(flatText.frame)>=CGRectGetMaxX(flatTitle.frame)+8 && CGRectGetMaxX(flatText.frame)==267 && flatAvatar.frame.origin.x==277 && flatDot.frame.origin.x==305,@"flat rich unread text, avatar and image-subclass badge keep distinct roles");
    UIView *leftOverhang=View(MMBadgeView.class,CGRectMake(-3,-2,8,8));[hint addSubview:leftOverhang];
    HookMMTableViewCellLayout(unread);
    Check(leftOverhang.frame.origin.x==-3 && leftOverhang.frame.origin.y==-2,@"noncolliding composite preserves native overhanging badge coordinates");
    UITableViewCell *unknown=Cell(discover,0,1);
    UIView *unknownContent=View(TextStateProfileCardContentView.class,CGRectMake(120,10,230,40));
    UILabel *unknownTitle=(id)View(UILabel.class,CGRectMake(56,20,54,20));unknownTitle.tag=1010;
    [unknown.contentView addSubview:unknownTitle];[unknown.contentView addSubview:unknownContent];
    CGRect originalTitle=unknownTitle.frame,originalUnknown=unknownContent.frame;
    HookMMTableViewCellLayout(unknown);
    Check(CGRectEqualToRect(unknownTitle.frame,originalTitle) && CGRectEqualToRect(unknownContent.frame,originalUnknown) && Background(unknown),@"unknown overflowing custom composite keeps native geometry atomically while background remains rounded");
    UITableViewCell *noTitle=Cell(discover,0,1);UIView *orphan=View(UIImageView.class,CGRectMake(250,10,32,32));[noTitle.contentView addSubview:orphan];
    HookMMTableViewCellLayout(noTitle);Check(orphan.frame.origin.x==250,@"unrecognized discovery row has no guessed image role");
    flatDot.hidden=YES;flatDot.alpha=.4;HookMMTableViewCellLayout(flat);
    Check(flatDot.hidden && Near(flatDot.alpha,.4) && flatDot.frame.origin.y==11,@"native unread visibility and alpha remain authoritative");
    UITableView *more=Table();id moreOwner=Owner(CSListCornerPageMore,more);UITableViewCell *m=Cell(more,0,1);
    UIImageView *icon=(id)View(UIImageView.class,CGRectMake(16,10,24,24));UILabel *title=(id)View(UILabel.class,CGRectMake(52,10,150,20));[m.contentView addSubview:icon];[m.contentView addSubview:title];
    CSListCornerMoreDecorate(m,more,m.path,moreOwner);Check(icon.frame.origin.x==31 && title.frame.origin.x==67 && Background(m).frame.size.width==352,@"More keeps its direct icon/title formula");
    // Global cell hooks must not query any table in disabled or non-target layouts.
    for(UITableView *table in @[contacts,discover,more]) {
        UITableViewCell *cell=Cell(table,0,0);NSUInteger queriesBefore=table.queries;table.throwsOnQuery=YES;[FixtureConfiguration saveEnabled:NO];
        HookMMTableViewCellLayout(cell);HookNewContactsItemCellLayout(cell);Check(table.queries==queriesBefore,@"disabled global layout executes without a row query");table.throwsOnQuery=NO;
    }
    Configure();UITableView *other=Table();Owner(CSListCornerPageSession,other);UITableViewCell *otherCell=Cell(other,0,0);other.throwsOnQuery=YES;HookMMTableViewCellLayout(otherCell);HookNewContactsItemCellLayout(otherCell);Check(other.queries==0,@"enabled global layout excludes unrelated owned table before query");
    UIView *header=View(MMUIButton.class,CGRectMake(0,0,390,200));header.backgroundColor=[UIColor colorWithRed:.8 green:.7 blue:.6 alpha:1];more.tableHeaderView=header;[more addSubview:header];
    UIView *avatar=View(MMHeadImageView.class,CGRectMake(0,10,60,60)),*name=View(MMCPLabel.class,CGRectMake(80,10,200,24)),*status=View(TextStatePublishEntryButton.class,CGRectMake(90,75,64,25)),*topic=View(TextStateFriendTopicButton.class,CGRectMake(90,75,50,25)),*detail=View(TextStateProfileCardContentView.class,CGRectMake(0,110,390,80)),*qr=View(MMUIButton.class,CGRectMake(350,30,20,20));
    for(UIView *v in @[avatar,name,status,topic,detail,qr])[header addSubview:v];
    CSListCornerMoreDecorateHeader(header);UIView *bg=CSListCornerOwnedBackground(header);
    Check(header.frame.origin.x==15 && header.frame.size.width==352 && avatar.frame.origin.x==16 && name.frame.origin.x==92 && status.frame.origin.x==92 && topic.frame.origin.x==164,@"More profile native avatar/title/status formulas retained");
    Check(header.backgroundColor.alpha==0 && Near(bg.backgroundColor.red,.8) && !header.layer.mask && !detail.layer.mask && qr.userInteractionEnabled && !bg.userInteractionEnabled,@"profile preserves native color/status/touch targets and rounds only plugin background");
    NSUInteger invalidations=header.layoutInvalidations;for(NSUInteger n=0;n<20;n++)CSListCornerMoreDecorateHeader(header);Check(header.layoutInvalidations==invalidations && topic.frame.origin.x==164,@"profile normal layout invalidation remains bounded and buttons do not drift");
    header.frame=CGRectMake(0,0,390,240);bg.layer.mask=nil;header.backgroundColor=UIColor.whiteColor;CSListCornerMoreDecorateHeader(header);Check(header.frame.size.height==240 && header.frame.size.width==352 && bg.layer.mask && bg.backgroundColor.red==1,@"profile native width/height/color/mask reset repaired while preserving expanded height");
    more.frame=CGRectMake(0,0,500,700);CSListCornerMoreDecorateHeader(header);Check(header.frame.size.width==462 && detail.frame.size.width==462 && detail.frame.size.height==80,@"profile uses actual container width and preserves status-detail height");
    UIView *ordinary=View(MMUIButton.class,CGRectMake(0,0,120,44));[other addSubview:ordinary];Check(CGRectEqualToRect(CSListCornerMoreHeaderFrame(ordinary,ordinary.frame),ordinary.frame),@"ordinary MMUIButton never becomes a profile card");
}
static void ReviewCompatibilityTests(void) {
    Configure();
    UITableView *more=Table();Owner(CSListCornerPageMore,more);
    UIView *header=View(MMUIButton.class,CGRectMake(0,0,390,200));
    more.tableHeaderView=header;[more addSubview:header];
    for(Class cls in @[TextStateProfileCardContentView.class,MMUIView.class]) {
        UIView *detail=View(cls,CGRectMake(0,110,390,0));detail.alpha=.65;detail.hidden=NO;[header addSubview:detail];
        CSListCornerMoreDecorateHeader(header);
        Check(!detail.hidden && Near(detail.alpha,.65) && detail.frame.size.height==0,@"zero-height native state content retains its own visibility and height");
        // Native expansion changes the actual business content, not merely the outer header.
        detail.frame=CGRectMake(0,110,390,80);
        CSListCornerMoreDecorateHeader(header);
        Check(!detail.hidden && Near(detail.alpha,.65) && detail.frame.size.height==80 && detail.frame.size.width==352,@"collapsed state content expands with native visibility, opacity and height preserved");
        detail.hidden=YES;detail.alpha=.35;detail.frame=CGRectMake(0,110,390,0);
        CSListCornerMoreDecorateHeader(header);
        Check(detail.hidden && Near(detail.alpha,.35) && detail.frame.size.height==0,@"native-hidden collapsed status retains its original opacity");
        detail.hidden=NO;detail.frame=CGRectMake(0,110,390,120);
        CSListCornerMoreDecorateHeader(header);
        Check(!detail.hidden && Near(detail.alpha,.35) && detail.frame.size.height==120,@"native unhide after collapse remains visible without plugin alpha suppression");
        [detail removeFromSuperview];
    }
    UIView *line=View(UIView.class,CGRectMake(0,0,390,.5));[header addSubview:line];
    CSListCornerMoreDecorateHeader(header);
    Check(line.hidden && line.alpha==0,@"exact UIView separator keeps the established thin-line hiding behavior");
    [FixtureConfiguration saveEnabled:NO];
    UITableView *session=Table();id owner=Owner(CSListCornerPageSession,session);session.backgroundView=[UIView new];
    session.backgroundColor=UIColor.clearColor;session.backgroundView.backgroundColor=UIColor.whiteColor;
    session.showsVerticalScrollIndicator=YES;session.separatorStyle=(UITableViewCellSeparatorStyle)99;
    UITableViewCell *cell=Cell(session,0,0);UIView *item=View(MainFrameItemView.class,cell.bounds);[cell.contentView addSubview:item];
    session.throwsOnQuery=YES;
    CSListCornerPrepareTable(owner,CSListCornerPageSession,YES);
    Check([session.backgroundColor isEqual:[FixtureConfiguration.snapshot backgroundForStyle:session.traitCollection.userInterfaceStyle]],@"disabled session appearance still applies configured background");
    Check([session.backgroundView.backgroundColor isEqual:session.backgroundColor] && !session.showsVerticalScrollIndicator,@"disabled session appearance matches viewport background and preserves hidden scroll indicator");
    Check(session.separatorStyle==(UITableViewCellSeparatorStyle)99 && session.queries==0,@"disabled session preparation changes only existing appearance properties without querying table data");
    CGRect nativeFrame=item.frame;NSUInteger contentSubviews=cell.contentView.subviews.count;
    CSListCornerSessionDecorate(cell,session,cell.path,owner);
    HookMMTableViewCellLayout(cell);HookNewContactsItemCellLayout(cell);
    Check(CGRectEqualToRect(CSListCornerSessionItemFrame(item,nativeFrame),nativeFrame) && cell.contentView.subviews.count==contentSubviews && session.queries==0,@"disabled session cell and global layout decoration remain inactive with zero queries");
    UITableView *contacts=Table();id contactsOwner=Owner(CSListCornerPageContacts,contacts);contacts.backgroundColor=UIColor.whiteColor;contacts.showsVerticalScrollIndicator=YES;
    CSListCornerPrepareTable(contactsOwner,CSListCornerPageContacts,YES);
    Check([contacts.backgroundColor isEqual:UIColor.whiteColor] && contacts.showsVerticalScrollIndicator,@"disabled preparation exception is restricted to session appearance");
    Configure();
}
static void SessionViewportTests(void) {
    Configure();
    for(NSNumber *enabled in @[@NO,@YES]) for(NSNumber *count in @[@0,@3,@40]) {
        [FixtureConfiguration saveEnabled:enabled.boolValue];
        UITableView *table=Table();table.rows=@[count];id owner=Owner(CSListCornerPageSession,table);
        table.backgroundView=View(UIView.class,table.bounds);table.backgroundView.backgroundColor=CSListCornerCanvasColor();
        table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;
        CSListCornerPrepareTable(owner,CSListCornerPageSession,YES);
        Check([table.backgroundColor isEqual:table.backgroundView.backgroundColor] && [table.backgroundColor isEqual:enabled.boolValue ? CSListCornerCanvasColor() : UIColor.whiteColor],@"empty, short and long lists retain gray card canvas only when corners are enabled");
        Check(CGRectEqualToRect(table.backgroundView.frame,table.bounds),@"session viewport backing retains screen height instead of content height");
        if(count.unsignedIntegerValue && enabled.boolValue){
            UITableViewCell *last=Cell(table,count.integerValue-1,0);last.contentView.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;
            CSListCornerSessionDecorate(last,table,last.path,owner);
            Check([Background(last).backgroundColor isEqual:UIColor.whiteColor] && ![Background(last).backgroundColor isEqual:table.backgroundView.backgroundColor],@"white session card stays distinct from its gray canvas below the short list");
        }
        table.window=[UIWindow new];
        table.throwsOnQuery=YES;NSUInteger queries=table.queries;__block NSUInteger calls=0;
        HookSessionViewportLayout(owner,^{calls++;table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleDark;table.backgroundView=View(UIView.class,table.bounds);table.backgroundView.backgroundColor=CSListCornerCanvasColor();});
        Check(calls==1 && [table.backgroundColor isEqual:enabled.boolValue ? UIColor.blackColor : [FixtureConfiguration.snapshot backgroundForStyle:UIUserInterfaceStyleDark]] && [table.backgroundColor isEqual:table.backgroundView.backgroundColor],@"native layout updates replaced viewport and dark theme even with zero cells");
        for(NSUInteger n=0;n<8;n++)HookSessionViewportLayout(owner,^{});
        Check(table.queries==queries && table.reloads==0 && table.layoutInvalidations==0,@"viewport color repair needs no list query, reload or scheduled layout");
        HookSessionViewportLayout(owner,^{table.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;table.backgroundView=nil;});
        Check(!table.backgroundView && [table.backgroundColor isEqual:enabled.boolValue ? CSListCornerCanvasColor() : UIColor.whiteColor],@"light theme retains configured canvas/flat mode without inventing a background container");
    }
    Configure();
}
static void SessionFirstLayoutTests(void) {
    Configure();
    for(NSUInteger fake=0;fake<2;fake++) {
        void (*layout)(id,void (^)(void))=fake ? HookFakeMainFrameCellLayout : HookNewMainFrameCellLayout;
        UITableView *table=Table();id owner=Owner(CSListCornerPageSession,table);
        table.window=[UIWindow new];
        for(NSUInteger role=0;role<4;role++) {
            table.rows=role==3 ? @[@1] : @[@3];
            NSInteger row=role==0 || role==3 ? 0 : (role==1 ? 1 : 2);
            UITableViewCell *cell=Cell(table,row,0);cell.contentView.frame=CGRectMake(0,0,390,44);
            CSListCornerSessionDecorate(cell,table,cell.path,owner);
            UIView *background=Background(cell);Check(background.frame.size.height==44,@"fixture reproduces a card drawn before native final row height");
            table.throwsOnQuery=YES;NSUInteger queries=table.queries;
            __block NSUInteger originalCalls=0;
            layout(cell,^{originalCalls++;cell.frame=CGRectMake(0,0,390,64);cell.contentView.frame=cell.bounds;});
            Check(originalCalls==1 && background.frame.size.height==64 && ((CAShapeLayer *)background.layer.mask).frame.size.height==64,@"real/fake cell final layout repairs card and mask to complete row height");
            Check(Rounded(background,CGPointMake(1,1))==!(role==0 || role==3) && Rounded(background,CGPointMake(1,63))==!(role==2 || role==3),@"layout keeps existing first/middle/last/single card corners");
            CAShapeLayer *mask=(id)background.layer.mask;CGPathRef path=mask.path;
            for(NSUInteger n=0;n<20;n++)layout(cell,^{});
            Check(Background(cell)==background && background.layer.mask==mask && mask.path==path && table.queries==queries && table.reloads==0 && cell.layoutInvalidations==0,@"layout repair reuses rendering state without row/path queries, refreshes or scheduled layouts");
            background.layer.mask=nil;layout(cell,^{});
            Check(background.layer.mask==mask,@"native mask reset is repaired without recomputing group roles");
            layout(cell,^{cell.contentView.frame=CGRectMake(-80,0,450,76);});
            Check(background.frame.origin.x==15 && background.frame.size.width==412 && background.frame.size.height==76 && cell.contentView.frame.origin.x==-80,@"width/height changes follow actual content coordinates and preserve swipe translation");
            UIView *oldContent=cell.contentView,*replacement=View(UIView.class,CGRectMake(0,0,450,76));
            layout(cell,^{cell.contentView=replacement;[cell addSubview:replacement];});
            Check(Background(cell)==background && background.superview==replacement && ![oldContent.subviews containsObject:background],@"first-layout actual content replacement retains only one correctly sized card");
            [FixtureConfiguration saveEnabled:NO];
            layout(cell,^{cell.contentView.frame=CGRectMake(0,0,450,90);});
            Check(background.superview==nil,@"disabling corners removes the existing card even without another cell delivery");
            Configure();table.throwsOnQuery=NO;
        }
        UITableViewCell *fresh=Cell(table,0,0);table.throwsOnQuery=YES;
        layout(fresh,^{});Check(fresh.contentView.subviews.count==0,@"layout with no established card does not invent a grouping role");
        UITableView *search=Table();search.responder=owner;search.throwsOnQuery=YES;
        UITableViewCell *searchCell=Cell(search,0,0);layout(searchCell,^{});
        Check(search.queries==0 && searchCell.contentView.subviews.count==0,@"session-class cells in search tables are excluded");
    }
    UITableView *grouped=Table();id groupOwner=Owner(CSListCornerPageSession,grouped);
    grouped.window=[UIWindow new];
    CSGroupListAdapter *adapter=[CSGroupListAdapter new];adapter.active=YES;adapter.projection=[ProjectionFixture new];adapter.projection.sections=@[@[CardRow(1,@"B"),CardRow(3,@"D")]];adapter.nativeToDisplay=@{Path(3,0):Path(1,0)};grouped.groupAdapter=adapter;
    UITableViewCell *groupCell=Cell(grouped,3,0);groupCell.contentView.frame=CGRectMake(0,0,390,44);grouped.throwsOnQuery=YES;
    CSGroupWithNativeIndices(grouped,^{CSListCornerSessionDecorate(groupCell,grouped,Path(3,0),groupOwner);});
    CSGroupWithDisplayIndices(grouped,^{HookNewMainFrameCellLayout(groupCell,^{groupCell.contentView.frame=CGRectMake(0,0,390,70);});});
    Check(grouped.queries==0 && Rounded(Background(groupCell),CGPointMake(1,1)) && !Rounded(Background(groupCell),CGPointMake(1,69)),@"layout outside native index scope preserves the established filtered-group last-row role");
    CGRect stable=Background(groupCell).frame;
    HookNewMainFrameCellLayout(groupCell,^{groupCell.contentView.frame=CGRectZero;});
    Check(CGRectEqualToRect(Background(groupCell).frame,stable),@"transient zero layout does not erase an existing card");
    ReentrantContentCell *reentrant=[[ReentrantContentCell alloc] initWithFrame:CGRectMake(0,0,390,60)];reentrant.contentView.frame=reentrant.bounds;[grouped addSubview:reentrant];
    CSGroupWithNativeIndices(grouped,^{CSListCornerSessionDecorate(reentrant,grouped,Path(3,0),groupOwner);});
    __weak ReentrantContentCell *weakCell=reentrant;__block NSUInteger visits=0;
    reentrant.onContent=^{visits++;CSListCornerRefreshSessionGeometry(weakCell);};
    CSListCornerRefreshSessionGeometry(reentrant);reentrant.onContent=nil;
    Check(visits==1,@"geometry repair guard blocks contentView-triggered recursive layout");
}
static void SessionGeometrySnapshotTests(void) {
    Configure();
    UITableView *table=Table();
    id owner=Owner(CSListCornerPageSession,table);
    table.window=[UIWindow new];
    UITableViewCell *cell=Cell(table,0,0);
    cell.separatorInset=(UIEdgeInsets){1,2,3,4};
    cell.layoutMargins=(UIEdgeInsets){5,6,7,8};
    cell.preservesSuperviewLayoutMargins=YES;
    cell.backgroundColor=UIColor.whiteColor;
    __block NSUInteger nativeLayouts=0;
    NSUInteger snapshots=FixtureConfiguration.snapshotCalls;
    HookFakeMainFrameCellLayout(cell,^{nativeLayouts++;});
    HookNewMainFrameCellLayout(cell,^{nativeLayouts++;});
    Check(FixtureConfiguration.snapshotCalls==snapshots,@"fresh native and fake cell layouts skip the configuration snapshot");
    Check(nativeLayouts==2 && cell.contentView.subviews.count==0,@"fresh cell layout runs both native callbacks and leaves native content intact");

    CSListCornerSessionDecorate(cell,table,cell.path,owner);
    UIView *card=CSListCornerExistingSessionBackground(cell);
    Check(card.superview==cell.contentView,@"normal display establishes an owned session card");
    [FixtureConfiguration saveEnabled:NO];
    snapshots=FixtureConfiguration.snapshotCalls;
    HookNewMainFrameCellLayout(cell,^{nativeLayouts++;});
    Check(FixtureConfiguration.snapshotCalls>snapshots && !card.superview,@"decorated cell reads disabled configuration and removes the owned card");
    Check(UIEdgeInsetsEqualToEdgeInsets(cell.separatorInset,(UIEdgeInsets){1,2,3,4}) &&
          UIEdgeInsetsEqualToEdgeInsets(cell.layoutMargins,(UIEdgeInsets){5,6,7,8}) &&
          cell.preservesSuperviewLayoutMargins && [cell.backgroundColor isEqual:UIColor.whiteColor],
          @"disabling the card restores the native margins, separator and paint");
    snapshots=FixtureConfiguration.snapshotCalls;
    HookNewMainFrameCellLayout(cell,^{nativeLayouts++;});
    Check(FixtureConfiguration.snapshotCalls==snapshots && nativeLayouts==4,@"subsequent native layout skips the snapshot after disable cleanup");

    Configure();
    CSListCornerSessionDecorate(cell,table,cell.path,owner);
    Check(CSListCornerExistingSessionBackground(cell).superview==cell.contentView,@"the same cell can be decorated again on display");
    CSListCornerRemoveSessionAppearance(cell);
    snapshots=FixtureConfiguration.snapshotCalls;
    HookNewMainFrameCellLayout(cell,^{nativeLayouts++;});
    Check(FixtureConfiguration.snapshotCalls==snapshots && nativeLayouts==5 && !CSListCornerExistingSessionBackground(cell),
          @"layout between reuse cleanup and display leaves the cell native and skips the snapshot");
}
static void ContactsCountFooterTests(void) {
    Configure();UITableView *table=Table();ContactsViewController *owner=Owner(CSListCornerPageContacts,table);
    UIView *footer=View(UIView.class,CGRectMake(0,900,390,50));footer.backgroundColor=UIColor.whiteColor;
    UILabel *label=(id)View(UILabel.class,CGRectMake(0,15,390,20));label.text=@"2 个朋友";label.backgroundColor=UIColor.whiteColor;
    __block NSUInteger originals=0;
    table.throwsOnQuery=YES;
    // Run the extracted creation hook: decoration must follow native installation.
    HookContactsInitCount(owner,table,^{ originals++;table.tableFooterView=footer;[footer addSubview:label];owner->m_countLabel=label; });
    Check(originals==1 && [footer.backgroundColor isEqual:CSListCornerCanvasColor()] && label.backgroundColor.alpha==0,@"count footer creation preserves original callback and replaces the native white paint");
    Check(table.tableFooterView==footer && CGRectEqualToRect(footer.frame,CGRectMake(0,900,390,50)) && CGRectEqualToRect(label.frame,CGRectMake(0,15,390,20)) && [label.text isEqual:@"2 个朋友"],@"count footer identity, height, label geometry and displayed count remain native");
    UIView *sibling=View(UIView.class,CGRectMake(0,0,20,20));sibling.backgroundColor=UIColor.whiteColor;[footer addSubview:sibling];
    HookContactsCountLayout(owner,^{ originals++;footer.backgroundColor=UIColor.whiteColor;label.text=@"3 个朋友"; });
    Check(originals==2 && [footer.backgroundColor isEqual:CSListCornerCanvasColor()] && [label.text isEqual:@"3 个朋友"] && [sibling.backgroundColor isEqual:UIColor.whiteColor],@"native refresh/layout repaints footer without touching count or unrelated subviews");
    for(NSUInteger n=0;n<20;n++)HookContactsCountLayout(owner,^{ originals++; });
    Check(table.queries==0 && table.reloads==0 && footer.layoutInvalidations==0,@"footer repair performs no row query, reload or layout request");
    footer.hidden=YES;label.alpha=.4;CSListCornerContactsDecorateCountFooter(owner);
    Check(footer.hidden && Near(label.alpha,.4) && footer.userInteractionEnabled,@"count footer visibility, alpha and hit testing remain native");
    UIView *replacement=View(UIView.class,CGRectMake(0,900,450,70));replacement.backgroundColor=UIColor.whiteColor;table.tableFooterView=replacement;
    HookContactsCountLayout(owner,^{ originals++; });
    Check([replacement.backgroundColor isEqual:UIColor.whiteColor],@"replacement footer with stale count label is not modified");
    UILabel *newLabel=(id)View(UILabel.class,CGRectMake(0,20,450,30));newLabel.text=@"0 个朋友";[replacement addSubview:newLabel];owner->m_countLabel=newLabel;
    HookContactsCountLayout(owner,^{ originals++; });
    Check([replacement.backgroundColor isEqual:CSListCornerCanvasColor()] && replacement.frame.size.height==70 && [newLabel.text isEqual:@"0 个朋友"],@"replacement count footer supports empty count and wider/taller native layout");
    [FixtureConfiguration saveEnabled:NO];replacement.backgroundColor=UIColor.whiteColor;newLabel.backgroundColor=UIColor.whiteColor;
    HookContactsCountLayout(owner,^{ originals++; });
    Check([replacement.backgroundColor isEqual:UIColor.whiteColor] && [newLabel.backgroundColor isEqual:UIColor.whiteColor],@"disabled rounding leaves count footer paint untouched");
    Configure();UITableView *other=Table();id otherOwner=Owner(CSListCornerPageDiscover,other);other.tableFooterView=replacement;
    CSListCornerContactsDecorateCountFooter(otherOwner);
    Check([replacement.backgroundColor isEqual:UIColor.whiteColor],@"other page footer is excluded");
    HookContactsInitCount(owner,other,^{ originals++; });
    Check([replacement.backgroundColor isEqual:UIColor.whiteColor],@"count creation hook excludes a non-owned table argument");
    owner->m_countLabel=nil;CSListCornerContactsDecorateCountFooter(owner);
    Check([replacement.backgroundColor isEqual:UIColor.whiteColor],@"missing private label safely preserves the native footer");
    table.tableFooterView=nil;CSListCornerContactsDecorateCountFooter(owner);
}
static void ScreenshotRegressionTests(void) {
    Configure();
    UITableView *contacts=Table();id owner=Owner(CSListCornerPageContacts,contacts);
    MMTableSectionHeaderView *section=(id)View(MMTableSectionHeaderView.class,CGRectMake(0,0,390,44));
    section.contentView.frame=section.bounds;section.contentView.backgroundColor=UIColor.whiteColor;
    section.backgroundView=View(UIView.class,section.bounds);section.backgroundView.backgroundColor=UIColor.whiteColor;[section addSubview:section.backgroundView];
    section.backgroundImageView=(id)View(UIImageView.class,section.bounds);section.backgroundImageView.image=[NSObject new];
    section.starImageView=(id)View(UIImageView.class,CGRectMake(16,14,16,16));id starImage=[NSObject new];section.starImageView.image=starImage;
    section.titleLabel=(id)View(UILabel.class,CGRectMake(40,10,200,24));
    section.topLineView=View(UIView.class,CGRectMake(0,0,390,.5));section.bottomLineView=View(UIView.class,CGRectMake(0,43.5,390,.5));
    for(UIView *view in @[section.backgroundImageView,section.starImageView,section.titleLabel,section.topLineView,section.bottomLineView])[section.contentView addSubview:view];
    contacts.throwsOnQuery=YES;
    Check(CSListCornerSectionView(owner,contacts,section,4,CSListCornerPageContacts,NO)==section,@"contacts keeps original star/letter header and native identity");
    Check([section.contentView.backgroundColor isEqual:CSListCornerCanvasColor()] && [section.backgroundView.backgroundColor isEqual:CSListCornerCanvasColor()],@"star and alphabet header content/background surfaces match canvas");
    Check(!section.backgroundImageView.image && [section.backgroundImageView.backgroundColor isEqual:CSListCornerCanvasColor()],@"opaque header background image no longer covers canvas");
    Check(section.starImageView.image==starImage && !section.starImageView.hidden && !section.titleLabel.hidden,@"header star and title remain native visible content");
    Check(section.topLineView.hidden && section.bottomLineView.hidden && contacts.queries==0,@"header known line roles hidden without table data queries");
    [contacts addSubview:section];section.backgroundImageView.image=[NSObject new];section.topLineView.hidden=NO;
    HookMMTableSectionHeaderViewLayout(section);
    Check(!section.backgroundImageView.image && section.topLineView.hidden && contacts.queries==0,@"native header relayout/reuse repairs paint and lines without querying data");
    [FixtureConfiguration saveEnabled:NO];id resetImage=[NSObject new];section.backgroundImageView.image=resetImage;section.topLineView.hidden=NO;
    HookMMTableSectionHeaderViewLayout(section);
    Check(section.backgroundImageView.image==resetImage && !section.topLineView.hidden,@"disabled section layout preserves native paint and line state");
    Configure();UITableView *unrelatedTable=Table();Owner(CSListCornerPageSession,unrelatedTable);[unrelatedTable addSubview:section];unrelatedTable.throwsOnQuery=YES;
    HookMMTableSectionHeaderViewLayout(section);
    Check(section.backgroundImageView.image==resetImage && !section.topLineView.hidden && unrelatedTable.queries==0,@"shared section class outside Contacts is untouched");
    contacts.footerLineVisible=YES;contacts.separatorStyle=(UITableViewCellSeparatorStyle)99;
    CSListCornerPrepareTable(owner,CSListCornerPageContacts,NO);
    Check(!contacts.footerLineVisible && contacts.separatorStyle==UITableViewCellSeparatorStyleNone,@"appearance repairs table separators and native extra footer line");
    Check(contacts.sectionIndexBackgroundColor && contacts.sectionIndexBackgroundColor.alpha==0 && contacts.sectionIndexTrackingBackgroundColor.alpha==0,@"alphabet index backgrounds are transparent on appearance");
    UIView *plainHeader=View(UIView.class,CGRectMake(0,0,390,44));
    UIView *plainPaint=View(UIView.class,plainHeader.bounds);plainPaint.backgroundColor=UIColor.whiteColor;
    UILabel *plainTitle=(id)View(UILabel.class,CGRectMake(16,10,200,24));plainTitle.backgroundColor=UIColor.whiteColor;
    UIView *plainLine=View(UIView.class,CGRectMake(0,43.5,390,.5));
    [plainHeader addSubview:plainPaint];[plainPaint addSubview:plainTitle];[plainPaint addSubview:plainLine];
    CSListCornerSectionView(owner,contacts,plainHeader,5,CSListCornerPageContacts,NO);
    Check([plainPaint.backgroundColor isEqual:CSListCornerCanvasColor()] && plainTitle.backgroundColor.alpha==0 && !plainTitle.hidden && plainLine.hidden,@"plain generated alphabet header surfaces and line are handled without removing title");
    contacts.throwsOnQuery=NO;
    UITableViewCell *cell=Cell(contacts,0,4);
    UIView *wrapper=View(MMUIView.class,cell.bounds);cell->m_subContentView=wrapper;[cell.contentView addSubview:wrapper];
    UIView *line=View(UIView.class,CGRectMake(52,59.5,338,.5));[wrapper addSubview:line];
    _UITableViewCellSeparatorView *namedLine=[[_UITableViewCellSeparatorView alloc] initWithFrame:CGRectMake(52,59.5,338,.5)];
    [cell.contentView addSubview:namedLine];
    UIView *zeroBusiness=View(TextStateProfileCardContentView.class,CGRectMake(0,60,390,0));[wrapper addSubview:zeroBusiness];
    UIView *progress=View(UIView.class,CGRectMake(52,25,300,.5));[wrapper addSubview:progress];
    CSListCornerContactsDecorate(cell,contacts,cell.path,owner);
    Check(line.hidden && namedLine.hidden,@"native thin edge line and nested UIKit separator are removed");
    Check(!zeroBusiness.hidden && !progress.hidden,@"zero-height business views and interior progress lines are preserved");
    NSUInteger writes=namedLine.visibilityWrites;
    HookMMTableViewCellLayout(cell);
    Check(namedLine.visibilityWrites==writes,@"a stable separator does not receive redundant visibility writes");
    namedLine.hidden=NO;namedLine.alpha=1;
    HookMMTableViewCellLayout(cell);
    Check(namedLine.hidden && namedLine.alpha==0,@"the next layout hides a separator restored by the native view");
    UITableView *more=Table();Owner(CSListCornerPageMore,more);UITableViewCell *moreCell=Cell(more,0,1);
    UIView *lateLine=View(UIView.class,CGRectMake(52,59.5,338,.5));[moreCell.contentView addSubview:lateLine];
    more.throwsOnQuery=YES;HookMMTableViewCellLayout(moreCell);
    Check(lateLine.hidden && more.queries==0,@"More late native layout repairs separators without querying row data");
    UIView *header=View(MMUIButton.class,CGRectMake(0,0,390,200));header.backgroundColor=UIColor.clearColor;more.tableHeaderView=header;[more addSubview:header];
    UIView *nativePaint=View(UIView.class,header.bounds);nativePaint.userInteractionEnabled=NO;nativePaint.backgroundColor=UIColor.whiteColor;[header addSubview:nativePaint];
    UIView *detail=View(TextStateProfileCardContentView.class,CGRectMake(0,120,390,80));detail.backgroundColor=UIColor.whiteColor;[header addSubview:detail];
    CSListCornerMoreDecorateHeader(header);UIView *card=CSListCornerOwnedBackground(header);
    Check(nativePaint.backgroundColor.alpha==0 && [card.backgroundColor isEqual:UIColor.whiteColor],@"opaque noninteractive profile backing paint moves into rounded plugin background");
    Check(!Rounded(card,CGPointMake(1,199)) && !header.layer.mask && !detail.layer.mask && !detail.hidden && detail.backgroundColor.alpha==1,@"profile bottom corner is cut while native status content retains its surface and visibility");
    for(NSUInteger n=0;n<10;n++)CSListCornerMoreDecorateHeader(header);
    Check([card.backgroundColor isEqual:UIColor.whiteColor] && nativePaint.backgroundColor.alpha==0 && header.subviews.count==3,@"profile backing remains stable without overlay accumulation");
    nativePaint.backgroundColor=[UIColor colorWithRed:.1 green:.1 blue:.1 alpha:1];
    CSListCornerMoreDecorateHeader(header);
    Check(nativePaint.backgroundColor.alpha==0 && Near(card.backgroundColor.red,.1),@"native profile backing color reset updates owned background and is cleared again");
    [FixtureConfiguration saveEnabled:NO];lateLine.hidden=NO;lateLine.alpha=1;HookMMTableViewCellLayout(moreCell);
    Check(!lateLine.hidden && more.queries==0,@"disabled More separator repair remains inactive");
    Configure();
}
#include "FoldedCardIntegrationTests.h"
#include "SessionSectionSpacingTests.h"
#include "SessionSpacingAppearanceTests.h"
#include "ListRestoreTests.h"
#include "ListCornerAppearanceTests.h"
int main(int argc,const char **argv) { @autoreleasepool {
    if(argc!=2)return 2;
    NSDictionary *baseline=[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])] options:0 error:NULL];
    FixtureDefaults=[MemoryDefaults new];FixtureConfiguration=[[CountingListCornerConfiguration alloc] initWithDefaults:FixtureDefaults];
    method_setImplementation(class_getClassMethod(CSListCornerConfiguration.class,@selector(sharedConfiguration)),(IMP)SharedConfiguration);
    ConfigurationTests(baseline);ConfigurationBoundaryTests();HeightTests(baseline);SessionSectionSpacingTests();SessionSpacingAppearanceTests();RendererTests();GroupRegionBackgroundTests();OwnershipAndSessionTests();ContactsDiscoverMoreTests();ReviewCompatibilityTests();ScreenshotRegressionTests();ContactsCountFooterTests();SessionFirstLayoutTests();SessionGeometrySnapshotTests();SessionViewportTests();FoldedCardIntegrationTests();SessionLifecycleRestoreTests();SessionRestoreBoundaryTests();SessionAttachedCellTests();SharedCellLayoutScopeTests();SessionRestorePaintTests();ListCornerPageAppearanceTests();
    SessionDecorationLifecycleTests();
    SessionAliasedContentPaintTests();
    fprintf(stdout,"List corners: %lu checks, %lu failures (production modules, extracted Hooks + group role function, real index scopes; host doubles, no device rendering claim)\n",(unsigned long)checks,(unsigned long)failures);
    return failures?1:0;
} }
