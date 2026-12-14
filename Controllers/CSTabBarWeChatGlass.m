#import "CSTabBarWeChatGlass.h"
#import "CSTabBarGeometry.h"
#import "CSTabBarMaterialView.h"
#import "CSTabBarPreferences.h"
#import "CSQuickPanelActionRouter.h"
#import "CSQuickPanelPreferences.h"
#import <objc/runtime.h>

// These declarations match the Objective-C metadata of WeChat 8.0.81.35.
@interface CSWeChatGlassBar : UIView
@property(nonatomic, readonly, weak) id visibilityDelegate;
@property(nonatomic, readonly) NSArray<UIControl *> *itemViews;
@property(nonatomic, readonly) UIView *motionContainer;
@property(nonatomic, readonly, getter=isVertical) BOOL vertical;
@property(nonatomic, readonly) BOOL dragging;
@property(nonatomic, readonly) NSUInteger previewIndex, selectedIndex;
@property(nonatomic, readonly) CGPoint trackingPoint, pressOrigin;
@property(nonatomic, readonly) CGFloat dragAnchor;
- (void)cancelInteraction;
- (CGFloat)itemWidth;
- (CGPoint)selectionPosition;
- (void)updateGeometry;
- (void)updateSelectionPositionAnimated:(BOOL)animated layoutChange:(BOOL)layoutChange;
- (void)updateMask;
@end

@interface CSWeChatGlassController : UIViewController
@property(nonatomic, readonly) CSWeChatGlassBar *tabBarView;
- (void)updateTabBarLayout;
@end

@interface CSWeChatGlassItem : UIControl
@property(nonatomic, readonly) UIView *liquidGlassContentView;
@property(nonatomic, readonly) UIView *itemView;
@property(nonatomic, readonly) UIView *customContentView;
@end

@interface CSWeChatGlassState : NSObject
@property(nonatomic, weak) CSWeChatGlassBar *bar;
@property(nonatomic, weak) CSWeChatGlassController *owner;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic, strong) CSTabBarMaterialView *material;
@property(nonatomic, strong) UIImageView *icon;
@property(nonatomic, strong) UIColor *iconColor;
@property(nonatomic, copy) NSString *action;
@property(nonatomic) CGRect originalFrame;
@property(nonatomic) BOOL hasOriginalFrame;
@property(nonatomic) BOOL actionPending;
- (void)performFunctionAction;
@end

// A transition copy has no home controller. Keep only the horizontal
// selection geometry, without making the copy an interactive home bar.
@interface CSGlassTransitionSelection : NSObject
@property(nonatomic) CGFloat width, centerX;
@end
@implementation CSGlassTransitionSelection @end

static char CSWeChatGlassStateKey, CSGlassTransitionSelectionKey;
static __weak CSWeChatGlassBar *CSActiveHomeGlassBar;

static BOOL CSUsesClass(id object, NSString *name) {
    Class target=NSClassFromString(name);
    for (Class cls=object_getClass(object); target && cls; cls=class_getSuperclass(cls)) {
        if (cls==target) return YES;
    }
    return NO;
}

static CSWeChatGlassController *CSGlassOwner(CSWeChatGlassBar *bar) {
    if (!CSUsesClass(bar,@"WCLiquidGlassTabBarView") ||
        ![bar respondsToSelector:@selector(visibilityDelegate)]) return nil;
    CSWeChatGlassController *owner=bar.visibilityDelegate;
    if (!CSUsesClass(owner,@"NewMainTabBarViewController") ||
        ![owner respondsToSelector:@selector(tabBarView)] || owner.tabBarView!=bar) return nil;
    return owner;
}

BOOL CSTabBarIsNativeGlassBar(id bar) {
    return CSGlassOwner(bar)!=nil;
}

static BOOL CSGlassIsHorizontal(CSWeChatGlassBar *bar) {
    return [bar respondsToSelector:@selector(isVertical)] && !bar.vertical;
}

BOOL CSTabBarWeChatGlassIsHomeActive(void) {
    CSWeChatGlassBar *bar=CSActiveHomeGlassBar;
    return CSTabBarIsNativeGlassBar(bar) && CSGlassIsHorizontal(bar);
}

static CSWeChatGlassState *CSGlassState(CSWeChatGlassBar *bar, BOOL create) {
    CSWeChatGlassState *state=objc_getAssociatedObject(bar,&CSWeChatGlassStateKey);
    if (!state && create) {
        CSWeChatGlassController *owner=CSGlassOwner(bar);
        if (!owner) return nil;
        state=[CSWeChatGlassState new];
        state.bar=bar;
        state.owner=owner;
        objc_setAssociatedObject(bar,&CSWeChatGlassStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

static BOOL CSValidRect(CGRect rect) {
    return isfinite(rect.origin.x) && isfinite(rect.origin.y) &&
        isfinite(rect.size.width) && isfinite(rect.size.height) &&
        rect.size.width>0 && rect.size.height>0;
}

static CSTabBarRect CSLayoutRect(CGRect rect) {
    return (CSTabBarRect){rect.origin.x,rect.origin.y,rect.size.width,rect.size.height};
}

static CGRect CSViewRect(CSTabBarRect rect) {
    return CGRectMake(rect.x,rect.y,rect.width,rect.height);
}

static BOOL CSGlassIsRTL(CSWeChatGlassBar *bar) {
    return bar.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
}

static CSTabBarLayout CSGlassLayout(CSWeChatGlassBar *bar, CGRect frame, CGFloat hostWidth) {
    CSTabBarPreferences *preferences=CSTabBarPreferences.current;
    if (!preferences.enabled || !CSGlassIsHorizontal(bar) ||
        ![bar respondsToSelector:@selector(itemViews)] || bar.itemViews.count!=4 ||
        !CSValidRect(frame)) return (CSTabBarLayout){0};
    CSTabBarLayout layout=CSTabBarLayoutMake(CSLayoutRect(frame),preferences.structure,preferences.functionGap,
        preferences.functionSize,preferences.centerButtonScale,CSGlassIsRTL(bar),hostWidth);
    if (layout.actionRect.width<44 || layout.actionRect.height<44) return (CSTabBarLayout){0};
    return layout;
}

CGRect CSTabBarWeChatGlassFrame(id controller, CGRect nativeFrame) {
    if (!CSUsesClass(controller,@"NewMainTabBarViewController") ||
        ![controller respondsToSelector:@selector(tabBarView)]) return nativeFrame;
    CSWeChatGlassBar *bar=[(CSWeChatGlassController *)controller tabBarView];
    if (!CSTabBarIsNativeGlassBar(bar)) return nativeFrame;
    CSActiveHomeGlassBar=bar;
    CSWeChatGlassState *state=CSGlassState(bar,YES);
    state.originalFrame=nativeFrame;
    state.hasOriginalFrame=CSValidRect(nativeFrame);
    UIView *host=bar.superview;
    if (!host) return nativeFrame;
    // WeChat calculates y and height for its safe area and transition. Only the
    // horizontal room occupied by the native platter changes in separated mode.
    CSTabBarLayout layout=CSGlassLayout(bar,nativeFrame,CGRectGetWidth(host.bounds));
    if (layout.structure!=CSTabBarStructureSeparated) return nativeFrame;
    return CGRectMake(layout.mainRect.x,CGRectGetMinY(nativeFrame),layout.mainRect.width,CGRectGetHeight(nativeFrame));
}

static CSTabBarLayout CSCenteredGlassLayout(CSWeChatGlassBar *bar) {
    if (!CSTabBarIsNativeGlassBar(bar) || ![bar respondsToSelector:@selector(motionContainer)] ||
        CSTabBarPreferences.current.structure!=CSTabBarStructureCentered) return (CSTabBarLayout){0};
    UIView *motion=bar.motionContainer;
    CGRect bounds=motion.bounds;
    if (!motion || !CSValidRect(bounds)) bounds=bar.bounds;
    return CSGlassLayout(bar,bounds,CGRectGetWidth(bounds));
}

CGFloat CSTabBarWeChatGlassItemWidth(id object, CGFloat nativeWidth) {
    CSGlassTransitionSelection *selection=objc_getAssociatedObject(object,&CSGlassTransitionSelectionKey);
    if (selection) return selection.width;
    CSWeChatGlassBar *bar=object;
    CSTabBarLayout layout=CSCenteredGlassLayout(bar);
    if (layout.structure!=CSTabBarStructureCentered) return nativeWidth;
    CSTabBarRect slot=CSTabBarLayoutItemRect(layout,0,4,CSGlassIsRTL(bar));
    return MIN(nativeWidth,slot.width);
}

void CSTabBarWeChatGlassDidUpdateGeometry(id object) {
    CSWeChatGlassBar *bar=object;
    CSTabBarLayout layout=CSCenteredGlassLayout(bar);
    UIView *motion=layout.structure==CSTabBarStructureCentered ? bar.motionContainer : nil;
    if (!motion || !CSValidRect(motion.bounds)) return;
    NSArray<UIControl *> *items=bar.itemViews;
    BOOL rtl=CSGlassIsRTL(bar);
    for (NSUInteger index=0;index<items.count;index++) {
        CSWeChatGlassItem *item=(id)items[index];
        if (!item.superview || ![item respondsToSelector:@selector(liquidGlassContentView)]) continue;
        CGRect slot=CSViewRect(CSTabBarLayoutItemRect(layout,(unsigned)index,4,rtl));
        CGPoint center=CGPointMake(CGRectGetMidX(slot),CGRectGetMidY(slot));
        CGPoint itemCenter=item.center;
        itemCenter.x=[motion convertPoint:center toView:item.superview].x;
        if (!CGPointEqualToPoint(item.center,itemCenter)) item.center=itemCenter;
        UIView *content=item.liquidGlassContentView;
        if (content.superview && content!=item) {
            CGPoint contentCenter=content.center;
            contentCenter.x=[motion convertPoint:center toView:content.superview].x;
            if (!CGPointEqualToPoint(content.center,contentCenter)) content.center=contentCenter;
        }
    }
}

CGPoint CSTabBarWeChatGlassSelectionPosition(id object, CGPoint nativePosition) {
    CSGlassTransitionSelection *selection=objc_getAssociatedObject(object,&CSGlassTransitionSelectionKey);
    if (selection) return CGPointMake(selection.centerX,nativePosition.y);
    CSWeChatGlassBar *bar=object;
    CSTabBarLayout layout=CSCenteredGlassLayout(bar);
    if (layout.structure!=CSTabBarStructureCentered || bar.dragging) return nativePosition;
    NSUInteger index=bar.previewIndex;
    if (index>=4) index=bar.selectedIndex;
    if (index<4) {
        CSTabBarRect slot=CSTabBarLayoutItemRect(layout,(unsigned)index,4,CSGlassIsRTL(bar));
        nativePosition.x=slot.x+slot.width/2;
    }
    return nativePosition;
}

CGFloat CSTabBarWeChatGlassTrackingPosition(id object, CGFloat nativePosition) {
    CSWeChatGlassBar *bar=object;
    CSTabBarLayout layout=CSCenteredGlassLayout(bar);
    if (layout.structure!=CSTabBarStructureCentered) return nativePosition;
    CSTabBarRect first=CSTabBarLayoutItemRect(layout,0,4,NO);
    CSTabBarRect last=CSTabBarLayoutItemRect(layout,3,4,NO);
    CGFloat rawPosition=bar.dragAnchor+bar.trackingPoint.x-bar.pressOrigin.x;
    return CSTabBarClamp(rawPosition,first.x+first.width/2,last.x+last.width/2,nativePosition);
}

NSUInteger CSTabBarWeChatGlassIndexAtPoint(id object, CGPoint point, NSUInteger nativeIndex) {
    CSWeChatGlassBar *bar=object;
    CSTabBarLayout layout=CSCenteredGlassLayout(bar);
    if (layout.structure!=CSTabBarStructureCentered) return nativeIndex;
    CGRect action=CSViewRect(layout.actionRect);
    if (point.x>=CGRectGetMinX(action) && point.x<CGRectGetMaxX(action)) return NSNotFound;
    BOOL rtl=CSGlassIsRTL(bar);
    for (NSUInteger index=0;index<4;index++) {
        CSTabBarRect slot=CSTabBarLayoutItemRect(layout,(unsigned)index,4,rtl);
        if (point.x>=slot.x && point.x<slot.x+slot.width) return index;
    }
    return point.x<layout.mainRect.x ? (rtl ? 3 : 0) : (rtl ? 0 : 3);
}

static void CSUpdateFunctionAppearance(CSWeChatGlassState *state, BOOL centered) {
    CSTabBarPreferences *preferences=CSTabBarPreferences.current;
    UIButton *button=state.button;
    UITraitCollection *traits=state.bar.traitCollection;
    BOOL dark=traits.userInterfaceStyle==UIUserInterfaceStyleDark;
    UIColor *color=[(preferences.functionIconColor ?: [UIColor colorWithWhite:dark ? 1 : 0 alpha:1])
        resolvedColorWithTraitCollection:traits];
    if (![state.action isEqualToString:preferences.functionAction] || ![state.iconColor isEqual:color]) {
        state.action=preferences.functionAction;
        state.iconColor=color;
        button.accessibilityLabel=[CSQuickPanelPreferences titleForActionIdentifier:state.action];
        NSString *symbol=[CSQuickPanelPreferences symbolNameForActionIdentifier:state.action] ?: @"qrcode.viewfinder";
        state.icon.image=[[UIImage systemImageNamed:symbol] imageWithTintColor:color renderingMode:UIImageRenderingModeAlwaysOriginal];
    }
    BOOL crystal=centered && preferences.centerCrystalEnabled;
    // A custom fill replaces only the separated key's glass, including its fallback.
    UIColor *background=crystal ? nil : preferences.functionBackgroundColor;
    BOOL useGlass=!centered && !background;
    BOOL hasEffect=CSTabBarConfigureFunctionGlass(button,useGlass);
    CGRect bounds=button.bounds;
    CGFloat edge=MIN(CGRectGetWidth(bounds),CGRectGetHeight(bounds));
    CGFloat iconSize=centered ? MIN(42,MAX(22,edge*.56)) : MIN(32,MAX(20,edge*.48));
    button.backgroundColor=background ?: UIColor.clearColor;
    button.layer.cornerRadius=edge/2;
    button.layer.borderWidth=crystal ? 0 : preferences.functionBorderWidth;
    if (button.layer.borderWidth>0) {
        UIColor *outline=preferences.borderColor ?: [UIColor colorWithWhite:dark ? 1 : 0 alpha:.18];
        button.layer.borderColor=[outline resolvedColorWithTraitCollection:traits].CGColor;
    }
    state.material.hidden=!crystal && (!useGlass || hasEffect);
    if (crystal) {
        iconSize=[state.material applyCenterCrystalInBounds:bounds scale:preferences.centerButtonScale traitCollection:traits];
    } else if (!state.material.hidden) {
        if (!CGRectEqualToRect(state.material.frame,bounds)) state.material.frame=bounds;
        [state.material applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:edge/2 traitCollection:traits];
    }
    CGRect iconFrame=CGRectMake(CGRectGetMidX(bounds)-iconSize/2,CGRectGetMidY(bounds)-iconSize/2,iconSize,iconSize);
    if (!CGRectEqualToRect(state.icon.frame,iconFrame)) state.icon.frame=iconFrame;
}

static void CSCreateFunctionButton(CSWeChatGlassState *state) {
    state.button=[UIButton buttonWithType:UIButtonTypeCustom];
    state.button.isAccessibilityElement=YES;
    state.button.accessibilityTraits=UIAccessibilityTraitButton;
    state.button.accessibilityIdentifier=@"cs.tabbar.function";
    [state.button addTarget:state action:@selector(performFunctionAction) forControlEvents:UIControlEventTouchUpInside];
    state.material=[CSTabBarMaterialView new];
    state.material.userInteractionEnabled=NO;
    [state.button addSubview:state.material];
    state.icon=[UIImageView new];
    state.icon.userInteractionEnabled=NO;
    state.icon.contentMode=UIViewContentModeScaleAspectFit;
    [state.button addSubview:state.icon];
}

void CSTabBarWeChatGlassUpdate(id object) {
    CSWeChatGlassBar *bar=object;
    CSWeChatGlassState *state=CSGlassState(bar,NO);
    if (!CSTabBarIsNativeGlassBar(bar) || !bar.superview || !bar.window) {
        [state.button removeFromSuperview];
        return;
    }
    CSActiveHomeGlassBar=bar;
    state=state ?: CSGlassState(bar,YES);
    CGRect originalFrame=state.hasOriginalFrame ? state.originalFrame : bar.frame;
    UIView *host=bar.superview;
    CSTabBarLayout layout=CSGlassLayout(bar,originalFrame,CGRectGetWidth(host.bounds));
    CGRect actionRect=CSViewRect(layout.actionRect);
    if (layout.structure==CSTabBarStructureClassic || !CSValidRect(actionRect)) {
        [state.button removeFromSuperview];
        return;
    }
    // Read the laid-out native frame for the shared vertical axis. During a
    // transition the presentation of the bar can move beyond its resting frame.
    CGRect actualFrame=bar.frame;
    CGFloat offsetX=CGRectGetMinX(actualFrame)-layout.mainRect.x;
    if (layout.structure==CSTabBarStructureCentered) offsetX=CGRectGetMidX(actualFrame)-CGRectGetMidX(originalFrame);
    actionRect.origin.x+=offsetX;
    actionRect.origin.y=CGRectGetMidY(actualFrame)-CGRectGetHeight(actionRect)/2;
    if (!state.button) CSCreateFunctionButton(state);
    if (state.button.superview!=host) [host addSubview:state.button];
    if (!CGRectEqualToRect(state.button.frame,actionRect)) state.button.frame=actionRect;
    state.button.hidden=bar.hidden;
    state.button.alpha=bar.alpha;
    state.button.enabled=bar.userInteractionEnabled;
    if (host.subviews.lastObject!=state.button) [host bringSubviewToFront:state.button];
    CSUpdateFunctionAppearance(state,layout.structure==CSTabBarStructureCentered);
}

BOOL CSTabBarWeChatGlassFunctionRect(id object, CGRect *rect) {
    CSWeChatGlassState *state=CSGlassState(object,NO);
    UIButton *button=state.button;
    CSWeChatGlassBar *bar=object;
    if (!button.superview || button.superview!=bar.superview || !bar.window ||
        bar.hidden || bar.alpha<=.01 || !bar.userInteractionEnabled ||
        button.hidden || button.alpha<=.01 || !button.enabled || !CSTabBarIsNativeGlassBar(bar)) return NO;
    if (rect) *rect=button.frame;
    return YES;
}

BOOL CSTabBarWeChatGlassContainsFunctionPoint(id object, CGPoint point) {
    CSWeChatGlassBar *bar=object;
    CGRect rect;
    return CSTabBarWeChatGlassFunctionRect(bar,&rect) &&
        CGRectContainsPoint(rect,[bar convertPoint:point toView:bar.superview]);
}

BOOL CSTabBarWeChatGlassContainsPoint(id bar, CGPoint point, BOOL *handled) {
    BOOL contains=CSTabBarWeChatGlassContainsFunctionPoint(bar,point);
    if (handled) *handled=contains;
    return contains;
}

UIView *CSTabBarWeChatGlassHitTest(id object, CGPoint point, UIEvent *event, BOOL *handled) {
    if (!CSTabBarWeChatGlassContainsPoint(object,point,handled)) return nil;
    UIButton *button=CSGlassState(object,NO).button;
    return [button hitTest:[(UIView *)object convertPoint:point toView:button] withEvent:event];
}

static void CSGlassCopyCenteredSelection(CSWeChatGlassBar *bar, CSWeChatGlassBar *snapshot) {
    if (CSCenteredGlassLayout(bar).structure!=CSTabBarStructureCentered || bar.dragging ||
        ![bar respondsToSelector:@selector(itemWidth)] || ![bar respondsToSelector:@selector(selectionPosition)] ||
        ![snapshot respondsToSelector:@selector(updateGeometry)] ||
        ![snapshot respondsToSelector:@selector(updateSelectionPositionAnimated:layoutChange:)] ||
        ![snapshot respondsToSelector:@selector(updateMask)]) return;
    CGFloat width=[bar itemWidth], centerX=[bar selectionPosition].x;
    if (!isfinite(width) || width<=0 || !isfinite(centerX)) return;
    CSGlassTransitionSelection *selection=[CSGlassTransitionSelection new];
    selection.width=width;
    selection.centerX=centerX;
    objc_setAssociatedObject(snapshot,&CSGlassTransitionSelectionKey,selection,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // WeChat already laid out an ordinary four-slot lens before returning
    // its snapshot. Recompute it before the first frame and on later layouts.
    [UIView performWithoutAnimation:^{
        [snapshot updateGeometry];
        [snapshot updateSelectionPositionAnimated:NO layoutChange:NO];
        [snapshot updateMask];
    }];
}

// WeChat rebuilds the transition bar with generic WCTabBarItemViews. Their
// layout stretches the snapshots of the outer controls to the new slots.
// Keep the native platter and lens, but carry over the inner views (including
// badges) at their actual positions in the live bar's coordinate system.
static void CSGlassCopyTransitionItems(CSWeChatGlassBar *bar, UIView *snapshot) {
    if (!CSUsesClass(snapshot,@"WCLiquidGlassTabBarView") ||
        ![snapshot respondsToSelector:@selector(itemViews)] || !CSGlassIsHorizontal(bar) ||
        !CGRectEqualToRect(bar.bounds,snapshot.bounds)) return;
    NSArray *sources=bar.itemViews, *targets=((CSWeChatGlassBar *)snapshot).itemViews;
    if (sources.count!=4 || targets.count!=4) return;
    NSMutableArray<UIView *> *copies=[NSMutableArray arrayWithCapacity:4];
    NSMutableArray<UIView *> *originals=[NSMutableArray arrayWithCapacity:4];
    for (NSUInteger index=0;index<4;index++) {
        CSWeChatGlassItem *source=sources[index], *target=targets[index];
        if (![source respondsToSelector:@selector(itemView)] ||
            ![target respondsToSelector:@selector(customContentView)]) return;
        UIView *inner=source.itemView, *old=target.customContentView;
        if (![inner isKindOfClass:UIView.class] || ![inner isDescendantOfView:bar] ||
            ![old isKindOfClass:UIView.class] || ![old isDescendantOfView:snapshot] ||
            inner.hidden || inner.alpha<=.01) return;
        [inner layoutIfNeeded];
        CGRect frame=[inner convertRect:inner.bounds toView:bar];
        if (!CSValidRect(frame)) return;
        UIView *copy=[inner snapshotViewAfterScreenUpdates:YES];
        if (!copy || copy==inner || copy.superview) return;
        copy.frame=frame;
        copy.userInteractionEnabled=NO;
        copy.accessibilityElementsHidden=YES;
        [copies addObject:copy];
        [originals addObject:old];
    }
    CSGlassCopyCenteredSelection(bar,(id)snapshot);
    for (UIView *old in originals) old.hidden=YES;
    for (UIView *copy in copies) [snapshot addSubview:copy];
}

static UIView *CSGlassTransitionAction(CSWeChatGlassState *state) {
    UIButton *button=state.button;
    CSTabBarPreferences *p=CSTabBarPreferences.current;
    // Recreate live glass on pop because a bitmap can omit the effect.
    UIView *copy=nil;
    if (!state.material.hidden && p.structure==CSTabBarStructureCentered && p.centerCrystalEnabled) {
        copy=[[UIView alloc] initWithFrame:button.bounds];
        CSTabBarMaterialView *disc=[CSTabBarMaterialView new];
        [copy addSubview:disc];
        [disc applyCenterCrystalInBounds:copy.bounds scale:p.centerButtonScale traitCollection:state.bar.traitCollection];
    } else if (button.configuration && state.icon.image) {
        UIButton *glass=[UIButton buttonWithType:UIButtonTypeCustom];
        glass.frame=button.bounds;
        if (CSTabBarConfigureFunctionGlass(glass,YES)) copy=glass;
    } else if (state.material.hidden && state.icon.image) {
        copy=[[UIView alloc] initWithFrame:button.bounds];
    }
    if (!copy) return [button snapshotViewAfterScreenUpdates:NO];
    copy.backgroundColor=button.backgroundColor;
    copy.layer.cornerRadius=button.layer.cornerRadius;
    copy.layer.borderWidth=button.layer.borderWidth;
    copy.layer.borderColor=button.layer.borderColor;
    UIImageView *icon=[[UIImageView alloc] initWithFrame:state.icon.frame];
    icon.image=state.icon.image;
    icon.contentMode=state.icon.contentMode;
    [copy addSubview:icon];
    return copy;
}

UIView *CSTabBarWeChatGlassSnapshot(id object, UIView *nativeSnapshot) {
    // Navigation can disable hits before asking for its transition copy.
    // The copy still needs the visible items, even while touches are blocked.
    if (!nativeSnapshot || nativeSnapshot==object || !CSTabBarIsNativeGlassBar(object) ||
        !CSTabBarPreferences.current.enabled) return nativeSnapshot;
    CSWeChatGlassState *state=CSGlassState(object,NO);
    UIButton *button=state.button;
    if (!button.superview || button.superview!=state.bar.superview || !state.bar.window ||
        !CSGlassIsHorizontal(state.bar)) return nativeSnapshot;
    CSGlassCopyTransitionItems(state.bar,nativeSnapshot);
    UIView *action=CSGlassTransitionAction(state);
    if (!action) return nativeSnapshot;
    CGRect rect=[button convertRect:button.bounds toView:state.bar];
    [nativeSnapshot addSubview:action];
    nativeSnapshot.clipsToBounds=NO;
    action.frame=rect;
    action.userInteractionEnabled=NO;
    action.accessibilityElementsHidden=YES;
    return nativeSnapshot;
}

void CSTabBarWeChatGlassPreferencesDidChange(void) {
    CSWeChatGlassBar *bar=CSActiveHomeGlassBar;
    CSWeChatGlassController *owner=CSGlassOwner(bar);
    if (!owner) return;
    CSWeChatGlassState *state=CSGlassState(bar,NO);
    CSTabBarPreferences *preferences=CSTabBarPreferences.current;
    BOOL refreshGeometry=state.button.superview ||
        (preferences.enabled && preferences.structure!=CSTabBarStructureClassic);
    if ([owner respondsToSelector:@selector(updateTabBarLayout)]) [owner updateTabBarLayout];
    if (refreshGeometry && bar.window && CSGlassIsHorizontal(bar) &&
        [bar respondsToSelector:@selector(cancelInteraction)]) [bar cancelInteraction];
    [bar setNeedsLayout];
    CSTabBarWeChatGlassUpdate(bar);
}

@implementation CSWeChatGlassState
- (void)performFunctionAction {
    if (self.actionPending || !CSTabBarWeChatGlassFunctionRect(self.bar,NULL) ||
        !CSTabBarPreferences.current.enabled || !self.action.length ||
        self.owner.viewIfLoaded.window!=self.bar.window) return;
    self.actionPending=YES;
    if ([self.bar respondsToSelector:@selector(cancelInteraction)]) [self.bar cancelInteraction];
    NSString *action=self.action;
    __weak CSWeChatGlassState *weakState=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        CSWeChatGlassState *state=weakState;
        state.actionPending=NO;
        if ([state.action isEqualToString:action] && CSTabBarPreferences.current.enabled &&
            CSTabBarWeChatGlassFunctionRect(state.bar,NULL) &&
            state.owner.viewIfLoaded.window==state.bar.window) {
            [CSQuickPanelActionRouter performActionWithIdentifier:action fromViewController:state.owner];
        }
    });
}

- (void)dealloc {
    [_button removeFromSuperview];
}
@end
