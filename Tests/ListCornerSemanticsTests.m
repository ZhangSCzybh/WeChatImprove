#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "CSListCornerConfiguration.h"
#import "CSListCornerSectionPolicy.h"
#import "CSListCornerRenderer.h"
#import "CSGroupListAdapter.h"
#import "CSGroupProjection.h"
#import <math.h>

@interface MemoryDefaults : NSObject <CSListCornerDefaults>
@property(nonatomic,strong) NSMutableDictionary *values;
@property(nonatomic) NSUInteger reads,writes,syncs;
@property(nonatomic,copy) void (^readProbe)(void);
@end
@implementation MemoryDefaults
- (instancetype)init { if((self=[super init]))_values=[NSMutableDictionary dictionary];return self; }
- (id)objectForKey:(NSString *)key { if (self.readProbe) self.readProbe(); self.reads++;return self.values[key]; }
- (BOOL)boolForKey:(NSString *)key { return [[self objectForKey:key] boolValue]; }
- (void)setFloat:(float)value forKey:(NSString *)key { self.writes++;self.values[key]=@(value); }
- (void)setBool:(BOOL)value forKey:(NSString *)key { self.writes++;self.values[key]=@(value); }
- (BOOL)synchronize { self.syncs++;return YES; }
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

#include "ListCornerBodies.h"

static NSUInteger checks, failures;
static void Check(BOOL pass, NSString *message) {
    checks++;
    if (!pass) {
        failures++;
        fprintf(stderr, "FAIL: %s\n", message.UTF8String);
    }
}
static BOOL Near(double a, double b) { return fabs(a-b)<0.001; }
static UIView *View(Class cls, CGRect frame) { return [[cls alloc] initWithFrame:frame]; }
static NSIndexPath *Path(NSInteger row, NSInteger section) { return [NSIndexPath indexPathForRow:row inSection:section]; }
static BOOL Rounded(UIView *background, CGPoint point) {
    return CGPathContainsPoint(((CAShapeLayer *)background.layer.mask).path, NULL, point, NO);
}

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
    MemoryDefaults *busyDefaults=[MemoryDefaults new];
    CSListCornerConfiguration *busyConfig=[[CSListCornerConfiguration alloc] initWithDefaults:busyDefaults];
    CSListCornerSnapshot *published=busyConfig.snapshot;
    NSUInteger singleRead=busyDefaults.reads;
    [busyConfig saveNumber:19 forKey:kListCornerRadiusKey];
    __weak CSListCornerConfiguration *weakConfig=busyConfig;
    __block NSUInteger readsDuringChange=0;
    busyDefaults.readProbe=^{ if (++readsDuringChange<=2*singleRead) [weakConfig invalidate]; };
    CSListCornerSnapshot *during=busyConfig.snapshot;
    busyDefaults.readProbe=nil;
    Check(during==published && readsDuringChange==singleRead,@"overlapping defaults writes keep the last published snapshot and bound the current layout to one read pass");
    Check(busyConfig.snapshot.radius==19 && published.radius==10,@"the next quiet read publishes the changed radius");
    CSListCornerSnapshot *defaults=FixtureConfiguration.snapshot;
    Check(!defaults.enabled && Near(defaults.radius,10) && Near(defaults.leftMargin,15) && Near(defaults.rightMargin,15) && Near(defaults.pinnedGap,10) && Near(defaults.normalGap,10),@"frozen numeric defaults and disabled switch");
    for(NSArray *entry in ProductionKeys()) Check([baseline[@"keys"][entry[0]] isEqual:entry[1]],@"all 30 persisted keys match the list settings schema");
    NSUInteger reads=FixtureDefaults.reads;Check(FixtureConfiguration.snapshot==defaults && FixtureDefaults.reads==reads,@"immutable configuration snapshot is cached");
    FixtureDefaults.values[@"unrelated.fixture.preference"]=@YES;
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:FixtureDefaults];
    Check(FixtureConfiguration.snapshot==defaults,@"unrelated defaults notification reuses the published appearance");
    [FixtureConfiguration saveNumber:kDefaultCornerRadius forKey:kListCornerRadiusKey];
    Check(FixtureConfiguration.snapshot==defaults && FixtureDefaults.values[kListCornerRadiusKey]!=nil,
          @"persisting an explicit default does not change the effective appearance");
    [FixtureConfiguration saveNumber:0 forKey:kListTopSessionTopMarginKey];Check(FixtureConfiguration.snapshot.pinnedGap==0 && defaults.pinnedGap==10,@"explicit zero gap and immutable old snapshot");
    FixtureDefaults.values[kListCornerRadiusKey]=@0;
    [FixtureConfiguration invalidate];
    Check(FixtureConfiguration.snapshot.radius==5,@"stored zero radius is bounded by the same minimum as new values");
    FixtureDefaults.values[kListCornerRadiusKey]=@24;
    NSUInteger notificationWrites=FixtureDefaults.writes, notificationSyncs=FixtureDefaults.syncs;
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:FixtureDefaults];
    Check(FixtureDefaults.writes==notificationWrites && FixtureDefaults.syncs==notificationSyncs,@"defaults notification invalidates without writes or synchronization");
    Check(FixtureConfiguration.snapshot.radius==24,@"defaults notification invalidates cache");
    for(UIUserInterfaceStyle style=UIUserInterfaceStyleLight;style<=UIUserInterfaceStyleDark;style++) {
        UIColor *bg=[defaults backgroundForStyle:style];Check(Near(bg.alpha,1) && Near(bg.red,style==UIUserInterfaceStyleDark?0.11:1),@"missing card colors use opaque defaults per style");
        Check([defaults pinnedColorForStyle:style].alpha==0 && [defaults normalColorForStyle:style].alpha==0,@"missing gap colors use a clear default in both styles");
    }
    for (CSListCornerColorRole role = CSListCornerColorCard; role <= CSListCornerColorNormalGap; role++) {
        for (UIUserInterfaceStyle style = UIUserInterfaceStyleLight; style <= UIUserInterfaceStyleDark; style++) {
            UIColor *color = [UIColor colorWithRed:.2 green:.3 blue:.4 alpha:.5];
            [FixtureConfiguration saveColor:color forRole:role style:style];
        }
    }
    CSListCornerSnapshot *custom=FixtureConfiguration.snapshot;
    for(UIUserInterfaceStyle style=UIUserInterfaceStyleLight;style<=UIUserInterfaceStyleDark;style++) {
        for(UIColor *c in @[[custom backgroundForStyle:style],[custom pinnedColorForStyle:style],[custom normalColorForStyle:style]]) Check(Near(c.red,.2) && Near(c.green,.3) && Near(c.blue,.4) && Near(c.alpha,.5),@"six RGBA values preserve channels and opacity");
    }
    Check(FixtureDefaults.syncs==FixtureDefaults.writes-18,@"color saves synchronize as one complete RGBA operation");
    for (NSString *key in @[kListLightModeBgColorRedKey, kListLightModeBgColorGreenKey, kListLightModeBgColorBlueKey, kListLightModeBgColorAlphaKey]) {
        FixtureDefaults.values[key]=@0;
    }
    [FixtureConfiguration invalidate];
    Check([FixtureConfiguration.snapshot backgroundForStyle:UIUserInterfaceStyleLight].alpha==0,@"a stored all-zero palette displays transparent black");
    for (UIUserInterfaceStyle style = UIUserInterfaceStyleLight; style <= UIUserInterfaceStyleDark; style++) {
        [FixtureConfiguration saveColor:UIColor.clearColor forRole:CSListCornerColorCard style:style];
        UIColor *color = [FixtureConfiguration.snapshot backgroundForStyle:style];
        Check(color.red==0 && color.green==0 && color.blue==0 && color.alpha==0,@"explicit transparent black survives save and read");
        NSString *alphaKey = style == UIUserInterfaceStyleDark ? kListDarkModeBgColorAlphaKey : kListLightModeBgColorAlphaKey;
        Check([FixtureDefaults.values[alphaKey] isEqual:@0], @"transparent black stores a standard alpha channel");
    }
    [FixtureConfiguration saveEnabled:YES];
    NSUInteger beforeReset=FixtureDefaults.syncs;
    [FixtureConfiguration resetAppearance];
    CSListCornerSnapshot *reset=FixtureConfiguration.snapshot;
    Check(reset.enabled && reset.radius==10 && reset.leftMargin==15 && reset.rightMargin==15 && reset.pinnedGap==10 && reset.normalGap==10,@"production reset preserves switch and numeric defaults");
    Check(FixtureDefaults.syncs==beforeReset+1,@"reset synchronizes once");
    for (UIUserInterfaceStyle style = UIUserInterfaceStyleLight; style <= UIUserInterfaceStyleDark; style++) {
        UIColor *card=[reset backgroundForStyle:style], *defaultCard=[defaults backgroundForStyle:style];
        Check(Near(card.red,defaultCard.red) && Near(card.green,defaultCard.green) &&
              Near(card.blue,defaultCard.blue) && Near(card.alpha,defaultCard.alpha) &&
              [reset pinnedColorForStyle:style].alpha==0 && [reset normalColorForStyle:style].alpha==0,
              @"reset restores all three palettes in each theme");
    }
    NSArray<NSString *> *keys=@[kListCornerRadiusKey,kListLeftMarginKey,kListRightMarginKey,kListTopSessionTopMarginKey,kListNormalSessionTopMarginKey];
    for(NSUInteger n=0;n<keys.count;n++) {
        CGFloat minimum=[baseline[@"numericRanges"][n][0] doubleValue],maximum=[baseline[@"numericRanges"][n][1] doubleValue];
        NSRange range = CSListCornerNumberRange(keys[n]);
        Check(range.location==minimum && NSMaxRange(range)==maximum,@"picker uses the established configuration range");
        for(NSInteger value=-1;value<=55;value++) {
            [FixtureConfiguration saveNumber:value forKey:keys[n]];
            Check([FixtureDefaults.values[keys[n]] doubleValue]==MIN(maximum,MAX(minimum,value)),@"saving respects the picker bounds");
        }
    }
}
static void ConfigurationBoundaryTests(void) {
    MemoryDefaults *memory=[MemoryDefaults new];
    CSListCornerConfiguration *configuration=[[CSListCornerConfiguration alloc] initWithDefaults:memory];
    NSArray *keys=@[kListCornerRadiusKey,kListLeftMarginKey,kListRightMarginKey,kListTopSessionTopMarginKey,kListNormalSessionTopMarginKey];
    const CGFloat defaults[]={10,15,15,10,10};
    NSArray *inputs=@[@0,@1,@5,@10.25,@15,@30,@50,@(-4)];
    const CGFloat expected[][5]={
        {5,1,1,0,0},{5,1,1,1,1},{5,5,5,5,5},{10.25,10.25,10.25,10.25,10.25},
        {15,15,15,15,15},{30,30,30,30,30},{30,30,30,50,50},{5,1,1,0,0}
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
        for(NSUInteger mode=0;mode<3;mode++) {
            [memory.values removeAllObjects];
            if(mode!=1) {
                memory.values[rgbaKeys[0]]=@0.2;memory.values[rgbaKeys[1]]=@0.4;memory.values[rgbaKeys[2]]=@0.8;
            }
            memory.values[rgbaKeys[3]]=mode==0 ? @0 : mode==1 ? @0.5 : @(-1);
            NSDictionary *before=memory.values.copy;
            [configuration invalidate];CSListCornerSnapshot *snapshot=configuration.snapshot;
            NSArray *colors=@[[snapshot backgroundForStyle:UIUserInterfaceStyleLight],[snapshot backgroundForStyle:UIUserInterfaceStyleDark],
                [snapshot pinnedColorForStyle:UIUserInterfaceStyleLight],[snapshot pinnedColorForStyle:UIUserInterfaceStyleDark],
                [snapshot normalColorForStyle:UIUserInterfaceStyleLight],[snapshot normalColorForStyle:UIUserInterfaceStyleDark]];
            UIColor *color=colors[role];
            if (mode==0) {
                Check(Near(color.red,.2) && Near(color.green,.4) && Near(color.blue,.8) && color.alpha==0,
                    @"complete RGBA palettes preserve explicit transparency");
            } else {
                Check(Near(color.red,role==0 ? 1 : role==1 ? .11 : 0) && Near(color.alpha,role<2 ? 1 : 0),
                    @"incomplete or out-of-range alpha palettes use the theme default");
            }
            Check([before isEqual:memory.values],@"color snapshot reads do not rewrite stored values");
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
static void SectionPolicyTests(NSDictionary *baseline) {
    NSArray *pageNames = @[@"Session", @"Contacts", @"Discover", @"More"];
    CGFloat original = [baseline[@"headerOriginal"] doubleValue];
    for (NSUInteger page = 0; page < pageNames.count; page++) {
        NSString *name = pageNames[page];
        NSArray *sections = baseline[@"headerSections"];
        for (NSUInteger index = 0; index < sections.count; index++) {
            NSInteger section = [sections[index] integerValue];
            CGFloat expected = [baseline[@"headers"][name][index] doubleValue];
            Check(Near(CSListCornerHeaderHeight(page, YES, original, section, 10, 10), expected), @"enabled height retains spacing rules");
            Check(Near(CSListCornerHeaderHeight(page, NO, original, section, 10, 10), original), @"disabled preserves original header height");
        }
        Check(Near(CSListCornerFooterHeight(page, YES, original), [baseline[@"footers"][name] doubleValue]), @"enabled footer policy");
        Check(Near(CSListCornerFooterHeight(page, NO, original), original), @"disabled preserves original footer height");
    }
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

    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && [background.backgroundColor isEqual:color] &&
          !background.hidden && !background.layer.mask && !background.userInteractionEnabled,
          @"group background fills its existing bounds when list corners are disabled");
    [configuration saveEnabled:YES];
    [configuration saveNumber:12 forKey:kListCornerRadiusKey];
    [configuration saveNumber:18 forKey:kListLeftMarginKey];
    [configuration saveNumber:26 forKey:kListRightMarginKey];
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) &&
          Near(background.layer.cornerRadius,12) && !Rounded(background,CGPointMake(1,1)) &&
          !Rounded(background,CGPointMake(345,51)),
          @"group background follows the configured left and right insets and rounds all corners");

    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,@0,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && Near(background.layer.cornerRadius,12),
          @"an explicit zero uses full width and preserves the inherited radius");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@50,@20.5,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(22.5,3,349,52)) && Near(background.layer.cornerRadius,13),
          @"a custom inset replaces both card margins independently of custom rounding");

    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@50,nil,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) && Near(background.layer.cornerRadius,13),
          @"the custom ratio overrides only the list radius and retains the card margins");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@0,nil,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(20,3,346,52)) && !background.layer.mask && Near(background.layer.cornerRadius,0),
          @"zero percent uses a rectangular group background inside the card margins");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,color);
    Check(Near(background.layer.cornerRadius,12), @"clearing the override restores the list radius");
    CAShapeLayer *mask=(id)background.layer.mask;
    CGPathRef path=mask.path;
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,UIColor.whiteColor);
    Check(background.layer.mask==mask && mask.path==path && [background.backgroundColor isEqual:UIColor.whiteColor],
          @"color changes reuse the existing mask and path");
    [configuration saveNumber:30 forKey:kListCornerRadiusKey];
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,48,16),configuration.snapshot,nil,nil,color);
    Check(!background.hidden && Near(background.frame.size.width,4) && Near(background.layer.cornerRadius,2),
          @"narrow group backgrounds clamp the radius to the physical content");
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,30,16),configuration.snapshot,nil,nil,color);
    Check(background.hidden,@"group background is hidden when insets consume all the width");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,nil);
    Check(background.hidden,@"clearing the group background color hides only its background");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,color);
    Check(!background.hidden && Near(background.layer.cornerRadius,26) && background.layer.mask==mask,
          @"valid bounds and color restore the rounded background");

    [configuration saveEnabled:NO];
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,nil,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && !background.layer.mask &&
          !background.layer.masksToBounds && Near(background.layer.cornerRadius,0),
          @"disabling list corners restores the rectangular group background");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,nil,@30,color);
    Check(CGRectEqualToRect(background.frame,CGRectMake(32,3,330,52)) && Near(background.layer.cornerRadius,0),
          @"the explicit inset applies with list corners disabled");
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,11,52),configuration.snapshot,nil,@30,color);
    Check(!background.hidden && CGRectEqualToRect(background.frame,CGRectMake(5,0,1,52)),
          @"a narrow preview keeps a symmetric drawable region");
    CSListApplyGroupRegionBackground(background,regionBounds,configuration.snapshot,@100,nil,color);
    Check(CGRectEqualToRect(background.frame,regionBounds) && Near(background.layer.cornerRadius,26),
          @"custom rounding works at full width when list corners are off");
    CSListApplyGroupRegionBackground(background,CGRectMake(0,0,11,52),configuration.snapshot,@100,nil,color);
    Check(Near(background.layer.cornerRadius,5.5), @"the shortest side determines the maximum in narrow bounds");
    Check(CGRectEqualToRect(tab.frame,tabFrame) && tab.userInteractionEnabled &&
          !tab.layer.mask && !region.layer.mask && region.subviews.firstObject==background,
          @"background changes leave the group container and interactive content untouched");
}
static CSGroupRow *CardRow(NSUInteger row,NSString *name) {
    return [[CSGroupRow alloc] initWithNativePath:Path(row,0) userName:name kind:CSGroupRowKindSession category:CSGroupRowCategoryGroup top:NO unreadCount:0 redDot:NO];
}
static void GroupRoleTests(void) {
    UITableView *table = [UITableView new];
    CSGroupListAdapter *adapter = [CSGroupListAdapter new];
    adapter.active = YES;
    adapter.projection = [ProjectionFixture new];
    adapter.projection.sections = @[@[CardRow(1, @"B"), CardRow(3, @"D")]];
    adapter.nativeToDisplay = @{Path(1, 0):Path(0, 0), Path(3, 0):Path(1, 0)};
    table.groupAdapter = adapter;
    __block BOOL first = NO, last = NO;
    CSGroupWithNativeIndices(table, ^{
        Check(CSGroupCardPosition(table, Path(3, 0), &first, &last) && !first && last, @"mapped native row gets the final display role");
        Check(!CSGroupCardPosition(table, Path(2, 0), &first, &last), @"unmapped native path has no group role");
    });
    CSGroupWithDisplayIndices(table, ^{
        Check(CSGroupCardPosition(table, Path(0, 0), &first, &last) && first && !last, @"display path gets the first group role");
    });
    adapter.active = NO;
    Check(!CSGroupCardPosition(table, Path(0, 0), &first, &last), @"inactive grouping leaves the role to the page");
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc != 2) return 2;
        NSDictionary *baseline = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:@(argv[1])] options:0 error:NULL];
        if (!baseline) return 2;
        FixtureDefaults = [MemoryDefaults new];
        FixtureConfiguration = [[CountingListCornerConfiguration alloc] initWithDefaults:FixtureDefaults];
        method_setImplementation(class_getClassMethod(CSListCornerConfiguration.class, @selector(sharedConfiguration)), (IMP)SharedConfiguration);
        ConfigurationTests(baseline);
        ConfigurationBoundaryTests();
        SectionPolicyTests(baseline);
        GroupRegionBackgroundTests();
        GroupRoleTests();
        printf("List corner configuration and shared policy: %lu checks, %lu failures (production code, macOS host)\n",
               (unsigned long)checks, (unsigned long)failures);
        return failures ? 1 : 0;
    }
}
