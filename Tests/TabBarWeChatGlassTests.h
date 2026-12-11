#import "CSTabBarWeChatGlass.h"

@interface WCLiquidGlassTabBarItemContentView : UIView
@property (nonatomic, strong) UIImageView *imageView, *selectedImageView;
@property (nonatomic, strong) UILabel *titleLabel, *selectedTitleLabel;
@end
@implementation WCLiquidGlassTabBarItemContentView @end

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
    NSUInteger actions=functionActionCount;
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    DrainClickQueue();
    assert(functionActionCount==actions+1 && lastFunctionSource==owner && owner.selectedIndex==0);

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
    bar.effectiveUserInterfaceLayoutDirection=UIUserInterfaceLayoutDirectionRightToLeft;
    CSTabBarWeChatGlassDidUpdateGeometry(bar);
    assert(CSTabBarWeChatGlassIndexAtPoint(bar,CGPointMake(centers[0],function.y),0)==3);
    assert(equal(CSTabBarWeChatGlassSelectionPosition(bar,CGPointZero).x,centers[0]));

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
