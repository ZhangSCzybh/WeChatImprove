@interface StableTabBarHost : NSObject
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIView *root;
@property(nonatomic,strong) MMTabBar *bar;
@property(nonatomic,strong) id owner;
@property(nonatomic,strong) NSArray<MMTabBarItemView *> *items;
@property(nonatomic,strong) NSArray<UIControl *> *buttons;
@end
@implementation StableTabBarHost @end

static StableTabBarHost *MakeStableTabBarHost(BOOL modern) {
    StableTabBarHost *host=[StableTabBarHost new];
    host.window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,390,844)];host.window.safeAreaInsets=(UIEdgeInsets){0,0,34,0};
    host.root=[[UIView alloc] initWithFrame:host.window.bounds];[host.window addSubview:host.root];
    host.bar=modern ? (id)[WCTabBarView new] : [MMTabBar new];host.bar.frame=CGRectMake(0,761,390,83);[host.root addSubview:host.bar];
    UIView *background=[[UIView alloc] initWithFrame:host.bar.bounds];[host.bar addSubview:background];
    host.owner=modern ? (id)[NewMainTabBarViewController new] : [MainTabBarViewController new];[host.owner setView:host.root];
    if (modern) {((WCTabBarView *)host.bar).backgroundContentView=background;((WCTabBarView *)host.bar).visibilityDelegate=host.owner;[host.owner setTabBarView:(id)host.bar];}
    else {host.bar.backgroundView=background;host.bar.customDelegate=host.owner;[host.owner setTabBar:host.bar];}
    NSMutableArray *models=[NSMutableArray array],*items=[NSMutableArray array],*buttons=[NSMutableArray array];
    for (NSUInteger index=0;index<4;index++) {
        MMTabbarItem *model=[MMTabbarItem new];model.index=index;
        [models addObject:model];MMMainTabBarItemView *wrapper=StructureModernButton(model,index);MMTabBarItemView *item=wrapper.itemView;
        item.imageView.image=model.image;item.textLabel.text=model.title;
        UIControl *button=modern ? wrapper : [[UIControl alloc] initWithFrame:wrapper.frame];
        [button addTarget:host.owner action:@selector(nativeClick:) forControlEvents:UIControlEventTouchUpInside];
        [host.bar addSubview:button];if(!modern){item.frame=wrapper.frame;[host.bar addSubview:item];}
        [items addObject:item];[buttons addObject:button];
    }
    host.items=items;host.buttons=buttons;host.bar.items=models;
    if(modern)((WCTabBarView *)host.bar).itemViews=buttons;else{host.bar.tabBarItemViews=items;[host.owner setButtons:buttons];}
    return host;
}
static void SetStableTabBarPreferences(CSTabBarStructure structure) {
    [isolated setBool:YES forKey:kTabBarStyleEnabledKey];[isolated setBool:NO forKey:kTabBarHideTextKey];
    [isolated setInteger:CSTabBarClickEffectCapsule forKey:kTabBarClickEffectKey];
    [isolated setInteger:structure forKey:kTabBarStructureKey];[isolated setBool:YES forKey:kTabBarSwipeSwitchKey];
    [isolated setInteger:0 forKey:kTabBarHapticFeedbackKey];[isolated setInteger:0 forKey:kTabBarBorderAnimationKey];
    [isolated setDouble:.9 forKey:kTabBarScaleKey];[isolated setDouble:52 forKey:kTabBarContentHeightKey];
    [isolated setDouble:52 forKey:kTabBarFunctionSizeKey];[isolated setDouble:1 forKey:kTabBarCenterButtonScaleKey];
    [isolated setObject:@"global_search" forKey:kTabBarFunctionActionKey];[CSTabBarPreferences reload];
}
static NSHashTable<UIView *> *stableUpdateViews;
static NSUInteger stableUpdateFrameChanges;
static IMP stableUpdateOriginalSetFrame;
static void RecordStableUpdateFrame(UIView *view,SEL selector,CGRect frame) {
    if ([stableUpdateViews containsObject:view] && !CGRectEqualToRect(view.frame,frame)) stableUpdateFrameChanges++;
    ((void (*)(id,SEL,CGRect))stableUpdateOriginalSetFrame)(view,selector,frame);
}
static void TestTabBarStableUpdates(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];
    Method setter=class_getInstanceMethod(UIView.class,@selector(setFrame:));
    stableUpdateOriginalSetFrame=method_setImplementation(setter,(IMP)RecordStableUpdateFrame);
    @try {
        for (NSNumber *modern in @[@NO,@YES]) {
            StableTabBarHost *host=MakeStableTabBarHost(modern.boolValue);
            NSMutableArray *nativeFrames=[NSMutableArray array];
            for (UIView *button in host.buttons) [nativeFrames addObject:[NSValue valueWithCGRect:button.frame]];
            SetStableTabBarPreferences(CSTabBarStructureCentered);
            [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];
            [CSTabBarPreferences reload];CSTabBarUpdate(host.bar);
            stableUpdateViews=[NSHashTable weakObjectsHashTable];
            for (NSUInteger index=0;index<host.items.count;index++) {
                [stableUpdateViews addObject:host.buttons[index]];
                MMTabBarItemView *item=host.items[index];
                for (UIView *view in @[item,item.imageView,item.textLabel,item.badgeView]) [stableUpdateViews addObject:view];
            }
            stableUpdateFrameChanges=0;
            for (NSUInteger pass=0;pass<20;pass++) CSTabBarUpdate(host.bar);
            if (stableUpdateFrameChanges) NSLog(@"stable tabbar update changed native frames %lu times (modern=%@)",(unsigned long)stableUpdateFrameChanges,modern);
            assert(stableUpdateFrameChanges==0);
            // A real native layout still gets native geometry before it runs.
            CSTabBarBeginLayout(host.bar);
            for (NSUInteger index=0;index<host.buttons.count;index++) assert(CGRectEqualToRect([host.buttons[index] frame],[nativeFrames[index] CGRectValue]));
            CSTabBarEndLayout(host.bar);
            stableUpdateFrameChanges=0;
            for (NSUInteger pass=0;pass<20;pass++) CSTabBarUpdate(host.bar);
            assert(stableUpdateFrameChanges==0);
            [isolated setBool:NO forKey:kTabBarStyleEnabledKey];[CSTabBarPreferences reload];CSTabBarUpdate(host.bar);
            for (NSUInteger index=0;index<host.buttons.count;index++) assert(CGRectEqualToRect([host.buttons[index] frame],[nativeFrames[index] CGRectValue]));
            stableUpdateViews=nil;
        }
        NSLog(@"tabbar stable update/native geometry restore: PASS");
    } @finally {
        stableUpdateViews=nil;
        method_setImplementation(setter,stableUpdateOriginalSetFrame);
        [isolated setPersistentDomain:saved forName:suite];[CSTabBarPreferences reload];
    }
}
