#import "CSListCornerRenderer.h"
#import "CSListCornerConfiguration.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

static char CardRenderStateKey;

@interface CSListCornerRenderState : NSObject
@property (nonatomic, strong) CAShapeLayer *mask;
@property (nonatomic, strong) UIBezierPath *path;
@property (nonatomic) CGSize size;
@property (nonatomic) CGFloat radius;
@property (nonatomic) UIRectCorner corners;
@end
@implementation CSListCornerRenderState @end

static BOOL CSListBackgroundFrameIsValid(CGRect frame) {
    return isfinite(frame.origin.x) && isfinite(frame.origin.y) &&
           isfinite(frame.size.width) && isfinite(frame.size.height) && frame.size.width>0 && frame.size.height>0;
}

void CSListApplyCardBackground(UIView *background, CGRect frame, CGFloat radius,
                               BOOL first, BOOL last, UIColor *color) {
    if (!background || !CSListBackgroundFrameIsValid(frame) || !isfinite(radius)) return;
    radius=MAX(0,radius);
    background.userInteractionEnabled=NO;
    CSListCornerRenderState *state=objc_getAssociatedObject(background,&CardRenderStateKey);
    if (!state) {
        state=[CSListCornerRenderState new];
        state.mask=[CAShapeLayer layer];
        objc_setAssociatedObject(background,&CardRenderStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIRectCorner corners=first && last ? UIRectCornerAllCorners :
        first ? UIRectCornerTopLeft|UIRectCornerTopRight :
        last ? UIRectCornerBottomLeft|UIRectCornerBottomRight : 0;
    CGFloat pathRadius=corners ? radius : 0;
    BOOL shapeChanged=!state.path || !CGSizeEqualToSize(state.size,frame.size) ||
        state.radius!=pathRadius || state.corners!=corners;
    if (shapeChanged) {
        CGRect rect=CGRectMake(0,0,frame.size.width,frame.size.height);
        // Keep UIKit's original path factories and corner-radius behavior.
        if (first && last) state.path=[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius];
        else if (corners) state.path=[UIBezierPath bezierPathWithRoundedRect:rect byRoundingCorners:corners cornerRadii:CGSizeMake(radius,radius)];
        else state.path=[UIBezierPath bezierPathWithRect:rect];
        state.size=frame.size; state.radius=pathRadius; state.corners=corners;
    }
    CALayer *layer=background.layer;
    CGFloat layerRadius=first && last ? radius : 0;
    CGPathRef path=state.path.CGPath;
    BOOL resetPath=shapeChanged || !state.mask.path ||
        (state.mask.path!=path && !CGPathEqualToPath(state.mask.path,path));
    if (resetPath || !CGRectEqualToRect(state.mask.frame,CGRectMake(0,0,frame.size.width,frame.size.height)) || layer.mask!=state.mask || layer.cornerRadius!=layerRadius || !layer.masksToBounds) {
        // Reusing a mask must not introduce implicit morph animations when a cell changes groups.
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        state.mask.frame=CGRectMake(0,0,frame.size.width,frame.size.height);
        if (resetPath) state.mask.path=path;
        if (layer.mask!=state.mask) layer.mask=state.mask;
        if (layer.cornerRadius!=layerRadius) layer.cornerRadius=layerRadius;
        if (!layer.masksToBounds) layer.masksToBounds=YES;
        [CATransaction commit];
    }
    // Compare actual properties, not just the last request: native reuse may have reset them.
    if (![background.backgroundColor isEqual:color]) background.backgroundColor=color;
    if (!CGRectEqualToRect(background.frame,frame)) background.frame=frame;
}

BOOL CSListRefreshCardBackground(UIView *background, CGRect frame, CGFloat radius, UIColor *color) {
    CSListCornerRenderState *state=objc_getAssociatedObject(background,&CardRenderStateKey);
    if (!state.path) return NO;
    BOOL first=(state.corners & UIRectCornerTopLeft)!=0;
    BOOL last=(state.corners & UIRectCornerBottomLeft)!=0;
    CSListApplyCardBackground(background,frame,radius,first,last,color);
    return YES;
}

void CSListApplyGroupRegionBackground(UIView *background, CGRect bounds,
                                      CSListCornerSnapshot *configuration, NSNumber *cornerPercent, UIColor *color) {
    CGRect frame=bounds;
    if (configuration.enabled) {
        frame.origin.x+=configuration.leftMargin;
        frame.size.width-=configuration.leftMargin+configuration.rightMargin;
    }
    BOOL hidden=!color || !CSListBackgroundFrameIsValid(frame);
    if (background.hidden!=hidden) background.hidden=hidden;
    if (hidden) return;

    CGFloat maximumRadius=MIN(frame.size.width,frame.size.height)/2;
    CGFloat radius=cornerPercent ? cornerPercent.doubleValue/100 * maximumRadius :
        (configuration.enabled ? MIN(configuration.radius,maximumRadius) : 0);
    if (radius>0) {
        CSListApplyCardBackground(background,frame,radius,YES,YES,color);
        return;
    }

    CALayer *layer=background.layer;
    if (layer.mask || layer.cornerRadius || layer.masksToBounds) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        layer.mask=nil;
        layer.cornerRadius=0;
        layer.masksToBounds=NO;
        [CATransaction commit];
    }
    if (background.userInteractionEnabled) background.userInteractionEnabled=NO;
    if (![background.backgroundColor isEqual:color]) background.backgroundColor=color;
    if (!CGRectEqualToRect(background.frame,frame)) background.frame=frame;
}
