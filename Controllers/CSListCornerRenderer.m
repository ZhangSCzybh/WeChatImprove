#import "CSListCornerRenderer.h"
#import "CSListCornerConfiguration.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

static char GroupCornerStateKey;

@interface CSGroupCornerState : NSObject
@property (nonatomic, strong) CAShapeLayer *mask;
@property (nonatomic, strong) UIBezierPath *path;
@property (nonatomic) CGSize size;
@property (nonatomic) CGFloat radius;
@end
@implementation CSGroupCornerState @end

BOOL CSListCornerValidRect(CGRect frame) {
    return isfinite(frame.origin.x) && isfinite(frame.origin.y) &&
           isfinite(frame.size.width) && isfinite(frame.size.height) && frame.size.width>0 && frame.size.height>0;
}

UIColor *CSListCornerCanvasColor(void) {
    static UIColor *light;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ light=[UIColor colorWithRed:0.929 green:0.929 blue:0.929 alpha:1]; });
    return light;
}
UIColor *CSListCornerCanvasColorForStyle(UIUserInterfaceStyle style) {
    return style==UIUserInterfaceStyleDark ? UIColor.blackColor : CSListCornerCanvasColor();
}

static void CSListRoundGroupBackground(UIView *background, CGRect frame, CGFloat radius) {
    CSGroupCornerState *state = objc_getAssociatedObject(background, &GroupCornerStateKey);
    if (!state) {
        state = [CSGroupCornerState new];
        state.mask = [CAShapeLayer layer];
        objc_setAssociatedObject(background, &GroupCornerStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGRect bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
    BOOL shapeChanged = !state.path || !CGSizeEqualToSize(state.size, frame.size) || state.radius != radius;
    if (shapeChanged) {
        state.path = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:radius];
        state.size = frame.size;
        state.radius = radius;
    }
    CALayer *layer = background.layer;
    CGPathRef path = state.path.CGPath;
    BOOL pathChanged = shapeChanged || !state.mask.path || !CGPathEqualToPath(state.mask.path, path);
    if (pathChanged || !CGRectEqualToRect(state.mask.frame, bounds) || layer.mask != state.mask ||
        layer.cornerRadius != radius || !layer.masksToBounds) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        state.mask.frame = bounds;
        if (pathChanged) state.mask.path = path;
        if (layer.mask != state.mask) layer.mask = state.mask;
        if (layer.cornerRadius != radius) layer.cornerRadius = radius;
        if (!layer.masksToBounds) layer.masksToBounds = YES;
        [CATransaction commit];
    }
}

void CSListApplyGroupRegionBackground(UIView *background, CGRect bounds,
                                      CSListCornerSnapshot *configuration, NSNumber *cornerPercent,
                                      NSNumber *horizontalInset, UIColor *color) {
    CGRect frame=bounds;
    if (horizontalInset) {
        // Preserve a drawable region when a narrow preview cannot fit both margins.
        CGFloat inset = MIN(horizontalInset.doubleValue, MAX(0, (frame.size.width - 1) / 2));
        frame.origin.x += inset;
        frame.size.width -= 2 * inset;
    } else if (configuration.enabled) {
        frame.origin.x+=configuration.leftMargin;
        frame.size.width-=configuration.leftMargin+configuration.rightMargin;
    }
    BOOL hidden=!color || !CSListCornerValidRect(frame);
    if (background.hidden!=hidden) background.hidden=hidden;
    if (hidden) return;

    CGFloat maximumRadius=MIN(frame.size.width,frame.size.height)/2;
    CGFloat radius=cornerPercent ? cornerPercent.doubleValue/100 * maximumRadius :
        (configuration.enabled ? MIN(configuration.radius,maximumRadius) : 0);
    CALayer *layer = background.layer;
    if (radius > 0) {
        CSListRoundGroupBackground(background, frame, radius);
    } else if (layer.mask || layer.cornerRadius || layer.masksToBounds) {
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
