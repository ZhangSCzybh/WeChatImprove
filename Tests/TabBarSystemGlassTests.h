#import "CSTabBarSystemGlass.h"

// Host tests exercise the native bridge and host routing. UIKit's liquid lens,
// refraction and drag interpolation are deliberately not recreated by doubles.
static NSUInteger systemGlassChecks;
#define SystemGlassCheck(condition) do { systemGlassChecks++; if (!(condition)) { NSLog(@"tabbar system glass FAIL line %d: %s",__LINE__,#condition);exit(1); } } while (0)

static CSTabBarSystemGlass *FindSystemGlass(UIView *view) {
    if ([view isKindOfClass:CSTabBarSystemGlass.class]) return (id)view;
    for (UIView *child in view.subviews) { CSTabBarSystemGlass *found=FindSystemGlass(child);if(found)return found; }
    return nil;
}
static UIImage *SystemGlassImage(CGFloat width,CGFloat height) {
    UIImage *image=[UIImage new];image.size=CGSizeMake(width,height);image.scale=3;image.renderingMode=UIImageRenderingModeAlwaysOriginal;return image;
}
static NSArray<UITabBarItem *> *SystemGlassModels(void) {
    NSMutableArray *items=[NSMutableArray array];
    for (NSUInteger i=0;i<4;i++) {
        UITabBarItem *item=[[UITabBarItem alloc] initWithTitle:[NSString stringWithFormat:@"Page %lu",(unsigned long)i] image:SystemGlassImage(52,40) tag:20+i];
        item.selectedImage=SystemGlassImage(24,24);item.badgeValue=i==1 ? @"8" : nil;
        item.accessibilityLabel=[NSString stringWithFormat:@"Spoken %lu",(unsigned long)i];item.accessibilityHint=@"Open page";
        item.accessibilityValue=@"Unread";item.accessibilityIdentifier=[NSString stringWithFormat:@"source.tab.%lu",(unsigned long)i];item.isAccessibilityElement=YES;
        item.badgeColor=[UIColor colorWithRed:.7 green:.2 blue:.3 alpha:1];
        [item setTitleTextAttributes:@{@"weight":@600} forState:UIControlStateSelected];
        [item setBadgeTextAttributes:@{@"size":@10} forState:UIControlStateNormal];
        [items addObject:item];
    }
    return items;
}
static void TestSystemGlassComponent(void) {
    CSTestSystemGlassAvailable=NO;
    SystemGlassCheck(![CSTabBarSystemGlass isAvailable]);
    SystemGlassCheck(![[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(0,0,351,52)]);
    CSTestSystemGlassAvailable=YES;CSTestGlassAvailable=NO;
    SystemGlassCheck(![CSTabBarSystemGlass isAvailable]);
    CSTestGlassAvailable=YES;
    SystemGlassCheck([CSTabBarSystemGlass isAvailable]);
    CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(0,0,351,52)];
    SystemGlassCheck(glass && [glass.tabBar isKindOfClass:UITabBar.class] && glass.tabBar.superview==glass);
    SystemGlassCheck([CSTabBarSystemGlass visualProviderClassForTabBar:glass.tabBar]==NSClassFromString(@"CSTestNativeTabBarVisualProvider"));
    SystemGlassCheck(![CSTabBarSystemGlass visualProviderClassForTabBar:[UITabBar new]]);
    SystemGlassCheck(![CSTabBarSystemGlass visualProviderClassForTabBar:[MMTabBar new]]);
    SystemGlassCheck(equal(glass.safeAreaInsets.bottom,0) && equal(glass.tabBar.safeAreaInsets.bottom,0));
    NSArray<UITabBarItem *> *sources=SystemGlassModels();UIColor *tint=[UIColor colorWithRed:.1 green:.7 blue:.3 alpha:1];
    [glass updateWithItems:sources selectedIndex:2 hideTitles:NO tintColor:tint];
    [glass layoutIfNeeded];
    SystemGlassCheck(CGRectEqualToRect(glass.tabBar.frame,glass.bounds));
    SystemGlassCheck(glass.selectedIndex==2 && glass.tabBar.items.count==4 && glass.tabBar.tintColor==tint);
    for (NSUInteger i=0;i<4;i++) {
        UITabBarItem *source=sources[i],*copy=glass.tabBar.items[i];
        SystemGlassCheck(copy!=source && [copy.title isEqual:source.title] && [copy.accessibilityLabel isEqual:source.accessibilityLabel]);
        SystemGlassCheck([copy.accessibilityHint isEqual:source.accessibilityHint] && copy.tag==source.tag && copy.enabled==source.enabled);
        SystemGlassCheck([copy.accessibilityValue isEqual:source.accessibilityValue] && [copy.accessibilityIdentifier isEqual:source.accessibilityIdentifier] && copy.isAccessibilityElement);
        SystemGlassCheck(copy.badgeValue==source.badgeValue && copy.badgeColor==source.badgeColor);
        SystemGlassCheck(MAX(copy.image.size.width,copy.image.size.height)<=26 && copy.image.renderingMode==source.image.renderingMode);
        SystemGlassCheck(copy.selectedImage==source.selectedImage);
        SystemGlassCheck([[copy titleTextAttributesForState:UIControlStateSelected] isEqual:[source titleTextAttributesForState:UIControlStateSelected]]);
        SystemGlassCheck([[copy badgeTextAttributesForState:UIControlStateNormal] isEqual:[source badgeTextAttributesForState:UIControlStateNormal]]);
        SystemGlassCheck(equal(source.image.size.width,52) && [source.title hasPrefix:@"Page"]);
    }
    NSArray<UITabBarItem *> *copies=glass.tabBar.items;UIImage *scaled=copies[0].image;
    NSUInteger animations=CSTestViewAnimations.count;
    for(NSUInteger pass=0;pass<20;pass++) [glass updateWithItems:sources selectedIndex:2 hideTitles:NO tintColor:tint];
    SystemGlassCheck(glass.tabBar.items==copies && [glass.tabBar.items[0] image]==scaled);
    SystemGlassCheck(CSTestViewAnimations.count==animations);
    [glass updateWithItems:sources selectedIndex:1 hideTitles:YES tintColor:tint];
    SystemGlassCheck(![glass.tabBar.items[0] title] && [[glass.tabBar.items[0] accessibilityLabel] isEqual:[sources[0] accessibilityLabel]]);
    SystemGlassCheck(equal(MAX([glass.tabBar.items[0] image].size.width,[glass.tabBar.items[0] image].size.height),34));
    __block NSUInteger calls=0,last=NSNotFound;
    glass.selectionHandler=^(NSUInteger index){calls++;last=index;};
    UITabBarItem *valid=glass.tabBar.items[3];glass.tabBar.selectedItem=valid;
    [glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:valid];
    SystemGlassCheck(calls==1 && last==3 && glass.selectedIndex==3);
    valid.enabled=NO;[glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:valid];
    [glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:[UITabBarItem new]];
    [glass.tabBar.delegate tabBar:[UITabBar new] didSelectItem:glass.tabBar.items[0]];
    SystemGlassCheck(calls==1);
    [glass invalidateInteraction];SystemGlassCheck(glass.tabBar.userInteractionEnabled);
    UIView *snapshot=[glass snapshotAfterScreenUpdates:YES];SystemGlassCheck(snapshot && !snapshot.userInteractionEnabled);
    [glass updateWithItems:@[] selectedIndex:0 hideTitles:NO tintColor:nil];
    SystemGlassCheck(glass.tabBar.items.count==0 && !glass.tabBar.userInteractionEnabled && glass.selectedIndex==NSNotFound);
    [glass updateWithItems:sources selectedIndex:0 hideTitles:NO tintColor:nil];
    SystemGlassCheck(glass.tabBar.items.count==4 && glass.selectedIndex==0 && glass.tabBar.userInteractionEnabled);
    CSTestSystemGlassAvailable=NO;
}

// Model only UIKit's stable geometry: a responsive platter, fixed native
// height and padding between the platter and its item controls.
@interface CSTestLiquidLensView : UIView @end
@implementation CSTestLiquidLensView @end
@interface _UITabBarGlassBackground : UIView @end
@implementation _UITabBarGlassBackground @end
@interface _UITabBarItemPlatterView : UIView @end
@implementation _UITabBarItemPlatterView @end
@interface CSTestNativeGlassFilter : NSObject
@property(nonatomic,copy) NSString *name;
@end
@implementation CSTestNativeGlassFilter @end
static CALayer *SystemGlassFilterLayer(void) {
    CALayer *layer=[CALayer layer];CSTestNativeGlassFilter *filter=[CSTestNativeGlassFilter new];filter.name=@"glassBackground";layer.filters=@[filter];layer.cornerRadius=20;layer.masksToBounds=YES;return layer;
}
static void LayoutSystemGlass(CSTabBarSystemGlass *glass) { [glass.tabBar layoutIfNeeded];[glass layoutIfNeeded]; }
static BOOL SystemGlassRectsEqual(CGRect a,CGRect b) {
    return equal(a.origin.x,b.origin.x) && equal(a.origin.y,b.origin.y) && equal(a.size.width,b.size.width) && equal(a.size.height,b.size.height);
}
static CGRect SystemGlassActualFixtureContentRect(CSTabBarSystemGlass *glass) {
    CALayer *platter=glass.tabBar.testNativeGlassLayer;
    if(platter && glass.tabBar.testNativeGlassCarrierMode>=2) {
        UIEdgeInsets insets=glass.tabBar.testNativeLayoutInsets;
        CGRect visible=CGRectMake(insets.left,insets.top,MAX(1,glass.tabBar.bounds.size.width-insets.left-insets.right),glass.tabBar.testNativeRowHeight);
        return [glass.tabBar convertRect:visible toView:glass];
    }
    if(glass.tabBar.testNativeGlassCarrierMode==1)platter=nil;
    return platter ? [platter convertRect:platter.bounds toLayer:glass.layer] :
        [glass.tabBar.testNativeItemRow convertRect:glass.tabBar.testNativeItemRow.bounds toView:glass];
}
static void InstallSystemGlassItemRow(CSTabBarSystemGlass *glass,BOOL withFilter) {
    glass.tabBar.testNativeRowMode=YES;
    glass.tabBar.testNativeLayoutInsets=(UIEdgeInsets){7,11,5,13};
    glass.tabBar.testNativeRowHeight=58;
    glass.tabBar.testNativeItemPadding=withFilter ? (UIEdgeInsets){3,8,3,8} : UIEdgeInsetsZero;
    if(withFilter){glass.tabBar.testNativeGlassLayer=SystemGlassFilterLayer();[glass.tabBar.layer addSublayer:glass.tabBar.testNativeGlassLayer];}
    LayoutSystemGlass(glass);
}
static void TestSystemGlassMeasuredLayout(void) {
    CSTestSystemGlassAvailable=YES;
    for(NSNumber *filtered in @[@NO,@YES]) {
        CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(19,15,320,52)];
        [glass updateWithItems:SystemGlassModels() selectedIndex:0 hideTitles:NO tintColor:nil];
        SystemGlassCheck(glass.itemFrames.count==0 && CGRectEqualToRect(glass.itemContentRect,glass.bounds));
        __block NSUInteger callbacks=0;__weak CSTabBarSystemGlass *weakGlass=glass;
        glass.contentLayoutHandler=^{ callbacks++;[weakGlass layoutIfNeeded]; };
        InstallSystemGlassItemRow(glass,filtered.boolValue);
        NSArray<UIControl *> *controls=glass.tabBar.testNativeControls;controls[1].enabled=NO;
        SystemGlassCheck(callbacks==1 && glass.itemFrames.count==4 && SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        for(NSNumber *width in @[@176,@240,@320,@390,@744,@1024]) for(NSNumber *height in @[@44,@52,@62,@80]) {
            glass.frame=CGRectMake(19,15,width.doubleValue,height.doubleValue);LayoutSystemGlass(glass);
            SystemGlassCheck(SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
            SystemGlassCheck(equal(glass.tabBar.transform.a,glass.tabBar.transform.d) && equal(glass.tabBar.transform.b,0) && equal(glass.tabBar.transform.c,0));
            for(NSUInteger i=0;i<4;i++){
                CGRect expected=[controls[i] convertRect:controls[i].bounds toView:glass];
                SystemGlassCheck(SystemGlassRectsEqual(glass.itemFrames[i].CGRectValue,expected));
            }
            // UIKit's raw item dimensions remain owned by its layout fixture.
            SystemGlassCheck(equal(controls[0].frame.size.height,filtered.boolValue?52:58));
        }
        CGRect canvas=glass.tabBar.bounds,content=glass.itemContentRect;CGPoint center=glass.tabBar.center;
        CGAffineTransform transform=glass.tabBar.transform;NSUInteger stableCallbacks=callbacks;
        for(NSUInteger i=0;i<20;i++)LayoutSystemGlass(glass);
        SystemGlassCheck(callbacks==stableCallbacks && CGRectEqualToRect(glass.tabBar.bounds,canvas) && CGPointEqualToPoint(glass.tabBar.center,center) && CGAffineTransformEqualToTransform(glass.tabBar.transform,transform));
        // A transition/provider may finish its native child layout after the
        // wrapper was fitted. No manual wrapper layout is allowed to rescue it.
        glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
        glass.tabBar.testNativeLateTransform=CGAffineTransformIdentity;
        glass.tabBar.testNativeLateCenter=CGPointMake(center.x+17,center.y-23);
        [glass.tabBar layoutSubviews];
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        SystemGlassCheck(CGPointEqualToPoint(glass.tabBar.center,center) && CGAffineTransformEqualToTransform(glass.tabBar.transform,transform));
        glass.tabBar.bounds=CGRectMake(0,0,canvas.size.width,canvas.size.height+31);
        [glass.tabBar layoutSubviews];
        SystemGlassCheck(CGRectEqualToRect(glass.tabBar.bounds,canvas) && SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        CSTestLiquidLensView *lens=[[CSTestLiquidLensView alloc] initWithFrame:CGRectMake(0,-20,180,100)];
        [lens addSubview:[[UIControl alloc] initWithFrame:lens.bounds]];CALayer *lensGlass=SystemGlassFilterLayer();[lens.layer addSublayer:lensGlass];[glass.tabBar addSubview:lens];
        for(NSUInteger i=0;i<12;i++){lens.frame=CGRectMake(-i*2,-i*3,500+i,150+i);lensGlass.frame=lens.bounds;LayoutSystemGlass(glass);}
        SystemGlassCheck(callbacks==stableCallbacks && SystemGlassRectsEqual(glass.itemContentRect,content) && CGRectEqualToRect(glass.tabBar.bounds,canvas));
        glass.tabBar.effectiveUserInterfaceLayoutDirection=UIUserInterfaceLayoutDirectionRightToLeft;LayoutSystemGlass(glass);
        SystemGlassCheck(callbacks==stableCallbacks+1 && glass.itemFrames.count==4 && SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        for(NSUInteger i=0;i<4;i++)SystemGlassCheck(SystemGlassRectsEqual(glass.itemFrames[i].CGRectValue,[controls[3-i] convertRect:controls[3-i].bounds toView:glass]));
        NSArray *settledFrames=glass.itemFrames;CGRect settledContent=glass.itemContentRect;
        controls[2].hidden=YES;LayoutSystemGlass(glass);
        SystemGlassCheck([glass.itemFrames isEqual:settledFrames] && SystemGlassRectsEqual(glass.itemContentRect,settledContent));
        SystemGlassCheck(CGPointEqualToPoint(glass.tabBar.center,center) && CGAffineTransformEqualToTransform(glass.tabBar.transform,transform));
        controls[2].hidden=NO;LayoutSystemGlass(glass);SystemGlassCheck(glass.itemFrames.count==4);
        UIControl *unexpected=[[UIControl alloc] initWithFrame:CGRectMake(0,0,20,20)];[glass.tabBar addSubview:unexpected];LayoutSystemGlass(glass);
        SystemGlassCheck([glass.itemFrames isEqual:settledFrames] && SystemGlassRectsEqual(glass.itemContentRect,settledContent));[unexpected removeFromSuperview];LayoutSystemGlass(glass);SystemGlassCheck(glass.itemFrames.count==4);
        glass.tabBar.testNativeRowMode=NO;CGRect original=controls[0].frame;
        controls[0].frame=CGRectMake(NAN,0,74,58);LayoutSystemGlass(glass);SystemGlassCheck([glass.itemFrames isEqual:settledFrames]);
        controls[0].frame=original;glass.tabBar.testNativeRowMode=YES;LayoutSystemGlass(glass);SystemGlassCheck(glass.itemFrames.count==4);
        glass.tabBar.testNativeRowMode=NO;controls[0].frame=CGRectMake(0,0,0,58);LayoutSystemGlass(glass);SystemGlassCheck([glass.itemFrames isEqual:settledFrames]);
        glass.tabBar.testNativeRowMode=YES;LayoutSystemGlass(glass);SystemGlassCheck(glass.itemFrames.count==4);
        glass.tabBar.testNativeRowMode=NO;[glass.tabBar.testNativeItemRow removeFromSuperview];[glass.tabBar.testNativeGlassLayer removeFromSuperlayer];
        glass.frame=CGRectMake(19,15,330,60);LayoutSystemGlass(glass);
        SystemGlassCheck(glass.itemFrames.count==0 && CGRectEqualToRect(glass.itemContentRect,glass.bounds));glass.contentLayoutHandler=nil;
    }
}

static void TestSystemGlassLateCarrierLayout(void) {
    CSTestSystemGlassAvailable=YES;
    for(NSUInteger mode=1;mode<=5;mode++) for(NSNumber *rawHeight in @[@58,@62]) {
        CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(19,15,320,52)];
        [glass updateWithItems:SystemGlassModels() selectedIndex:0 hideTitles:NO tintColor:nil];
        InstallSystemGlassItemRow(glass,NO);
        glass.tabBar.testNativeRowHeight=rawHeight.doubleValue;
        glass.tabBar.testNativeItemPadding=mode==1 ? UIEdgeInsetsZero : (UIEdgeInsets){3,8,3,8};
        LayoutSystemGlass(glass);
        CGRect originalCanvas=glass.tabBar.bounds;CGPoint originalCenter=glass.tabBar.center;
        CGAffineTransform originalTransform=glass.tabBar.transform;
        // The native provider creates its backdrop carrier after the first fit.
        // Its large capture bounds are intentionally different from its face.
        CALayer *carrier=mode==5 ? [CAShapeLayer layer] : SystemGlassFilterLayer();
        if(mode==5){CSTestNativeGlassFilter *filter=[CSTestNativeGlassFilter new];filter.name=@"glassBackground";carrier.filters=@[filter];}
        carrier.cornerRadius=0;carrier.masksToBounds=NO;
        if(mode==2) {
            CALayer *mask=[CALayer layer];mask.backgroundColor=[UIColor colorWithWhite:0 alpha:1].CGColor;carrier.mask=mask;
        } else if(mode==3) {
            CAShapeLayer *mask=[CAShapeLayer layer];mask.fillColor=[UIColor colorWithWhite:0 alpha:1].CGColor;carrier.mask=mask;
        }
        glass.tabBar.testNativeGlassLayer=carrier;glass.tabBar.testNativeGlassCarrierMode=mode;
        if(mode==4) {
            CALayer *clip=[CALayer layer];clip.masksToBounds=YES;clip.cornerRadius=20;
            glass.tabBar.testNativeGlassClipLayer=clip;[glass.tabBar.layer addSublayer:clip];[clip addSublayer:carrier];
        } else [glass.tabBar.layer addSublayer:carrier];
        LayoutSystemGlass(glass);
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        if(mode==1) {
            // A bare render/capture surface is not a visible shape and must not
            // change a settled fit merely by appearing in the layer tree.
            SystemGlassCheck(CGRectEqualToRect(glass.tabBar.bounds,originalCanvas) && CGPointEqualToPoint(glass.tabBar.center,originalCenter) && CGAffineTransformEqualToTransform(glass.tabBar.transform,originalTransform));
        }
        for(NSNumber *height in @[@44,@52,@62,@80]) {
            glass.frame=CGRectMake(19,15,320,height.doubleValue);LayoutSystemGlass(glass);
            if(!SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds)) NSLog(@"carrier mode=%lu rawHeight=%@ height=%@ actual=%@ wrapper=%@ canvas=%@ center={%g,%g} scale={%g,%g} content=%@",(unsigned long)mode,rawHeight,height,[NSValue valueWithCGRect:SystemGlassActualFixtureContentRect(glass)],[NSValue valueWithCGRect:glass.bounds],[NSValue valueWithCGRect:glass.tabBar.bounds],glass.tabBar.center.x,glass.tabBar.center.y,glass.tabBar.transform.a,glass.tabBar.transform.d,[NSValue valueWithCGRect:glass.itemContentRect]);
            SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
            CGRect fittedCanvas=glass.tabBar.bounds;CGPoint fittedCenter=glass.tabBar.center;
            CGAffineTransform fittedTransform=glass.tabBar.transform;
            for(NSUInteger pass=0;pass<5;pass++) {
                glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
                glass.tabBar.testNativeLateTransform=CGAffineTransformIdentity;
                glass.tabBar.testNativeLateCenter=CGPointMake(fittedCenter.x+9,fittedCenter.y+17);
                [glass.tabBar layoutSubviews];
                SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
                SystemGlassCheck(CGRectEqualToRect(glass.tabBar.bounds,fittedCanvas) && CGPointEqualToPoint(glass.tabBar.center,fittedCenter) && CGAffineTransformEqualToTransform(glass.tabBar.transform,fittedTransform));
            }
        }
        [glass updateWithItems:@[] selectedIndex:0 hideTitles:NO tintColor:nil];
        SystemGlassCheck(glass.itemFrames.count==0 && CGRectEqualToRect(glass.itemContentRect,glass.bounds) && glass.selectedIndex==NSNotFound);
    }
}

// A disabled center spacer need not have a UIControl. Initial visible-platter
// fitting must work even before a complete logical item row is available.
static void TestSystemGlassPlatterWithoutCompleteRow(void) {
    CSTestSystemGlassAvailable=YES;
    NSMutableArray<UITabBarItem *> *models=SystemGlassModels().mutableCopy;
    UITabBarItem *spacer=[UITabBarItem new];spacer.enabled=NO;
    [models insertObject:spacer atIndex:2];
    for(NSNumber *count in @[@0,@4,@6]) for(NSNumber *height in @[@44,@62]) {
        CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(19,15,320,height.doubleValue)];
        [glass updateWithItems:models selectedIndex:0 hideTitles:NO tintColor:nil];
        glass.tabBar.testNativeControlCountAdjustment=count.integerValue-5;
        glass.tabBar.testNativeRowMode=YES;
        glass.tabBar.testNativeLayoutInsets=(UIEdgeInsets){7,11,5,13};
        glass.tabBar.testNativeRowHeight=62;
        glass.tabBar.testNativeItemPadding=(UIEdgeInsets){3,8,3,8};
        glass.tabBar.testNativeGlassLayer=SystemGlassFilterLayer();
        [glass.tabBar.layer addSublayer:glass.tabBar.testNativeGlassLayer];
        LayoutSystemGlass(glass);
        SystemGlassCheck(glass.itemFrames.count==0);
        SystemGlassCheck(SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        CGRect canvas=glass.tabBar.bounds;CGPoint center=glass.tabBar.center;
        CGAffineTransform transform=glass.tabBar.transform;
        for(NSUInteger pass=0;pass<5;pass++) {
            glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
            glass.tabBar.testNativeLateTransform=CGAffineTransformIdentity;
            glass.tabBar.testNativeLateCenter=CGPointMake(center.x+8,center.y-13);
            [glass.tabBar layoutSubviews];
            SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
            SystemGlassCheck(CGRectEqualToRect(glass.tabBar.bounds,canvas) && CGPointEqualToPoint(glass.tabBar.center,center) && CGAffineTransformEqualToTransform(glass.tabBar.transform,transform));
        }
        glass.tabBar.testNativeControlCountAdjustment=0;LayoutSystemGlass(glass);
        SystemGlassCheck(glass.itemFrames.count==5 && SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        NSArray<NSValue *> *settledFrames=glass.itemFrames;
        glass.tabBar.testNativeControlCountAdjustment=count.integerValue-5;LayoutSystemGlass(glass);
        SystemGlassCheck([glass.itemFrames isEqualToArray:settledFrames] && SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        [glass updateWithItems:@[] selectedIndex:0 hideTitles:NO tintColor:nil];
        SystemGlassCheck(glass.itemFrames.count==0 && CGRectEqualToRect(glass.itemContentRect,glass.bounds) && glass.selectedIndex==NSNotFound);
    }
}

static void TestSystemGlassCappedPlatterWidth(void) {
    CSTestSystemGlassAvailable=YES;
    for(NSNumber *width in @[@216,@320,@390]) for(NSNumber *height in @[@44,@62]) {
        CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(19,15,width.doubleValue,height.doubleValue)];
        [glass updateWithItems:SystemGlassModels() selectedIndex:0 hideTitles:NO tintColor:nil];
        glass.tabBar.testNativeMaximumRowWidth=248;
        InstallSystemGlassItemRow(glass,YES);
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
        SystemGlassCheck(SystemGlassRectsEqual(glass.itemContentRect,glass.bounds) && glass.itemFrames.count==4);
        for(NSUInteger i=0;i<glass.itemFrames.count;i++) {
            UIControl *control=glass.tabBar.testNativeControls[i];
            SystemGlassCheck(SystemGlassRectsEqual(glass.itemFrames[i].CGRectValue,[control convertRect:control.bounds toView:glass]));
        }
        CGPoint center=glass.tabBar.center;
        glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
        glass.tabBar.testNativeLateTransform=CGAffineTransformIdentity;
        glass.tabBar.testNativeLateCenter=CGPointMake(center.x-9,center.y+13);
        [glass.tabBar layoutSubviews];
        SystemGlassCheck(SystemGlassRectsEqual(SystemGlassActualFixtureContentRect(glass),glass.bounds));
    }
}

static void TestSystemGlassUnavailableMeasurement(void) {
    CSTestSystemGlassAvailable=YES;
    CSTabBarSystemGlass *glass=[[CSTabBarSystemGlass alloc] initWithFrame:CGRectMake(19,15,320,52)];
    [glass updateWithItems:SystemGlassModels() selectedIndex:0 hideTitles:NO tintColor:nil];
    glass.tabBar.testNativeRowMode=YES;
    glass.tabBar.testNativeControlCountAdjustment=-4;
    glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
    glass.tabBar.testNativeLayoutsBeforeOverride=1;
    glass.tabBar.testNativeLateTransform=CGAffineTransformMakeScale(.8,.8);
    glass.tabBar.testNativeLateCenter=CGPointMake(11,17);
    // Layout the wrapper directly so the second underlying child layout is
    // the sizing pass, which has no confirmed row to record in the fit cache.
    [glass layoutIfNeeded];
    SystemGlassCheck(!glass.tabBar.testNativeOverrideGeometryOnNextLayout);
    SystemGlassCheck(CGRectEqualToRect(glass.tabBar.bounds,glass.bounds));
    SystemGlassCheck(CGPointEqualToPoint(glass.tabBar.center,CGPointMake(CGRectGetMidX(glass.bounds),CGRectGetMidY(glass.bounds))));
    SystemGlassCheck(CGAffineTransformEqualToTransform(glass.tabBar.transform,CGAffineTransformIdentity));
    SystemGlassCheck(glass.itemFrames.count==0 && CGRectEqualToRect(glass.itemContentRect,glass.bounds));
}

@interface SystemGlassHost : NSObject
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIView *root;
@property(nonatomic,strong) MMTabBar *bar;
@property(nonatomic,strong) id owner;
@property(nonatomic,strong) NSArray<MMTabbarItem *> *models;
@property(nonatomic,strong) NSArray<MMTabBarItemView *> *items;
@property(nonatomic,strong) NSArray<UIControl *> *buttons;
@property(nonatomic) BOOL modern;
@end
@implementation SystemGlassHost @end

static SystemGlassHost *MakeSystemGlassHost(BOOL modern) {
    SystemGlassHost *host=[SystemGlassHost new];host.modern=modern;
    host.window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,390,844)];host.window.safeAreaInsets=(UIEdgeInsets){0,0,34,0};
    host.root=[[UIView alloc] initWithFrame:host.window.bounds];[host.window addSubview:host.root];
    host.bar=modern ? (id)[WCTabBarView new] : [MMTabBar new];host.bar.frame=CGRectMake(0,761,390,83);[host.root addSubview:host.bar];
    UIView *background=[[UIView alloc] initWithFrame:host.bar.bounds];[host.bar addSubview:background];
    host.owner=modern ? (id)[NewMainTabBarViewController new] : [MainTabBarViewController new];[host.owner setView:host.root];
    if (modern) {((WCTabBarView *)host.bar).backgroundContentView=background;((WCTabBarView *)host.bar).visibilityDelegate=host.owner;[host.owner setTabBarView:(id)host.bar];}
    else {host.bar.backgroundView=background;host.bar.customDelegate=host.owner;[host.owner setTabBar:host.bar];}
    NSMutableArray *models=[NSMutableArray array],*items=[NSMutableArray array],*buttons=[NSMutableArray array];
    NSArray<UITabBarItem *> *nativeModels=SystemGlassModels();
    for (NSUInteger index=0;index<4;index++) {
        UITabBarItem *source=nativeModels[index];MMTabbarItem *model=[MMTabbarItem new];model.index=index;
        model.title=source.title;model.image=source.image;model.selectedImage=source.selectedImage;model.badgeValue=source.badgeValue;model.badgeColor=source.badgeColor;
        model.accessibilityLabel=source.accessibilityLabel;model.accessibilityHint=source.accessibilityHint;model.accessibilityValue=source.accessibilityValue;model.accessibilityIdentifier=source.accessibilityIdentifier;model.isAccessibilityElement=YES;
        [models addObject:model];MMMainTabBarItemView *wrapper=StructureModernButton(model,index);MMTabBarItemView *item=wrapper.itemView;
        item.imageView.image=model.image;item.textLabel.text=model.title;
        UIControl *button=modern ? wrapper : [[UIControl alloc] initWithFrame:wrapper.frame];
        [button addTarget:host.owner action:@selector(nativeClick:) forControlEvents:UIControlEventTouchUpInside];
        [host.bar addSubview:button];if(!modern){item.frame=wrapper.frame;[host.bar addSubview:item];}
        [items addObject:item];[buttons addObject:button];
    }
    host.models=models;host.items=items;host.buttons=buttons;host.bar.items=models;
    if(modern)((WCTabBarView *)host.bar).itemViews=buttons;else{host.bar.tabBarItemViews=items;[host.owner setButtons:buttons];}
    return host;
}
static void SetSystemGlassPreferences(CSTabBarStructure structure) {
    [isolated setBool:YES forKey:kTabBarStyleEnabledKey];[isolated setBool:NO forKey:kTabBarHideTextKey];
    [isolated setInteger:CSTabBarMaterialLiquidGlass forKey:kTabBarMaterialKey];[isolated setInteger:CSTabBarClickEffectCapsule forKey:kTabBarClickEffectKey];
    [isolated setInteger:structure forKey:kTabBarStructureKey];[isolated setBool:YES forKey:kTabBarSwipeSwitchKey];
    [isolated setInteger:0 forKey:kTabBarHapticFeedbackKey];[isolated setInteger:0 forKey:kTabBarBorderAnimationKey];
    [isolated setDouble:.9 forKey:kTabBarScaleKey];[isolated setDouble:52 forKey:kTabBarContentHeightKey];
    [isolated setDouble:52 forKey:kTabBarFunctionSizeKey];[isolated setDouble:1 forKey:kTabBarCenterButtonScaleKey];
    [isolated setObject:@"global_search" forKey:kTabBarFunctionActionKey];[CSTabBarPreferences reload];
}
static void TestNativeFunctionGlass(void) {
    CSTestGlassButtonConfigurationAvailable=YES;
    CSTestSystemGlassAvailable=YES;
    SystemGlassHost *host=MakeSystemGlassHost(YES);
    SetSystemGlassPreferences(CSTabBarStructureCentered);
    [isolated setObject:@"scan" forKey:kTabBarFunctionActionKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    UIButton *function=(UIButton *)FunctionColorControl(host.bar);
    CSTabBarMaterialView *material=(CSTabBarMaterialView *)FunctionColorMaterial(function);
    SystemGlassCheck([function isKindOfClass:UIButton.class] && function.userInteractionEnabled);
    SystemGlassCheck(FindSystemGlass(host.bar) && material && material.hidden && !material.userInteractionEnabled);
    SystemGlassCheck(function.configuration && function.configuration.cornerStyle==UIButtonConfigurationCornerStyleCapsule);
    NSDirectionalEdgeInsets insets=function.configuration.contentInsets;
    SystemGlassCheck(insets.top==0 && insets.leading==0 && insets.bottom==0 && insets.trailing==0);
    UIButtonConfiguration *configuration=function.configuration;
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(function.configuration==configuration);

    NSUInteger actions=functionActionCount;
    [function sendActionsForControlEvents:UIControlEventTouchDown];
    DrainClickQueue();
    SystemGlassCheck(functionActionCount==actions);
    [function sendActionsForControlEvents:UIControlEventTouchCancel];
    [function sendActionsForControlEvents:UIControlEventTouchDown];
    [function sendActionsForControlEvents:UIControlEventTouchDragOutside];
    [function sendActionsForControlEvents:UIControlEventTouchUpOutside];
    DrainClickQueue();
    SystemGlassCheck(functionActionCount==actions);
    [function sendActionsForControlEvents:UIControlEventTouchDown];
    [function sendActionsForControlEvents:UIControlEventTouchUpInside];
    [function sendActionsForControlEvents:UIControlEventTouchUpInside];
    SystemGlassCheck(functionActionCount==actions);
    DrainClickQueue();
    SystemGlassCheck(functionActionCount==actions+1 && [lastFunctionAction isEqualToString:@"scan"] && lastFunctionSource==host.owner);

    UIView *snapshot=MaterialSnapshot(host.bar,host.items,YES);
    UIButton *snapshotFunction=(UIButton *)FunctionColorControl(snapshot);
    SystemGlassCheck(snapshotFunction && !snapshotFunction.configuration && !snapshotFunction.userInteractionEnabled);
    [snapshotFunction sendActionsForControlEvents:UIControlEventTouchUpInside];
    DrainClickQueue();
    SystemGlassCheck(functionActionCount==actions+1);

    // The independent button still uses native press when the main bar uses underline.
    [isolated setInteger:CSTabBarClickEffectUnderline forKey:kTabBarClickEffectKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(!FindSystemGlass(host.bar) && function.configuration);
    [function sendActionsForControlEvents:UIControlEventTouchUpInside];
    [function sendActionsForControlEvents:UIControlEventTouchUpInside];
    SystemGlassCheck(functionActionCount==actions+1);
    DrainClickQueue();
    SystemGlassCheck(functionActionCount==actions+2);

    CSTestReduceTransparencyEnabled=YES;
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(!function.configuration && !material.hidden && !material.effect);
    CSTestReduceTransparencyEnabled=NO;
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(function.configuration && material.hidden);
    [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(!function.configuration && !material.hidden);

    // UIKit can decline to create a button configuration, leaving the static material.
    CSTestGlassButtonConfigurationAvailable=NO;
    [isolated setInteger:CSTabBarMaterialLiquidGlass forKey:kTabBarMaterialKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    SystemGlassCheck(!function.configuration && !material.hidden && material.usingNativeGlass);
    SystemGlassCheck(![(UIGlassEffect *)material.effect isInteractive]);
    [host.root removeFromSuperview];
}
static void TestSystemGlassInsetBackground(Class backgroundClass) {
    CSTestSystemGlassAvailable=YES;
    SystemGlassHost *host=MakeSystemGlassHost(YES);
    SetSystemGlassPreferences(CSTabBarStructureCentered);
    [isolated setDouble:322 forKey:kTabBarContentWidthKey];
    [isolated setDouble:62 forKey:kTabBarContentHeightKey];
    [isolated setObject:@"scan" forKey:kTabBarFunctionActionKey];
    [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    CGRect standardAction=FunctionColorControl(host.bar).frame;
    SystemGlassCheck(equal(standardAction.size.height,62));

    [isolated setInteger:CSTabBarMaterialLiquidGlass forKey:kTabBarMaterialKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate(host.bar);
    CSTabBarSystemGlass *glass=FindSystemGlass(host.bar);
    SystemGlassCheck(glass && SystemGlassRectsEqual(glass.bounds,CGRectMake(0,0,322,62)));
    glass.tabBar.testNativeRowMode=YES;
    LayoutSystemGlass(glass);
    SystemGlassCheck(glass.itemFrames.count==5);
    SystemGlassCheck(SystemGlassRectsEqual(glass.tabBar.testNativeItemRow.frame,glass.tabBar.bounds));

    // The provider inserts a 282×42 pt visible surface inside the 322×62 pt
    // hit area. The disabled center item may no longer have its own control.
    UIView *background=[backgroundClass new];
    background.userInteractionEnabled=NO;
    glass.tabBar.testNativeGlassBackground=background;
    glass.tabBar.testNativeGlassBackgroundInsets=(UIEdgeInsets){0,20,20,20};
    glass.tabBar.testNativeControlCountAdjustment=-1;
    [glass.tabBar insertSubview:background atIndex:0];
    LayoutSystemGlass(glass);
    SystemGlassCheck(glass.tabBar.testNativeControls.count==4);
    SystemGlassCheck(equal(glass.tabBar.transform.d,1));
    SystemGlassCheck(SystemGlassRectsEqual([background convertRect:background.bounds toView:glass],glass.bounds));
    for (NSUInteger pass=0;pass<5;pass++) {
        [glass.tabBar layoutSubviews];
        CGRect visible=[background convertRect:background.bounds toView:host.bar];
        CGRect action=FunctionColorControl(host.bar).frame;
        SystemGlassCheck(SystemGlassRectsEqual(visible,glass.frame));
        SystemGlassCheck(SystemGlassRectsEqual(action,standardAction));
        SystemGlassCheck(equal(CGRectGetMidY(action),CGRectGetMidY(visible)));
    }
    [isolated removeObjectForKey:kTabBarContentWidthKey];
    [host.root removeFromSuperview];
}
static void SelectSystemGlassItem(CSTabBarSystemGlass *glass,NSUInteger index) {
    UITabBarItem *item=glass.tabBar.items[index];glass.tabBar.selectedItem=item;
    [glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:item];
}
static void CheckSystemGlassRestored(SystemGlassHost *host) {
    SystemGlassCheck(!FindSystemGlass(host.bar));
    for(NSUInteger index=0;index<4;index++) {
        SystemGlassCheck(!host.buttons[index].hidden);
        SystemGlassCheck(!host.items[index].hidden);
    }
}
static void CheckSystemGlassLifecycle(SystemGlassHost *host) {
    SetSystemGlassPreferences(CSTabBarStructureCentered);
    [isolated setInteger:1 forKey:kTabBarHapticFeedbackKey];
    FunctionSetColor(kTabBarSelectedIconColorKey,.2,.4,.7,1);[CSTabBarPreferences reload];CSTabBarUpdate(host.bar);
    CSTabBarSystemGlass *glass=FindSystemGlass(host.bar);SystemGlassCheck(glass!=nil);
    [host.owner setSelectionRequests:[NSMutableArray array]];[host.owner setSelectedIndex:0];CSTabBarSelectionDidChange(host.owner);
    NSUInteger haptics=CSTestHapticCount;NSInteger clicks=[host.owner nativeClicks];SelectSystemGlassItem(glass,3);
    SystemGlassCheck([host.owner selectedIndex]==2 && [[host.owner selectionRequests] isEqualToArray:@[@2]] && CSTestHapticCount==haptics+1);
    SelectSystemGlassItem(glass,3);
    SystemGlassCheck([host.owner nativeClicks]==clicks+1 && [[host.owner selectionRequests] isEqualToArray:@[@2]] && CSTestHapticCount==haptics+1);
    // Cache the selected tint per source image and resolved color: repeated host
    // layouts must not replace the image UIKit is currently refracting.
    for(NSNumber *style in @[@(UIUserInterfaceStyleLight),@(UIUserInterfaceStyleDark)]) {
        host.bar.traitCollection.userInterfaceStyle=style.integerValue;CSTabBarUpdate(host.bar);
        UIImage *selected=glass.tabBar.items[3].selectedImage;
        SystemGlassCheck(selected && selected!=host.models[2].selectedImage && equal(selected.appliedTint.red,.2));
        for(NSUInteger pass=0;pass<20;pass++)CSTabBarUpdate(host.bar);
        SystemGlassCheck(FindSystemGlass(host.bar)==glass && glass.tabBar.items[3].selectedImage==selected && !host.models[2].selectedImage.appliedTint);
    }
    host.bar.traitCollection.userInterfaceStyle=UIUserInterfaceStyleLight;
    host.models[1].badgeValue=@"99";host.models[1].accessibilityValue=@"99 unread";CSTabBarUpdate(host.bar);
    SystemGlassCheck([glass.tabBar.items[1].badgeValue isEqual:@"99"] && [glass.tabBar.items[1].accessibilityValue isEqual:@"99 unread"]);
    [isolated setObject:@"Renamed chat" forKey:kTabBarTextChatKey];[isolated setBool:YES forKey:kTabBarHideTextKey];[CSTabBarPreferences reload];CSTabBarUpdate(host.bar);
    SystemGlassCheck(!glass.tabBar.items[0].title && [glass.tabBar.items[0].accessibilityLabel isEqual:host.models[0].accessibilityLabel]);
    [isolated setBool:NO forKey:kTabBarHideTextKey];[CSTabBarPreferences reload];CSTabBarUpdate(host.bar);
    SystemGlassCheck([glass.tabBar.items[0].title isEqual:@"Renamed chat"] && [host.models[0].title isEqual:@"Page 0"]);
    [isolated removeObjectForKey:kTabBarTextChatKey];
    NSUInteger requests=[[host.owner selectionRequests] count];
    UIApplication.sharedApplication.applicationState=UIApplicationStateInactive;
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationWillResignActiveNotification object:nil];DrainClickQueue();
    SystemGlassCheck(FindSystemGlass(host.bar)==glass && !glass.userInteractionEnabled);
    [glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:glass.tabBar.items[1]];
    SystemGlassCheck([[host.owner selectionRequests] count]==requests && [host.owner selectedIndex]==2);
    UIApplication.sharedApplication.applicationState=UIApplicationStateActive;
    [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidBecomeActiveNotification object:nil];DrainClickQueue();
    SystemGlassCheck(FindSystemGlass(host.bar)==glass && glass.userInteractionEnabled && glass.selectedIndex==3);
    UIWindowScene *scene=[UIWindowScene new];host.window.windowScene=scene;scene.activationState=UISceneActivationStateForegroundInactive;
    [NSNotificationCenter.defaultCenter postNotificationName:UISceneWillDeactivateNotification object:scene];DrainClickQueue();
    SystemGlassCheck(!glass.userInteractionEnabled);
    [glass.tabBar.delegate tabBar:glass.tabBar didSelectItem:glass.tabBar.items[1]];
    SystemGlassCheck([[host.owner selectionRequests] count]==requests);
    scene.activationState=UISceneActivationStateForegroundActive;
    [NSNotificationCenter.defaultCenter postNotificationName:UISceneDidActivateNotification object:scene];DrainClickQueue();
    SystemGlassCheck(FindSystemGlass(host.bar)==glass && glass.userInteractionEnabled);
    SelectSystemGlassItem(glass,1);
    SystemGlassCheck([host.owner selectedIndex]==1 && [[host.owner selectionRequests] count]==requests+1 && CSTestHapticCount==haptics+2);
    host.window.windowScene=nil;
    for(NSString *key in @[kTabBarSelectedIconColorRedKey,kTabBarSelectedIconColorGreenKey,kTabBarSelectedIconColorBlueKey,kTabBarSelectedIconColorAlphaKey]) [isolated removeObjectForKey:key];
    [isolated setBool:NO forKey:kTabBarStyleEnabledKey];[CSTabBarPreferences reload];CSTabBarUpdate(host.bar);CheckSystemGlassRestored(host);
}
static void ExerciseSystemGlassHost(BOOL modern) {
    SystemGlassHost *host=MakeSystemGlassHost(modern);MMTabBar *bar=host.bar;
    for(NSNumber *structureValue in @[@0,@1,@2]) {
        CSTabBarStructure structure=structureValue.integerValue;BOOL centered=structure==CSTabBarStructureCentered;
        SetSystemGlassPreferences(structure);[host.owner setSelectedIndex:0];CSTabBarUpdate(bar);
        CSTabBarSystemGlass *glass=FindSystemGlass(bar);
        SystemGlassCheck(glass && glass.tabBar.items.count==(centered?5u:4u) && glass.selectedIndex==0);
        InstallSystemGlassItemRow(glass,YES);
        SystemGlassCheck(SystemGlassRectsEqual(glass.itemContentRect,glass.bounds));
        SystemGlassCheck(!FindIndicator(bar));
        SystemGlassCheck(glass.userInteractionEnabled && glass.tabBar.userInteractionEnabled);
        SystemGlassCheck(equal(host.window.safeAreaInsets.bottom,34) && equal(glass.safeAreaInsets.bottom,0));
        NSArray<UITabBarItem *> *copies=glass.tabBar.items;NSUInteger animations=submittedAnimationCount,viewAnimations=CSTestViewAnimations.count;
        for(NSUInteger pass=0;pass<20;pass++)CSTabBarUpdate(bar);
        SystemGlassCheck(FindSystemGlass(bar)==glass && glass.tabBar.items==copies);
        SystemGlassCheck(submittedAnimationCount==animations && CSTestViewAnimations.count==viewAnimations);
        for(NSUInteger index=0;index<4;index++) {
            NSUInteger mapped=centered && index>=2 ? index+1:index;UITabBarItem *copy=glass.tabBar.items[mapped];
            SystemGlassCheck(host.buttons[index].hidden && (modern || host.items[index].hidden));
            SystemGlassCheck(copy.enabled && [copy.title isEqual:host.models[index].title]);
            SystemGlassCheck([copy.accessibilityLabel isEqual:host.models[index].accessibilityLabel]);
            SystemGlassCheck(copy.image && copy.selectedImage && MAX(copy.image.size.width,copy.image.size.height)<=26);
            SystemGlassCheck(copy.badgeValue==host.models[index].badgeValue);
        }
        if(centered) {
            UITabBarItem *spacer=glass.tabBar.items[2];
            SystemGlassCheck(!spacer.enabled && !spacer.image && !spacer.selectedImage && !spacer.title && !spacer.isAccessibilityElement);
            NSUInteger requests=[[host.owner selectionRequests] count];SelectSystemGlassItem(glass,2);
            SystemGlassCheck([[host.owner selectionRequests] count]==requests && [host.owner selectedIndex]==0);
        }
        [host.owner setSelectionRequests:[NSMutableArray array]];
        SelectSystemGlassItem(glass,centered?4:3);
        SystemGlassCheck([host.owner selectedIndex]==3 && [[host.owner selectionRequests] isEqualToArray:@[@3]]);
        [host.owner setSelectedIndex:1];CSTabBarSelectionDidChange(host.owner);
        SystemGlassCheck(glass.selectedIndex==1);
        [host.owner setSelectedIndex:2];CSTabBarSelectionDidChange(host.owner);
        SystemGlassCheck(glass.selectedIndex==(centered?3u:2u));
        BOOL handled=NO;CGPoint first=ButtonCenter(host.buttons,0);[glass layoutIfNeeded];
        UIView *hit=CSTabBarHitTest(bar,first,nil,&handled);
        // The headless UIView double returns itself instead of recursively
        // testing children; UIKit forwards this wrapper hit into its UITabBar.
        SystemGlassCheck(handled && hit && (hit==glass || [hit isDescendantOfView:glass.tabBar]));
        SystemGlassCheck([glass.tabBar hitTest:[bar convertPoint:first toView:glass.tabBar] withEvent:nil]==glass.tabBar);
        NSUInteger requests=[[host.owner selectionRequests] count];CSTabBarTouchBegin(bar,first);CSTabBarTouchMove(bar,ButtonCenter(host.buttons,3));CSTabBarTouchEnd(bar,ButtonCenter(host.buttons,3));
        SystemGlassCheck([[host.owner selectionRequests] count]==requests && [host.owner selectedIndex]==2);
        if(structure!=CSTabBarStructureClassic) {
            UIControl *function=FunctionColorControl(bar);SystemGlassCheck(function && bar.subviews.lastObject==function);
            CGRect nativeContent=[glass convertRect:glass.itemContentRect toView:bar];
            SystemGlassCheck(equal(CGRectGetMidY(function.frame),CGRectGetMidY(nativeContent)));
            if(centered){CGRect middle=[glass convertRect:glass.itemFrames[2].CGRectValue toView:bar];SystemGlassCheck(equal(CGRectGetMidX(function.frame),CGRectGetMidX(middle)));}
            CGRect aligned=function.frame;for(NSUInteger pass=0;pass<20;pass++)CSTabBarUpdate(bar);
            SystemGlassCheck(SystemGlassRectsEqual(function.frame,aligned));
            for(NSUInteger pass=0;pass<5;pass++) {
                // A native provider's layout finishes after the host adapter.
                // The visible platter and action must already agree without
                // explicitly re-running CSTabBarUpdate or wrapper layout.
                CGPoint nativeCenter=glass.tabBar.center;
                glass.tabBar.testNativeOverrideGeometryOnNextLayout=YES;
                glass.tabBar.testNativeLateTransform=CGAffineTransformIdentity;
                glass.tabBar.testNativeLateCenter=CGPointMake(nativeCenter.x-13,nativeCenter.y+21);
                [glass.tabBar layoutSubviews];
                CGRect actual=[glass convertRect:SystemGlassActualFixtureContentRect(glass) toView:bar];
                SystemGlassCheck(equal(CGRectGetHeight(actual),CGRectGetHeight(glass.bounds)) && equal(CGRectGetMidY(function.frame),CGRectGetMidY(actual)));
                SystemGlassCheck(SystemGlassRectsEqual(function.frame,aligned));
                if(centered){CGRect middle=[glass convertRect:glass.itemFrames[2].CGRectValue toView:bar];SystemGlassCheck(equal(CGRectGetMidX(function.frame),CGRectGetMidX(middle)));}
            }
            CGPoint center=CGPointMake(CGRectGetMidX(function.frame),CGRectGetMidY(function.frame));
            SystemGlassCheck(CSTabBarHitTest(bar,center,nil,&handled)==function && handled);
            NSUInteger actions=functionActionCount;[function sendActionsForControlEvents:UIControlEventTouchUpInside];
            [function sendActionsForControlEvents:UIControlEventTouchUpInside];SystemGlassCheck(functionActionCount==actions);DrainClickQueue();
            SystemGlassCheck(functionActionCount==actions+1 && [host.owner selectedIndex]==2 && lastFunctionSource==host.owner);
            actions=functionActionCount;[function sendActionsForControlEvents:UIControlEventTouchUpInside];[host.owner setSelectedIndex:1];DrainClickQueue();SystemGlassCheck(functionActionCount==actions);
            [host.owner setSelectedIndex:2];CSTabBarSelectionDidChange(host.owner);
            [function sendActionsForControlEvents:UIControlEventTouchUpInside];[isolated setObject:@"scan" forKey:kTabBarFunctionActionKey];[CSTabBarPreferences reload];DrainClickQueue();SystemGlassCheck(functionActionCount==actions);
            [isolated setObject:@"global_search" forKey:kTabBarFunctionActionKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
        }
        UIView *snapshot=MaterialSnapshot(bar,host.items,modern);
        SystemGlassCheck(snapshot && !snapshot.userInteractionEnabled && !FindIndicator(snapshot));
        if(modern){
            SEL translucency=NSSelectorFromString(@"_isTranslucent");
            SystemGlassCheck([snapshot isKindOfClass:WCTabBarView.class] && [snapshot respondsToSelector:translucency]);
            SystemGlassCheck(((BOOL (*)(id,SEL))[snapshot methodForSelector:translucency])(snapshot,translucency));
            CSTabBarSystemGlass *snapshotGlass=FindSystemGlass(snapshot);
            SystemGlassCheck(snapshotGlass && snapshotGlass!=glass && !snapshotGlass.userInteractionEnabled && !snapshotGlass.tabBar.userInteractionEnabled);
            CGRect liveFrame=glass.frame;NSArray *liveItems=glass.tabBar.items;NSUInteger actions=functionActionCount,requests=[[host.owner selectionRequests] count];
            for(NSUInteger pass=0;pass<4;pass++){[snapshot layoutIfNeeded];CSTabBarUpdate((id)snapshot);}
            SystemGlassCheck(!snapshot.userInteractionEnabled && !snapshotGlass.userInteractionEnabled && !snapshotGlass.tabBar.userInteractionEnabled);
            [snapshotGlass.tabBar.delegate tabBar:snapshotGlass.tabBar didSelectItem:snapshotGlass.tabBar.items[1]];
            [FunctionColorControl(snapshot) sendActionsForControlEvents:UIControlEventTouchUpInside];DrainClickQueue();
            SystemGlassCheck(functionActionCount==actions && [[host.owner selectionRequests] count]==requests && glass.tabBar.items==liveItems && CGRectEqualToRect(glass.frame,liveFrame));
        }
        SystemGlassCheck(FindSystemGlass(bar)==glass && glass.superview && !glass.hidden);
        // Changing source enabled/hidden state does not disable the whole native bar.
        host.models[3].enabled=NO;CSTabBarUpdate(bar);
        SystemGlassCheck(FindSystemGlass(bar)==glass && !glass.tabBar.items[centered?4:3].enabled);
        requests=[[host.owner selectionRequests] count];SelectSystemGlassItem(glass,centered?4:3);
        SystemGlassCheck([[host.owner selectionRequests] count]==requests);
        host.models[3].enabled=YES;CSTabBarUpdate(bar);
        SystemGlassCheck(glass.tabBar.items[centered?4:3].enabled);
        [isolated setInteger:CSTabBarMaterialStandard forKey:kTabBarMaterialKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);CheckSystemGlassRestored(host);
        SetSystemGlassPreferences(structure);CSTabBarUpdate(bar);SystemGlassCheck(FindSystemGlass(bar)!=nil);
        [isolated setInteger:CSTabBarClickEffectUnderline forKey:kTabBarClickEffectKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);CheckSystemGlassRestored(host);
        SetSystemGlassPreferences(structure);CSTabBarUpdate(bar);SystemGlassCheck(FindSystemGlass(bar)!=nil);
        CSTestSystemGlassAvailable=NO;CSTabBarUpdate(bar);CheckSystemGlassRestored(host);
        CSTestSystemGlassAvailable=YES;CSTabBarUpdate(bar);SystemGlassCheck(FindSystemGlass(bar)!=nil);
        [isolated setBool:NO forKey:kTabBarStyleEnabledKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);CheckSystemGlassRestored(host);
    }
    CheckSystemGlassLifecycle(host);
    // Preserve a host's original hidden flags across repeated native layouts and fallback.
    host.buttons[1].hidden=YES;host.items[2].hidden=YES;
    SetSystemGlassPreferences(CSTabBarStructureCentered);CSTabBarUpdate(bar);
    CSTabBarSystemGlass *glass=FindSystemGlass(bar);SystemGlassCheck(glass!=nil);
    SystemGlassCheck(!glass.tabBar.items[1].enabled && !glass.tabBar.items[3].enabled && glass.tabBar.items[0].enabled);
    for(NSUInteger pass=0;pass<20;pass++)CSTabBarUpdate(bar);
    SystemGlassCheck(FindSystemGlass(bar)==glass && !glass.tabBar.items[1].enabled && !glass.tabBar.items[3].enabled && glass.tabBar.items[0].enabled);
    [isolated setBool:NO forKey:kTabBarStyleEnabledKey];[CSTabBarPreferences reload];CSTabBarUpdate(bar);
    SystemGlassCheck(!FindSystemGlass(bar) && host.buttons[1].hidden && host.items[2].hidden);
    SystemGlassCheck(!host.buttons[0].hidden && !host.items[0].hidden && !host.buttons[2].hidden && !host.items[1].hidden);
    [host.root removeFromSuperview];
}

static void TestTabBarSystemGlass(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];[isolated setPersistentDomain:@{} forName:suite];
    TestSystemGlassComponent();
    TestSystemGlassMeasuredLayout();
    TestSystemGlassLateCarrierLayout();
    TestSystemGlassPlatterWithoutCompleteRow();
    TestSystemGlassCappedPlatterWidth();
    TestSystemGlassUnavailableMeasurement();
    TestSystemGlassInsetBackground(_UITabBarGlassBackground.class);
    TestSystemGlassInsetBackground(_UITabBarItemPlatterView.class);
    TestNativeFunctionGlass();
    CSTestSystemGlassAvailable=YES;ExerciseSystemGlassHost(NO);ExerciseSystemGlassHost(YES);
    [isolated setPersistentDomain:saved forName:suite];[CSTabBarPreferences reload];
    CSTestSystemGlassAvailable=NO;CSTestGlassAvailable=YES;
    NSLog(@"tabbar native UIKit glass/provider bridge: PASS (%lu checks)",(unsigned long)systemGlassChecks);
}
