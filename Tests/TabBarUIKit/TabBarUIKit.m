#import <UIKit/UIKit.h>
@implementation NSValue (CSTestUIKitGeometry)
+ (NSValue *)valueWithCGRect:(CGRect)rect { return [self valueWithBytes:&rect objCType:@encode(CGRect)]; }
- (CGRect)CGRectValue { CGRect rect;[self getValue:&rect size:sizeof(rect)];return rect; }
@end
NSString *const UIAccessibilityReduceMotionStatusDidChangeNotification=@"reduceMotion";
NSString *const UIAccessibilityReduceTransparencyStatusDidChangeNotification=@"reduceTransparency";
NSString *const UIApplicationDidBecomeActiveNotification=@"applicationActive";
NSString *const UISceneDidActivateNotification=@"sceneActive";
NSString *const UIApplicationWillResignActiveNotification=@"applicationInactive";
NSString *const UISceneWillDeactivateNotification=@"sceneInactive";
@implementation UIApplication
+ (instancetype)sharedApplication { static UIApplication *app; if (!app) app=[self new]; return app; }
@end
@implementation UIWindowScene @end
BOOL CSTestReduceMotionEnabled=NO;
BOOL CSTestReduceTransparencyEnabled=NO;
BOOL CSTestGlassAvailable=YES;
BOOL CSTestGlassButtonConfigurationAvailable=NO;
BOOL CSTestSystemGlassAvailable=NO;
NSUInteger CSTestSystemGlassProviderRequests=0;
@interface CSTestNativeTabBarVisualProvider : NSObject @end
@implementation CSTestNativeTabBarVisualProvider @end
@interface _UITabBarVisualProviderFactory : NSObject
+ (Class)visualProviderClassForIdiom:(NSInteger)idiom;
@end
@implementation _UITabBarVisualProviderFactory
+ (BOOL)respondsToSelector:(SEL)selector {
    return selector==@selector(visualProviderClassForIdiom:) && !CSTestSystemGlassAvailable ? NO : [super respondsToSelector:selector];
}
+ (Class)visualProviderClassForIdiom:(NSInteger)idiom {
    CSTestSystemGlassProviderRequests++;
    return CSTestSystemGlassAvailable && idiom==0 ? CSTestNativeTabBarVisualProvider.class : Nil;
}
@end
NSUInteger CSTestGlassCreationMode=0,CSTestGlassCreationCount=0,CSTestBlurCreationCount=0;
NSUInteger CSTestHapticCount=0;
BOOL UIAccessibilityIsReduceMotionEnabled(void) { return CSTestReduceMotionEnabled; }
BOOL UIAccessibilityIsReduceTransparencyEnabled(void) { return CSTestReduceTransparencyEnabled; }
@implementation UITraitCollection @end
@implementation CSTestViewAnimation @end
NSMutableArray<CSTestViewAnimation *> *CSTestViewAnimations;
NSMutableArray<NSNumber *> *CSTestIndicatorFrameWrites;
static NSUInteger CSTestAnimationKind;
@implementation UIColor { CGColorRef _color; }
+ (instancetype)clearColor { static UIColor *c; if (!c) c=[self colorWithRed:0 green:0 blue:0 alpha:0]; return c; }
+ (instancetype)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a {
    UIColor *c=[self new]; c.red=r;c.green=g;c.blue=b;c.alpha=a;
    c->_color=CGColorCreateGenericRGB(r,g,b,a); return c;
}
+ (instancetype)colorWithWhite:(CGFloat)white alpha:(CGFloat)alpha { return [self colorWithRed:white green:white blue:white alpha:alpha]; }
- (UIColor *)colorWithAlphaComponent:(CGFloat)alpha { return [UIColor colorWithRed:self.red green:self.green blue:self.blue alpha:alpha]; }
- (CGColorRef)CGColor { return _color; }
- (UIColor *)resolvedColorWithTraitCollection:(UITraitCollection *)trait { return self; }
- (void)dealloc { if (_color) CGColorRelease(_color); }
@end
@implementation UIView
+ (void)performWithoutAnimation:(void (^)(void))actions { NSUInteger previous=CSTestAnimationKind;CSTestAnimationKind=0;actions();CSTestAnimationKind=previous; }
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay options:(UIViewAnimationOptions)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion {
    if (!CSTestViewAnimations) CSTestViewAnimations=[NSMutableArray array];
    CSTestViewAnimation *record=[CSTestViewAnimation new];record.duration=duration;record.delay=delay;record.options=options;
    [CSTestViewAnimations addObject:record];NSUInteger previous=CSTestAnimationKind;CSTestAnimationKind=1;if (animations) animations();CSTestAnimationKind=previous;if(completion)completion(YES);
}
+ (void)animateWithDuration:(NSTimeInterval)duration delay:(NSTimeInterval)delay usingSpringWithDamping:(CGFloat)damping initialSpringVelocity:(CGFloat)velocity options:(UIViewAnimationOptions)options animations:(void (^)(void))animations completion:(void (^)(BOOL))completion {
    if (!CSTestViewAnimations) CSTestViewAnimations=[NSMutableArray array];
    CSTestViewAnimation *record=[CSTestViewAnimation new];record.duration=duration;record.delay=delay;record.options=options;record.spring=YES;record.damping=damping;record.velocity=velocity;
    [CSTestViewAnimations addObject:record];NSUInteger previous=CSTestAnimationKind;CSTestAnimationKind=2;if (animations) animations();CSTestAnimationKind=previous;if(completion)completion(YES);
}
- (void)cs_initializeTestView { _alpha=1;_userInteractionEnabled=YES;_transform=CGAffineTransformIdentity;_layer=[CALayer layer];_subviews=[NSMutableArray array];_traitCollection=[UITraitCollection new]; }
- (instancetype)init { if ((self=[super init])) [self cs_initializeTestView];return self; }
- (instancetype)initWithFrame:(CGRect)frame { if ((self=[super init])) {[self cs_initializeTestView];self.frame=frame;}return self; }
- (void)setFrame:(CGRect)frame { _frame=frame; _bounds.size=frame.size;if(isfinite(frame.origin.x)&&isfinite(frame.origin.y)&&isfinite(frame.size.width)&&isfinite(frame.size.height)){self.layer.bounds=_bounds;self.layer.position=self.center;}if([self.layer.name isEqualToString:@"cs.tabbar.indicator"]){if(!CSTestIndicatorFrameWrites)CSTestIndicatorFrameWrites=[NSMutableArray array];[CSTestIndicatorFrameWrites addObject:@(CSTestAnimationKind)];} }
- (void)setBounds:(CGRect)bounds { _bounds=bounds;self.layer.bounds=bounds; }
- (void)setTransform:(CGAffineTransform)transform { _transform=transform;[self.layer setAffineTransform:transform]; }
- (CGPoint)center { return CGPointMake(CGRectGetMidX(self.frame),CGRectGetMidY(self.frame)); }
- (void)setCenter:(CGPoint)center { _frame.origin=CGPointMake(center.x-_frame.size.width/2,center.y-_frame.size.height/2);self.layer.position=center; }
- (UIWindow *)window { if ([self isKindOfClass:UIWindow.class]) return (id)self; return self.superview.window; }
- (void)addSubview:(UIView *)view { if (view.superview==self) [view removeFromSuperview]; [self insertSubview:view atIndex:self.subviews.count]; }
- (void)insertSubview:(UIView *)view atIndex:(NSInteger)index { [view removeFromSuperview];view.superview=self;[self.subviews insertObject:view atIndex:index];[self.layer addSublayer:view.layer]; }
- (void)bringSubviewToFront:(UIView *)view { if(view.superview==self) [self addSubview:view]; }
- (void)removeFromSuperview { [self.superview.subviews removeObjectIdenticalTo:self];self.superview=nil;[self.layer removeFromSuperlayer]; }
- (BOOL)isDescendantOfView:(UIView *)view { for (UIView *v=self;v;v=v.superview) if(v==view)return YES;return NO; }
- (CGPoint)convertPoint:(CGPoint)p toView:(UIView *)view {
    for(UIView *v=self;v;v=v.superview){p.x-=CGRectGetMidX(v.bounds);p.y-=CGRectGetMidY(v.bounds);p=CGPointApplyAffineTransform(p,v.transform);p.x+=v.center.x;p.y+=v.center.y;}
    NSMutableArray<UIView *> *ancestors=[NSMutableArray array];for(UIView *v=view;v;v=v.superview)[ancestors addObject:v];
    for(UIView *v in ancestors.reverseObjectEnumerator){p.x-=v.center.x;p.y-=v.center.y;p=CGPointApplyAffineTransform(p,CGAffineTransformInvert(v.transform));p.x+=CGRectGetMidX(v.bounds);p.y+=CGRectGetMidY(v.bounds);}return p;
}
- (CGRect)convertRect:(CGRect)r toView:(UIView *)view {
    CGPoint points[]={r.origin,CGPointMake(CGRectGetMaxX(r),CGRectGetMinY(r)),CGPointMake(CGRectGetMinX(r),CGRectGetMaxY(r)),CGPointMake(CGRectGetMaxX(r),CGRectGetMaxY(r))};
    CGFloat minX=INFINITY,minY=INFINITY,maxX=-INFINITY,maxY=-INFINITY;for(NSUInteger i=0;i<4;i++){CGPoint p=[self convertPoint:points[i] toView:view];minX=MIN(minX,p.x);minY=MIN(minY,p.y);maxX=MAX(maxX,p.x);maxY=MAX(maxY,p.y);}return CGRectMake(minX,minY,maxX-minX,maxY-minY);
}
- (CGPoint)convertPoint:(CGPoint)p fromView:(UIView *)view { if(view)return [view convertPoint:p toView:self];UIView *root=[UIView new];return [root convertPoint:p toView:self]; }
- (CGRect)convertRect:(CGRect)r fromView:(UIView *)view { if(view)return [view convertRect:r toView:self];UIView *root=[UIView new];return [root convertRect:r toView:self]; }
- (UIView *)hitTest:(CGPoint)p withEvent:(id)event { return !self.hidden && self.alpha>.01 && self.userInteractionEnabled && CGRectContainsPoint(self.bounds,p) ? self : nil; }
- (void)setNeedsLayout {}
- (void)layoutSubviews {}
- (void)layoutIfNeeded { [self layoutSubviews]; }
- (void)didMoveToWindow {}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width,49+self.safeAreaInsets.bottom); }
- (UIView *)snapshotViewAfterScreenUpdates:(BOOL)afterUpdates { UIView *copy=[[UIView alloc] initWithFrame:self.frame];copy.bounds=self.bounds;copy.userInteractionEnabled=NO;return copy; }
@end
@implementation UIWindow @end
@implementation UITouch
- (CGPoint)locationInView:(UIView *)view { return [self.testView convertPoint:self.testLocation toView:view]; }
@end
@implementation UIEvent
- (NSSet<UITouch *> *)touchesForView:(UIView *)view { return self.allTouches; }
@end
#ifndef CS_INPUT_GESTURE_RUNTIME_TEST
@implementation UIGestureRecognizer
- (instancetype)init { if((self=[super init]))_enabled=YES;return self; }
@end
#endif
@implementation UIImage
- (instancetype)init { if((self=[super init])) _scale=1;return self; }
+ (instancetype)systemImageNamed:(NSString *)name { UIImage *image=[self new];image.path=name;return image; }
+ (instancetype)imageWithContentsOfFile:(NSString *)path { if (![NSFileManager.defaultManager fileExistsAtPath:path]) return nil;UIImage *image=[self new];image.path=path;return image; }
- (UIImage *)imageWithTintColor:(UIColor *)color renderingMode:(NSInteger)mode {
    UIImage *image=[UIImage new];image.sourceImage=self;image.appliedTint=color;image.renderedSize=self.renderedSize;image.size=self.size;image.scale=self.scale;image.renderingMode=mode;return image;
}
- (UIImage *)imageWithRenderingMode:(UIImageRenderingMode)mode { UIImage *image=[UIImage new];image.sourceImage=self;image.path=self.path;image.renderedSize=self.renderedSize;image.size=self.size;image.scale=self.scale;image.renderingMode=mode;return image; }
- (void)drawInRect:(CGRect)rect {}
@end
@implementation UIGraphicsImageRendererFormat
+ (instancetype)preferredFormat { UIGraphicsImageRendererFormat *format=[self new];format.scale=1;return format; }
@end
@implementation UIGraphicsImageRendererContext {
    CGContextRef _CGContext;
}
- (instancetype)init {
    if ((self=[super init])) {
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        _CGContext=CGBitmapContextCreate(NULL,32,32,8,0,space,(CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(space);
    }
    return self;
}
- (CGContextRef)CGContext { return _CGContext; }
- (void)dealloc { CGContextRelease(_CGContext); }
@end
@implementation UIGraphicsImageRenderer {
    CGSize _size;
}
- (instancetype)initWithSize:(CGSize)size { if ((self=[super init])) _size=size; return self; }
- (instancetype)initWithSize:(CGSize)size format:(UIGraphicsImageRendererFormat *)format { return [self initWithSize:size]; }
- (UIImage *)imageWithActions:(void (^)(UIGraphicsImageRendererContext *context))actions {
    actions([UIGraphicsImageRendererContext new]);UIImage *image=[UIImage new];image.renderedSize=_size;image.size=_size;return image;
}
@end
@implementation UIImageView @end
@implementation UIFont
- (instancetype)init { if((self=[super init]))_lineHeight=12;return self; }
@end
@implementation UILabel
- (instancetype)init { if((self=[super init]))_font=[UIFont new];return self; }
- (instancetype)initWithFrame:(CGRect)frame { if((self=[super initWithFrame:frame]))_font=[UIFont new];return self; }
@end
@interface CSTestAction : NSObject
@property(nonatomic,weak) id target;
@property(nonatomic) SEL action;
@property(nonatomic) UIControlEvents events;
@end
@implementation CSTestAction @end
@implementation UIControl
- (instancetype)init { if((self=[super init])){_actions=[NSMutableArray array];_enabled=YES;}return self; }
- (instancetype)initWithFrame:(CGRect)frame { if((self=[super initWithFrame:frame])){_actions=[NSMutableArray array];_enabled=YES;}return self; }
- (void)addTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)events { CSTestAction *a=[CSTestAction new];a.target=target;a.action=action;a.events=events;[self.actions addObject:a]; }
- (void)removeTarget:(id)target action:(SEL)action forControlEvents:(UIControlEvents)events { for(CSTestAction *a in self.actions.copy)if((!target || a.target==target) && (!action || a.action==action) && (a.events&events)){a.events&=~events;if(!a.events)[self.actions removeObject:a];} }
- (void)sendActionsForControlEvents:(UIControlEvents)events { [self sendActionsForControlEvents:events withEvent:nil]; }
- (void)sendActionsForControlEvents:(UIControlEvents)events withEvent:(UIEvent *)event { for(CSTestAction *a in self.actions.copy)if((a.events&events) && a.target)[self sendAction:a.action to:a.target forEvent:event]; }
- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    NSMethodSignature *signature=[target methodSignatureForSelector:action];
    NSUInteger count=signature.numberOfArguments;
    if(count==2)((void(*)(id,SEL))[target methodForSelector:action])(target,action);
    else if(count==3)((void(*)(id,SEL,id))[target methodForSelector:action])(target,action,self);
    else if(count==4)((void(*)(id,SEL,id,id))[target methodForSelector:action])(target,action,self,event);
    else [NSException raise:NSInvalidArgumentException format:@"Unsupported host control action %@",NSStringFromSelector(action)];
}
- (void)cancelTrackingWithEvent:(UIEvent *)event {}
@end
@implementation UIButtonConfiguration
+ (instancetype)glassButtonConfiguration {
    if (!CSTestGlassButtonConfigurationAvailable) return nil;
    UIButtonConfiguration *configuration=[self new];
    configuration.contentInsets=(NSDirectionalEdgeInsets){4,10,4,10};
    return configuration;
}
@end
@implementation UIButton {
    NSMutableDictionary<NSNumber *, UIImage *> *_backgroundImages;
    NSMutableDictionary<NSNumber *, UIImage *> *_images;
    NSMutableDictionary<NSNumber *, NSString *> *_titles;
    NSMutableDictionary<NSNumber *, NSAttributedString *> *_attributedTitles;
    UIImageView *_imageView;
}
+ (instancetype)buttonWithType:(UIButtonType)type { return [self new]; }
- (UIImageView *)imageView {
    if (!_imageView) {
        _imageView = [UIImageView new];
        [self addSubview:_imageView];
    }
    return _imageView;
}
- (void)setImage:(UIImage *)image forState:(UIControlState)state {
    if (!_images) _images = [NSMutableDictionary dictionary];
    _images[@(state)] = image;
    self.imageView.image = self.currentImage;
}
- (UIImage *)imageForState:(UIControlState)state {
    return _images[@(state)] ?: _images[@(UIControlStateNormal)];
}
- (UIImage *)currentImage {
    return [self imageForState:self.isHighlighted ? UIControlStateHighlighted : UIControlStateNormal];
}
- (void)setTitle:(NSString *)title forState:(UIControlState)state {
    if (!_titles) _titles = [NSMutableDictionary dictionary];
    _titles[@(state)] = [title copy];
}
- (NSString *)titleForState:(UIControlState)state {
    return _titles[@(state)] ?: _titles[@(UIControlStateNormal)];
}
- (NSString *)currentTitle {
    return [self titleForState:self.state];
}
- (UIControlState)state {
    if (!self.enabled) return UIControlStateDisabled;
    return self.isHighlighted ? UIControlStateHighlighted : UIControlStateNormal;
}
- (void)setAttributedTitle:(NSAttributedString *)title forState:(UIControlState)state {
    if (!_attributedTitles) _attributedTitles = [NSMutableDictionary dictionary];
    _attributedTitles[@(state)] = [title copy];
}
- (NSAttributedString *)attributedTitleForState:(UIControlState)state {
    return _attributedTitles[@(state)];
}
- (NSAttributedString *)currentAttributedTitle {
    return [self attributedTitleForState:self.state] ?: [self attributedTitleForState:UIControlStateNormal];
}
- (void)setBackgroundImage:(UIImage *)image forState:(UIControlState)state {
    if (!_backgroundImages) _backgroundImages=[NSMutableDictionary dictionary];
    _backgroundImages[@(state)]=image;
}
- (UIImage *)backgroundImageForState:(UIControlState)state {
    return _backgroundImages[@(state)] ?: _backgroundImages[@(UIControlStateNormal)];
}
- (UIImage *)currentBackgroundImage {
    return [self backgroundImageForState:self.isHighlighted ? UIControlStateHighlighted : UIControlStateNormal];
}
@end
@implementation UITabBarItem {
    NSMutableDictionary *_titleAttributes,*_badgeAttributes;
}
- (instancetype)init { if((self=[super init])){_enabled=YES;_titleAttributes=[NSMutableDictionary dictionary];_badgeAttributes=[NSMutableDictionary dictionary];}return self; }
- (instancetype)initWithTitle:(NSString *)title image:(UIImage *)image tag:(NSInteger)tag { if((self=[self init])){self.title=title;self.image=image;self.tag=tag;}return self; }
- (NSDictionary *)titleTextAttributesForState:(UIControlState)state { return _titleAttributes[@(state)]; }
- (void)setTitleTextAttributes:(NSDictionary *)attributes forState:(UIControlState)state { if(attributes)_titleAttributes[@(state)]=attributes;else[_titleAttributes removeObjectForKey:@(state)]; }
- (NSDictionary *)badgeTextAttributesForState:(UIControlState)state { return _badgeAttributes[@(state)]; }
- (void)setBadgeTextAttributes:(NSDictionary *)attributes forState:(UIControlState)state { if(attributes)_badgeAttributes[@(state)]=attributes;else[_badgeAttributes removeObjectForKey:@(state)]; }
@end
@implementation UITabBar
- (void)setItems:(NSArray<UITabBarItem *> *)items animated:(BOOL)animated { self.items=items; }
- (void)layoutSubviews {
    [super layoutSubviews];if(!self.testNativeRowMode)return;
    if(!self.testNativeItemRow){self.testNativeItemRow=[UIView new];[self addSubview:self.testNativeItemRow];}
    NSUInteger controlCount=(NSUInteger)MAX(0,(NSInteger)self.items.count+self.testNativeControlCountAdjustment);
    if(self.testNativeControls.count!=controlCount){
        for(UIView *view in self.testNativeItemRow.subviews.copy)[view removeFromSuperview];
        NSMutableArray *controls=[NSMutableArray array];for(NSUInteger i=0;i<controlCount;i++){UIControl *control=[UIControl new];[control addSubview:[[UIControl alloc] initWithFrame:CGRectMake(3,3,10,10)]];[controls addObject:control];}
        self.testNativeControls=controls;for(UIControl *control in controls.reverseObjectEnumerator)[self.testNativeItemRow addSubview:control];
    }
    UIEdgeInsets insets=self.testNativeLayoutInsets;
    CGFloat height=self.testNativeRowHeight>0 ? self.testNativeRowHeight : MAX(1,self.bounds.size.height-insets.top-insets.bottom);
    CGFloat availableWidth=MAX(1,self.bounds.size.width-insets.left-insets.right);
    CGFloat width=self.testNativeMaximumRowWidth>0 ? MIN(availableWidth,self.testNativeMaximumRowWidth) : availableWidth;
    CGRect platter=CGRectMake(insets.left+(availableWidth-width)/2,insets.top,width,height);
    UIEdgeInsets padding=self.testNativeItemPadding;
    self.testNativeItemRow.frame=CGRectMake(platter.origin.x+padding.left,platter.origin.y+padding.top,MAX(1,platter.size.width-padding.left-padding.right),MAX(1,platter.size.height-padding.top-padding.bottom));
    for(NSUInteger i=0;i<self.testNativeControls.count;i++)self.testNativeControls[i].frame=CGRectMake(i*self.testNativeItemRow.bounds.size.width/self.items.count,0,self.testNativeItemRow.bounds.size.width/self.items.count,self.testNativeItemRow.bounds.size.height);
    if (self.testNativeGlassBackground) {
        UIEdgeInsets glassInsets=self.testNativeGlassBackgroundInsets;
        self.testNativeGlassBackground.frame=CGRectMake(glassInsets.left,glassInsets.top,
            MAX(1,self.bounds.size.width-glassInsets.left-glassInsets.right),
            MAX(1,self.bounds.size.height-glassInsets.top-glassInsets.bottom));
    }
    if(self.testNativeGlassLayer) {
        CALayer *carrier=self.testNativeGlassLayer;
        CGRect oversized=CGRectInset(platter,-90,-60);
        NSUInteger mode=self.testNativeGlassCarrierMode;
        if(mode==4) {
            self.testNativeGlassClipLayer.frame=platter;
            carrier.frame=CGRectInset(self.testNativeGlassClipLayer.bounds,-90,-60);
        } else {
            carrier.frame=mode ? oversized : platter;
            if(mode==2) {
                carrier.mask.frame=CGRectOffset(platter,-oversized.origin.x,-oversized.origin.y);
            } else if(mode==3) {
                CAShapeLayer *mask=(id)carrier.mask;
                mask.frame=carrier.bounds;
                CGRect visible=CGRectOffset(platter,-oversized.origin.x,-oversized.origin.y);
                CGPathRef path=CGPathCreateWithRect(visible,NULL);mask.path=path;CGPathRelease(path);
            } else if(mode==5) {
                CGRect visible=CGRectOffset(platter,-oversized.origin.x,-oversized.origin.y);
                CGPathRef path=CGPathCreateWithRect(visible,NULL);((CAShapeLayer *)carrier).path=path;CGPathRelease(path);
            }
        }
    }
    if(self.testNativeOverrideGeometryOnNextLayout) {
        if(self.testNativeLayoutsBeforeOverride) { self.testNativeLayoutsBeforeOverride--;return; }
        self.testNativeOverrideGeometryOnNextLayout=NO;
        self.transform=self.testNativeLateTransform;
        self.center=self.testNativeLateCenter;
    }
}
- (UIView *)hitTest:(CGPoint)point withEvent:(id)event { self.testHitCount++;return [super hitTest:point withEvent:event]; }
@end
@implementation UIScreen
+ (instancetype)mainScreen { static UIScreen *screen;if(!screen){screen=[self new];screen.scale=2;}return screen; }
@end
@implementation UIViewController
- (UIView *)viewIfLoaded { return self.view; }
@end
@implementation UITabBarController @end
@implementation UINavigationController @end
@implementation UIScrollView
- (UIEdgeInsets)adjustedContentInset { UIEdgeInsets i=self.contentInset;i.bottom+=self.systemBottom;return i; }
@end
@implementation UITableView @end
@implementation UIVisualEffect @end
@implementation UIBlurEffect
+ (instancetype)effectWithStyle:(UIBlurEffectStyle)style { CSTestBlurCreationCount++;UIBlurEffect *effect=[self new];effect.style=style;return effect; }
@end
@implementation UIGlassEffect
+ (BOOL)respondsToSelector:(SEL)selector {
    if (selector==@selector(effectWithStyle:) && !CSTestGlassAvailable) return NO;
    return [super respondsToSelector:selector];
}
+ (instancetype)effectWithStyle:(NSInteger)style {
    CSTestGlassCreationCount++;
    if(CSTestGlassCreationMode==1)return nil;
    if(CSTestGlassCreationMode==2)[NSException raise:@"UnsupportedGlassFixture" format:@"native glass unavailable"];
    UIGlassEffect *effect=[self new];effect.style=style;return effect;
}
@end
@implementation UIVisualEffectView
- (instancetype)init { return [self initWithEffect:nil]; }
- (instancetype)initWithEffect:(UIVisualEffect *)effect {
    if((self=[super init])){_effect=effect;_contentView=[UIView new];[self addSubview:_contentView];}return self;
}
- (void)layoutSubviews { [super layoutSubviews];self.contentView.frame=self.bounds; }
@end
@implementation UIBezierPath { CGPathRef _path; }
+ (instancetype)bezierPathWithRoundedRect:(CGRect)rect cornerRadius:(CGFloat)radius { UIBezierPath *p=[self new];p->_path=CGPathCreateWithRoundedRect(rect,radius,radius,NULL);return p; }
- (CGPathRef)CGPath { return _path; }
- (BOOL)containsPoint:(CGPoint)p { return CGPathContainsPoint(_path,NULL,p,NO); }
- (void)dealloc { if(_path)CGPathRelease(_path); }
@end
@implementation UIImpactFeedbackGenerator
- (instancetype)initWithStyle:(UIImpactFeedbackStyle)style { return [super init]; }
- (void)impactOccurred { CSTestHapticCount++; }
@end
