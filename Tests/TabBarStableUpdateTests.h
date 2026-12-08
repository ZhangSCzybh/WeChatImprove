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
            SystemGlassHost *host=MakeSystemGlassHost(modern.boolValue);
            NSMutableArray *nativeFrames=[NSMutableArray array];
            for (UIView *button in host.buttons) [nativeFrames addObject:[NSValue valueWithCGRect:button.frame]];
            SetSystemGlassPreferences(CSTabBarStructureCentered);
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
