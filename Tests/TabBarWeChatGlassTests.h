#import "CSTabBarWeChatGlass.h"

@interface WCLiquidGlassTabBarItemContentView : UIView
@property (nonatomic, strong) UIImageView *imageView, *selectedImageView;
@property (nonatomic, strong) UILabel *titleLabel, *selectedTitleLabel;
@end
@implementation WCLiquidGlassTabBarItemContentView @end

@interface CSGlassTransitionTestItem : UIControl
@property(nonatomic,strong) UIView *customContentView;
@end
@implementation CSGlassTransitionTestItem @end

static char TestGlassContentKey;
@interface MMTabBarItemView (CSGlassTestAppearance)
- (WCLiquidGlassTabBarItemContentView *)glassContentView;
@end
@implementation MMTabBarItemView (CSGlassTestAppearance)
- (WCLiquidGlassTabBarItemContentView *)glassContentView {
    return objc_getAssociatedObject(self,&TestGlassContentKey);
}
@end

@interface WCLiquidGlassTabBarView : WCTabBarView
@property (nonatomic, strong) UIView *platterView;
@property (nonatomic, strong) UIView *glassContentView;
@property (nonatomic, strong) UIView *motionContainer;
@property (nonatomic) NSUInteger selectedIndex, previewIndex, cancellations;
@property (nonatomic) BOOL vertical, dragging;
@property (nonatomic) CGPoint trackingPoint, pressOrigin;
@property (nonatomic) CGFloat dragAnchor;
@property (nonatomic) CGFloat lensWidth;
@property (nonatomic) CGPoint lensCenter;
@property (nonatomic) NSUInteger maskUpdates;
- (BOOL)isVertical;
- (CGFloat)firstItemPosition;
- (CGFloat)itemStep;
- (CGFloat)itemWidth;
- (void)cancelInteraction;
@end

@interface MMMainTabBarItemView (CSGlassTestContent)
- (UIView *)liquidGlassContentView;
@end
@implementation MMMainTabBarItemView (CSGlassTestContent)
- (UIView *)liquidGlassContentView { return self.itemView; }
@end

@implementation WCLiquidGlassTabBarView
- (BOOL)isVertical { return self.vertical; }
- (CGFloat)firstItemPosition { return CGRectGetWidth(self.bounds)/8; }
- (CGFloat)itemStep { return CGRectGetWidth(self.bounds)/4; }
- (CGFloat)itemWidth { return CSTabBarWeChatGlassItemWidth(self,[self itemStep]-4); }
- (CGPoint)selectionPosition {
    return CSTabBarWeChatGlassSelectionPosition(self,CGPointMake(self.firstItemPosition+self.itemStep*self.selectedIndex,31));
}
- (void)updateGeometry { self.lensWidth=self.itemWidth; }
- (void)updateSelectionPositionAnimated:(BOOL)animated layoutChange:(BOOL)layoutChange {
    assert(!animated && !layoutChange);
    self.lensCenter=self.selectionPosition;
}
- (void)updateMask { self.maskUpdates++; }
- (void)cancelInteraction { self.cancellations++; }
@end

static UIButton *WeChatGlassFunction(UIView *host, WCLiquidGlassTabBarView *bar) {
    for (UIView *view in @[host,bar,bar.glassContentView]) {
        for (UIView *child in view.subviews) {
            if ([child isKindOfClass:UIButton.class]) return (UIButton *)child;
        }
    }
    return nil;
}

static WCLiquidGlassTabBarView *GlassTransitionForBar(WCLiquidGlassTabBarView *bar) {
    WCLiquidGlassTabBarView *transition=[[WCLiquidGlassTabBarView alloc] initWithFrame:bar.bounds];
    transition.selectedIndex=bar.selectedIndex;
    NSMutableArray *slots=[NSMutableArray array];
    for (UIView *item in bar.itemViews) {
        CSGlassTransitionTestItem *slot=[CSGlassTransitionTestItem new];
        slot.frame=CGRectOffset(item.frame,25.0/3,0);
        slot.customContentView=[[UIView alloc] initWithFrame:slot.bounds];
        [slot addSubview:slot.customContentView];
        [transition addSubview:slot];
        [slots addObject:slot];
    }
    transition.itemViews=slots;
    return transition;
}

static void TestTabBarWeChatGlass(NSString *suite) {
    NSDictionary *saved=[isolated persistentDomainForName:suite];
    [isolated setPersistentDomain:@{} forName:suite];
    [isolated setBool:YES forKey:kTabBarStyleEnabledKey];
    [isolated setInteger:CSTabBarStructureSeparated forKey:kTabBarStructureKey];
    [isolated setObject:@"global_search" forKey:kTabBarFunctionActionKey];
    [CSTabBarPreferences reload];
    UIWindow *window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,390,844)];
    NewMainTabBarViewController *owner=[NewMainTabBarViewController new];
    UIView *host=[[UIView alloc] initWithFrame:window.bounds];
    owner.view=host;
    [window addSubview:host];
    CGRect nativeFrame=CGRectMake(19.5,760,351,60);
    WCLiquidGlassTabBarView *bar=[[WCLiquidGlassTabBarView alloc] initWithFrame:nativeFrame];
    owner.tabBarView=bar;
    bar.visibilityDelegate=owner;
    bar.platterView=[[UIView alloc] initWithFrame:bar.bounds];
    bar.glassContentView=[[UIView alloc] initWithFrame:bar.bounds];
    bar.motionContainer=bar.glassContentView;
    bar.previewIndex=NSNotFound;
    [host addSubview:bar];
    [bar addSubview:bar.platterView];
    [bar addSubview:bar.glassContentView];
    NSMutableArray *items=[NSMutableArray array];
    NSMutableArray *models=[NSMutableArray array];
    for (NSUInteger index=0;index<4;index++) {
        MMTabbarItem *model=[MMTabbarItem new];
        model.index=index;
        model.badgeValue=index==1 ? @"9" : nil;
        MMMainTabBarItemView *item=StructureModernButton(model,index);
        item.frame=CGRectMake(index*87.75,0,87.75,60);
        [bar.glassContentView addSubview:item];
        [models addObject:model];
        [items addObject:item];
    }
    bar.items=models;
    bar.itemViews=items;
    assert(CSTabBarIsNativeGlassBar(bar));
    MMTabBarItemView *firstItem=[items[0] itemView];
    WCLiquidGlassTabBarItemContentView *content=[[WCLiquidGlassTabBarItemContentView alloc] initWithFrame:CGRectMake(0,0,70,60)];
    [firstItem addSubview:content];
    content.imageView=[[UIImageView alloc] initWithFrame:CGRectMake(19,6,28,28)];
    content.selectedImageView=[[UIImageView alloc] initWithFrame:CGRectMake(21,6,28,28)];
    content.titleLabel=[UILabel new];
    content.selectedTitleLabel=[UILabel new];
    [content addSubview:content.imageView];
    [content addSubview:content.selectedImageView];
    objc_setAssociatedObject(firstItem,&TestGlassContentKey,content,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [isolated setBool:YES forKey:kTabBarHideTextKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate((id)bar);
    assert(content.titleLabel.hidden && content.selectedTitleLabel.hidden);
    assert(equal(content.imageView.center.y,30) && equal(content.selectedImageView.center.y,30));
    assert(equal(content.imageView.center.x,33) && equal(content.selectedImageView.center.x,35));
    content.imageView.center=CGPointMake(33,20);
    CSTabBarLayoutWeChatGlassItemIcons(content);
    assert(equal(content.imageView.center.y,30));
    [isolated setBool:NO forKey:kTabBarHideTextKey];
    [CSTabBarPreferences reload];
    CSTabBarUpdate((id)bar);
    content.imageView.center=CGPointMake(33,20);
    CSTabBarLayoutWeChatGlassItemIcons(content);
    assert(!content.titleLabel.hidden && !content.selectedTitleLabel.hidden && equal(content.imageView.center.y,20));
    CGRect separate=CSTabBarWeChatGlassFrame(owner,nativeFrame);
    assert(CGRectGetMinX(separate)<CGRectGetMidX(nativeFrame) && CGRectGetWidth(separate)<CGRectGetWidth(nativeFrame));
    assert(CSTabBarWeChatGlassIsHomeActive());
    bar.frame=separate;
    bar.platterView.frame=bar.bounds;
    bar.glassContentView.frame=bar.bounds;
    CSTabBarWeChatGlassDidUpdateGeometry(bar);
    CSTabBarWeChatGlassUpdate(bar);
    UIButton *button=WeChatGlassFunction(host,bar);
    assert(button && !button.hidden && button.superview==host && CGRectGetMinX(button.frame)>=CGRectGetMaxX(separate));
    assert(bar.items.count==4 && bar.itemViews.count==4 && !bar.platterView.hidden);
    // A saved center crystal setting must not hide the separated key's custom surface.
    CGRect separateKey=button.frame;
    BOOL savedGlassButton=CSTestGlassButtonConfigurationAvailable;
    CSTestGlassButtonConfigurationAvailable=YES;
    [isolated setBool:YES forKey:kTabBarCenterCrystalEnabledKey];
    [isolated setDouble:2.5 forKey:kTabBarFunctionBorderWidthKey];
    FunctionSetColor(kTabBarFunctionBackgroundColorKey,.2,.5,.8,.65);
    [CSTabBarPreferences reload];
    CSTabBarWeChatGlassUpdate(bar);
    UIColor *fill=CSTabBarPreferences.current.functionBackgroundColor;
    assert(!button.configuration && FunctionColorMaterial(button).hidden);
    assert(CGColorEqualToColor(button.backgroundColor.CGColor,fill.CGColor) && equal(button.layer.borderWidth,2.5));
    assert(CGRectEqualToRect(button.frame,separateKey) && equal(button.layer.cornerRadius,CGRectGetWidth(separateKey)/2));
    UIView *coloredCopy=CSTabBarWeChatGlassSnapshot(bar,GlassTransitionForBar(bar)).subviews.lastObject;
    assert(CGColorEqualToColor(coloredCopy.backgroundColor.CGColor,fill.CGColor) && equal(coloredCopy.layer.borderWidth,2.5));
    FunctionClearColor(kTabBarFunctionBackgroundColorKey);
    [CSTabBarPreferences reload];
    CSTabBarWeChatGlassUpdate(bar);
    assert(button.configuration && equal(button.backgroundColor.alpha,0) && equal(button.layer.borderWidth,2.5));
    // A pop uses generic snapshot slots, even when the source bar did not
    // use those positions. Reproduce the recorded offset for each active tab.
    bar.userInteractionEnabled=NO;
    for (NSUInteger selected=0;selected<4;selected++) {
        bar.selectedIndex=selected;
        WCLiquidGlassTabBarView *transition=GlassTransitionForBar(bar);
        NSArray *slots=transition.itemViews;
        assert(CSTabBarWeChatGlassSnapshot(bar,transition)==transition);
        assert(transition.maskUpdates==0);
        assert(transition.subviews.count==9);
        for (NSUInteger index=0;index<4;index++) {
            UIView *source=[items[index] itemView], *copy=transition.subviews[4+index];
            assert([slots[index] customContentView].hidden && !source.hidden);
            assert(CGRectEqualToRect(copy.frame,[source convertRect:source.bounds toView:bar]));
            assert(!copy.userInteractionEnabled && copy.accessibilityElementsHidden);
        }
        UIView *action=transition.subviews.lastObject;
        assert(CGRectEqualToRect(action.frame,[button convertRect:button.bounds toView:bar]));
        assert(!action.userInteractionEnabled && action.accessibilityElementsHidden);
        if (button.configuration) assert([(UIButton *)action configuration]);
        assert(equal(action.layer.borderWidth,2.5) && CGColorEqualToColor(action.layer.borderColor,button.layer.borderColor));
        assert(bar.selectedIndex==selected && CGRectEqualToRect(bar.frame,separate));
    }
    bar.selectedIndex=0;
    bar.userInteractionEnabled=YES;
    NSUInteger actions=functionActionCount;
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    DrainClickQueue();
    assert(functionActionCount==actions+1 && lastFunctionSource==owner && owner.selectedIndex==0);

    CSTestGlassButtonConfigurationAvailable=savedGlassButton;
    [isolated setBool:NO forKey:kTabBarCenterCrystalEnabledKey];
    FunctionSetColor(kTabBarFunctionBackgroundColorKey,.2,.5,.8,.65);
    [isolated setInteger:CSTabBarStructureCentered forKey:kTabBarStructureKey];
    [CSTabBarPreferences reload];
    bar.frame=CSTabBarWeChatGlassFrame(owner,nativeFrame);
    assert(CGRectEqualToRect(bar.frame,nativeFrame));
    bar.platterView.frame=bar.bounds;
    bar.glassContentView.frame=bar.bounds;
    CSTabBarWeChatGlassDidUpdateGeometry(bar);
    CSTabBarWeChatGlassUpdate(bar);
    button=WeChatGlassFunction(host,bar);
    assert(button && !button.hidden && button.configuration==nil);
    assert(CGColorEqualToColor(button.backgroundColor.CGColor,fill.CGColor) && equal(button.layer.borderWidth,2.5));
    CGRect buttonRect=[button convertRect:button.bounds toView:bar];
    assert(equal(CGRectGetMidX(buttonRect),CGRectGetMidX(bar.bounds)));
    CGFloat centers[4];
    for (NSUInteger index=0;index<4;index++) {
        UIView *item=items[index];
        CGPoint center=[item convertPoint:CGPointMake(CGRectGetMidX(item.bounds),CGRectGetMidY(item.bounds)) toView:bar];
        centers[index]=center.x;
        assert(!CGRectContainsPoint(buttonRect,center));
        assert(CSTabBarWeChatGlassIndexAtPoint(bar,center,index)==index);
        bar.selectedIndex=index;
        assert(equal(CSTabBarWeChatGlassSelectionPosition(bar,CGPointZero).x,center.x));
        WCLiquidGlassTabBarView *transition=GlassTransitionForBar(bar);
        assert(transition.itemWidth>bar.itemWidth);
        assert(CSTabBarWeChatGlassSnapshot(bar,transition)==transition);
        assert(!CSTabBarIsNativeGlassBar(transition) && transition.maskUpdates==1);
        assert(equal(transition.lensWidth,bar.itemWidth) && equal(transition.lensCenter.x,center.x));
        assert(equal(transition.lensCenter.y,31));
        [transition updateGeometry];
        [transition updateSelectionPositionAnimated:NO layoutChange:NO];
        assert(equal(transition.lensCenter.x,center.x) && equal(transition.lensWidth,bar.itemWidth));
    }
    assert(centers[2]-centers[1]>centers[1]-centers[0]);
    assert(equal(CSTabBarWeChatGlassTrackingPosition(bar,0),centers[0]));
    bar.dragAnchor=centers[1];
    bar.trackingPoint=CGPointMake(600,0);
    assert(equal(CSTabBarWeChatGlassTrackingPosition(bar,0),centers[3]));
    assert([models[1] badgeValue] && bar.itemViews.count==4);
    CGPoint function=CGPointMake(CGRectGetMidX(buttonRect),CGRectGetMidY(buttonRect));
    assert(CSTabBarWeChatGlassContainsFunctionPoint(bar,function));
    assert(CSTabBarWeChatGlassIndexAtPoint(bar,function,1)==NSNotFound);
    BOOL handled=NO;
    assert(CSTabBarWeChatGlassHitTest(bar,function,nil,&handled)==button && handled);
    CSTabBarWeChatGlassHitTest(bar,CGPointMake(centers[0],function.y),nil,&handled);
    assert(!handled);
    UIView *snapshot=[[UIView alloc] initWithFrame:bar.bounds];
    assert(CSTabBarWeChatGlassSnapshot(bar,snapshot)==snapshot);
    assert(snapshot.subviews.count==1 && !snapshot.subviews[0].userInteractionEnabled);
    UIVisualEffectView *material=FunctionColorMaterial(button);
    UIImageView *icon=FunctionColorImage(button);
    CGRect originalIcon=icon.frame;
    assert(!CSTabBarPreferences.current.centerCrystalEnabled && material.hidden && icon);
    [isolated setBool:YES forKey:kTabBarCenterCrystalEnabledKey];
    [CSTabBarPreferences reload];
    CSTabBarWeChatGlassUpdate(bar);
    assert(!material.hidden && equal(material.bounds.size.width,44) && equal(material.bounds.size.height,44));
    assert(equal(button.backgroundColor.alpha,0) && equal(button.layer.borderWidth,0));
    assert(equal(material.layer.cornerRadius,22) && equal(material.center.x,icon.center.x) && equal(material.center.y,icon.center.y));
    assert(icon.frame.size.width<originalIcon.size.width && CGRectEqualToRect([button convertRect:button.bounds toView:bar],buttonRect));
    CGPoint edge=CGPointMake(CGRectGetMinX(buttonRect)+1,function.y);
    assert(CSTabBarWeChatGlassHitTest(bar,edge,nil,&handled)==button && handled);
    WCLiquidGlassTabBarView *crystalTransition=GlassTransitionForBar(bar);
    CSTabBarWeChatGlassSnapshot(bar,crystalTransition);
    UIView *copy=crystalTransition.subviews.lastObject;
    assert(!copy.userInteractionEnabled && copy.accessibilityElementsHidden && CGRectEqualToRect(copy.frame,buttonRect));
    assert(equal(crystalTransition.lensCenter.x,centers[3]) && equal(crystalTransition.lensWidth,bar.itemWidth));
    assert([copy.subviews.firstObject isKindOfClass:CSTabBarMaterialView.class] && copy.subviews.firstObject!=material);
    assert(CGRectEqualToRect(copy.subviews.firstObject.frame,material.frame) && !copy.subviews.firstObject.hidden);
    assert([copy.subviews.lastObject isKindOfClass:UIImageView.class] && CGRectEqualToRect(copy.subviews.lastObject.frame,icon.frame));
    [isolated setBool:NO forKey:kTabBarCenterCrystalEnabledKey];
    [CSTabBarPreferences reload];
    CSTabBarWeChatGlassUpdate(bar);
    assert(material.hidden && CGRectEqualToRect(icon.frame,originalIcon));
    assert(CGColorEqualToColor(button.backgroundColor.CGColor,fill.CGColor) && equal(button.layer.borderWidth,2.5));
    [isolated setDouble:0 forKey:kTabBarFunctionBorderWidthKey];
    [CSTabBarPreferences reload];
    CSTabBarWeChatGlassUpdate(bar);
    assert(equal(button.layer.borderWidth,0) && CGColorEqualToColor(button.backgroundColor.CGColor,fill.CGColor));
    bar.effectiveUserInterfaceLayoutDirection=UIUserInterfaceLayoutDirectionRightToLeft;
    CSTabBarWeChatGlassDidUpdateGeometry(bar);
    assert(CSTabBarWeChatGlassIndexAtPoint(bar,CGPointMake(centers[0],function.y),0)==3);
    assert(equal(CSTabBarWeChatGlassSelectionPosition(bar,CGPointZero).x,centers[0]));
    WCLiquidGlassTabBarView *rtlTransition=GlassTransitionForBar(bar);
    CSTabBarWeChatGlassSnapshot(bar,rtlTransition);
    assert(equal(rtlTransition.lensCenter.x,centers[0]) && equal(rtlTransition.lensWidth,bar.itemWidth));

    [isolated setInteger:CSTabBarStructureClassic forKey:kTabBarStructureKey];
    [CSTabBarPreferences reload];
    assert(CGRectEqualToRect(CSTabBarWeChatGlassFrame(owner,nativeFrame),nativeFrame));
    CSTabBarWeChatGlassDidUpdateGeometry(bar);
    CSTabBarWeChatGlassUpdate(bar);
    assert(!WeChatGlassFunction(host,bar) || WeChatGlassFunction(host,bar).hidden);
    assert(!CSTabBarWeChatGlassContainsFunctionPoint(bar,function));
    assert(bar.itemViews.count==4 && !bar.platterView.hidden);
    [isolated setPersistentDomain:saved forName:suite];
    RefreshClickPreferences();
    NSLog(@"WeChat native glass separated/centered/classic: PASS");
}
