#import "CSTabBarMaterialView.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#include <math.h>

BOOL CSTabBarConfigureFunctionGlass(UIButton *button, BOOL enabled) {
    if (@available(iOS 26.0, *)) {
        if (enabled && !UIAccessibilityIsReduceTransparencyEnabled()) {
            if (!button.configuration) {
                UIButtonConfiguration *configuration=[UIButtonConfiguration glassButtonConfiguration];
                configuration.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
                configuration.contentInsets=NSDirectionalEdgeInsetsZero;
                button.configuration=configuration;
            }
            return button.configuration!=nil;
        }
    }
    if (button.configuration) button.configuration=nil;
    return NO;
}

// Runtime lookup keeps iOS 15 deployment independent of the iOS 26 class.
// This is the public UIGlassEffect factory; no UIKit provider/filter hooks.
static Class CSNativeGlassClass(void) {
    if (@available(iOS 26.0, *)) {
        Class cls=NSClassFromString(@"UIGlassEffect");
        if ([cls respondsToSelector:NSSelectorFromString(@"effectWithStyle:")]) return cls;
    }
    return Nil;
}

static UIVisualEffect *CSNativeGlassEffect(Class cls) {
    if (!cls) return nil;
    @try {
        // UIGlassEffectStyleRegular is the public enum's zero value.
        id effect=((id (*)(id,SEL,NSInteger))objc_msgSend)(cls,NSSelectorFromString(@"effectWithStyle:"),0);
        if (![effect isKindOfClass:UIVisualEffect.class]) return nil;
        SEL interactive=NSSelectorFromString(@"setInteractive:");
        if ([effect respondsToSelector:interactive]) ((void (*)(id,SEL,BOOL))objc_msgSend)(effect,interactive,NO);
        return effect;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@interface CSTabBarMaterialView ()
@property(nonatomic, readwrite) BOOL usingNativeGlass;
@property(nonatomic, strong) UIView *glassFill;
@property(nonatomic, strong) UIView *selectionTint;
@property(nonatomic, strong) CAGradientLayer *glassEdge;
@property(nonatomic, strong) CAShapeLayer *edgeMask;
@property(nonatomic) BOOL configured, renderedDark, renderedReducedTransparency, renderedSelection;
@property(nonatomic) CSTabBarMaterial renderedMaterial;
@property(nonatomic) Class renderedGlassClass;
@property(nonatomic) CGFloat renderedRadius;
@end

@implementation CSTabBarMaterialView
- (instancetype)init {
    return [self initWithEffect:nil];
}
- (instancetype)initWithEffect:(UIVisualEffect *)effect {
    if ((self=[super initWithEffect:effect])) {
        self.userInteractionEnabled=NO;
        self.contentView.userInteractionEnabled=NO;
        self.backgroundColor=UIColor.clearColor;
        self.clipsToBounds=YES;
        self.layer.cornerCurve=kCACornerCurveContinuous;
        _edgeHighlightWidth=1;
        _glassFill=[UIView new];
        _glassFill.userInteractionEnabled=NO;
        _glassFill.hidden=YES;
        [self.contentView addSubview:_glassFill];
        _selectionTint=[UIView new];
        _selectionTint.userInteractionEnabled=NO;
        _selectionTint.hidden=YES;
        [self.contentView addSubview:_selectionTint];
        _glassEdge=[CAGradientLayer layer];
        _glassEdge.startPoint=CGPointMake(0,0);
        _glassEdge.endPoint=CGPointMake(1,1);
        _glassEdge.locations=@[@0,@.34,@.68,@1];
        _glassEdge.hidden=YES;
        _edgeMask=[CAShapeLayer layer];
        _edgeMask.fillColor=UIColor.clearColor.CGColor;
        _edgeMask.strokeColor=[UIColor colorWithRed:1 green:1 blue:1 alpha:1].CGColor;
        _edgeMask.lineWidth=1;
        _glassEdge.mask=_edgeMask;
        [self.contentView.layer addSublayer:_glassEdge];
    }
    return self;
}
- (void)applyMaterial:(CSTabBarMaterial)material cornerRadius:(CGFloat)radius traitCollection:(UITraitCollection *)traits {
    [self applyMaterial:material cornerRadius:radius traitCollection:traits selection:NO];
}
- (void)applySelectionMaterial:(CSTabBarMaterial)material cornerRadius:(CGFloat)radius traitCollection:(UITraitCollection *)traits color:(UIColor *)color {
    [self applyMaterial:material cornerRadius:radius traitCollection:traits selection:YES];
    UIColor *resolved=[color resolvedColorWithTraitCollection:traits];
    BOOL glass=material==CSTabBarMaterialLiquidGlass;
    if (glass) {
        self.backgroundColor=UIColor.clearColor;
        // Cap tint opacity so an existing opaque color cannot hide the glass.
        self.selectionTint.hidden=self.renderedReducedTransparency || !resolved;
        if (resolved) self.selectionTint.backgroundColor=[resolved colorWithAlphaComponent:MIN(.18,CGColorGetAlpha(resolved.CGColor))];
    } else {
        self.selectionTint.hidden=YES;
        BOOL dark=traits.userInterfaceStyle==UIUserInterfaceStyleDark;
        self.backgroundColor=resolved ?: [UIColor colorWithWhite:dark ? 1 : 0 alpha:dark ? .12 : .08];
    }
}
- (void)applyMaterial:(CSTabBarMaterial)material cornerRadius:(CGFloat)radius traitCollection:(UITraitCollection *)traits selection:(BOOL)selection {
    BOOL glass=material==CSTabBarMaterialLiquidGlass;
    BOOL dark=traits.userInterfaceStyle==UIUserInterfaceStyleDark;
    BOOL reduced=glass && UIAccessibilityIsReduceTransparencyEnabled();
    Class factory=glass && !reduced ? CSNativeGlassClass() : Nil;
    BOOL changed=!self.configured || self.renderedMaterial!=material || self.renderedSelection!=selection || self.renderedDark!=dark ||
        self.renderedReducedTransparency!=reduced || self.renderedGlassClass!=factory;
    CGFloat maximum=MAX(0,MIN(CGRectGetWidth(self.bounds),CGRectGetHeight(self.bounds))/2);
    radius=isfinite(radius) ? MIN(maximum,MAX(0,radius)) : maximum;
    self.renderedRadius=radius;
    self.layer.cornerRadius=radius;
    if (changed) {
        self.configured=YES;
        self.renderedMaterial=material;
        self.renderedSelection=selection;
        self.renderedDark=dark;
        self.renderedReducedTransparency=reduced;
        self.renderedGlassClass=factory;
        self.usingNativeGlass=NO;
        self.backgroundColor=UIColor.clearColor;
        self.selectionTint.hidden=YES;
        if (!glass) {
            self.effect=selection ? nil : [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
            self.glassFill.hidden=YES;
            self.glassEdge.hidden=YES;
        } else if (reduced) {
            self.effect=nil;
            // Keep selection distinguishable when glass must become opaque.
            CGFloat channel=selection ? (dark ? .22 : .86) : (dark ? .12 : .96);
            self.glassFill.backgroundColor=[UIColor colorWithRed:channel green:channel blue:channel alpha:1];
            self.glassFill.hidden=NO;
            self.glassEdge.hidden=YES;
        } else {
            UIVisualEffect *native=CSNativeGlassEffect(factory);
            self.usingNativeGlass=native!=nil;
            self.effect=native ?: [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
            // A persistent rim distinguishes the selected capsule from the bar
            // even when neither the finger nor the selected index is moving.
            self.glassFill.hidden=native!=nil && !selection;
            self.glassEdge.hidden=native!=nil && !selection;
            if (!native || selection) {
                CGFloat channel=selection ? 1 : (dark ? .08 : 1);
                CGFloat alpha=native ? (dark ? .08 : .14) : (dark ? .24 : .20);
                self.glassFill.backgroundColor=[UIColor colorWithRed:channel green:channel blue:channel alpha:alpha];
                self.glassEdge.colors=@[
                    (__bridge id)[UIColor colorWithRed:1 green:1 blue:1 alpha:selection ? .94 : (dark ? .46 : .86)].CGColor,
                    (__bridge id)[UIColor colorWithRed:1 green:1 blue:1 alpha:.08].CGColor,
                    (__bridge id)[UIColor colorWithRed:0 green:0 blue:0 alpha:dark ? .20 : .09].CGColor,
                    (__bridge id)[UIColor colorWithRed:1 green:1 blue:1 alpha:dark ? .24 : .56].CGColor];
            }
        }
    }
    [self updateGlassGeometry];
}
- (void)updateGlassGeometry {
    CGRect bounds=self.bounds;
    CGFloat width=self.edgeHighlightWidth;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.glassFill.frame=bounds;
    self.glassFill.layer.cornerRadius=self.renderedRadius;
    self.selectionTint.frame=bounds;
    self.selectionTint.layer.cornerRadius=self.renderedRadius;
    self.glassEdge.frame=bounds;
    self.glassEdge.opacity=width>0 ? 1 : 0;
    self.edgeMask.frame=CGRectMake(0,0,CGRectGetWidth(bounds),CGRectGetHeight(bounds));
    self.edgeMask.lineWidth=width;
    CGRect edge=CGRectInset(self.edgeMask.bounds,width/2,width/2);
    if (width>0 && edge.size.width>0 && edge.size.height>0)
        self.edgeMask.path=[UIBezierPath bezierPathWithRoundedRect:edge cornerRadius:MAX(0,self.renderedRadius-width/2)].CGPath;
    else self.edgeMask.path=nil;
    [CATransaction commit];
}
- (void)setEdgeHighlightWidth:(CGFloat)width {
    width=isfinite(width) ? MIN(6,MAX(0,width)) : 1;
    if (_edgeHighlightWidth==width) return;
    _edgeHighlightWidth=width;
    [self updateGlassGeometry];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateGlassGeometry];
}
@end
