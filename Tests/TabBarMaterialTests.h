#import "CSTabBarMaterialView.h"

// Material decisions and lifecycle are executable on macOS; physical optical
// quality and UIKit's native refraction still require an iOS device.
static NSUInteger materialChecks;
#define MaterialCheck(condition) do {materialChecks++; if(!(condition)){NSLog(@"tabbar material FAIL line %d: %s",__LINE__,#condition);exit(1);}} while(0)

static BOOL MaterialHasVisibleOpaqueFill(CSTabBarMaterialView *view) {
    for (UIView *child in view.contentView.subviews)
        if (!child.hidden && child.backgroundColor && equal(child.backgroundColor.alpha,1)) return YES;
    return NO;
}

static void TestMaterialPreferences(NSString *suite) {
    [isolated removeObjectForKey:kTabBarMaterialKey];
    NSDictionary *before=[isolated persistentDomainForName:suite];
    [CSTabBarPreferences reload];
    MaterialCheck(CSTabBarPreferences.current.material==CSTabBarMaterialStandard);
    MaterialCheck([[isolated persistentDomainForName:suite] isEqualToDictionary:before]);
    for (NSNumber *value in @[@0,@1]) {
        [isolated setObject:value forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];
        MaterialCheck(CSTabBarPreferences.current.material==CSTabBarMaterialStandard);
        MaterialCheck([[isolated objectForKey:kTabBarMaterialKey] isEqual:value]);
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
static void TestCenterCrystalMaterial(void) {
    UITraitCollection *traits=[UITraitCollection new];
    CSTabBarMaterialView *view=[CSTabBarMaterialView new];
    CGRect target=CGRectMake(0,0,69,62);
    for (NSNumber *dark in @[@NO,@YES]) {
        traits.userInterfaceStyle=dark.boolValue ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
        for (NSNumber *reduced in @[@NO,@YES]) {
            CSTestReduceTransparencyEnabled=reduced.boolValue;
            CGFloat side=[view applyCenterCrystalInBounds:target scale:1 traitCollection:traits];
            MaterialCheck(equal(side,24) && CGRectEqualToRect(view.frame,CGRectMake(12.5,9,44,44)));
            MaterialCheck(reduced.boolValue ? MaterialHasVisibleOpaqueFill(view) : view.usingNativeGlass);
            CAGradientLayer *ring=(id)view.contentView.layer.sublayers.lastObject;
            MaterialCheck([ring.type isEqual:kCAGradientLayerConic] && !ring.hidden && ring.colors.count>3);
            MaterialCheck([ring.colors.firstObject isEqual:ring.colors.lastObject]);
            CAShapeLayer *mask=(id)ring.mask;
            MaterialCheck(mask.path && mask.lineWidth>=1 && mask.lineWidth<=2);
            NSUInteger count=view.contentView.layer.sublayers.count;
            UIVisualEffect *effect=view.effect;
            [view applyCenterCrystalInBounds:target scale:1 traitCollection:traits];
            MaterialCheck(view.effect==effect && count==view.contentView.layer.sublayers.count);
            [view applyMaterial:CSTabBarMaterialStandard cornerRadius:22 traitCollection:traits];
            MaterialCheck(ring.hidden && [ring.type isEqual:kCAGradientLayerAxial]);
        }
    }
    CSTestReduceTransparencyEnabled=NO;
    CSTestGlassAvailable=NO;
    [view applyCenterCrystalInBounds:CGRectMake(0,0,44,44) scale:.75 traitCollection:traits];
    MaterialCheck(!view.usingNativeGlass && [view.effect isKindOfClass:UIBlurEffect.class]);
    MaterialCheck(equal(view.bounds.size.width,32) && equal(view.bounds.size.height,32));
    [view applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:16 traitCollection:traits];
    CAGradientLayer *fallback=(id)view.contentView.layer.sublayers.lastObject;
    MaterialCheck(!fallback.hidden && [fallback.type isEqual:kCAGradientLayerAxial] && fallback.colors.count==4);
}
static void TestTabBarMaterials(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];[isolated setPersistentDomain:@{} forName:suite];
    TestMaterialPreferences(suite);TestFunctionBorderPreferences(suite);TestSharedMaterialComponent();TestCenterCrystalMaterial();
    CSTestGlassAvailable=YES;CSTestGlassCreationMode=0;CSTestReduceTransparencyEnabled=NO;
    [isolated setPersistentDomain:saved forName:suite];RefreshClickPreferences();
    NSLog(@"tabbar legacy material preference/shared material: PASS (%lu checks)",(unsigned long)materialChecks);
}
#undef MaterialCheck
