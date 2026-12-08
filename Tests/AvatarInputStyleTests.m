#import <UIKit/UIKit.h>
#import "CSAvatarRotation.h"
#import "CSInputTextDimensions.h"
#import "CSInputTextStyle.h"
#import "CSTabBarMaterialView.h"
#import <objc/runtime.h>
#import <assert.h>

static NSUInteger checks;
#define Check(condition) do { checks++; if (!(condition)) { fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#condition); abort(); } } while(0)
static void Pump(void) { [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.03]]; }
@interface CountingDefaults : NSUserDefaults
@property(nonatomic,strong) NSMutableDictionary *values;
@property(nonatomic) NSUInteger reads;
@end
@implementation CountingDefaults
- (instancetype)init { if ((self=[super init])) _values=[NSMutableDictionary dictionary]; return self; }
- (id)objectForKey:(NSString *)key { self.reads++;return self.values[key]; }
- (BOOL)boolForKey:(NSString *)key { return [[self objectForKey:key] boolValue]; }
- (double)doubleForKey:(NSString *)key { return [[self objectForKey:key] doubleValue]; }
- (void)setObject:(id)value forKey:(NSString *)key { self.values[key]=value; }
- (void)removeObjectForKey:(NSString *)key { [self.values removeObjectForKey:key]; }
@end
@interface CountingLayer : CALayer
@property(nonatomic,strong) NSMutableDictionary *submitted;
@property(nonatomic) NSUInteger adds, styleWrites;
@end
@implementation CountingLayer
- (instancetype)init { if ((self=[super init])) _submitted=[NSMutableDictionary dictionary];return self; }
- (void)addAnimation:(CAAnimation *)animation forKey:(NSString *)key { self.adds++;self.submitted[key]=[animation copy]; }
- (CAAnimation *)animationForKey:(NSString *)key { return self.submitted[key]; }
- (void)removeAnimationForKey:(NSString *)key { [self.submitted removeObjectForKey:key]; }
- (void)removeAllAnimations { [self.submitted removeAllObjects]; }
- (void)setCornerRadius:(CGFloat)value { self.styleWrites++;[super setCornerRadius:value]; }
- (void)setBorderWidth:(CGFloat)value { self.styleWrites++;[super setBorderWidth:value]; }
- (void)setBorderColor:(CGColorRef)value { self.styleWrites++;[super setBorderColor:value]; }
@end
@interface TestNativeInner : NSObject
@property(nonatomic,strong) UIColor *placeHolderColor;
@property(nonatomic) BOOL placeholderMultiLine;
@end
@implementation TestNativeInner @end
@interface TestNativeDictation : UIView
@property(nonatomic,strong) UIButton *iconButton;
@property(nonatomic,strong) UIView *iconBackroundView, *textMaskView;
@property(nonatomic,strong) UIImageView *staticIcon, *preparingIcon, *activeIcon;
@property(nonatomic) NSUInteger nativeTaps;
- (void)handleNativeTap;
@end
@implementation TestNativeDictation
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _iconBackroundView = [[UIView alloc] initWithFrame:self.bounds];
        _textMaskView = [[UIView alloc] initWithFrame:self.bounds];
        _iconButton = [[UIButton alloc] initWithFrame:self.bounds];
        CGRect iconFrame = CGRectMake(6, 7, 24, 24);
        _staticIcon = [[UIImageView alloc] initWithFrame:iconFrame];
        _preparingIcon = [[UIImageView alloc] initWithFrame:iconFrame];
        _activeIcon = [[UIImageView alloc] initWithFrame:iconFrame];
        _preparingIcon.hidden = YES;
        _activeIcon.hidden = YES;
        for (UIView *view in @[_iconBackroundView, _textMaskView, _staticIcon, _preparingIcon, _activeIcon, _iconButton])
            [self addSubview:view];
        [_iconButton addTarget:self action:@selector(handleNativeTap) forControlEvents:UIControlEventTouchUpInside];
    }
    return self;
}
- (void)handleNativeTap { self.nativeTaps++; }
@end
@interface TestNativeInput : UIView
@property(nonatomic,strong) UIImageView *backgroundView;
@property(nonatomic,strong) TestNativeDictation *dictationIcon;
@property(nonatomic,copy) NSString *placeHolder;
@property(nonatomic,copy) NSAttributedString *attributePlaceholder;
@property(nonatomic,strong) TestNativeInner *textView;
@property(nonatomic) NSUInteger writes,nativeLayouts,nativeMoves,nativeAdjustments;
@property(nonatomic) double textViewMinHeight,textViewOriginHeight;
@property(nonatomic) CGFloat dictationGlyphShiftY;
@property(nonatomic,copy) NSString *typedText;
@property(nonatomic) NSRange selectedRange;
- (void)setPlaceHolderColor:(UIColor *)color;
- (void)setPlaceHolderMultiLine:(BOOL)value;
- (void)setPlaceholder:(NSString *)text animated:(BOOL)animated;
- (void)setAttributedPlaceholder:(NSAttributedString *)text animated:(BOOL)animated;
- (void)resetTextViewOriginHeight:(double)height;
- (CGSize)adjustSize;
- (void)refreshDictationIconPosition;
@end
@implementation TestNativeInput
- (instancetype)init { if ((self=[super init])) { self.layer=[CountingLayer layer];_textView=[TestNativeInner new];_textView.placeHolderColor=[UIColor colorWithWhite:.3 alpha:1];_placeHolder=@"Native"; }return self; }
- (void)setPlaceHolder:(NSString *)text { self.writes++;BOOL changed=![_placeHolder isEqual:text];_placeHolder=[text copy];if(changed) self.attributePlaceholder=nil; }
- (void)setAttributePlaceholder:(NSAttributedString *)text { self.writes++;_attributePlaceholder=[text copy]; }
- (void)setPlaceHolderColor:(UIColor *)color { self.writes++;self.textView.placeHolderColor=color; }
- (void)setPlaceHolderMultiLine:(BOOL)value { self.writes++;self.textView.placeholderMultiLine=value; }
- (void)setPlaceholder:(NSString *)text animated:(BOOL)animated { self.placeHolder=text; }
- (void)setAttributedPlaceholder:(NSAttributedString *)text animated:(BOOL)animated { self.attributePlaceholder=text; }
- (void)layoutSubviews { self.nativeLayouts++; }
- (void)didMoveToWindow { self.nativeMoves++; }
- (void)resetTextViewOriginHeight:(double)height {
    self.textViewOriginHeight = height;
    self.textViewMinHeight = height;
}
- (CGSize)adjustSize {
    self.nativeAdjustments++;
    return CGSizeMake(CGRectGetWidth(self.frame), MAX(self.textViewOriginHeight, self.textViewMinHeight));
}
- (void)refreshDictationIconPosition {
    TestNativeDictation *dictation = self.dictationIcon;
    if (!dictation) return;
    for (UIImageView *glyph in @[dictation.staticIcon, dictation.preparingIcon, dictation.activeIcon]) {
        glyph.center = CGPointMake(glyph.center.x, glyph.center.y + self.dictationGlyphShiftY);
    }
}
@end
@interface TestNativeTool : UIView {
    @public UIView *m_keyboardBackgroundView;
}
@property(nonatomic,strong) TestNativeInput *textView;
@property(nonatomic,strong) UIView *toolView, *toolPanelView;
@property(nonatomic,strong) UIView *fakeTextBackgroundView;
@property(nonatomic,strong) UIButton *recordButton, *expressionButton, *inputModeChangeButton, *attachmentButton;
@property(nonatomic) NSUInteger nativeUpdates;
@property(nonatomic) CGFloat nativeInputWidth, extraLineHeight, nativeBottomInset;
@property(nonatomic) unsigned long long positionMode;
@property(nonatomic,copy) void (^duringRecordingFade)(void);
- (double)getDefaultTextViewHeight;
- (void)updateToolViewHeight:(BOOL)animated;
- (void)updateToolViewHeight:(BOOL)animated withAnimationBlock:(void (^)(void))animation;
- (void)onWillAppear;
- (void)onViewDidInit;
- (void)setInputMode:(unsigned long long)mode animated:(BOOL)animated;
@end
@implementation TestNativeTool
- (void)layoutSubviews { self.nativeUpdates++; }
- (double)getDefaultTextViewHeight { return 38; }
- (void)updateToolViewHeight:(BOOL)animated {
    [self updateToolViewHeight:animated withAnimationBlock:nil];
}
- (void)updateToolViewHeight:(BOOL)animated withAnimationBlock:(void (^)(void))animation {
    self.nativeUpdates++;
    if (self.nativeInputWidth > 0) {
        double baseline = [self getDefaultTextViewHeight];
        CGFloat textHeight = MAX(self.textView.textViewOriginHeight, self.textView.textViewMinHeight) + self.extraLineHeight;
        self.textView.frame = CGRectMake(50, 8, self.nativeInputWidth, textHeight);
        self.recordButton.frame = CGRectMake(50, 8, self.nativeInputWidth, baseline);
        CGFloat growth = self.recordButton.hidden ? textHeight - baseline : 0;
        CGRect rowFrame = self.toolPanelView.frame;
        rowFrame.size.height = 50 + growth;
        self.toolPanelView.frame = rowFrame;
        CGRect toolbarFrame = self.toolView.frame;
        toolbarFrame.size.height = CGRectGetHeight(rowFrame) + self.nativeBottomInset;
        self.toolView.frame = toolbarFrame;
    }
    if (animation) animation();
}
- (void)onWillAppear { self.nativeUpdates++; }
- (void)onViewDidInit { self.nativeUpdates++; }
- (void)setInputMode:(unsigned long long)mode animated:(BOOL)animated {
    self.textView.hidden=mode==1;
    if (animated && mode != 1 && !self.recordButton.hidden && self.duringRecordingFade) {
        void (^duringFade)(void) = self.duringRecordingFade;
        self.duringRecordingFade = nil;
        self.recordButton.alpha = 0;
        [self layoutSubviews];
        duringFade();
    }
    self.recordButton.hidden=mode!=1;
    if (mode == 1) self.recordButton.alpha = 1;
    if (self.nativeInputWidth > 0) [self updateToolViewHeight:animated];
}
@end

// Isolate these style unit tests from the gesture runtime while retaining every
// bridge call in the generated hooks. The input gesture runtime suite
// covers real CSInputTextStyle + CSInputTextGesture behavior together.
void CSInputTextGestureChatVisibility(UIViewController *controller, BOOL visible) {}
void CSInputTextGestureApplyGrow(UIView *grow) {}
void CSInputTextGestureApplyTool(UIView *tool) {}

#import "StyleHooksUnderTest.h"

@interface BaseMsgContentViewController (TestInputTool)
@property(nonatomic,strong) MMInputToolView *toolView;
@end
@implementation BaseMsgContentViewController (TestInputTool)
static char TestInputToolKey;
- (MMInputToolView *)toolView { return objc_getAssociatedObject(self, &TestInputToolKey); }
- (void)setToolView:(MMInputToolView *)toolView {
    objc_setAssociatedObject(self, &TestInputToolKey, toolView, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

static NSProcessInfoThermalState thermal=NSProcessInfoThermalStateNominal;
static NSProcessInfoThermalState TestThermal(id object,SEL selector) { return thermal; }
static IMP decodeOriginal;
static NSUInteger decodes;
static id CountDecode(id cls,SEL selector,Class expected,NSData *data,NSError **error) {
    decodes++;
    return ((id(*)(id,SEL,Class,id,NSError **))decodeOriginal)(cls,selector,expected,data,error);
}
static NSString *Key(NSString *suffix) { return [@"com.wechat.enhance.inputText." stringByAppendingString:suffix]; }
static void InputSet(CountingDefaults *defaults,NSString *key,id value) { [defaults setObject:value forKey:Key(key)]; }
static void Post(NSString *name,id object) { [NSNotificationCenter.defaultCenter postNotificationName:name object:object]; }
static BOOL Rotating(UIView *view) { return [view.layer animationForKey:@"cs.avatar.rotation"]!=nil; }

static void TestAvatars(CountingDefaults *defaults,UIWindow *window) {
    CSAvatarRotationInstall(defaults);CSAvatarRotationInstall(defaults);
    MoreViewController *page=[MoreViewController new];page.view=[[UIView alloc] initWithFrame:window.bounds];[window addSubview:page.view];
    [page viewDidAppear:NO];
    for (Class cls in @[MMHeadImageView.class,FakeHeadImageView.class]) {
        UIView *avatar=[[cls alloc] initWithFrame:CGRectMake(20,20,60,60)];avatar.layer=[CountingLayer layer];avatar.tag=101;[page.view addSubview:avatar];[avatar didMoveToWindow];
        Check(!Rotating(avatar));
        [defaults setObject:@YES forKey:@"rotateAvatar"];CSAvatarRotationPreferencesChanged();Pump();Check(Rotating(avatar));
        CountingLayer *layer=(id)avatar.layer;NSUInteger reads=defaults.reads,adds=layer.adds;
        for(NSUInteger i=0;i<10000;i++)CSAvatarRotationUpdate(avatar);
        Check(defaults.reads==reads);Check(layer.adds==adds);
        CABasicAnimation *unrelated=[CABasicAnimation animationWithKeyPath:@"opacity"];[layer addAnimation:unrelated forKey:@"native"];
        avatar.hidden=YES;Check(!Rotating(avatar));Check([layer animationForKey:@"native"]!=nil);
        avatar.hidden=NO;Check(Rotating(avatar));avatar.alpha=0;Check(!Rotating(avatar));avatar.alpha=1;Check(Rotating(avatar));
        avatar.tag=99;Check(!Rotating(avatar));avatar.tag=101;Check(Rotating(avatar));
        page.view.hidden=YES;[page viewDidLayoutSubviews];Check(!Rotating(avatar));page.view.hidden=NO;[page viewDidLayoutSubviews];Check(Rotating(avatar));
        page.view.clipsToBounds=YES;avatar.frame=CGRectMake(20,1000,60,60);[page viewDidLayoutSubviews];Check(!Rotating(avatar));avatar.frame=CGRectMake(20,20,60,60);[page viewDidLayoutSubviews];Check(Rotating(avatar));
        [page viewWillDisappear:NO];Check(!Rotating(avatar));Post(UIApplicationDidBecomeActiveNotification,nil);Check(!Rotating(avatar));[page viewDidAppear:NO];Check(Rotating(avatar));
        Post(UIApplicationWillResignActiveNotification,nil);Check(!Rotating(avatar));Post(UIApplicationDidBecomeActiveNotification,nil);Check(Rotating(avatar));
        UIApplication.sharedApplication.applicationState=UIApplicationStateBackground;CSAvatarRotationUpdate(avatar);Check(!Rotating(avatar));UIApplication.sharedApplication.applicationState=UIApplicationStateActive;CSAvatarRotationUpdate(avatar);Check(Rotating(avatar));
        Post(UISceneWillDeactivateNotification,window.windowScene);Check(!Rotating(avatar));Post(UISceneDidActivateNotification,window.windowScene);Check(Rotating(avatar));
        UIWindowScene *other=[UIWindowScene new];Post(UISceneWillDeactivateNotification,other);Check(Rotating(avatar));
        window.windowScene.activationState=UISceneActivationStateBackground;CSAvatarRotationUpdate(avatar);Check(!Rotating(avatar));window.windowScene.activationState=UISceneActivationStateForegroundActive;CSAvatarRotationUpdate(avatar);Check(Rotating(avatar));
        for (NSNumber *state in @[@(NSProcessInfoThermalStateSerious),@(NSProcessInfoThermalStateCritical)]) { thermal=state.integerValue;Post(NSProcessInfoThermalStateDidChangeNotification,nil);Check(!Rotating(avatar)); }
        thermal=NSProcessInfoThermalStateFair;Post(NSProcessInfoThermalStateDidChangeNotification,nil);Check(Rotating(avatar));
        CSTestReduceMotionEnabled=YES;Post(UIAccessibilityReduceMotionStatusDidChangeNotification,nil);Check(!Rotating(avatar));CSTestReduceMotionEnabled=NO;Post(UIAccessibilityReduceMotionStatusDidChangeNotification,nil);Check(Rotating(avatar));
        [layer removeAllAnimations];CSAvatarRotationUpdate(avatar);Check(Rotating(avatar));
        [defaults setObject:@10 forKey:@"rotateSpeed"];CSAvatarRotationPreferencesChanged();Pump();Check([layer animationForKey:@"cs.avatar.rotation"].duration==2);
        [defaults setObject:@0 forKey:@"rotateSpeed"];CSAvatarRotationPreferencesChanged();Pump();Check([layer animationForKey:@"cs.avatar.rotation"].duration==7);
        [defaults setObject:@100 forKey:@"rotateSpeed"];CSAvatarRotationPreferencesChanged();Pump();Check([layer animationForKey:@"cs.avatar.rotation"].duration==2);
        [avatar removeFromSuperview];[avatar didMoveToWindow];Check(!Rotating(avatar));[page.view addSubview:avatar];[avatar didMoveToWindow];Check(Rotating(avatar));
        [defaults setObject:@NO forKey:@"rotateAvatar"];CSAvatarRotationPreferencesChanged();Pump();Check(!Rotating(avatar));
        [avatar removeFromSuperview];
    }
    __weak UIView *released;
    @autoreleasepool { UIView *view=[MMHeadImageView new];view.tag=101;released=view;CSAvatarRotationUpdate(view); }
    Check(released==nil);[page.view removeFromSuperview];
}

static void TestInputs(CountingDefaults *defaults,UIWindow *window) {
    CSInputTextStyleInstall(defaults);CSInputTextStyleInstall(defaults);
    BaseMsgContentViewController *chat=[BaseMsgContentViewController new];chat.view=[[UIView alloc] initWithFrame:window.bounds];chat.view.testOwner=chat;[window addSubview:chat.view];
    MMInputToolView *tool=[MMInputToolView new];[chat.view addSubview:tool];
    MMGrowTextView *view=[MMGrowTextView new];[tool addSubview:view];tool.textView=view;
    view.layer.cornerRadius=4;view.layer.borderWidth=2;UIColor *nativeBorder=[UIColor colorWithWhite:.2 alpha:1];view.layer.borderColor=nativeBorder.CGColor;
    UIColor *nativeColor=view.textView.placeHolderColor;view.typedText=@"未发送内容";view.selectedRange=NSMakeRange(2,1);
    [chat viewWillAppear:NO];[view layoutSubviews];Check([view.placeHolder isEqual:@"Native"]);Check(view.writes==0);
    InputSet(defaults,@"enabled",@YES);InputSet(defaults,@"roundedCorners",@YES);InputSet(defaults,@"border.enabled",@YES);InputSet(defaults,@"content",@"Custom");
    NSData *color=[NSKeyedArchiver archivedDataWithRootObject:[UIColor colorWithWhite:.8 alpha:1] requiringSecureCoding:YES error:NULL];Check(color!=nil);InputSet(defaults,@"color",color);InputSet(defaults,@"alpha",@0);
    CSInputTextStylePreferencesChanged();Pump();Check([view.placeHolder isEqual:@"Custom"]);Check(view.textView.placeHolderColor.alpha==0);Check(view.textView.placeholderMultiLine);Check(view.layer.cornerRadius==18);Check(view.layer.borderWidth==1);
    NSAttributedString *cached=view.attributePlaceholder;NSUInteger reads=defaults.reads,decodeCount=decodes,fonts=CSStyleTestFonts,writes=view.writes,layerWrites=((CountingLayer*)view.layer).styleWrites,resolutions=CSStyleTestColorResolutions;
    for(NSUInteger i=0;i<10000;i++) { [view layoutSubviews];[tool layoutSubviews];[tool updateToolViewHeight:NO]; }
    Check(defaults.reads==reads);Check(decodes==decodeCount);Check(CSStyleTestFonts==fonts);Check(view.writes==writes);Check(((CountingLayer*)view.layer).styleWrites==layerWrites);Check(view.attributePlaceholder==cached);Check(view.nativeLayouts==10001);Check(tool.nativeUpdates==20000);
    Check(CSStyleTestColorResolutions==resolutions);
    Check([view.typedText isEqual:@"未发送内容"]);Check(NSEqualRanges(view.selectedRange,NSMakeRange(2,1)));
    for(NSUInteger i=0;i<1000;i++)Post(NSUserDefaultsDidChangeNotification,defaults);Pump();Check(defaults.reads-reads==20);Check(decodes==decodeCount);Check(view.writes==writes);
    [view setPlaceholder:@"新原生占位" animated:YES];Check([view.placeHolder isEqual:@"Custom"]);Check([view.attributePlaceholder.string isEqual:@"Custom"]);
    NSAttributedString *nativeAttributed=[[NSAttributedString alloc] initWithString:@"原生富文本"];
    [view setAttributedPlaceholder:nativeAttributed animated:YES];Check([view.attributePlaceholder.string isEqual:@"Custom"]);
    TestNativeInner *newInner=[TestNativeInner new];newInner.placeHolderColor=nativeColor;view.textView=newInner;[view layoutSubviews];Check(view.textView.placeholderMultiLine);Check(view.textView.placeHolderColor.alpha==0);
    UIColor *laterNativeColor=[UIColor colorWithWhite:.1 alpha:1];[view setPlaceHolderColor:laterNativeColor];[view setPlaceHolderMultiLine:NO];Check(view.textView.placeholderMultiLine);
    UITraitCollection *dark=[UITraitCollection new];dark.userInterfaceStyle=UIUserInterfaceStyleDark;view.traitCollection=dark;[view traitCollectionDidChange:nil];Check(CGColorGetComponents(view.layer.borderColor)[0]>.6);Check(CSStyleTestColorResolutions==resolutions+1);
    view.layer.cornerRadius=6;view.layer.borderWidth=3;[view layoutSubviews];Check(view.layer.cornerRadius==18);Check(view.layer.borderWidth==1);
    InputSet(defaults,@"enabled",@NO);InputSet(defaults,@"roundedCorners",@NO);InputSet(defaults,@"border.enabled",@NO);CSInputTextStylePreferencesChanged();Pump();
    Check([view.placeHolder isEqual:@"新原生占位"]);Check([view.attributePlaceholder isEqual:nativeAttributed]);Check(view.textView.placeHolderColor==laterNativeColor);Check(!view.textView.placeholderMultiLine);Check(view.layer.cornerRadius==6);Check(!view.clipsToBounds);Check(view.layer.borderWidth==3);Check(CGColorEqualToColor(view.layer.borderColor,nativeBorder.CGColor));
    writes=view.writes;[view layoutSubviews];Check(view.writes==writes);
    InputSet(defaults,@"border.enabled",@YES);CSInputTextStylePreferencesChanged();Pump();Check(view.layer.borderWidth==1);Check(view.layer.cornerRadius==6);Check([view.placeHolder isEqual:@"新原生占位"]);
    InputSet(defaults,@"enabled",@YES);InputSet(defaults,@"color",[@"bad archive" dataUsingEncoding:NSUTF8StringEncoding]);InputSet(defaults,@"content",@"Updated");CSInputTextStylePreferencesChanged();Pump();Check([view.placeHolder isEqual:@"Updated"]);decodeCount=decodes;[view layoutSubviews];Check(decodes==decodeCount);
    MMGrowTextView *unrelated=[MMGrowTextView new];[window addSubview:unrelated];[unrelated layoutSubviews];Check([unrelated.placeHolder isEqual:@"Native"]);Check(unrelated.writes==0);
    [chat viewWillDisappear:NO];Check([view.placeHolder isEqual:@"新原生占位"]);Check(view.layer.borderWidth==3);[chat viewWillAppear:NO];Check([view.placeHolder isEqual:@"Updated"]);
    BaseMsgContentViewController *second=[BaseMsgContentViewController new];second.view=[UIView new];second.view.testOwner=second;[second viewWillAppear:NO];[second viewWillDisappear:NO];Check([view.placeHolder isEqual:@"Updated"]);
    [view removeFromSuperview];[window addSubview:view];[view didMoveToSuperview];Check([view.placeHolder isEqual:@"新原生占位"]);[tool addSubview:view];[view didMoveToSuperview];Check([view.placeHolder isEqual:@"Updated"]);
    MMGrowTextView *fresh=[MMGrowTextView new];[tool addSubview:fresh];[fresh didMoveToWindow];Check([fresh.placeHolder isEqual:@"Updated"]);Check(fresh.nativeMoves==1);
    __weak UIView *released;
    @autoreleasepool { MMGrowTextView *temporary=[MMGrowTextView new];[tool addSubview:temporary];[temporary layoutSubviews];[temporary removeFromSuperview];released=temporary; }
    Check(released==nil);
    // Notification delivery must return while the main thread is occupied.
    reads=defaults.reads;dispatch_semaphore_t finished=dispatch_semaphore_create(0);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{ for(NSUInteger i=0;i<1000;i++)Post(NSUserDefaultsDidChangeNotification,nil);dispatch_semaphore_signal(finished); });
    Check(dispatch_semaphore_wait(finished,dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC))==0);Check(defaults.reads==reads);Pump();Check(defaults.reads-reads==20);
    [chat.view removeFromSuperview];[unrelated removeFromSuperview];
}

static NSArray<CSTabBarMaterialView *> *VisibleGlass(UIView *row) {
    NSMutableArray<CSTabBarMaterialView *> *surfaces=[NSMutableArray array];
    for (UIView *view in row.subviews) {
        if ([view isKindOfClass:CSTabBarMaterialView.class] && !view.hidden) {
            [surfaces addObject:(CSTabBarMaterialView *)view];
        }
    }
    return surfaces;
}

static CSTabBarMaterialView *GlassAtPoint(UIView *row, CGPoint point) {
    for (CSTabBarMaterialView *surface in VisibleGlass(row)) {
        if (CGRectContainsPoint(surface.frame,point)) return surface;
    }
    return nil;
}

static UIButton *InputIconButton(CGRect frame, NSString *symbol) {
    UIButton *button = [[MMUIButton alloc] initWithFrame:frame];
    UIImage *artwork = [UIImage systemImageNamed:symbol];
    artwork.size = CGSizeMake(24, 24);
    [button setImage:artwork forState:UIControlStateNormal];
    button.imageView.frame = CGRectMake((CGRectGetWidth(frame) - 24) / 2, (CGRectGetHeight(frame) - 24) / 2, 24, 24);
    return button;
}

static CGFloat InputButtonDisplayedIconWidth(UIButton *button) {
    return CGRectGetWidth([button.imageView convertRect:button.imageView.bounds toView:button]);
}

static CGRect CenteredIconFrame(UIImageView *glyph, UIView *row) {
    CGRect bounds = glyph.bounds;
    return [glyph convertRect:CGRectInset(bounds, (CGRectGetWidth(bounds) - glyph.image.size.width) / 2,
                                         (CGRectGetHeight(bounds) - glyph.image.size.height) / 2) toView:row];
}

static void TestInputGlass(CountingDefaults *defaults, UIWindow *window) {
    Check([CSInputTextLiquidGlassEnabledKey isEqual:Key(@"liquidGlass.enabled")]);
    Check([CSInputTextBackgroundColorKey isEqual:Key(@"backgroundColor")]);
    BaseMsgContentViewController *chat=[BaseMsgContentViewController new];
    chat.view=[[UIView alloc] initWithFrame:window.bounds];
    chat.view.safeAreaInsets=(UIEdgeInsets){0,0,24,0};
    chat.view.testOwner=chat;
    [window addSubview:chat.view];
    MMInputToolView *tool=[MMInputToolView new];
    tool.frame=CGRectMake(0,CGRectGetHeight(chat.view.bounds)-104,390,80);
    [chat.view addSubview:tool];
    UIView *row=[[UIView alloc] initWithFrame:tool.bounds];
    [tool addSubview:row];
    tool.toolView=row;
    UIView *keyboardBackdrop = [[UIView alloc] initWithFrame:CGRectMake(0,80,390,24)];
    tool->m_keyboardBackgroundView = keyboardBackdrop;
    [tool addSubview:keyboardBackdrop];
    UIBlurEffect *originalBlur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    UIVisualEffectView *nativeBackdropBlur = [[UIVisualEffectView alloc] initWithEffect:originalBlur];
    nativeBackdropBlur.frame = row.bounds;
    nativeBackdropBlur.tag = 102289;
    [row addSubview:nativeBackdropBlur];
    UIVisualEffectView *unrelatedBlur = [[UIVisualEffectView alloc] initWithEffect:originalBlur];
    unrelatedBlur.frame = row.bounds;
    unrelatedBlur.tag = 102290;
    [row addSubview:unrelatedBlur];
    MMGrowTextView *input=[MMGrowTextView new];
    input.frame=CGRectMake(50,8,236,38);
    input.typedText=@"正在写的草稿";
    input.selectedRange=NSMakeRange(1,2);
    input.backgroundView=[[UIImageView alloc] initWithFrame:input.bounds];
    [input addSubview:input.backgroundView];
    tool.textView=input;
    tool.fakeTextBackgroundView=[[UIView alloc] initWithFrame:input.frame];
    tool.recordButton=[[MMTransparentButton alloc] initWithFrame:CGRectMake(50,8,236,38)];
    tool.recordButton.hidden=YES;
    tool.inputModeChangeButton=[[UIButton alloc] initWithFrame:CGRectMake(8,8,36,38)];
    tool.expressionButton=[[UIButton alloc] initWithFrame:CGRectMake(288,8,36,38)];
    tool.attachmentButton=[[UIButton alloc] initWithFrame:CGRectMake(334,8,36,38)];
    for (UIView *target in @[tool.fakeTextBackgroundView,input,tool.recordButton,tool.inputModeChangeButton,
                              tool.expressionButton,tool.attachmentButton]) [row addSubview:target];

    UIColor *nativeFill=[UIColor colorWithWhite:.94 alpha:1];
    UIColor *nativeBorder=[UIColor colorWithWhite:.2 alpha:1];
    UIColor *nativeBackdrop=[UIColor colorWithWhite:.82 alpha:1];
    row.backgroundColor=nativeBackdrop;
    input.backgroundColor=nativeFill;
    tool.recordButton.backgroundColor=nativeFill;
    UIImage *idleRecordingImage=[UIImage systemImageNamed:@"native-record-button-white-background"];
    UIImage *pressedRecordingImage=[UIImage systemImageNamed:@"native-record-button-pressed-background"];
    [tool.recordButton setBackgroundImage:idleRecordingImage forState:UIControlStateNormal];
    [tool.recordButton setBackgroundImage:pressedRecordingImage forState:UIControlStateHighlighted];
    UILabel *recordLabel=[[UILabel alloc] initWithFrame:tool.recordButton.bounds];
    recordLabel.text=@"按住 说话";
    [tool.recordButton addSubview:recordLabel];
    input.layer.borderColor=nativeBorder.CGColor;
    input.layer.borderWidth=2;
    InputSet(defaults,@"enabled",@NO);
    InputSet(defaults,@"border.enabled",@YES);
    InputSet(defaults,@"border.width",@3);
    [chat viewWillAppear:NO];
    [tool layoutSubviews];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(VisibleGlass(row).count==0 && input.layer.borderWidth==3);
    Check(!nativeBackdropBlur.hidden && !unrelatedBlur.hidden);

    UIColor *desiredColor=[UIColor colorWithRed:.72 green:.62 blue:.95 alpha:1];
    NSData *archived=[NSKeyedArchiver archivedDataWithRootObject:desiredColor requiringSecureCoding:YES error:NULL];
    Check(archived!=nil);
    [defaults setObject:archived forKey:CSInputTextBackgroundColorKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(CGColorEqualToColor(row.backgroundColor.CGColor,desiredColor.CGColor));
    Check(nativeBackdropBlur.hidden && !unrelatedBlur.hidden);
    Check(nativeBackdropBlur.effect == originalBlur && unrelatedBlur.effect == originalBlur);
    nativeBackdropBlur.hidden = NO;
    [tool layoutSubviews];
    Check(nativeBackdropBlur.hidden && !unrelatedBlur.hidden);
    Check(CGColorEqualToColor(input.backgroundColor.CGColor,nativeFill.CGColor));
    UIView *safeAreaFill=tool.subviews.lastObject;
    Check(safeAreaFill!=row && CGRectEqualToRect(safeAreaFill.frame,CGRectMake(0,80,390,24)));
    Check(!safeAreaFill.userInteractionEnabled && CGColorEqualToColor(safeAreaFill.backgroundColor.CGColor,desiredColor.CGColor));
    [tool bringSubviewToFront:keyboardBackdrop];
    Check(tool.subviews.lastObject == keyboardBackdrop);
    [tool layoutSubviews];
    Check(tool.subviews.lastObject == safeAreaFill && !keyboardBackdrop.hidden);
    [tool setInputMode:1 animated:NO];
    Check(CGColorEqualToColor(row.backgroundColor.CGColor,desiredColor.CGColor));
    Check(CGColorEqualToColor(tool.recordButton.backgroundColor.CGColor,nativeFill.CGColor));
    Check(tool.recordButton.currentBackgroundImage==idleRecordingImage);
    [tool setInputMode:0 animated:NO];

    [defaults setObject:@YES forKey:CSInputTextLiquidGlassEnabledKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    CSTabBarMaterialView *center=GlassAtPoint(row,input.center);
    Check(center && VisibleGlass(row).count==3);
    Check(CGColorEqualToColor(row.backgroundColor.CGColor,desiredColor.CGColor));
    Check(nativeBackdropBlur.hidden && !unrelatedBlur.hidden);
    Check(GlassAtPoint(row,tool.expressionButton.center)==center);
    Check(GlassAtPoint(row,tool.inputModeChangeButton.center)!=center);
    Check(GlassAtPoint(row,tool.attachmentButton.center)!=center);
    Check([row.subviews indexOfObject:center]<[row.subviews indexOfObject:input]);
    Check(input.layer.borderWidth==0 && input.backgroundView.hidden && tool.fakeTextBackgroundView.hidden);
    for (CSTabBarMaterialView *surface in VisibleGlass(row)) {
        Check(!surface.userInteractionEnabled && !surface.contentView.userInteractionEnabled);
        Check([surface hitTest:CGPointMake(10,10) withEvent:nil]==nil);
    }
    for (NSUInteger repeat=0; repeat<8; repeat++) [tool layoutSubviews];
    Check(GlassAtPoint(row,input.center)==center && VisibleGlass(row).count==3);
    Check([input.typedText isEqual:@"正在写的草稿"] && NSEqualRanges(input.selectedRange,NSMakeRange(1,2)));

    [tool setInputMode:1 animated:YES];
    CSTabBarMaterialView *voice=GlassAtPoint(row,tool.recordButton.center);
    CSTabBarMaterialView *emoji=GlassAtPoint(row,tool.expressionButton.center);
    Check(voice && emoji && voice!=emoji && VisibleGlass(row).count==4);
    Check([row.subviews indexOfObject:voice]<[row.subviews indexOfObject:tool.recordButton]);
    Check(tool.recordButton.userInteractionEnabled && [tool.recordButton hitTest:CGPointMake(10,10) withEvent:nil]==tool.recordButton);
    Check(tool.recordButton.currentBackgroundImage==nil);
    Check(tool.fakeTextBackgroundView.hidden);
    Check([recordLabel.text isEqual:@"按住 说话"] && !recordLabel.hidden);
    tool.recordButton.highlighted=YES;
    [tool layoutSubviews];
    Check(tool.recordButton.currentBackgroundImage==pressedRecordingImage);
    tool.recordButton.highlighted=NO;
    Check(tool.recordButton.currentBackgroundImage==nil);
    UIImage *updatedRecordingImage=[UIImage systemImageNamed:@"next-native-record-button-background"];
    UIColor *updatedNativeFill=[UIColor colorWithWhite:.91 alpha:1];
    __block BOOL sampledRecordingFade = NO;
    __weak TestNativeTool *transitioningTool = tool;
    tool.duringRecordingFade = ^{
        TestNativeTool *currentTool = transitioningTool;
        UIButton *recordButton = currentTool.recordButton;
        sampledRecordingFade = YES;
        Check(!recordButton.hidden && recordButton.alpha == 0);
        Check(recordButton.currentBackgroundImage == nil);
        Check(CGColorEqualToColor(recordButton.backgroundColor.CGColor, UIColor.clearColor.CGColor));
        [recordButton setBackgroundImage:updatedRecordingImage forState:UIControlStateNormal];
        recordButton.backgroundColor = updatedNativeFill;
        [currentTool layoutSubviews];
        Check(recordButton.currentBackgroundImage == nil);
        Check(CGColorEqualToColor(recordButton.backgroundColor.CGColor, UIColor.clearColor.CGColor));
    };
    [tool setInputMode:0 animated:YES];
    Check(sampledRecordingFade && tool.recordButton.hidden && tool.recordButton.currentBackgroundImage == nil);
    [tool setInputMode:1 animated:NO];
    Check(tool.recordButton.currentBackgroundImage==nil);
    voice=GlassAtPoint(row,tool.recordButton.center);
    Check(CGColorEqualToColor(row.backgroundColor.CGColor,desiredColor.CGColor));
    CSTestReduceTransparencyEnabled=YES;
    Post(UIAccessibilityReduceTransparencyStatusDidChangeNotification,nil);
    Pump();
    Check(voice.effect==nil && !voice.usingNativeGlass);
    CSTestReduceTransparencyEnabled=NO;
    Post(UIAccessibilityReduceTransparencyStatusDidChangeNotification,nil);
    Pump();
    Check(voice.effect!=nil);

    [defaults setObject:@NO forKey:CSInputTextLiquidGlassEnabledKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(VisibleGlass(row).count==0 && CGColorEqualToColor(tool.recordButton.backgroundColor.CGColor,updatedNativeFill.CGColor));
    Check(tool.recordButton.currentBackgroundImage==updatedRecordingImage);
    tool.recordButton.highlighted=YES;
    Check(tool.recordButton.currentBackgroundImage==pressedRecordingImage);
    tool.recordButton.highlighted=NO;
    Check(CGColorEqualToColor(row.backgroundColor.CGColor,desiredColor.CGColor));
    [tool setInputMode:0 animated:NO];
    Check(input.layer.borderWidth==3);
    Check(CGColorEqualToColor(input.backgroundColor.CGColor,nativeFill.CGColor));
    Check(!input.backgroundView.hidden && !tool.fakeTextBackgroundView.hidden);
    Check([[defaults objectForKey:Key(@"border.width")] integerValue]==3);

    [defaults removeObjectForKey:CSInputTextBackgroundColorKey];
    [defaults setObject:@YES forKey:CSInputTextLiquidGlassEnabledKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(VisibleGlass(row).count==3 && CGColorEqualToColor(row.backgroundColor.CGColor,nativeBackdrop.CGColor));
    Check(safeAreaFill.superview==nil);
    Check(!nativeBackdropBlur.hidden && !unrelatedBlur.hidden);

    nativeBackdropBlur.hidden = YES;
    [defaults setObject:archived forKey:CSInputTextBackgroundColorKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    [defaults removeObjectForKey:CSInputTextBackgroundColorKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(nativeBackdropBlur.hidden && !unrelatedBlur.hidden);
    nativeBackdropBlur.hidden = NO;
    [defaults setObject:archived forKey:CSInputTextBackgroundColorKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(nativeBackdropBlur.hidden && safeAreaFill.superview == tool);

    [tool setInputMode:1 animated:NO];
    [tool.recordButton setBackgroundImage:nil forState:UIControlStateNormal];
    Check(tool.recordButton.currentBackgroundImage==nil);
    [chat viewWillDisappear:NO];
    Check(VisibleGlass(row).count==0 && input.layer.borderWidth==2);
    Check(!nativeBackdropBlur.hidden && !unrelatedBlur.hidden && safeAreaFill.superview == nil);
    Check(CGColorEqualToColor(row.backgroundColor.CGColor, nativeBackdrop.CGColor));
    [defaults removeObjectForKey:CSInputTextBackgroundColorKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(tool.recordButton.currentBackgroundImage==nil && !tool.fakeTextBackgroundView.hidden);
    Check(CGColorEqualToColor(input.layer.borderColor,nativeBorder.CGColor));
    [chat.view removeFromSuperview];
}

static void TestInputToolbarIcons(CountingDefaults *defaults, UIWindow *window) {
    BaseMsgContentViewController *chat = [BaseMsgContentViewController new];
    chat.view = [[UIView alloc] initWithFrame:window.bounds];
    chat.view.testOwner = chat;
    [window addSubview:chat.view];
    MMInputToolView *tool = [[MMInputToolView alloc] initWithFrame:CGRectMake(0, 770, 390, 74)];
    [chat.view addSubview:tool];
    chat.toolView = tool;
    UIView *row = [[UIView alloc] initWithFrame:tool.bounds];
    [tool addSubview:row];
    tool.toolView = row;
    MMGrowTextView *input = [[MMGrowTextView alloc] initWithFrame:CGRectMake(50, 8, 236, 38)];
    TestNativeDictation *dictation = [[TestNativeDictation alloc] initWithFrame:CGRectMake(194, 0, 36, 38)];
    UIColor *backdrop = [UIColor colorWithWhite:.87 alpha:1];
    dictation.iconBackroundView.backgroundColor = backdrop;
    input.dictationIcon = dictation;
    [input addSubview:dictation];
    tool.textView = input;
    tool.recordButton = [[MMTransparentButton alloc] initWithFrame:input.frame];
    tool.recordButton.hidden = YES;
    [tool.recordButton setTitle:@"按住说话" forState:UIControlStateNormal];
    [tool.recordButton setTitle:@"松开结束" forState:UIControlStateHighlighted];
    [tool.recordButton setTitle:@"录音不可用" forState:UIControlStateDisabled];
    tool.inputModeChangeButton = InputIconButton(CGRectMake(8, 8, 36, 38), @"waveform");
    tool.expressionButton = InputIconButton(CGRectMake(288, 8, 36, 38), @"face.smiling");
    tool.attachmentButton = InputIconButton(CGRectMake(334, 8, 36, 38), @"plus.circle");
    UIImage *nativePlus = tool.attachmentButton.currentImage;
    UIImage *nativePressedPlus = [UIImage systemImageNamed:@"highlighted.circle"];
    [tool.attachmentButton setImage:nativePressedPlus forState:UIControlStateHighlighted];
    for (UIView *control in @[input, tool.recordButton, tool.inputModeChangeButton,
                              tool.expressionButton, tool.attachmentButton]) [row addSubview:control];
    [chat viewWillAppear:NO];
    [tool layoutSubviews];
    CGRect modeFrame = tool.inputModeChangeButton.frame;
    CGRect emojiFrame = tool.expressionButton.frame;
    CGRect attachmentFrame = tool.attachmentButton.frame;
    Check(InputButtonDisplayedIconWidth(tool.inputModeChangeButton) == 24);
    Check(InputButtonDisplayedIconWidth(tool.expressionButton) == 24);
    Check(InputButtonDisplayedIconWidth(tool.attachmentButton) == 24);
    Check([tool.attachmentButton.currentImage.sourceImage.path isEqual:@"plus"]);
    Check(tool.attachmentButton.currentImage.renderingMode == UIImageRenderingModeAlwaysOriginal);
    Check(tool.attachmentButton.currentImage.appliedTint != nil);
    Check([[tool.attachmentButton imageForState:UIControlStateHighlighted].sourceImage.path isEqual:@"plus"]);
    Check([tool.expressionButton.currentImage.path isEqual:@"face.smiling"]);
    UIImage *latestNativePlus = [UIImage systemImageNamed:@"plus.circle.fill"];
    [tool.attachmentButton setImage:latestNativePlus forState:UIControlStateNormal];
    Check(latestNativePlus != nativePlus && [tool.attachmentButton.currentImage.sourceImage.path isEqual:@"plus"]);
    Check(dictation.textMaskView.hidden);
    Check(CGColorEqualToColor(dictation.iconBackroundView.backgroundColor.CGColor, UIColor.clearColor.CGColor));
    Check(VisibleGlass(dictation).count == 0);
    CSTabBarMaterialView *sharedGlass = GlassAtPoint(row, input.center);
    Check(sharedGlass && !sharedGlass.userInteractionEnabled);
    CGRect micGlyphFrame = [dictation.staticIcon convertRect:dictation.staticIcon.bounds toView:row];
    Check(CGRectContainsRect(sharedGlass.frame, micGlyphFrame));
    Check(GlassAtPoint(row, tool.expressionButton.center) == sharedGlass);
    CGFloat compactShift = dictation.staticIcon.transform.tx;
    Check(compactShift > 0);
    input.dictationGlyphShiftY = 12;
    [input refreshDictationIconPosition];
    Check(dictation.staticIcon.transform.tx == 0);
    input.dictationGlyphShiftY = -12;
    [input refreshDictationIconPosition];
    Check(dictation.staticIcon.transform.tx == compactShift);
    Check(VisibleGlass(dictation).count == 0);

    // WeChat's microphone can draw a centered image in a view the size of its hit slot.
    UIImageView *emojiGlyph = tool.expressionButton.imageView;
    NSArray<UIImageView *> *paddedGlyphs = @[dictation.staticIcon, dictation.preparingIcon, dictation.activeIcon, emojiGlyph];
    NSMutableArray<NSValue *> *usualGlyphFrames = [NSMutableArray array];
    UIImage *usualEmojiArtwork = emojiGlyph.image;
    CGRect micHitFrame = dictation.iconButton.frame;
    for (UIImageView *glyph in paddedGlyphs) {
        [usualGlyphFrames addObject:[NSValue valueWithCGRect:glyph.frame]];
        UIImage *image = [UIImage systemImageNamed:@"native-padded-glyph"];
        image.size = CGSizeMake(24, 24);
        glyph.image = image;
        glyph.contentMode = UIViewContentModeCenter;
        glyph.transform = CGAffineTransformIdentity;
        glyph.frame = glyph == emojiGlyph ? tool.expressionButton.bounds : micHitFrame;
    }
    CGFloat nativeVisibleGap = CGRectGetMinX(CenteredIconFrame(emojiGlyph, row)) -
                               CGRectGetMaxX(CenteredIconFrame(dictation.staticIcon, row));
    [tool layoutSubviews];
    CGFloat visibleGap = CGRectGetMinX(CenteredIconFrame(emojiGlyph, row)) -
                         CGRectGetMaxX(CenteredIconFrame(dictation.staticIcon, row));
    Check(visibleGap > 0 && visibleGap < nativeVisibleGap);
    Check(CGRectEqualToRect(dictation.iconButton.frame, micHitFrame));
    Check(CGRectEqualToRect(tool.expressionButton.frame, emojiFrame));
    for (NSUInteger index = 0; index < paddedGlyphs.count; index++) {
        UIImageView *glyph = paddedGlyphs[index];
        glyph.image = glyph == emojiGlyph ? usualEmojiArtwork : nil;
        glyph.contentMode = UIViewContentModeScaleToFill;
        glyph.frame = [usualGlyphFrames[index] CGRectValue];
    }
    [tool layoutSubviews];

    CGRect micHitBounds = dictation.iconButton.bounds;
    [dictation.iconButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    Check(dictation.nativeTaps == 1);

    [defaults setObject:@18 forKey:CSInputTextModeIconSizePreference];
    [defaults setObject:@21 forKey:CSInputTextMicrophoneIconSizePreference];
    [defaults setObject:@30 forKey:CSInputTextEmojiIconSizePreference];
    [defaults setObject:@33 forKey:CSInputTextAttachmentIconSizePreference];
    [defaults setObject:@"  按住留言  " forKey:CSInputTextVoicePlaceholderPreference];
    UIColor *sharedColor = [UIColor colorWithRed:.22 green:.47 blue:.68 alpha:.8];
    NSData *sharedColorData = [NSKeyedArchiver archivedDataWithRootObject:sharedColor requiringSecureCoding:YES error:NULL];
    Check(sharedColorData != nil);
    InputSet(defaults, @"enabled", @NO);
    InputSet(defaults, @"fontSize", @23);
    InputSet(defaults, @"bold", @YES);
    InputSet(defaults, @"color", sharedColorData);
    InputSet(defaults, @"alpha", @.35);
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(InputButtonDisplayedIconWidth(tool.inputModeChangeButton) == 18);
    Check(InputButtonDisplayedIconWidth(tool.expressionButton) == 30);
    Check(InputButtonDisplayedIconWidth(tool.attachmentButton) == 33);
    Check(CGRectEqualToRect(tool.inputModeChangeButton.bounds, (CGRect){.size = modeFrame.size}));
    Check(CGRectEqualToRect(tool.expressionButton.bounds, (CGRect){.size = emojiFrame.size}));
    Check(CGRectEqualToRect(tool.attachmentButton.bounds, (CGRect){.size = attachmentFrame.size}));
    Check(CGRectEqualToRect(dictation.iconButton.bounds, micHitBounds));
    for (UIImageView *icon in @[dictation.staticIcon, dictation.preparingIcon, dictation.activeIcon]) {
        Check(CGRectGetWidth([icon convertRect:icon.bounds toView:dictation]) == 21);
    }
    Check([tool.recordButton.currentTitle isEqual:@"按住说话"]);
    [tool setInputMode:1 animated:NO];
    [tool layoutSubviews];
    Check(InputButtonDisplayedIconWidth(tool.inputModeChangeButton) == 18);
    Check(InputButtonDisplayedIconWidth(tool.expressionButton) == 30);
    Check(InputButtonDisplayedIconWidth(tool.attachmentButton) == 33);
    Check(input.hidden);
    Check(VisibleGlass(dictation).count == 0);
    CSTabBarMaterialView *voiceGlass = GlassAtPoint(row, tool.recordButton.center);
    Check(voiceGlass && GlassAtPoint(row, tool.expressionButton.center) != voiceGlass);
    Check(VisibleGlass(row).count == 4);
    Check([tool.recordButton.currentTitle isEqual:@"按住留言"]);
    NSAttributedString *customVoice = tool.recordButton.currentAttributedTitle;
    Check([customVoice.string isEqual:@"按住留言"]);
    UIFont *voiceFont = [customVoice attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL];
    UIColor *voiceColor = [customVoice attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
    Check(voiceFont.lineHeight == 23 && voiceFont.testBold);
    Check(CGColorEqualToColor(voiceColor.CGColor, [sharedColor colorWithAlphaComponent:.35].CGColor));
    [tool.recordButton setTitle:@"原生文字更新" forState:UIControlStateNormal];
    Check([tool.recordButton.currentTitle isEqual:@"按住留言"]);
    tool.recordButton.highlighted = YES;
    Check([tool.recordButton.currentTitle isEqual:@"松开结束"]);
    Check(tool.recordButton.currentAttributedTitle == nil);
    tool.recordButton.highlighted = NO;
    Check([tool.recordButton.currentAttributedTitle isEqual:customVoice]);
    tool.recordButton.enabled = NO;
    Check([tool.recordButton.currentTitle isEqual:@"录音不可用"]);
    Check(tool.recordButton.currentAttributedTitle == nil);
    tool.recordButton.enabled = YES;
    Check([tool.recordButton.currentAttributedTitle isEqual:customVoice]);
    NSAttributedString *nativeVoice = [[NSAttributedString alloc] initWithString:@"原生主题更新"
                                                                      attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:19]}];
    [tool.recordButton setAttributedTitle:nativeVoice forState:UIControlStateNormal];
    Check([tool.recordButton.currentAttributedTitle isEqual:customVoice]);

    for (NSString *key in CSInputTextIconSizePreferences()) [defaults removeObjectForKey:key];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(InputButtonDisplayedIconWidth(tool.inputModeChangeButton) == 24);
    Check(InputButtonDisplayedIconWidth(tool.expressionButton) == 24);
    Check(InputButtonDisplayedIconWidth(tool.attachmentButton) == 24);
    customVoice = tool.recordButton.currentAttributedTitle;
    Check([customVoice.string isEqual:@"按住留言"]);
    NSAttributedString *nativeVoiceDuringFade = [[NSAttributedString alloc] initWithString:@"淡出时的主题文字"
                                                                                  attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:18]}];
    __block BOOL sampledTitleFade = NO;
    __weak TestNativeTool *transitioningTool = tool;
    tool.duringRecordingFade = ^{
        UIButton *recordButton = transitioningTool.recordButton;
        sampledTitleFade = YES;
        Check(!recordButton.hidden && recordButton.alpha == 0);
        Check([recordButton.currentTitle isEqual:@"按住留言"]);
        Check([recordButton.currentAttributedTitle isEqual:customVoice]);
        [recordButton setTitle:@"淡出时的原生文字" forState:UIControlStateNormal];
        [recordButton setAttributedTitle:nativeVoiceDuringFade forState:UIControlStateNormal];
        Check([recordButton.currentTitle isEqual:@"按住留言"]);
        Check([recordButton.currentAttributedTitle isEqual:customVoice]);
    };
    [tool setInputMode:0 animated:YES];
    Check(sampledTitleFade && tool.recordButton.hidden);
    Check([tool.recordButton.currentTitle isEqual:@"按住留言"]);
    Check([tool.recordButton.currentAttributedTitle isEqual:customVoice]);
    [tool setInputMode:1 animated:NO];
    Check([tool.recordButton.currentTitle isEqual:@"按住留言"]);
    [tool setInputMode:0 animated:NO];
    [defaults removeObjectForKey:CSInputTextVoicePlaceholderPreference];
    [defaults setObject:@NO forKey:CSInputTextLiquidGlassEnabledKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check([tool.recordButton.currentTitle isEqual:@"淡出时的原生文字"]);
    Check([tool.recordButton.currentAttributedTitle isEqual:nativeVoiceDuringFade]);
    Check(tool.attachmentButton.currentImage == latestNativePlus);
    Check([tool.attachmentButton imageForState:UIControlStateHighlighted] == nativePressedPlus);
    [tool setInputMode:0 animated:NO];
    Check(!dictation.textMaskView.hidden);
    Check(dictation.iconBackroundView.backgroundColor == backdrop);
    Check(VisibleGlass(dictation).count == 0);
    Check(CGRectGetWidth([dictation.staticIcon convertRect:dictation.staticIcon.bounds toView:dictation]) == 24);
    [dictation.iconButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    Check(dictation.nativeTaps == 2);
    [chat viewWillDisappear:NO];
    [chat.view removeFromSuperview];
}

static void TestInputDimensions(CountingDefaults *defaults, UIWindow *window) {
    Check([CSInputTextWidthPercentKey isEqual:Key(@"dimensions.widthPercent")]);
    Check([CSInputTextBaseHeightKey isEqual:Key(@"dimensions.baseHeight")]);
    BaseMsgContentViewController *chat = [BaseMsgContentViewController new];
    chat.view = [[UIView alloc] initWithFrame:window.bounds];
    chat.view.testOwner = chat;
    [window addSubview:chat.view];

    MMInputToolView *tool = [[MMInputToolView alloc] initWithFrame:CGRectMake(0, 740, 390, 104)];
    [chat.view addSubview:tool];
    UIView *toolbar = [[UIView alloc] initWithFrame:tool.bounds];
    [tool addSubview:toolbar];
    tool.toolView = toolbar;
    UIView *row = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 50)];
    [toolbar addSubview:row];
    tool.toolPanelView = row;
    tool.nativeBottomInset = 24;
    CGRect nativeFrame = CGRectMake(50, 8, 236, 40);
    tool.nativeInputWidth = CGRectGetWidth(nativeFrame);
    MMGrowTextView *input = [[MMGrowTextView alloc] initWithFrame:nativeFrame];
    input.textViewOriginHeight = 38;
    input.textViewMinHeight = 40;
    input.typedText = @"草稿保留";
    input.selectedRange = NSMakeRange(1, 1);
    tool.textView = input;
    tool.recordButton = [[MMTransparentButton alloc] initWithFrame:CGRectMake(50, 8, 236, 38)];
    tool.recordButton.hidden = YES;
    tool.inputModeChangeButton = [[UIButton alloc] initWithFrame:CGRectMake(8, 8, 36, 38)];
    tool.expressionButton = [[UIButton alloc] initWithFrame:CGRectMake(288, 8, 36, 38)];
    tool.attachmentButton = [[UIButton alloc] initWithFrame:CGRectMake(334, 8, 36, 38)];
    for (UIView *target in @[input, tool.recordButton, tool.inputModeChangeButton,
                             tool.expressionButton, tool.attachmentButton]) [row addSubview:target];
    CGRect modeButtonFrame = tool.inputModeChangeButton.frame;
    CGRect expressionFrame = tool.expressionButton.frame;
    CGRect attachmentFrame = tool.attachmentButton.frame;
    [chat viewWillAppear:NO];
    [tool updateToolViewHeight:NO];
    Check([tool getDefaultTextViewHeight] == 38 && CGRectEqualToRect(input.frame, nativeFrame));
    Check(CGRectGetHeight(row.frame) == 52 && CGRectGetHeight(toolbar.frame) == 76);

    [defaults setObject:@75 forKey:CSInputTextWidthPercentKey];
    [defaults setObject:@52 forKey:CSInputTextBaseHeightKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    [tool updateToolViewHeight:NO];
    Check([tool getDefaultTextViewHeight] == 38 && input.textViewMinHeight == 52);
    Check(input.textViewOriginHeight == 52 && input.nativeAdjustments > 0);
    Check(CGRectGetWidth(input.frame) == 177 && CGRectGetHeight(input.frame) == 52);
    Check(CGRectGetHeight(row.frame) == 64 && CGRectGetHeight(toolbar.frame) == 88);
    Check(CGRectGetMidX(input.frame) == CGRectGetMidX(nativeFrame));
    Check(CGRectEqualToRect(tool.inputModeChangeButton.frame, modeButtonFrame));
    Check(CGRectEqualToRect(tool.expressionButton.frame, expressionFrame));
    Check(CGRectEqualToRect(tool.attachmentButton.frame, attachmentFrame));
    CSTabBarMaterialView *typingGlass = GlassAtPoint(row, input.center);
    Check(typingGlass && CGRectEqualToRect(typingGlass.frame, input.frame));

    CGRect customFrame = input.frame;
    for (NSUInteger repeat = 0; repeat < 10; repeat++) [tool layoutSubviews];
    Check(CGRectEqualToRect(input.frame, customFrame));
    Check([input.typedText isEqual:@"草稿保留"] && NSEqualRanges(input.selectedRange, NSMakeRange(1, 1)));

    tool.extraLineHeight = 28;
    [tool updateToolViewHeight:YES];
    Check(CGRectGetWidth(input.frame) == 177 && CGRectGetHeight(input.frame) == 80);
    Check(CGRectGetHeight(row.frame) == 92 && CGRectGetHeight(toolbar.frame) == 116);
    Check(CGRectEqualToRect(typingGlass.frame, input.frame));
    [tool setInputMode:1 animated:YES];
    Check(CGRectGetWidth(tool.recordButton.frame) == 177 && CGRectGetHeight(tool.recordButton.frame) == 52);
    Check(CGRectGetHeight(row.frame) == 64 && CGRectGetHeight(toolbar.frame) == 88);
    __block NSUInteger resizeCallbacks = 0;
    [tool updateToolViewHeight:YES withAnimationBlock:^{
        resizeCallbacks++;
        Check(CGRectGetHeight(row.frame) == 64 && CGRectGetHeight(toolbar.frame) == 88);
    }];
    Check(resizeCallbacks == 1);
    tool.positionMode = 1;
    [tool updateToolViewHeight:NO];
    Check(CGRectGetHeight(row.frame) == 64 && CGRectGetHeight(toolbar.frame) == 74);
    tool.positionMode = 0;
    [tool updateToolViewHeight:NO];
    Check(CGRectGetHeight(row.frame) == 64 && CGRectGetHeight(toolbar.frame) == 88);
    CSTabBarMaterialView *voiceGlass = GlassAtPoint(row, tool.recordButton.center);
    Check(voiceGlass && CGRectEqualToRect(voiceGlass.frame, tool.recordButton.frame));
    [tool setInputMode:0 animated:YES];
    Check(CGRectGetWidth(input.frame) == 177 && CGRectGetHeight(input.frame) == 80);
    Check(CGRectGetHeight(row.frame) == 92 && CGRectGetHeight(toolbar.frame) == 116);

    tool.nativeInputWidth = 208;
    [tool updateToolViewHeight:NO];
    Check(CGRectGetWidth(input.frame) == 156 && CGRectGetHeight(input.frame) == 80);
    NSUInteger adjustments = input.nativeAdjustments;
    [defaults setObject:@32 forKey:CSInputTextBaseHeightKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    [tool updateToolViewHeight:NO];
    Check([tool getDefaultTextViewHeight] == 38 && input.textViewMinHeight == 32);
    Check(input.textViewOriginHeight == 32 && input.nativeAdjustments > adjustments);
    Check(CGRectGetWidth(input.frame) == 156 && CGRectGetHeight(input.frame) == 60);
    Check(CGRectGetHeight(row.frame) == 72 && CGRectGetHeight(toolbar.frame) == 96);
    [tool setInputMode:1 animated:NO];
    Check(CGRectGetHeight(row.frame) == 44 && CGRectGetHeight(toolbar.frame) == 68);
    Check(CGRectGetHeight(tool.recordButton.frame) == 32);
    [tool setInputMode:0 animated:NO];

    [defaults removeObjectForKey:CSInputTextWidthPercentKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check(CGRectEqualToRect(input.frame, CGRectMake(50, 8, 208, 60)));

    adjustments = input.nativeAdjustments;
    [defaults removeObjectForKey:CSInputTextBaseHeightKey];
    CSInputTextStylePreferencesChanged();
    Pump();
    Check([tool getDefaultTextViewHeight] == 38 && input.textViewMinHeight == 40);
    Check(input.textViewOriginHeight == 38 && input.nativeAdjustments > adjustments);
    Check(CGRectEqualToRect(input.frame, CGRectMake(50, 8, 208, 68)));
    Check(CGRectGetHeight(row.frame) == 80 && CGRectGetHeight(toolbar.frame) == 104);
    [tool setInputMode:1 animated:NO];
    Check(CGRectGetHeight(row.frame) == 50 && CGRectGetHeight(toolbar.frame) == 74);
    Check(CGRectGetHeight(tool.recordButton.frame) == 38);
    [chat viewWillDisappear:NO];
    [chat.view removeFromSuperview];
}

int main(void) { @autoreleasepool {
    Method thermalMethod=class_getInstanceMethod(NSProcessInfo.processInfo.class,@selector(thermalState));IMP thermalOriginal=method_setImplementation(thermalMethod,(IMP)TestThermal);
    Method decode=class_getClassMethod(NSKeyedUnarchiver.class,@selector(unarchivedObjectOfClass:fromData:error:));decodeOriginal=method_setImplementation(decode,(IMP)CountDecode);
    CountingDefaults *avatarDefaults=[CountingDefaults new],*inputDefaults=[CountingDefaults new];
    UIWindow *window=[[UIWindow alloc] initWithFrame:CGRectMake(0,0,390,844)];window.windowScene=[UIWindowScene new];
    TestAvatars(avatarDefaults,window);TestInputs(inputDefaults,window);TestInputGlass(inputDefaults,window);
    TestInputDimensions(inputDefaults,window);
    TestInputToolbarIcons(inputDefaults,window);
    method_setImplementation(thermalMethod,thermalOriginal);method_setImplementation(decode,decodeOriginal);
    printf("PASS: %lu avatar/input production runtime + extracted hook checks; 20,000 avatar updates and 30,000 input callbacks without repeated hot-path reads/rebuilds/writes; host doubles only\n",(unsigned long)checks);
} return 0; }
