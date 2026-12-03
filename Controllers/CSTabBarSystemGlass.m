/*
 Native UITabBar bridge adapted from WCTabBarGlass by 5hux1n:
 https://github.com/5hux1n/WCTabBarGlass
 Source commit: 0332e4473a7a1da0129a93a9ba9b8b3af6a291ae
 The scoped floating-provider selection and item/icon bridge follow Tweak.x.

 MIT License

 Copyright (c) 2026 5hux1n

 Permission is hereby granted, free of charge, to any person obtaining a copy
 of this software and associated documentation files (the "Software"), to deal
 in the Software without restriction, including without limitation the rights
 to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 copies of the Software, and to permit persons to whom the Software is
 furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE.
 */

#import "CSTabBarSystemGlass.h"
#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>

// On Mach-O, `used` keeps this notice through dead stripping so binary-only
// distributions preserve the upstream permission and copyright notice.
__attribute__((used)) static const char CSWCTabBarGlassLicenseNotice[] =
    "Native UITabBar bridge adapted from WCTabBarGlass by 5hux1n.\n"
    "https://github.com/5hux1n/WCTabBarGlass\n"
    "Source commit: 0332e4473a7a1da0129a93a9ba9b8b3af6a291ae\n\n"
    "MIT License\n\n"
    "Copyright (c) 2026 5hux1n\n\n"
    "Permission is hereby granted, free of charge, to any person obtaining a copy\n"
    "of this software and associated documentation files (the \"Software\"), to deal\n"
    "in the Software without restriction, including without limitation the rights\n"
    "to use, copy, modify, merge, publish, distribute, sublicense, and/or sell\n"
    "copies of the Software, and to permit persons to whom the Software is\n"
    "furnished to do so, subject to the following conditions:\n\n"
    "The above copyright notice and this permission notice shall be included in all\n"
    "copies or substantial portions of the Software.\n\n"
    "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\n"
    "IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\n"
    "FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE\n"
    "AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\n"
    "LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\n"
    "OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE\n"
    "SOFTWARE.\n";

static Class CSFloatingTabBarProvider(void) {
    if (@available(iOS 26.0, *)) {
        Class glass=NSClassFromString(@"UIGlassEffect");
        Class factory=NSClassFromString(@"_UITabBarVisualProviderFactory");
        SEL selector=NSSelectorFromString(@"visualProviderClassForIdiom:");
        if (![glass respondsToSelector:NSSelectorFromString(@"effectWithStyle:")] ||
            ![factory respondsToSelector:selector]) return Nil;
        @try {
            id provider=((id (*)(id,SEL,NSInteger))objc_msgSend)(factory,selector,0);
            return provider && class_isMetaClass(object_getClass(provider)) ? provider : Nil;
        } @catch (__unused NSException *exception) {
            return Nil;
        }
    }
    return Nil;
}

@interface CSTabBarSystemGlass (CSNativeContentLayout)
- (void)captureNativeItemLayout;
- (void)nativeItemLayoutDidChange;
@end

@interface CSTabBarNativeGlassTabBar : UITabBar
@property(nonatomic, weak) CSTabBarSystemGlass *layoutOwner;
@end
@implementation CSTabBarNativeGlassTabBar
// This bar lives inside the already-positioned floating canvas. A navigation
// transition's large inherited bottom inset must not displace its native lens.
// Override only these owned views; never mutate the host/window safe area.
- (UIEdgeInsets)safeAreaInsets { return UIEdgeInsetsZero; }
- (void)layoutSubviews {
    [super layoutSubviews];
    [self.layoutOwner nativeItemLayoutDidChange];
}
@end

static UIImage *CSNormalizeNativeTabIcon(UIImage *image, CGFloat maximum,
                                       NSMapTable<UIImage *,UIImage *> *cache) {
    if (!image) return nil;
    CGSize size=image.size;
    if (!isfinite(size.width) || !isfinite(size.height) || size.width<=0 || size.height<=0) return nil;
    CGFloat side=MAX(size.width,size.height);
    if (side<=maximum+.5) return image;
    UIImage *cached=[cache objectForKey:image];
    if (cached) return cached;
    CGFloat factor=maximum/side;
    CGSize target=CGSizeMake(MAX(.5,round(size.width*factor*2)/2),MAX(.5,round(size.height*factor*2)/2));
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat preferredFormat];
    format.scale=image.scale>0 ? image.scale : UIScreen.mainScreen.scale;
    format.opaque=NO;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:target format:format];
    UIImage *resized=[renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake(0,0,target.width,target.height)];
    }];
    if (resized.renderingMode!=image.renderingMode) resized=[resized imageWithRenderingMode:image.renderingMode];
    [cache setObject:resized forKey:image];
    return resized;
}

// Only the stable native item controls define the row. A liquid lens may have
// its own controls and changing frames while a finger moves; it is not a layout
// anchor. Nested icon/badge controls likewise belong to their outer tab control.
static void CSCollectNativeItemControls(UIView *parent, NSMutableArray<UIControl *> *controls) {
    for (UIView *child in parent.subviews) {
        if (child.hidden || child.alpha<=.01 ||
            [NSStringFromClass(child.class) containsString:@"LiquidLens"]) continue;
        if ([child isKindOfClass:UIControl.class]) [controls addObject:(UIControl *)child];
        else CSCollectNativeItemControls(child,controls);
    }
}
static BOOL CSNativeItemFrameIsValid(CGRect frame, CGRect bounds) {
    return isfinite(frame.origin.x) && isfinite(frame.origin.y) &&
        isfinite(frame.size.width) && isfinite(frame.size.height) &&
        frame.size.width>0 && frame.size.height>0 &&
        !CGRectIsEmpty(CGRectIntersection(frame,bounds));
}

static void CSCollectExcludedGlassLayers(UIView *view, NSMutableSet<CALayer *> *excluded) {
    if (view.hidden || view.alpha<=.01 || [NSStringFromClass(view.class) containsString:@"LiquidLens"]) {
        [excluded addObject:view.layer];
        return;
    }
    for (UIView *child in view.subviews) CSCollectExcludedGlassLayers(child,excluded);
}

// A backdrop filter can sample beyond the visible plate. Its carrier bounds are
// not the plate's size: intersect masks and clipping/rounded ancestors before
// accepting it as a visible layout anchor. Read model geometry only.
static CGRect CSGlassMaskBounds(CALayer *mask) {
    if (!CATransform3DIsAffine(mask.transform)) return CGRectNull;
    CGRect content=mask.bounds;
    if ([mask isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)mask).path)
        content=CGPathGetPathBoundingBox(((CAShapeLayer *)mask).path);
    CGRect bounds=mask.bounds;
    content=CGRectOffset(content,-bounds.origin.x-mask.anchorPoint.x*bounds.size.width,
        -bounds.origin.y-mask.anchorPoint.y*bounds.size.height);
    content=CGRectApplyAffineTransform(content,mask.affineTransform);
    return CGRectOffset(content,mask.position.x,mask.position.y);
}
static CGRect CSVisibleGlassBounds(CALayer *layer, CALayer *root, BOOL requireShape) {
    CGRect visible=[layer convertRect:layer.bounds toLayer:root];
    BOOL shaped=NO;
    for (CALayer *part=layer;part;part=part.superlayer) {
        if (part.hidden || part.opacity<=.01) return CGRectNull;
        if ([part isKindOfClass:CAShapeLayer.class] && ((CAShapeLayer *)part).path) {
            CGRect path=CGPathGetPathBoundingBox(((CAShapeLayer *)part).path);
            visible=CGRectIntersection(visible,[part convertRect:path toLayer:root]);
            shaped=YES;
        }
        if (part.masksToBounds || part.cornerRadius>0) {
            visible=CGRectIntersection(visible,[part convertRect:part.bounds toLayer:root]);
            shaped=YES;
        }
        if (part.mask) {
            CGRect mask=CSGlassMaskBounds(part.mask);
            if (CGRectIsNull(mask)) return CGRectNull;
            visible=CGRectIntersection(visible,[part convertRect:mask toLayer:root]);
            shaped=YES;
        }
        if (part==root) break;
    }
    // An unbounded sampling layer is not evidence of a visible glass shape.
    return shaped || !requireShape ? visible : CGRectNull;
}
static BOOL CSPlateSpansCanvas(CGRect rect, CGRect canvas) {
    return CSNativeItemFrameIsValid(rect,canvas) &&
        CGRectGetWidth(rect)>=CGRectGetWidth(canvas)*.5 &&
        CGRectGetMinX(rect)<=CGRectGetMidX(canvas) && CGRectGetMaxX(rect)>=CGRectGetMidX(canvas);
}
// The native background can own the visible geometry even when its internal
// effect layer only exposes the backdrop sampling rectangle.
static void CSMeasureNativeGlassViews(UIView *view, CALayer *root, Class backgroundClass, CGRect *best) {
    NSString *name=NSStringFromClass(view.class);
    if (view.hidden || view.alpha<=.01 || [name containsString:@"LiquidLens"]) return;
    // The floating provider's item platter is the shared backdrop for all tabs.
    if ((backgroundClass && [view isKindOfClass:backgroundClass]) ||
        [name isEqualToString:@"_UITabBarItemPlatterView"] || [name hasSuffix:@"._UITabBarItemPlatterView"]) {
        CGRect rect=CSVisibleGlassBounds(view.layer,root,NO);
        if (!CGRectIsNull(rect) && CSPlateSpansCanvas(rect,root.bounds) &&
            (CGRectIsNull(*best) || rect.size.width*rect.size.height<best->size.width*best->size.height)) *best=rect;
    }
    for (UIView *child in view.subviews) CSMeasureNativeGlassViews(child,root,backgroundClass,best);
}
static void CSMeasureNativePlatter(CALayer *layer, CALayer *root, NSSet<CALayer *> *excluded,
                                   NSArray<NSValue *> *items, CGRect *best) {
    if ([excluded containsObject:layer] || layer.hidden || layer.opacity<=.01) return;
    BOOL glass=NO;
    for (id filter in layer.filters) {
        @try { if ([[filter valueForKey:@"name"] isEqual:@"glassBackground"]) { glass=YES;break; } }
        @catch (__unused NSException *exception) { /* Unknown filters stay untouched. */ }
    }
    if (glass) {
        CGRect rect=CSVisibleGlassBounds(layer,root,YES);
        BOOL covers=!CGRectIsNull(rect) && CSNativeItemFrameIsValid(rect,root.bounds);
        if (covers && !items.count) covers=CSPlateSpansCanvas(rect,root.bounds);
        for (NSValue *item in items) {
            CGRect frame=item.CGRectValue;
            if (!CGRectContainsPoint(rect,CGPointMake(CGRectGetMidX(frame),CGRectGetMidY(frame)))) { covers=NO;break; }
        }
        if (covers && (CGRectIsNull(*best) || rect.size.width*rect.size.height<best->size.width*best->size.height)) *best=rect;
    }
    for (CALayer *child in layer.sublayers) CSMeasureNativePlatter(child,root,excluded,items,best);
}

static BOOL CSGlassObjectsEqual(id first, id second) {
    return first==second || [first isEqual:second];
}
static void CSApplyNativeGlassGeometry(UITabBar *bar, CGRect bounds, CGAffineTransform transform, CGPoint center) {
    [UIView performWithoutAnimation:^{
        [CATransaction begin];[CATransaction setDisableActions:YES];
        if (!CGRectEqualToRect(bar.bounds,bounds)) bar.bounds=bounds;
        if (!CGAffineTransformEqualToTransform(bar.transform,transform)) bar.transform=transform;
        if (!CGPointEqualToPoint(bar.center,center)) bar.center=center;
        [CATransaction commit];
    }];
}

@interface CSTabBarSystemGlass () <UITabBarDelegate>
@property(nonatomic, readwrite, strong) UITabBar *tabBar;
@property(nonatomic, strong) NSMapTable<UIImage *,UIImage *> *scaledIcons, *scaledLargeIcons;
@property(nonatomic) BOOL updatingItems, invalidatingInteraction, publishingContentLayout, fittingNativeLayout;
@property(nonatomic) CGRect fittedTargetBounds;
@property(nonatomic) CGRect fittedNativeContentRect;
@property(nonatomic, copy) NSArray<NSValue *> *fittedNativeFrames;
@property(nonatomic, copy) NSArray<UITabBarItem *> *fittedItems;
@property(nonatomic) CGRect fittedCanvasBounds;
@property(nonatomic) CGPoint fittedCanvasCenter;
@property(nonatomic) CGAffineTransform fittedCanvasTransform;
@property(nonatomic) BOOL hasFittedNativeLayout, fittedVisiblePlatter, hideTitles, fittedHideTitles;
@property(nonatomic) UIUserInterfaceLayoutDirection fittedDirection;
@property(nonatomic) UIUserInterfaceStyle fittedStyle;
@property(nonatomic, readwrite) CGRect itemContentRect;
@property(nonatomic, readwrite, copy) NSArray<NSValue *> *itemFrames;
@end

@implementation CSTabBarSystemGlass
+ (BOOL)isAvailable { return CSFloatingTabBarProvider()!=Nil; }
+ (Class)visualProviderClassForTabBar:(UITabBar *)tabBar {
    return [tabBar isKindOfClass:CSTabBarNativeGlassTabBar.class] ? CSFloatingTabBarProvider() : Nil;
}
- (instancetype)init { return [self initWithFrame:CGRectZero]; }
- (instancetype)initWithFrame:(CGRect)frame {
    if (![CSTabBarSystemGlass isAvailable]) return nil;
    if ((self=[super initWithFrame:frame])) {
        self.backgroundColor=UIColor.clearColor;
        self.clipsToBounds=NO;
        _scaledIcons=[NSMapTable weakToStrongObjectsMapTable];
        _scaledLargeIcons=[NSMapTable weakToStrongObjectsMapTable];
        _tabBar=[[CSTabBarNativeGlassTabBar alloc] initWithFrame:self.bounds];
        _tabBar.backgroundColor=UIColor.clearColor;
        _tabBar.translucent=YES;
        _tabBar.clipsToBounds=NO;
        _tabBar.itemPositioning=UITabBarItemPositioningFill;
        _tabBar.insetsLayoutMarginsFromSafeArea=NO;
        _tabBar.layoutMargins=UIEdgeInsetsZero;
        _tabBar.delegate=self;
        ((CSTabBarNativeGlassTabBar *)_tabBar).layoutOwner=self;
        _fittedTargetBounds=CGRectNull;
        _itemContentRect=self.bounds;
        _itemFrames=@[];
        [self addSubview:_tabBar];
    }
    return self;
}
- (UIEdgeInsets)safeAreaInsets { return UIEdgeInsetsZero; }
- (NSUInteger)selectedIndex {
    NSArray<UITabBarItem *> *items=self.tabBar.items;
    UITabBarItem *selected=self.tabBar.selectedItem;
    return items.count && selected ? [items indexOfObjectIdenticalTo:selected] : NSNotFound;
}
- (CGRect)itemContentRect { return [self canReuseFittedNativeLayout] ? _itemContentRect : self.bounds; }
- (void)layoutSubviews {
    [super layoutSubviews];
    [self captureNativeItemLayout];
}
- (void)nativeItemLayoutDidChange {
    if (self.fittingNativeLayout || self.updatingItems || self.publishingContentLayout) return;
    // UIKit can lay out this child after the wrapper has already finished.
    // Repair a known fit before this layout transaction is displayed. Do not
    // recursively lay out the native child from its own post-layout callback.
    if (![self canReuseFittedNativeLayout]) { [self setNeedsLayout];return; }
    self.fittingNativeLayout=YES;
    BOOL boundsChanged=NO, needsFit=NO;
    @try {
        boundsChanged=!CGRectEqualToRect(self.tabBar.bounds,self.fittedCanvasBounds);
        [self restoreFittedNativeGeometry];
        if (!boundsChanged) {
            NSArray *frames=[self nativeItemFrames];
            BOOL measuredPlatter=NO;
            CGRect row=[self nativeContentRectForFrames:frames measuredPlatter:&measuredPlatter];
            needsFit=[self measurementChanged:row frames:frames measuredPlatter:measuredPlatter];
        }
    } @finally { self.fittingNativeLayout=NO; }
    if (boundsChanged) [self.tabBar setNeedsLayout];
    if (boundsChanged || needsFit) [self setNeedsLayout];
}
- (NSArray<NSValue *> *)nativeItemFrames {
    NSMutableArray<UIControl *> *controls=[NSMutableArray array];
    CSCollectNativeItemControls(self.tabBar,controls);
    NSUInteger count=self.tabBar.items.count;
    if (!count || controls.count!=count) return @[];
    NSMutableArray<NSValue *> *frames=[NSMutableArray arrayWithCapacity:count];
    for (UIControl *control in controls) {
        CGRect frame=[control convertRect:control.bounds toView:self.tabBar];
        if (!CSNativeItemFrameIsValid(frame,self.tabBar.bounds)) return @[];
        [frames addObject:[NSValue valueWithCGRect:frame]];
    }
    BOOL rtl=self.tabBar.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    [frames sortUsingComparator:^NSComparisonResult(NSValue *first, NSValue *second) {
        CGFloat left=CGRectGetMidX(first.CGRectValue), right=CGRectGetMidX(second.CGRectValue);
        NSComparisonResult order=left<right ? NSOrderedAscending : (left>right ? NSOrderedDescending : NSOrderedSame);
        return rtl ? -order : order;
    }];
    return frames;
}
- (CGRect)unionOfFrames:(NSArray<NSValue *> *)frames {
    CGRect rect=CGRectNull;
    for (NSValue *value in frames) rect=CGRectIsNull(rect) ? value.CGRectValue : CGRectUnion(rect,value.CGRectValue);
    return rect;
}
- (CGRect)nativeContentRectForFrames:(NSArray<NSValue *> *)frames measuredPlatter:(BOOL *)measuredPlatter {
    *measuredPlatter=NO;
    if (!self.tabBar.items.count) return CGRectNull;
    CALayer *root=self.tabBar.layer;
    Class backgroundClass=NSClassFromString(@"_UITabBarGlassBackground");
    CGRect platter=CGRectNull;
    CSMeasureNativeGlassViews(self.tabBar,root,backgroundClass,&platter);
    if (CGRectIsNull(platter)) {
        NSMutableSet<CALayer *> *excluded=[NSMutableSet set];
        CSCollectExcludedGlassLayers(self.tabBar,excluded);
        CSMeasureNativePlatter(root,root,excluded,frames,&platter);
    }
    *measuredPlatter=!CGRectIsNull(platter);
    return *measuredPlatter ? platter : [self unionOfFrames:frames];
}
- (BOOL)measurementChanged:(CGRect)row frames:(NSArray<NSValue *> *)frames measuredPlatter:(BOOL)measuredPlatter {
    if (CGRectIsNull(row) || (self.fittedVisiblePlatter && !measuredPlatter)) return NO;
    if (measuredPlatter!=self.fittedVisiblePlatter || !CGRectEqualToRect(self.fittedNativeContentRect,row)) return YES;
    // Missing controls alone should not invalidate an unchanged platter.
    return frames.count && ![self.fittedNativeFrames isEqualToArray:frames];
}
- (void)layoutNativeCanvas:(CGSize)size {
    CGRect bounds=CGRectMake(0,0,MAX(1,size.width),MAX(1,size.height));
    CGPoint center=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
    CSApplyNativeGlassGeometry(self.tabBar,bounds,CGAffineTransformIdentity,center);
    [self.tabBar setNeedsLayout];
    [self.tabBar layoutIfNeeded];
    CSApplyNativeGlassGeometry(self.tabBar,bounds,CGAffineTransformIdentity,center);
}
- (BOOL)canReuseFittedNativeLayout {
    return self.hasFittedNativeLayout && CGRectEqualToRect(self.fittedTargetBounds,self.bounds) &&
        self.tabBar.items.count && [self.fittedItems isEqualToArray:self.tabBar.items] &&
        self.fittedHideTitles==self.hideTitles &&
        self.fittedDirection==self.tabBar.effectiveUserInterfaceLayoutDirection &&
        self.fittedStyle==self.tabBar.traitCollection.userInterfaceStyle;
}
- (void)restoreFittedNativeGeometry {
    CSApplyNativeGlassGeometry(self.tabBar,self.fittedCanvasBounds,self.fittedCanvasTransform,self.fittedCanvasCenter);
}
- (void)recordFittedNativeGeometry {
    self.fittedCanvasBounds=self.tabBar.bounds;
    self.fittedCanvasCenter=self.tabBar.center;
    self.fittedCanvasTransform=self.tabBar.transform;
    self.fittedItems=self.tabBar.items;
    self.fittedHideTitles=self.hideTitles;
    self.fittedDirection=self.tabBar.effectiveUserInterfaceLayoutDirection;
    self.fittedStyle=self.tabBar.traitCollection.userInterfaceStyle;
    self.hasFittedNativeLayout=YES;
}
- (void)captureNativeItemLayout {
    if (self.updatingItems || self.publishingContentLayout || self.fittingNativeLayout) return;
    self.fittingNativeLayout=YES;
    NSMutableArray<NSValue *> *frames=[NSMutableArray array];
    CGRect content=self.bounds;
    @try {
        BOOL reusable=[self canReuseFittedNativeLayout];
        BOOL measuredPlatter=NO;
        if (reusable) [self restoreFittedNativeGeometry];
        [self.tabBar layoutIfNeeded];
        if (reusable) {
            [self restoreFittedNativeGeometry];
            NSArray<NSValue *> *settledFrames=[self nativeItemFrames];
            CGRect settled=[self nativeContentRectForFrames:settledFrames measuredPlatter:&measuredPlatter];
            if (![self measurementChanged:settled frames:settledFrames measuredPlatter:measuredPlatter]) return;
        }

        CGSize desired=self.bounds.size;
        [self layoutNativeCanvas:desired];
        NSArray<NSValue *> *rawFrames=[self nativeItemFrames];
        CGRect row=[self nativeContentRectForFrames:rawFrames measuredPlatter:&measuredPlatter];
        BOOL fitted=NO;
        if (desired.width>0 && desired.height>0 && !CGRectIsNull(row)) {
            // Give an inset platter the missing canvas height before applying
            // any scale. Some providers still use a fixed row height.
            if (measuredPlatter && row.size.height<desired.height-.01) {
                CGSize canvas=self.tabBar.bounds.size;
                [self layoutNativeCanvas:CGSizeMake(canvas.width,canvas.height+desired.height-row.size.height)];
                rawFrames=[self nativeItemFrames];
                row=[self nativeContentRectForFrames:rawFrames measuredPlatter:&measuredPlatter];
            }
            CGFloat scale=CGRectIsNull(row) ? 0 : desired.height/row.size.height;
            for (NSUInteger pass=0;pass<3 && isfinite(scale) && scale>0;pass++) {
                CGFloat dx=desired.width/scale-row.size.width;
                if (!isfinite(dx) || fabs(dx)<.01) break;
                CGSize canvas=self.tabBar.bounds.size;
                CGSize previousRowSize=row.size;
                [self layoutNativeCanvas:CGSizeMake(MAX(1,canvas.width+dx),canvas.height)];
                rawFrames=[self nativeItemFrames];
                row=[self nativeContentRectForFrames:rawFrames measuredPlatter:&measuredPlatter];
                if (CGRectIsNull(row)) break;
                scale=desired.height/row.size.height;
                if (CGSizeEqualToSize(previousRowSize,row.size)) break;
            }
            // A provider can cap the width. Correct the residual width on the
            // entire bar so the selection lens and hit testing still move together.
            CGFloat scaleX=CGRectIsNull(row) ? 0 : desired.width/row.size.width;
            if (isfinite(scaleX) && scaleX>0 && isfinite(scale) && scale>0) {
                CGRect canvas=self.tabBar.bounds;
                CGPoint center=CGPointMake(CGRectGetMidX(self.bounds)-(CGRectGetMidX(row)-CGRectGetMidX(canvas))*scaleX,
                    CGRectGetMidY(self.bounds)-(CGRectGetMidY(row)-CGRectGetMidY(canvas))*scale);
                CSApplyNativeGlassGeometry(self.tabBar,canvas,CGAffineTransformMakeScale(scaleX,scale),center);
                fitted=YES;
            }
        }
        if (reusable && (!fitted || (self.fittedVisiblePlatter && !measuredPlatter))) {
            [self restoreFittedNativeGeometry];
            return;
        }
        self.fittedTargetBounds=self.bounds;
        self.fittedNativeFrames=rawFrames;
        self.fittedNativeContentRect=row;
        self.fittedVisiblePlatter=measuredPlatter;
        self.hasFittedNativeLayout=NO;
        if (fitted) {
            [self recordFittedNativeGeometry];
            content=[self.tabBar convertRect:row toView:self];
            for (NSValue *value in rawFrames) {
                CGRect rect=[self.tabBar convertRect:value.CGRectValue toView:self];
                if (!CSNativeItemFrameIsValid(rect,self.bounds)) { [frames removeAllObjects];break; }
                [frames addObject:[NSValue valueWithCGRect:rect]];
            }
        }
    } @finally { self.fittingNativeLayout=NO; }
    if (CGRectEqualToRect(_itemContentRect,content) && [self.itemFrames isEqualToArray:frames]) return;
    _itemContentRect=content;
    self.itemFrames=frames;
    self.publishingContentLayout=YES;
    @try { if (self.contentLayoutHandler) self.contentLayoutHandler(); }
    @finally { self.publishingContentLayout=NO; }
}
- (void)updateWithItems:(NSArray<UITabBarItem *> *)items selectedIndex:(NSUInteger)selectedIndex
            hideTitles:(BOOL)hideTitles tintColor:(UIColor *)tintColor {
    if (self.updatingItems) return;
    self.hideTitles=hideTitles;
    BOOL valid=items.count>0 && items.count<=5 && selectedIndex<items.count;
    if (valid) for (id item in items) if (![item isKindOfClass:UITabBarItem.class]) { valid=NO; break; }
    if (!valid) {
        [self invalidateInteraction];
        self.updatingItems=YES;
        [self.tabBar setItems:@[] animated:NO];
        self.updatingItems=NO;
        self.tabBar.userInteractionEnabled=NO;
        [self captureNativeItemLayout];
        return;
    }
    self.updatingItems=YES;
    @try {
        self.tabBar.userInteractionEnabled=YES;
        if (!CSGlassObjectsEqual(self.tabBar.tintColor,tintColor)) self.tabBar.tintColor=tintColor;
        BOOL rebuild=self.tabBar.items.count!=items.count;
        NSMutableArray *copies=rebuild ? [NSMutableArray arrayWithCapacity:items.count] : nil;
        NSMapTable *cache=hideTitles ? self.scaledLargeIcons : self.scaledIcons;
        CGFloat maximum=hideTitles ? 34 : 26;
        for (NSUInteger index=0;index<items.count;index++) {
            UITabBarItem *source=items[index], *target=rebuild ? [UITabBarItem new] : self.tabBar.items[index];
            NSString *title=hideTitles ? nil : source.title;
            NSString *spoken=source.accessibilityLabel ?: source.title;
            UIImage *image=CSNormalizeNativeTabIcon(source.image,maximum,cache);
            UIImage *selected=CSNormalizeNativeTabIcon(source.selectedImage,maximum,cache);
            if (!CSGlassObjectsEqual(target.title,title)) target.title=title;
            if (!CSGlassObjectsEqual(target.accessibilityLabel,spoken)) target.accessibilityLabel=spoken;
            if (!CSGlassObjectsEqual(target.accessibilityHint,source.accessibilityHint)) target.accessibilityHint=source.accessibilityHint;
            if (!CSGlassObjectsEqual(target.accessibilityValue,source.accessibilityValue)) target.accessibilityValue=source.accessibilityValue;
            if (!CSGlassObjectsEqual(target.accessibilityIdentifier,source.accessibilityIdentifier)) target.accessibilityIdentifier=source.accessibilityIdentifier;
            if (target.isAccessibilityElement!=source.isAccessibilityElement) target.isAccessibilityElement=source.isAccessibilityElement;
            if (target.image!=image) target.image=image;
            if (target.selectedImage!=selected) target.selectedImage=selected;
            if (!CSGlassObjectsEqual(target.badgeValue,source.badgeValue)) target.badgeValue=source.badgeValue;
            if (!CSGlassObjectsEqual(target.badgeColor,source.badgeColor)) target.badgeColor=source.badgeColor;
            if (target.enabled!=source.enabled) target.enabled=source.enabled;
            if (target.tag!=source.tag) target.tag=source.tag;
            for (NSNumber *state in @[@(UIControlStateNormal),@(UIControlStateSelected)]) {
                UIControlState value=state.unsignedIntegerValue;
                NSDictionary *text=[source titleTextAttributesForState:value];
                if (!CSGlassObjectsEqual([target titleTextAttributesForState:value],text)) [target setTitleTextAttributes:text forState:value];
                NSDictionary *badge=[source badgeTextAttributesForState:value];
                if (!CSGlassObjectsEqual([target badgeTextAttributesForState:value],badge)) [target setBadgeTextAttributes:badge forState:value];
            }
            [copies addObject:target];
        }
        if (rebuild) [self.tabBar setItems:copies animated:NO];
        UITabBarItem *selected=self.tabBar.items[selectedIndex];
        // Reassigning every layout would interrupt UIKit's own liquid tracking.
        if (self.tabBar.selectedItem!=selected) self.tabBar.selectedItem=selected;
    } @finally { self.updatingItems=NO; }
    [self setNeedsLayout];
    [self layoutIfNeeded];
}
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
    if (self.updatingItems || self.invalidatingInteraction || tabBar!=self.tabBar || !self.userInteractionEnabled) return;
    NSUInteger index=[tabBar.items indexOfObjectIdenticalTo:item];
    if (index==NSNotFound || !item.enabled) return;
    if (self.selectionHandler) self.selectionHandler(index);
}
- (void)cancelTrackingInView:(UIView *)view {
    if ([view isKindOfClass:UIControl.class]) [(UIControl *)view cancelTrackingWithEvent:nil];
    for (UIGestureRecognizer *gesture in [view.gestureRecognizers copy]) {
        if (gesture.enabled) { gesture.enabled=NO; gesture.enabled=YES; }
    }
    for (UIView *child in [view.subviews copy]) [self cancelTrackingInView:child];
}
- (void)invalidateInteraction {
    if (self.invalidatingInteraction) return;
    self.invalidatingInteraction=YES;
    @try {
        BOOL enabled=self.tabBar.userInteractionEnabled;
        self.tabBar.userInteractionEnabled=NO;
        [self cancelTrackingInView:self.tabBar];
        self.tabBar.userInteractionEnabled=enabled;
    } @finally { self.invalidatingInteraction=NO; }
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [self invalidateInteraction];
}
- (UIView *)snapshotAfterScreenUpdates:(BOOL)afterUpdates {
    UIView *snapshot=[super snapshotViewAfterScreenUpdates:afterUpdates];
    snapshot.userInteractionEnabled=NO;
    return snapshot;
}
@end
