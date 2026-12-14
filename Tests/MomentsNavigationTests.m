#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <objc/message.h>
#import "CSCloseFriendSignatures.h"

@interface UIScrollView : NSObject
@property(nonatomic) CGPoint contentOffset;
@property(nonatomic) struct { CGFloat top; } adjustedContentInset;
@end
@implementation UIScrollView @end

@interface MMNavBarInteractiveConfig : NSObject
@property(nonatomic) NSUInteger navBarInteractiveStyle;
@property(nonatomic,strong) UIScrollView *scrollViewForNavBarInteraction;
@end
@implementation MMNavBarInteractiveConfig @end

@interface WCTimeLineViewController : NSObject
@property(nonatomic,strong) UIScrollView *tableView,*observed;
@property(nonatomic,strong) MMNavBarInteractiveConfig *navBarInteractiveConfig;
@property(nonatomic) NSUInteger registrations;
@property(nonatomic) CGPoint offset;
@end
@implementation WCTimeLineViewController
- (BOOL)shouldShowLiquidGlassNavigationBarEdgeEffect { return YES; }
- (void)setNavBarInteractiveConfig:(MMNavBarInteractiveConfig *)config {
    _navBarInteractiveConfig=config;
    self.observed=config.scrollViewForNavBarInteraction;
    self.registrations++;
}
- (BOOL)updateTimelineNavigationBarStyleForContentOffset:(CGPoint)offset {
    self.offset=offset;
    return offset.y>0;
}
@end

static BOOL GlassEnabled;
static BOOL Call0(id owner,NSString *name) { (void)owner; (void)name; return NO; }
static BOOL CSSettingsUsesGlassNavigation(void) { return GlassEnabled; }
#include "Read.h"
@interface CSMomentsLayoutAdapter : NSObject
@property(nonatomic,strong) WCTimeLineViewController *owner;
@property(nonatomic,strong) UIScrollView *table,*collection;
@property(nonatomic) BOOL glassNavigation,attached;
@property(nonatomic,weak) id glassNavigationConfig;
@end
@implementation CSMomentsLayoutAdapter
- (void)syncGlassPresentation {}
#include "Binding.h"
@end

static CSMomentsLayoutAdapter *page;
static CSMomentsLayoutAdapter *Adapter(id owner,BOOL create) {
    assert(!create);
    return owner==page.owner ? page : nil;
}
static void MSHookMessageEx(Class cls, SEL selector, IMP replacement, IMP *original) {
    *original=method_setImplementation(class_getInstanceMethod(cls,selector),replacement);
}
#include "Hooks.h"

static MMNavBarInteractiveConfig *Config(NSUInteger style,UIScrollView *source) {
    MMNavBarInteractiveConfig *config=[MMNavBarInteractiveConfig new];
    config.navBarInteractiveStyle=style;
    config.scrollViewForNavBarInteraction=source;
    return config;
}

int main(void) {
    @autoreleasepool {
        HookTimelineNavigation();
        assert(TimelineNavigationReady);
        WCTimeLineViewController *owner=[WCTimeLineViewController new];
        UIScrollView *table=[UIScrollView new],*feed=[UIScrollView new];
        page=[CSMomentsLayoutAdapter new];
        page.attached=YES;
        page.owner=owner;
        page.collection=feed;
        owner.tableView=page.table=table;
        owner.navBarInteractiveConfig=Config(1,table);
        [page setGlassNavigationActive:YES];
        assert(!page.glassNavigation && owner.registrations==1 && owner.observed==table);

        GlassEnabled=YES;
        [page setGlassNavigationActive:YES];
        [page setGlassNavigationActive:YES];
        assert(page.glassNavigation && owner.registrations==2 && owner.observed==feed);
        assert(![owner shouldShowLiquidGlassNavigationBarEdgeEffect]);
        feed.contentOffset=CGPointMake(0,380);
        feed.adjustedContentInset=(typeof(feed.adjustedContentInset)){12};
        table.adjustedContentInset=(typeof(table.adjustedContentInset)){112};
        assert([owner updateTimelineNavigationBarStyleForContentOffset:CGPointMake(7,0)]);
        assert(CGPointEqualToPoint(owner.offset,CGPointMake(7,280)));

        // Native transitions recreate the config with the embedded table as its source.
        MMNavBarInteractiveConfig *collapse=Config(4,table);
        owner.navBarInteractiveConfig=collapse;
        assert(owner.navBarInteractiveConfig==collapse && owner.observed==feed);
        feed.contentOffset=CGPointMake(0,-42);
        assert(![owner updateTimelineNavigationBarStyleForContentOffset:CGPointMake(0,500)]);
        assert(owner.offset.y==-142);
        owner.navBarInteractiveConfig=Config(1,table);
        assert(owner.observed==feed);

        WCTimeLineViewController *other=[WCTimeLineViewController new];
        other.navBarInteractiveConfig=Config(1,table);
        assert([other shouldShowLiquidGlassNavigationBarEdgeEffect]);
        assert(other.observed==table && [other updateTimelineNavigationBarStyleForContentOffset:CGPointMake(0,9)]);
        assert(other.offset.y==9);
        GlassEnabled=NO;
        [page setGlassNavigationActive:NO];
        assert(!page.glassNavigation && owner.observed==table);
        assert([owner shouldShowLiquidGlassNavigationBarEdgeEffect]);
        assert([owner updateTimelineNavigationBarStyleForContentOffset:CGPointMake(0,16)] && owner.offset.y==16);

        GlassEnabled=YES;
        owner.navBarInteractiveConfig=Config(2,table);
        [page setGlassNavigationActive:YES];
        assert(!page.glassNavigationConfig && owner.observed==table);
        owner.navBarInteractiveConfig=nil;
        owner.navBarInteractiveConfig=Config(4,table);
        assert(owner.observed==feed);
        UIScrollView *unrelated=[UIScrollView new];
        owner.navBarInteractiveConfig=Config(1,unrelated);
        assert([owner updateTimelineNavigationBarStyleForContentOffset:CGPointMake(0,21)] && owner.offset.y==21);
        [page setGlassNavigationActive:NO];
        assert(owner.observed==unrelated);
        puts("Moments native navigation tests passed");
    }
}
