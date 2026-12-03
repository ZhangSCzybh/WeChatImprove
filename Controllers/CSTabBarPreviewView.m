#import "CSTabBarPreviewView.h"
#import "CSTabBarPreferences.h"
#import "CSTabBarMaterialView.h"
#import "CSTabBarGeometry.h"
#import "CSTabBarSystemGlass.h"
#import "CSQuickPanelPreferences.h"
#import <QuartzCore/QuartzCore.h>

static CGRect CSPreviewRect(CSTabBarRect rect) {
    return CGRectMake(rect.x, rect.y, rect.width, rect.height);
}

@interface CSTabBarPreviewView ()
@property(nonatomic, strong) CSTabBarPreferences *preferences;
@property(nonatomic, strong) UIView *sample;
@property(nonatomic, strong) UIView *surface;
@property(nonatomic, strong) CSTabBarMaterialView *selection;
@property(nonatomic, strong) CSTabBarMaterialView *material;
@property(nonatomic, strong) UIButton *functionSurface;
@property(nonatomic, strong) CSTabBarMaterialView *functionMaterial;
@property(nonatomic, strong) UIImageView *functionImage;
@property(nonatomic, strong) NSArray<UIButton *> *tabs;
@property(nonatomic, strong) NSArray<UIImageView *> *icons;
@property(nonatomic, strong) NSArray<UILabel *> *labels;
@property(nonatomic) NSUInteger selectedIndex;
@property(nonatomic, strong) CSTabBarSystemGlass *systemGlass;
@end

@implementation CSTabBarPreviewView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.backgroundColor=UIColor.clearColor;
        self.clipsToBounds=YES;
        _sample=[UIView new];
        [self addSubview:_sample];
        _surface=[UIView new];
        _material=[CSTabBarMaterialView new];
        [_surface addSubview:_material];
        [_sample addSubview:_surface];
        _selection=[CSTabBarMaterialView new];
        [_surface addSubview:_selection];
        _functionSurface=[UIButton buttonWithType:UIButtonTypeCustom];
        _functionSurface.userInteractionEnabled=NO;
        _functionSurface.isAccessibilityElement=NO;
        _functionMaterial=[CSTabBarMaterialView new];
        [_functionSurface addSubview:_functionMaterial];
        _functionImage=[UIImageView new]; _functionImage.contentMode=UIViewContentModeScaleAspectFit;
        _functionImage.userInteractionEnabled=NO;
        [_functionSurface addSubview:_functionImage];
        [_sample addSubview:_functionSurface];
        NSMutableArray *tabs=[NSMutableArray array], *icons=[NSMutableArray array], *labels=[NSMutableArray array];
        for (NSUInteger index=0;index<4;index++) {
            UIButton *tab=[UIButton buttonWithType:UIButtonTypeCustom]; tab.tag=index;
            [tab addTarget:self action:@selector(selectTab:) forControlEvents:UIControlEventTouchUpInside];
            UIImageView *icon=[UIImageView new]; icon.contentMode=UIViewContentModeScaleAspectFit;
            UILabel *label=[UILabel new]; label.textAlignment=NSTextAlignmentCenter;
            label.font=[UIFont systemFontOfSize:10]; label.adjustsFontSizeToFitWidth=YES;
            [tab addSubview:icon]; [tab addSubview:label]; [_sample addSubview:tab];
            [tabs addObject:tab]; [icons addObject:icon]; [labels addObject:label];
        }
        _tabs=tabs; _icons=icons; _labels=labels;
        self.accessibilityLabel=@"底栏样式预览";
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSString *name in @[UIAccessibilityReduceTransparencyStatusDidChangeNotification,
            UIAccessibilityReduceMotionStatusDidChangeNotification,UIApplicationWillResignActiveNotification,
            UIApplicationDidBecomeActiveNotification,UISceneWillDeactivateNotification,UISceneDidActivateNotification,
            NSProcessInfoThermalStateDidChangeNotification])
            [center addObserver:self selector:@selector(materialEnvironmentChanged:) name:name object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)materialEnvironmentChanged:(__unused NSNotification *)notification {
    void (^update)(void)=^{
        [self.systemGlass invalidateInteraction];
        [self setNeedsLayout];
    };
    if (NSThread.isMainThread) update();
    else dispatch_async(dispatch_get_main_queue(),update);
}
- (void)updateWithPreferences:(CSTabBarPreferences *)preferences {
    [self.systemGlass invalidateInteraction];
    self.preferences=preferences;
    [self setNeedsLayout];
}
- (void)selectTab:(UIButton *)sender {
    if (sender.tag<0 || (NSUInteger)sender.tag>=self.tabs.count) return;
    self.selectedIndex=(NSUInteger)sender.tag;
    [self setNeedsLayout];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsLayout];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [self.systemGlass invalidateInteraction];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CSTabBarPreferences *p=self.preferences;
    CGFloat availableWidth=CGRectGetWidth(self.bounds)-24;
    if (!p || availableWidth<=0 || CGRectGetHeight(self.bounds)<=0) return;
    // Percentage input uses scale; retained point widths stay compatible until
    // explicitly replaced. Match the live host before fitting the settings card.
    CGFloat referenceWidth=CGRectGetWidth(self.window.bounds);
    if (!isfinite(referenceWidth) || referenceWidth<=0) referenceWidth=CGRectGetWidth(self.bounds);
    if (!isfinite(referenceWidth) || referenceWidth<=0) return;
    // Build the same natural geometry as the real bar, then fit the complete
    // sample into the compact card without reserving a full screen's lift area.
    CSTabBarRect total=CSTabBarFloatingRectWithWidth(referenceWidth,p.contentHeight,p.scale,p.contentHeight,0,p.contentWidth);
    BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    CSTabBarLayout layout=CSTabBarLayoutMake(total,(int)p.structure,p.functionGap,p.functionSize,p.centerButtonScale,rtl,referenceWidth);
    CGRect occupied=CSPreviewRect(layout.mainRect);
    if (layout.actionRect.width>0) occupied=CGRectUnion(occupied,CSPreviewRect(layout.actionRect));
    CGFloat sampleHeight=CGRectGetHeight(occupied);
    if (sampleHeight<=0) return;
    layout.mainRect.y-=CGRectGetMinY(occupied);
    layout.actionRect.y-=CGRectGetMinY(occupied);
    // Reserve the largest supported key at this bar height, so changing only
    // its size or spacing never makes the preview's main bar appear to shrink.
    CGFloat fitHeight=MAX(sampleHeight,MAX(80,p.contentHeight*1.35));
    CGFloat fit=MIN(1,MIN(availableWidth/referenceWidth,MAX(1,CGRectGetHeight(self.bounds)-40)/fitHeight));
    self.sample.bounds=CGRectMake(0,0,referenceWidth,sampleHeight);
    self.sample.transform=CGAffineTransformMakeScale(fit,fit);
    // Keep position changes visible while the style remains the focus.
    CGFloat liftOffset=8-CSTabBarClamp(p.lift,0,100,0)*.16;
    self.sample.center=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds)+liftOffset);
    CGRect main=CSPreviewRect(layout.mainRect);
    self.surface.frame=main; self.material.frame=self.surface.bounds;
    CGFloat radius=p.borderStyle==0 ? main.size.height/2 : MIN(p.cornerRadius,main.size.height/2);
    self.surface.layer.cornerRadius=radius;
    [self.material applyMaterial:p.material cornerRadius:radius traitCollection:self.traitCollection];
    BOOL glass=p.material==CSTabBarMaterialLiquidGlass;
    self.material.hidden=!glass && p.backgroundColor!=nil;
    self.surface.backgroundColor=glass ? UIColor.clearColor : (p.backgroundColor ?: UIColor.tertiarySystemGroupedBackgroundColor);
    self.surface.layer.borderColor=[p.borderColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.surface.layer.borderWidth=p.borderColor ? p.borderWidth : 0;
    UIColor *active=p.selectedIconColor ?: UIColor.systemGreenColor;
    NSArray *symbols=@[@"message",@"person.2",@"safari",@"person"];
    NSArray *selectedSymbols=@[@"message.fill",@"person.2.fill",@"safari.fill",@"person.fill"];
    NSArray *titles=@[@"微信",@"通讯录",@"发现",@"我"];
    CGRect selectedSlot=CGRectZero;
    for (NSUInteger i=0;i<4;i++) {
        BOOL selected=i==self.selectedIndex;
        CGRect slot=CSPreviewRect(CSTabBarLayoutItemRect(layout,(unsigned)i,4,rtl));
        UIButton *tab=self.tabs[i]; UIImageView *icon=self.icons[i]; UILabel *label=self.labels[i];
        tab.frame=slot;
        UIImage *custom=[p iconAtIndex:i selected:selected];
        icon.image=custom ?: [UIImage systemImageNamed:(selected ? selectedSymbols : symbols)[i]];
        icon.tintColor=selected ? active : UIColor.labelColor;
        CGFloat iconSize=MIN(28,MAX(18,slot.size.width-12));
        CGFloat y=p.hideText ? (slot.size.height-iconSize)/2 : MAX(3,(slot.size.height-iconSize-15)/2);
        icon.frame=CGRectMake((slot.size.width-iconSize)/2,y,iconSize,iconSize);
        label.frame=CGRectMake(2,CGRectGetMaxY(icon.frame)+2,MAX(0,slot.size.width-4),12);
        label.text=[p titleAtIndex:i] ?: titles[i]; label.hidden=p.hideText;
        label.textColor=selected ? active : UIColor.labelColor;
        tab.accessibilityLabel=[NSString stringWithFormat:@"预览%@",label.text];
        tab.accessibilityTraits=UIAccessibilityTraitButton | (selected ? UIAccessibilityTraitSelected : 0);
        if (selected) selectedSlot=CGRectOffset(slot,-main.origin.x,-main.origin.y);
    }
    BOOL underline=p.clickEffect==CSTabBarClickEffectUnderline;
    self.selection.hidden=p.clickEffect==CSTabBarClickEffectNone;
    self.selection.frame=underline ? CGRectMake(CGRectGetMidX(selectedSlot)-12,main.size.height-5,24,3) : CGRectInset(selectedSlot,4,4);
    self.selection.layer.cornerRadius=underline ? 1.5 : MIN(radius,CGRectGetHeight(self.selection.bounds)/2);
    CSTabBarMaterial selectionMaterial=p.clickEffect==CSTabBarClickEffectCapsule ? p.material : CSTabBarMaterialStandard;
    [self.selection applySelectionMaterial:selectionMaterial cornerRadius:self.selection.layer.cornerRadius
        traitCollection:self.traitCollection color:p.indicatorColor];
    // The supported path is a real UIKit UITabBar using the same native
    // floating provider as WCTabBarGlass. UIKit owns its lens and interactions.
    BOOL nativeGlass=glass && p.clickEffect==CSTabBarClickEffectCapsule && [CSTabBarSystemGlass isAvailable];
    self.surface.hidden=nativeGlass;
    for (UIButton *tab in self.tabs) tab.hidden=nativeGlass;
    if (nativeGlass) {
        if (!self.systemGlass) {
            self.systemGlass=[CSTabBarSystemGlass new];
            __weak typeof(self) weakSelf=self;
            self.systemGlass.contentLayoutHandler=^{ [weakSelf setNeedsLayout]; };
            self.systemGlass.selectionHandler=^(NSUInteger nativeIndex) {
                typeof(self) strongSelf=weakSelf;
                if (!strongSelf) return;
                BOOL centered=strongSelf.preferences.structure==CSTabBarStructureCentered;
                if (centered && nativeIndex==2) return;
                NSUInteger index=centered && nativeIndex>2 ? nativeIndex-1 : nativeIndex;
                if (index>=strongSelf.tabs.count) return;
                strongSelf.selectedIndex=index;
                [strongSelf setNeedsLayout];
            };
        }
        if (self.systemGlass.superview!=self.sample) [self.sample addSubview:self.systemGlass];
        self.systemGlass.frame=main;
        UIWindowScene *scene=self.window.windowScene;
        self.systemGlass.userInteractionEnabled=UIApplication.sharedApplication.applicationState==UIApplicationStateActive &&
            (!scene || scene.activationState==UISceneActivationStateForegroundActive);
        NSMutableArray<UITabBarItem *> *nativeItems=[NSMutableArray array];
        BOOL centered=p.structure==CSTabBarStructureCentered;
        for (NSUInteger i=0;i<4;i++) {
            if (centered && i==2) {
                UITabBarItem *spacer=[UITabBarItem new];
                spacer.enabled=NO;
                spacer.isAccessibilityElement=NO;
                [nativeItems addObject:spacer];
            }
            NSString *title=[p titleAtIndex:i] ?: titles[i];
            UIImage *customNormal=[p iconAtIndex:i selected:NO], *customSelected=[p iconAtIndex:i selected:YES];
            UIImage *normal=customNormal ? [customNormal imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] : [UIImage systemImageNamed:symbols[i]];
            UIImage *selected=customSelected ? [customSelected imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal] : [UIImage systemImageNamed:selectedSymbols[i]];
            UITabBarItem *item=[[UITabBarItem alloc] initWithTitle:title image:normal selectedImage:selected];
            item.accessibilityLabel=[NSString stringWithFormat:@"预览%@",title];
            [nativeItems addObject:item];
        }
        NSUInteger selected=centered && self.selectedIndex>=2 ? self.selectedIndex+1 : self.selectedIndex;
        [self.systemGlass updateWithItems:nativeItems selectedIndex:selected hideTitles:p.hideText tintColor:active];
    } else if (self.systemGlass) {
        [self.systemGlass invalidateInteraction];
        [self.systemGlass removeFromSuperview];
        self.systemGlass=nil;
    }
    self.functionSurface.hidden=p.structure==CSTabBarStructureClassic;
    CGRect functionFrame=CSPreviewRect(layout.actionRect);
    if (self.systemGlass && functionFrame.size.width>0) {
        [self.systemGlass layoutIfNeeded];
        CGRect row=[self.systemGlass convertRect:self.systemGlass.itemContentRect toView:self.sample];
        functionFrame.origin.y=CGRectGetMidY(row)-functionFrame.size.height/2;
        if (p.structure==CSTabBarStructureCentered && self.systemGlass.itemFrames.count==5) {
            CGRect middle=[self.systemGlass convertRect:self.systemGlass.itemFrames[2].CGRectValue toView:self.sample];
            functionFrame.origin.x=CGRectGetMidX(middle)-functionFrame.size.width/2;
        }
    }
    self.functionSurface.frame=functionFrame;
    self.functionMaterial.frame=self.functionSurface.bounds;
    CGFloat actionRadius=MIN(CGRectGetWidth(self.functionSurface.bounds),CGRectGetHeight(self.functionSurface.bounds))/2;
    self.functionSurface.layer.cornerRadius=actionRadius;
    CGFloat functionBorderWidth=glass ? 0 : p.functionBorderWidth;
    self.functionMaterial.edgeHighlightWidth=functionBorderWidth;
    BOOL interactiveGlass=CSTabBarConfigureFunctionGlass(self.functionSurface,glass && !self.functionSurface.hidden);
    self.functionSurface.userInteractionEnabled=interactiveGlass;
    if (!interactiveGlass) [self.functionMaterial applyMaterial:p.material cornerRadius:actionRadius traitCollection:self.traitCollection];
    self.functionMaterial.hidden=interactiveGlass || (!glass && p.functionBackgroundColor!=nil);
    self.functionSurface.backgroundColor=glass ? UIColor.clearColor : (p.functionBackgroundColor ?: UIColor.tertiarySystemGroupedBackgroundColor);
    BOOL centered=p.structure==CSTabBarStructureCentered;
    BOOL dark=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleDark;
    self.functionSurface.layer.borderWidth=functionBorderWidth;
    UIColor *functionOutline=p.borderColor ?: [UIColor colorWithWhite:dark ? 1 : 0 alpha:.18];
    self.functionSurface.layer.borderColor=[functionOutline resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.functionImage.image=[UIImage systemImageNamed:[CSQuickPanelPreferences symbolNameForActionIdentifier:p.functionAction] ?: @"qrcode.viewfinder"];
    self.functionImage.tintColor=[(p.functionIconColor ?: [UIColor colorWithRed:dark?1:0 green:dark?1:0 blue:dark?1:0 alpha:1]) resolvedColorWithTraitCollection:self.traitCollection];
    CGFloat minimumSide=MIN(CGRectGetWidth(self.functionSurface.bounds),CGRectGetHeight(self.functionSurface.bounds));
    CGFloat actionIcon=centered ? MIN(42,MAX(22,minimumSide*.56)) : MIN(32,MAX(20,minimumSide*.48));
    self.functionImage.frame=CGRectMake((CGRectGetWidth(self.functionSurface.bounds)-actionIcon)/2,(CGRectGetHeight(self.functionSurface.bounds)-actionIcon)/2,actionIcon,actionIcon);
    self.functionSurface.layer.shadowColor=UIColor.blackColor.CGColor;
    self.functionSurface.layer.shadowOpacity=centered ? (dark ? .24 : .16) : 0;
    self.functionSurface.layer.shadowRadius=8;
    self.functionSurface.layer.shadowOffset=CGSizeMake(0,3);
    self.functionSurface.layer.shadowPath=[UIBezierPath bezierPathWithRoundedRect:self.functionSurface.bounds cornerRadius:actionRadius].CGPath;
    // The center capsule sits above the neighboring slots, with icons protected.
    [self.sample bringSubviewToFront:self.functionSurface];
}
@end
