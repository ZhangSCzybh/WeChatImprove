#import "CSTabBarMaterialView.h"

// Material decisions and lifecycle are executable on macOS; physical optical
// quality and UIKit's native refraction still require an iOS device.
static NSUInteger materialChecks;
#define MaterialCheck(condition) do {materialChecks++; if(!(condition)){NSLog(@"tabbar material FAIL line %d: %s",__LINE__,#condition);exit(1);}} while(0)

static CSTabBarMaterialView *MaterialInSurface(UIView *surface) {
    for (UIView *child in surface.subviews)
        if ([child isKindOfClass:CSTabBarMaterialView.class]) return (id)child;
    return nil;
}
static UIView *MaterialMainSurface(UIView *bar) {
    for (UIView *child in bar.subviews)
        if (![child isKindOfClass:UIControl.class] && MaterialInSurface(child)) return child;
    return nil;
}
static NSUInteger MaterialCount(UIView *view) {
    NSUInteger count=[view isKindOfClass:CSTabBarMaterialView.class] ? 1 : 0;
    for (UIView *child in view.subviews) count+=MaterialCount(child);
    return count;
}
static BOOL MaterialHasVisibleOpaqueFill(CSTabBarMaterialView *view) {
    for (UIView *child in view.contentView.subviews)
        if (!child.hidden && child.backgroundColor && equal(child.backgroundColor.alpha,1)) return YES;
    return NO;
}
static BOOL MaterialHasVisibleLightTint(CSTabBarMaterialView *view) {
    for(UIView *child in view.contentView.subviews) {
        UIColor *color=child.backgroundColor;
        if(!child.hidden && equal(color.red,.6) && equal(color.green,.3) && equal(color.blue,.8) && color.alpha>0 && color.alpha<=.18)
            return YES;
    }
    return NO;
}
static UIColor *MaterialOpaqueFillColor(CSTabBarMaterialView *view) {
    for(UIView *child in view.contentView.subviews)
        if(!child.hidden && child.backgroundColor && equal(child.backgroundColor.alpha,1)) return child.backgroundColor;
    return nil;
}
static void TestMaterialPreferences(NSString *suite) {
    [isolated removeObjectForKey:kTabBarMaterialKey];
    NSDictionary *before=[isolated persistentDomainForName:suite];
    [CSTabBarPreferences reload];
    MaterialCheck(CSTabBarPreferences.current.material==CSTabBarMaterialStandard);
    MaterialCheck([[isolated persistentDomainForName:suite] isEqualToDictionary:before]);
    for (NSNumber *value in @[@0,@1]) {
        [isolated setObject:value forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];
        MaterialCheck(CSTabBarPreferences.current.material==value.integerValue);
    }
    for (id invalid in @[@"1",@[@1],@(-1),@2,@.5,@(NAN),@(INFINITY),@YES,@NO]) {
        [isolated setObject:invalid forKey:kTabBarMaterialKey];
        NSString *raw=[[isolated objectForKey:kTabBarMaterialKey] description];
        [CSTabBarPreferences reload];
        MaterialCheck(CSTabBarPreferences.current.material==CSTabBarMaterialStandard);
        MaterialCheck([[[isolated objectForKey:kTabBarMaterialKey] description] isEqual:raw]);
    }
    [isolated removeObjectForKey:kTabBarMaterialKey];
}
static void CheckFunctionBorderPreference(NSString *suite,CGFloat expected) {
    NSMutableDictionary *before=[[isolated persistentDomainForName:suite] mutableCopy];
    NSString *raw=[before[kTabBarFunctionBorderWidthKey] description];[before removeObjectForKey:kTabBarFunctionBorderWidthKey];
    [CSTabBarPreferences reload];
    MaterialCheck(equal(CSTabBarPreferences.current.functionBorderWidth,expected));
    NSMutableDictionary *after=[[isolated persistentDomainForName:suite] mutableCopy];
    NSString *current=[after[kTabBarFunctionBorderWidthKey] description];[after removeObjectForKey:kTabBarFunctionBorderWidthKey];
    MaterialCheck((!raw && !current) || [raw isEqual:current]);
    MaterialCheck([before isEqualToDictionary:after]);
}
static void TestFunctionBorderPreferences(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];
    [isolated setDouble:3.25 forKey:kTabBarBorderWidthKey];
    FunctionClearColor(@"com.wechat.enhance.tabbar_style.border_color");
    for(NSNumber *structure in @[@1,@2]) {
        [isolated setInteger:structure.integerValue forKey:kTabBarStructureKey];
        CGFloat fallback=structure.integerValue==CSTabBarStructureCentered ? .5 : 0;
        [isolated removeObjectForKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,fallback);
        for(id invalid in @[@(-.1),@6.01,@(NAN),@(INFINITY),@YES,@NO,@"2.5",@[]]) {
            [isolated setObject:invalid forKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,fallback);
        }
        for(NSNumber *width in @[@0,@.5,@2.5,@6]) {
            [isolated setObject:width forKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,width.doubleValue);
        }
        // The old shared width is inherited only when a legacy border color is
        // actually configured, preserving an existing custom outline.
        FunctionSetColor(@"com.wechat.enhance.tabbar_style.border_color",.2,.3,.4,.9);
        [isolated removeObjectForKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,3.25);
        [isolated setObject:@"bad" forKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,3.25);
        [isolated setObject:@0 forKey:kTabBarFunctionBorderWidthKey];CheckFunctionBorderPreference(suite,0);
        FunctionClearColor(@"com.wechat.enhance.tabbar_style.border_color");
    }
    [isolated setPersistentDomain:saved forName:suite];[CSTabBarPreferences reload];
}
static void TestSharedMaterialComponent(void) {
    CSTestGlassAvailable=YES;CSTestGlassCreationMode=0;CSTestReduceTransparencyEnabled=NO;
    CSTabBarMaterialView *view=[CSTabBarMaterialView new];
    view.frame=CGRectMake(0,0,351,52);
    UITraitCollection *traits=[UITraitCollection new];traits.userInterfaceStyle=UIUserInterfaceStyleLight;
    [view applyMaterial:CSTabBarMaterialStandard cornerRadius:26 traitCollection:traits];
    MaterialCheck([view.effect isKindOfClass:UIBlurEffect.class] && [(UIBlurEffect *)view.effect style]==UIBlurEffectStyleSystemMaterial && !view.usingNativeGlass);
    MaterialCheck(!view.userInteractionEnabled && !view.contentView.userInteractionEnabled);
    [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:26 traitCollection:traits];
    MaterialCheck(view.usingNativeGlass && [view.effect isKindOfClass:UIGlassEffect.class] && ![(UIGlassEffect *)view.effect isInteractive]);
    UIVisualEffect *effect=view.effect;NSUInteger glass=CSTestGlassCreationCount,blur=CSTestBlurCreationCount;
    NSUInteger children=view.contentView.subviews.count,layers=view.contentView.layer.sublayers.count;
    for (NSUInteger i=0;i<40;i++) [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:26 traitCollection:traits];
    MaterialCheck(view.effect==effect && CSTestGlassCreationCount==glass && CSTestBlurCreationCount==blur);
    MaterialCheck(view.contentView.subviews.count==children && view.contentView.layer.sublayers.count==layers);
    // Geometry changes must not rebuild the effect or exceed capsule bounds.
    view.frame=CGRectMake(0,0,240,44);
    [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:INFINITY traitCollection:traits];[view layoutIfNeeded];
    MaterialCheck(view.effect==effect && equal(view.layer.cornerRadius,22));
    [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:-9 traitCollection:traits];
    MaterialCheck(equal(view.layer.cornerRadius,0));
    // Missing public API, a nil factory result, and a thrown factory error all
    // choose the same supported material and do not retry on each layout.
    for (NSUInteger mode=0;mode<3;mode++) {
        CSTestGlassAvailable=mode!=0;CSTestGlassCreationMode=mode;
        [view applyMaterial:CSTabBarMaterialStandard cornerRadius:22 traitCollection:traits];
        [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
        MaterialCheck(!view.usingNativeGlass && [view.effect isKindOfClass:UIBlurEffect.class] && [(UIBlurEffect *)view.effect style]==UIBlurEffectStyleSystemUltraThinMaterial);
        glass=CSTestGlassCreationCount;blur=CSTestBlurCreationCount;effect=view.effect;
        for (NSUInteger i=0;i<40;i++) [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
        MaterialCheck(view.effect==effect && CSTestGlassCreationCount==glass && CSTestBlurCreationCount==blur);
        traits.userInterfaceStyle=UIUserInterfaceStyleDark;
        [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
        MaterialCheck(!view.usingNativeGlass && view.effect!=effect);
        traits.userInterfaceStyle=UIUserInterfaceStyleLight;
    }
    CSTestGlassAvailable=YES;CSTestGlassCreationMode=0;
    // A deliberate style change retries after a transient native failure.
    [view applyMaterial:CSTabBarMaterialStandard cornerRadius:22 traitCollection:traits];
    [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
    MaterialCheck(view.usingNativeGlass);
    for (NSNumber *dark in @[@NO,@YES]) {
        traits.userInterfaceStyle=dark.boolValue ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
        CSTestReduceTransparencyEnabled=YES;
        [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
        MaterialCheck(!view.effect && !view.usingNativeGlass && MaterialHasVisibleOpaqueFill(view));
        CSTestReduceTransparencyEnabled=NO;
        [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:22 traitCollection:traits];
        MaterialCheck(view.usingNativeGlass && view.effect);
    }
}
static UIView *MaterialSnapshot(MMTabBar *bar,NSArray *items,BOOL modern) {
    UIView *raw;
    if (modern) {
        WCTabBarView *copy=[[WCTabBarView alloc] initWithFrame:bar.frame];
        copy.traitCollection.userInterfaceStyle=bar.traitCollection.userInterfaceStyle;
        NSMutableArray *buttons=[NSMutableArray array];
        for (NSUInteger i=0;i<4;i++) {
            MMMainTabBarItemView *button=StructureModernButton([items[i] item],i);
            [copy addSubview:button];[buttons addObject:button];
        }
        copy.items=bar.items;copy.itemViews=buttons;raw=copy;
    } else {
        raw=[[UIView alloc] initWithFrame:bar.frame];
        for (UIView *item in items) [raw addSubview:[[UIImageView alloc] initWithFrame:item.frame]];
    }
    return CSTabBarStyleSnapshot(bar,raw);
}
static void CheckGlassSelection(MMTabBar *bar,CSTabBarMaterialView *indicator,UIVisualEffect *effect) {
    MaterialCheck(indicator && FindIndicator(bar)==indicator && !indicator.hidden && equal(indicator.alpha,1));
    MaterialCheck(indicator.usingNativeGlass && indicator.effect==effect && [effect isKindOfClass:UIGlassEffect.class]);
    MaterialCheck(!indicator.userInteractionEnabled && !indicator.contentView.userInteractionEnabled);
    MaterialCheck(MaterialHasVisibleLightTint(indicator));
    MaterialCheck(CGRectGetWidth(indicator.frame)>0 && CGRectGetHeight(indicator.frame)>3 && equal(indicator.layer.cornerRadius,CGRectGetHeight(indicator.frame)/2));
}
static void ExerciseSelectionMaterial(MMTabBar *bar,NSArray *items,NSArray *buttons,BOOL modern,id owner) {
    [isolated setInteger:CSTabBarClickEffectCapsule forKey:kTabBarClickEffectKey];
    [isolated setInteger:CSTabBarMaterialLiquidGlass forKey:kTabBarMaterialKey];
    [isolated setBool:YES forKey:kTabBarSwipeSwitchKey];
    FunctionSetColor(kTabBarIndicatorColorKey,.6,.3,.8,1);
    [owner setSelectedIndex:0];[[owner selectionRequests] removeAllObjects];
    [CSTabBarPreferences reload];CSTabBarUpdate(bar);
    UIView *found=FindIndicator(bar);MaterialCheck([found isKindOfClass:CSTabBarMaterialView.class]);
    CSTabBarMaterialView *indicator=(id)found;UIVisualEffect *effect=indicator.effect;
    // The selected capsule already has glass while idle, with no opaque color
    // painted on the effect view itself, even for a fully opaque saved color.
    CheckGlassSelection(bar,indicator,effect);
    MaterialCheck(equal(indicator.backgroundColor.alpha,0) && equal(CSTabBarPreferences.current.indicatorColor.alpha,1));
    NSUInteger nativeCreations=CSTestGlassCreationCount,blurCreations=CSTestBlurCreationCount;
    NSUInteger children=indicator.contentView.subviews.count,layers=indicator.contentView.layer.sublayers.count;
    for(NSUInteger i=0;i<30;i++)CSTabBarUpdate(bar);
    CheckGlassSelection(bar,indicator,effect);
    MaterialCheck(CSTestGlassCreationCount==nativeCreations && CSTestBlurCreationCount==blurCreations);
    MaterialCheck(indicator.contentView.subviews.count==children && indicator.contentView.layer.sublayers.count==layers);
    CGPoint first=ButtonCenter(buttons,0),second=ButtonCenter(buttons,1),last=ButtonCenter(buttons,3);
    CGRect badgeFrame=[items[1] badgeView].frame;id badge=[items[1] badgeView];UIImage *image=[items[1] imageView].image;
    UIControl *control=TouchControlAt(bar,second);MaterialCheck(control!=nil);
    SendTouch(control,UIControlEventTouchDown,bar,second);
    CheckGlassSelection(bar,indicator,effect);MaterialCheck([owner selectedIndex]==0);
    CGFloat pressedX=CGRectGetMidX(indicator.frame);
    SendTouch(control,UIControlEventTouchDragInside,bar,last);
    CheckGlassSelection(bar,indicator,effect);
    MaterialCheck(CGRectGetMidX(indicator.frame)>pressedX && [owner selectedIndex]==0);
    SendTouch(control,UIControlEventTouchUpInside,bar,last);
    CheckGlassSelection(bar,indicator,effect);
    MaterialCheck([owner selectedIndex]==3 && [[owner selectionRequests] isEqualToArray:@[@3]]);
    MaterialCheck(fabs(CGRectGetMidX(indicator.frame)-[bar convertPoint:last toView:indicator.superview].x)<=1);
    control=TouchControlAt(bar,first);MaterialCheck(control!=nil);
    SendTouch(control,UIControlEventTouchDown,bar,first);
    SendTouch(control,UIControlEventTouchDragInside,bar,second);
    CheckGlassSelection(bar,indicator,effect);
    SendTouch(control,UIControlEventTouchCancel,bar,second);
    CheckGlassSelection(bar,indicator,effect);
    MaterialCheck([owner selectedIndex]==3 && [[owner selectionRequests] isEqualToArray:@[@3]]);
    MaterialCheck(fabs(CGRectGetMidX(indicator.frame)-[bar convertPoint:last toView:indicator.superview].x)<=1);
    MaterialCheck(CSTestGlassCreationCount==nativeCreations && CSTestBlurCreationCount==blurCreations);
    MaterialCheck([items[1] badgeView]==badge && CGRectEqualToRect([items[1] badgeView].frame,badgeFrame) && [items[1] imageView].image==image);
    UIView *snapshot=MaterialSnapshot(bar,items,modern);UIView *snapshotFound=FindIndicator(snapshot);
    MaterialCheck(snapshot!=nil && [snapshotFound isKindOfClass:CSTabBarMaterialView.class]);
    CSTabBarMaterialView *snapshotIndicator=(id)snapshotFound;
    MaterialCheck(snapshotIndicator.usingNativeGlass && [snapshotIndicator.effect isKindOfClass:UIGlassEffect.class]);
    MaterialCheck(!snapshotIndicator.userInteractionEnabled && equal(snapshotIndicator.alpha,1));
    MaterialCheck(CGSizeEqualToSize(snapshotIndicator.bounds.size,indicator.bounds.size));
    for(NSNumber *dark in @[@NO,@YES]) {
        bar.traitCollection.userInterfaceStyle=dark.boolValue ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
        CSTestReduceTransparencyEnabled=YES;
        [NSNotificationCenter.defaultCenter postNotificationName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];DrainClickQueue();
        // Preferences/accessibility notifications intentionally stop and rebuild
        // feedback views, so re-find the new capsule after that boundary.
        found=FindIndicator(bar);MaterialCheck([found isKindOfClass:CSTabBarMaterialView.class]);indicator=(id)found;
        MaterialCheck(!indicator.effect && !indicator.usingNativeGlass && MaterialHasVisibleOpaqueFill(indicator));
        UIColor *selectionFill=MaterialOpaqueFillColor(indicator),*barFill=MaterialOpaqueFillColor(MaterialInSurface(MaterialMainSurface(bar)));
        MaterialCheck(selectionFill && barFill && !equal(selectionFill.red,barFill.red));
        CSTestReduceTransparencyEnabled=NO;
        [NSNotificationCenter.defaultCenter postNotificationName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];DrainClickQueue();
        indicator=(id)FindIndicator(bar);
        CheckGlassSelection(bar,indicator,indicator.effect);
    }
    bar.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;
    [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
    MaterialCheck(FindIndicator(bar)==indicator && !indicator.effect && !indicator.usingNativeGlass);
    MaterialCheck(equal(indicator.backgroundColor.red,.6) && equal(indicator.backgroundColor.green,.3) && equal(indicator.backgroundColor.blue,.8) && equal(indicator.backgroundColor.alpha,1));
    [isolated setInteger:CSTabBarMaterialLiquidGlass forKey:kTabBarMaterialKey];
    [isolated setInteger:CSTabBarClickEffectUnderline forKey:kTabBarClickEffectKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
    found=FindIndicator(bar);MaterialCheck([found isKindOfClass:CSTabBarMaterialView.class]);
    CSTabBarMaterialView *underline=(id)found;
    MaterialCheck(!underline.effect && !underline.usingNativeGlass && equal(CGRectGetHeight(underline.frame),3));
    MaterialCheck(equal(underline.backgroundColor.red,.6) && equal(underline.backgroundColor.alpha,1));
    [isolated setInteger:CSTabBarClickEffectNone forKey:kTabBarClickEffectKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
    MaterialCheck(FindIndicator(bar)==nil);
    for(NSString *key in @[kTabBarIndicatorColorRedKey,kTabBarIndicatorColorGreenKey,kTabBarIndicatorColorBlueKey,kTabBarIndicatorColorAlphaKey])
        [isolated removeObjectForKey:key];
}
static CAShapeLayer *MaterialStrokeLayer(UIView *view) {
    for(CALayer *layer in view.layer.sublayers)
        if([layer isKindOfClass:CAShapeLayer.class]) return (id)layer;
    return nil;
}
static CAGradientLayer *MaterialEdgeLayer(CSTabBarMaterialView *view) {
    for(CALayer *layer in view.contentView.layer.sublayers)
        if([layer isKindOfClass:CAGradientLayer.class]) return (id)layer;
    return nil;
}
static void ExerciseFunctionBorder(MMTabBar *bar,NSArray *items,BOOL modern,id owner) {
    if(CSTabBarPreferences.current.structure==CSTabBarStructureClassic) return;
    NSArray *editedKeys=@[kTabBarMaterialKey,kTabBarFunctionBorderWidthKey,kTabBarBorderWidthKey,
        kTabBarBorderColorRedKey,kTabBarBorderColorGreenKey,kTabBarBorderColorBlueKey,kTabBarBorderColorAlphaKey];
    NSMutableDictionary *saved=[NSMutableDictionary dictionary];
    for(NSString *key in editedKeys)saved[key]=[isolated objectForKey:key] ?: NSNull.null;
    FunctionSetColor(@"com.wechat.enhance.tabbar_style.border_color",.2,.3,.4,.9);
    [isolated setDouble:3.25 forKey:kTabBarBorderWidthKey];
    for(NSNumber *material in @[@0,@1]) {
        [isolated setInteger:material.integerValue forKey:kTabBarMaterialKey];
        BOOL glass=material.integerValue==CSTabBarMaterialLiquidGlass;
        for(NSNumber *width in @[@0,@.5,@2.5]) {
            [isolated setObject:width forKey:kTabBarFunctionBorderWidthKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
            CGFloat effectiveWidth=glass ? 0 : width.doubleValue;
            UIControl *function=FunctionColorControl(bar);CAShapeLayer *stroke=MaterialStrokeLayer(function);
            CSTabBarMaterialView *effect=(id)FunctionColorMaterial(function);CAShapeLayer *mainStroke=MaterialStrokeLayer(MaterialMainSurface(bar));
            MaterialCheck(function && stroke && equal(stroke.lineWidth,effectiveWidth));
            MaterialCheck(!glass || stroke.path==NULL || stroke.hidden);
            MaterialCheck(equal(effect.edgeHighlightWidth,effectiveWidth) && equal(mainStroke.lineWidth,3.25));
            MaterialCheck(!glass || (effect.usingNativeGlass && [effect.effect isKindOfClass:UIGlassEffect.class]));
            MaterialCheck(equal(CSTabBarPreferences.current.functionBorderWidth,width.doubleValue) && [width isEqual:[isolated objectForKey:kTabBarFunctionBorderWidthKey]]);
            UIView *snapshot=MaterialSnapshot(bar,items,modern);UIControl *copy=FunctionColorControl(snapshot);
            CAShapeLayer *copyStroke=MaterialStrokeLayer(copy);
            MaterialCheck(copy && !copy.userInteractionEnabled && copyStroke && equal(copyStroke.lineWidth,effectiveWidth));
            MaterialCheck(!glass || copyStroke.path==NULL || copyStroke.hidden);
            MaterialCheck(equal([(CSTabBarMaterialView *)FunctionColorMaterial(copy) edgeHighlightWidth],effectiveWidth));
            MaterialCheck(equal(MaterialStrokeLayer(MaterialMainSurface(snapshot)).lineWidth,3.25));
            NSUInteger actions=functionActionCount;[function sendActionsForControlEvents:UIControlEventTouchUpInside];
            MaterialCheck(functionActionCount==actions+1 && lastFunctionSource==owner);
        }
        [isolated removeObjectForKey:kTabBarFunctionBorderWidthKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
        MaterialCheck(equal(MaterialStrokeLayer(FunctionColorControl(bar)).lineWidth,glass ? 0 : 3.25));
    }
    // Glass suppresses the fixed rim even when the system effect is unavailable.
    CSTestGlassAvailable=NO;
    for(NSNumber *width in @[@0,@2.5]) {
        [isolated setObject:width forKey:kTabBarFunctionBorderWidthKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
        CSTabBarMaterialView *effect=(id)FunctionColorMaterial(FunctionColorControl(bar));
        CAGradientLayer *edge=MaterialEdgeLayer(effect);CAShapeLayer *mask=(id)edge.mask;
        MaterialCheck(!effect.usingNativeGlass && [effect.effect isKindOfClass:UIBlurEffect.class]);
        MaterialCheck(edge && mask && equal(mask.lineWidth,0));
        MaterialCheck(equal(edge.opacity,0) && mask.path==NULL);
        MaterialCheck(equal(MaterialStrokeLayer(MaterialMainSurface(bar)).lineWidth,3.25));
    }
    CSTestGlassAvailable=YES;
    [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
    CAShapeLayer *restoredStroke=MaterialStrokeLayer(FunctionColorControl(bar));
    MaterialCheck(restoredStroke && !restoredStroke.hidden && restoredStroke.path!=NULL && equal(restoredStroke.lineWidth,2.5));
    MaterialCheck(equal(MaterialStrokeLayer(MaterialMainSurface(bar)).lineWidth,3.25));
    [isolated removeObjectForKey:kTabBarFunctionBorderWidthKey];FunctionClearColor(@"com.wechat.enhance.tabbar_style.border_color");
    [CSTabBarPreferences reload];CSTabBarUpdate(bar);
    CGFloat fallback=CSTabBarPreferences.current.structure==CSTabBarStructureCentered ? .5 : 0;
    MaterialCheck(equal(MaterialStrokeLayer(FunctionColorControl(bar)).lineWidth,fallback));
    MaterialCheck(equal(MaterialStrokeLayer(MaterialMainSurface(bar)).lineWidth,0));
    for(NSString *key in editedKeys) {
        id value=saved[key];if(value==NSNull.null)[isolated removeObjectForKey:key];else[isolated setObject:value forKey:key];
    }
    [CSTabBarPreferences reload];CSTabBarUpdate(bar);
}
static void ExerciseMaterialHost(BOOL modern) {
    UIWindow *window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,390,844)];
    UIView *root=[[UIView alloc] initWithFrame:window.bounds];[window addSubview:root];
    MMTabBar *bar=modern ? (id)[WCTabBarView new] : [MMTabBar new];
    bar.frame=CGRectMake(0,761,390,83);[root addSubview:bar];
    UIColor *native=[UIColor colorWithRed:.9 green:.9 blue:.9 alpha:1];bar.backgroundColor=native;
    UIView *background=[[UIView alloc] initWithFrame:bar.bounds];[bar addSubview:background];
    id owner=modern ? (id)[NewMainTabBarViewController new] : [MainTabBarViewController new];[owner setView:root];
    if (modern) {((WCTabBarView *)bar).backgroundContentView=background;((WCTabBarView *)bar).visibilityDelegate=owner;[owner setTabBarView:(id)bar];}
    else {bar.backgroundView=background;bar.customDelegate=owner;[owner setTabBar:bar];}
    NSMutableArray *models=[NSMutableArray array],*items=[NSMutableArray array],*buttons=[NSMutableArray array],*images=[NSMutableArray array],*badges=[NSMutableArray array];
    for (NSUInteger i=0;i<4;i++) {
        MMTabbarItem *model=[MMTabbarItem new];model.index=i;[models addObject:model];
        MMMainTabBarItemView *wrapper=StructureModernButton(model,i);MMTabBarItemView *item=wrapper.itemView;
        item.imageView.image=[UIImage new];[images addObject:item.imageView.image];[badges addObject:item.badgeView];
        UIControl *button=modern ? wrapper : [[UIControl alloc] initWithFrame:wrapper.frame];
        [button addTarget:owner action:@selector(nativeClick:) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:button];if (!modern) {item.frame=wrapper.frame;[bar addSubview:item];}
        [items addObject:item];[buttons addObject:button];
    }
    bar.items=models;if(modern)((WCTabBarView *)bar).itemViews=buttons;else{bar.tabBarItemViews=items;[owner setButtons:buttons];}
    [isolated setBool:YES forKey:kTabBarStyleEnabledKey];[isolated setDouble:.9 forKey:kTabBarScaleKey];
    [isolated setInteger:CSTabBarClickEffectNone forKey:kTabBarClickEffectKey];
    [isolated setObject:@"global_search" forKey:kTabBarFunctionActionKey];
    FunctionSetColor(@"com.wechat.enhance.tabbar_style.bg_color",.7,.6,.5,.8);
    FunctionSetColor(kTabBarFunctionBackgroundColorKey,.1,.2,.3,.4);
    FunctionSetColor(kTabBarFunctionIconColorKey,.2,.4,.6,.8);
    for (NSNumber *structure in @[@0,@1,@2]) {
        [isolated setInteger:structure.integerValue forKey:kTabBarStructureKey];
        [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
        CGRect frames[4],badgeFrames[4];for(NSUInteger i=0;i<4;i++){frames[i]=[buttons[i] frame];badgeFrames[i]=[items[i] badgeView].frame;}
        for (NSNumber *choice in @[@0,@1,@0,@1]) {
            BOOL glass=choice.boolValue;
            [isolated setInteger:choice.integerValue forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
            UIView *surface=MaterialMainSurface(bar);CSTabBarMaterialView *material=MaterialInSurface(surface);
            UIControl *function=FunctionColorControl(bar);CSTabBarMaterialView *functionMaterial=(id)FunctionColorMaterial(function);
            MaterialCheck(material && material.hidden==!glass && material.usingNativeGlass==glass);
            MaterialCheck(glass ? equal(surface.backgroundColor.alpha,0) : surface.backgroundColor==CSTabBarPreferences.current.backgroundColor);
            MaterialCheck(MaterialCount(bar)==(structure.integerValue ? 2u : 1u));
            MaterialCheck(equal(CSTabBarPreferences.current.backgroundColor.red,.7) && equal(CSTabBarPreferences.current.functionBackgroundColor.red,.1));
            if (structure.integerValue) {
                MaterialCheck(function && functionMaterial && functionMaterial.hidden==!glass && functionMaterial.usingNativeGlass==glass);
                MaterialCheck(glass ? equal(function.backgroundColor.alpha,0) : function.backgroundColor==CSTabBarPreferences.current.functionBackgroundColor);
                MaterialCheck(equal(FunctionColorImage(function).image.appliedTint.red,.2) && equal(FunctionColorImage(function).image.appliedTint.alpha,.8));
                NSUInteger actions=functionActionCount;[function sendActionsForControlEvents:UIControlEventTouchUpInside];
                MaterialCheck(functionActionCount==actions+1 && lastFunctionSource==owner);
            }
            for(NSUInteger i=0;i<4;i++) {
                MaterialCheck([items[i] imageView].image==images[i] && [items[i] badgeView]==badges[i]);
                MaterialCheck(CGRectEqualToRect([buttons[i] frame],frames[i]) && CGRectEqualToRect([items[i] badgeView].frame,badgeFrames[i]));
            }
            UIVisualEffect *effect=material.effect;NSUInteger creations=CSTestGlassCreationCount,blur=CSTestBlurCreationCount;
            for(NSUInteger i=0;i<30;i++)CSTabBarUpdate(bar);
            MaterialCheck(material.effect==effect && CSTestGlassCreationCount==creations && CSTestBlurCreationCount==blur);
            MaterialCheck(MaterialCount(bar)==(structure.integerValue ? 2u : 1u));
            UIView *snapshot=MaterialSnapshot(bar,items,modern);
            CSTabBarMaterialView *snapshotMaterial=MaterialInSurface(MaterialMainSurface(snapshot));
            MaterialCheck(snapshotMaterial && snapshotMaterial.usingNativeGlass==glass && snapshotMaterial.hidden==!glass);
            UIControl *snapshotFunction=FunctionColorControl(snapshot);
            if(structure.integerValue) {
                MaterialCheck(snapshotFunction && !snapshotFunction.userInteractionEnabled && [(CSTabBarMaterialView *)FunctionColorMaterial(snapshotFunction) usingNativeGlass]==glass);
                NSUInteger actions=functionActionCount;[snapshotFunction sendActionsForControlEvents:UIControlEventTouchUpInside];MaterialCheck(actions==functionActionCount);
            }
        }
        // Accessibility notifications update the live material without edits to preferences.
        CSTestReduceTransparencyEnabled=YES;
        [NSNotificationCenter.defaultCenter postNotificationName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];DrainClickQueue();
        CSTabBarMaterialView *material=MaterialInSurface(MaterialMainSurface(bar));
        MaterialCheck(!material.effect && MaterialHasVisibleOpaqueFill(material));
        if(structure.integerValue) MaterialCheck(!FunctionColorMaterial(FunctionColorControl(bar)).effect);
        CSTestReduceTransparencyEnabled=NO;
        [NSNotificationCenter.defaultCenter postNotificationName:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];DrainClickQueue();
        MaterialCheck(material.usingNativeGlass);
        NSInteger clicks=[owner nativeClicks];[(UIControl *)buttons[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
        MaterialCheck([owner nativeClicks]==clicks+1 && [owner selectedIndex]==2);
        ExerciseSelectionMaterial(bar,items,buttons,modern,owner);
        ExerciseFunctionBorder(bar,items,modern,owner);
        [isolated setBool:NO forKey:kTabBarStyleEnabledKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
        MaterialCheck(!background.hidden && bar.backgroundColor==native && MaterialCount(bar)==0 && !FunctionColorControl(bar));
        [isolated setBool:YES forKey:kTabBarStyleEnabledKey];
    }
    [root removeFromSuperview];
}
static void TestTabBarMaterials(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];[isolated setPersistentDomain:@{} forName:suite];
    TestMaterialPreferences(suite);TestFunctionBorderPreferences(suite);TestSharedMaterialComponent();ExerciseMaterialHost(NO);ExerciseMaterialHost(YES);
    CSTestGlassAvailable=YES;CSTestGlassCreationMode=0;CSTestReduceTransparencyEnabled=NO;
    [isolated setPersistentDomain:saved forName:suite];RefreshClickPreferences();
    NSLog(@"tabbar liquid glass/fallback/native restore: PASS (%lu checks)",(unsigned long)materialChecks);
}
#undef MaterialCheck
