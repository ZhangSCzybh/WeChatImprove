#import "CSInputTextPreviewView.h"
#import "CSInputTextStyle.h"
#import "CSInputTextDimensions.h"
#import "CSTabBarMaterialView.h"
#import <math.h>

static double CSInputPreviewNumber(NSUserDefaults *defaults, NSString *suffix, double fallback) {
    id value=[defaults objectForKey:[@"com.wechat.enhance.inputText." stringByAppendingString:suffix]];
    double number=[value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
    return isfinite(number) ? number : fallback;
}

static CGRect CSInputPreviewCenteredRect(CGFloat centerX, CGFloat centerY, CGFloat width, CGFloat height) {
    return CGRectMake(centerX-width/2,centerY-height/2,width,height);
}

// The native chat bar owns these icons. Draw small, inert samples
// rather than using SF Symbols with different silhouettes and proportions.
static UIImage *CSInputPreviewToolbarIcon(NSUInteger kind, BOOL drawsOutline) {
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(28,28)];
    UIImage *image=[renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [UIColor.blackColor setStroke];
        [UIColor.blackColor setFill];
        if (drawsOutline) {
            UIBezierPath *outline=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(1,1,26,26)];
            outline.lineWidth=1.5;
            [outline stroke];
        }
        UIBezierPath *detail=[UIBezierPath bezierPath];
        detail.lineWidth=1.5;
        detail.lineCapStyle=kCGLineCapRound;
        detail.lineJoinStyle=kCGLineJoinRound;
        if (kind==0) {
            UIBezierPath *speaker=[UIBezierPath bezierPath];
            [speaker moveToPoint:CGPointMake(7.5,12)];
            [speaker addLineToPoint:CGPointMake(10,9.5)];
            [speaker addLineToPoint:CGPointMake(10,18.5)];
            [speaker addLineToPoint:CGPointMake(7.5,16)];
            [speaker closePath];
            [speaker fill];
            [detail moveToPoint:CGPointMake(13,10)];
            [detail addCurveToPoint:CGPointMake(13,18) controlPoint1:CGPointMake(16.5,12) controlPoint2:CGPointMake(16.5,16)];
            [detail moveToPoint:CGPointMake(16,7)];
            [detail addCurveToPoint:CGPointMake(16,21) controlPoint1:CGPointMake(22,11) controlPoint2:CGPointMake(22,17)];
        } else if (kind==1) {
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.4,8.5,3,3.6)] fill];
            [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(16.6,8.5,3,3.6)] fill];
            [detail moveToPoint:CGPointMake(6.8,15)];
            [detail addLineToPoint:CGPointMake(21.2,15)];
            [detail addCurveToPoint:CGPointMake(6.8,15) controlPoint1:CGPointMake(20,25) controlPoint2:CGPointMake(8,25)];
            [detail closePath];
        } else if (kind==2) {
            CGFloat inset=drawsOutline ? 7 : 5;
            [detail moveToPoint:CGPointMake(14,inset)];
            [detail addLineToPoint:CGPointMake(14,28-inset)];
            [detail moveToPoint:CGPointMake(inset,14)];
            [detail addLineToPoint:CGPointMake(28-inset,14)];
        } else {
            for (NSUInteger row=0;row<2;row++) {
                for (NSUInteger column=0;column<4;column++) {
                    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(7.9+column*3.5,9.6+row*4,1.8,1.8)] fill];
                }
            }
            [detail moveToPoint:CGPointMake(10,18.8)];
            [detail addLineToPoint:CGPointMake(18,18.8)];
        }
        [detail stroke];
    }];
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

@interface CSInputTextPreviewView ()
@property(nonatomic, strong) UIView *toolbar, *input;
@property(nonatomic, strong) UILabel *placeholderLabel;
@property(nonatomic, strong) UIImageView *voice, *emoji, *plus, *microphone;
@property(nonatomic, strong) UIImage *voiceIcon, *keyboardIcon, *plusIcon, *glassPlusIcon;
@property(nonatomic, strong) UISegmentedControl *mode;
@property(nonatomic, strong) CSTabBarMaterialView *inputGlass, *voiceGlass, *emojiGlass, *plusGlass;
@property(nonatomic, strong) UIColor *defaultBackgroundColor, *defaultInputColor;
@property(nonatomic, strong) UIColor *previewBorderColor, *customTextColor;
@property(nonatomic, strong) UIFont *previewFont, *customFont;
@property(nonatomic, copy) NSString *typingText, *voiceText;
@property(nonatomic) CGFloat previewRadius, previewBorderWidth;
@property(nonatomic) CGFloat widthPercent, baseHeight;
@property(nonatomic) CGFloat modeIconSize, microphoneIconSize, emojiIconSize, attachmentIconSize;
@property(nonatomic) BOOL liquidGlassEnabled, roundedCorners, customTypingEnabled;
@end

@implementation CSInputTextPreviewView
- (instancetype)initWithFrame:(CGRect)frame {
    self=[super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled=NO;
        self.isAccessibilityElement=YES;
        self.accessibilityLabel=@"文本占位预览，示例输入框不可编辑";
        self.defaultBackgroundColor=[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return [UIColor colorWithWhite:traits.userInterfaceStyle==UIUserInterfaceStyleDark ? .10 : .965 alpha:1];
        }];
        self.backgroundColor=self.defaultBackgroundColor;
        self.toolbar=[UIView new];
        self.toolbar.userInteractionEnabled=NO;
        [self addSubview:self.toolbar];
        self.input=[UIView new];
        self.defaultInputColor=[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
            return [UIColor colorWithWhite:traits.userInterfaceStyle==UIUserInterfaceStyleDark ? .18 : 1 alpha:1];
        }];
        self.input.backgroundColor=self.defaultInputColor;
        self.input.clipsToBounds=YES;
        [self.toolbar addSubview:self.input];
        self.placeholderLabel=[UILabel new];
        self.placeholderLabel.numberOfLines=2;
        self.placeholderLabel.textAlignment=NSTextAlignmentCenter;
        self.previewFont=[UIFont systemFontOfSize:15];
        self.previewRadius=5;
        [self.input addSubview:self.placeholderLabel];
        NSMutableArray<UIImageView *> *icons=[NSMutableArray array];
        for (NSUInteger kind=0;kind<3;kind++) {
            UIImageView *icon=[[UIImageView alloc] initWithImage:CSInputPreviewToolbarIcon(kind,YES)];
            icon.tintColor=UIColor.labelColor;
            icon.contentMode=UIViewContentModeScaleAspectFit;
            [self.toolbar addSubview:icon];
            [icons addObject:icon];
        }
        self.voice=icons[0]; self.emoji=icons[1]; self.plus=icons[2];
        self.voiceIcon=self.voice.image;
        self.keyboardIcon=CSInputPreviewToolbarIcon(3,YES);
        self.plusIcon=self.plus.image;
        self.glassPlusIcon=CSInputPreviewToolbarIcon(2,NO);
        self.microphone=[UIImageView new];
        self.microphone.contentMode=UIViewContentModeScaleAspectFit;
        self.microphone.hidden=YES;
        [self.toolbar addSubview:self.microphone];
        self.mode=[[UISegmentedControl alloc] initWithItems:@[@"打字", @"语音"]];
        self.mode.selectedSegmentIndex=0;
        self.mode.accessibilityLabel=@"输入栏预览模式";
        self.mode.hidden=YES;
        [self.mode addTarget:self action:@selector(previewModeChanged) forControlEvents:UIControlEventValueChanged];
        [self addSubview:self.mode];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(materialEnvironmentChanged:)
            name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    }
    return self;
}

- (void)materialEnvironmentChanged:(__unused NSNotification *)notification {
    if (NSThread.isMainThread) [self setNeedsLayout];
    else dispatch_async(dispatch_get_main_queue(), ^{ [self setNeedsLayout]; });
}

- (CSTabBarMaterialView *)addMaterialUnderView:(UIView *)view {
    CSTabBarMaterialView *material=[CSTabBarMaterialView new];
    [view.superview insertSubview:material belowSubview:view];
    return material;
}

- (void)reloadWithDefaults:(NSUserDefaults *)defaults textColor:(UIColor *)textColor borderColor:(UIColor *)borderColor
           backgroundColor:(UIColor *)backgroundColor {
    self.customTypingEnabled=[defaults boolForKey:@"com.wechat.enhance.inputText.enabled"];
    self.roundedCorners=[defaults boolForKey:@"com.wechat.enhance.inputText.roundedCorners"];
    self.liquidGlassEnabled=[defaults boolForKey:CSInputTextLiquidGlassEnabledKey];
    self.widthPercent=CSInputTextWidthPercent([defaults objectForKey:CSInputTextWidthPercentKey]);
    self.baseHeight=CSInputTextBaseHeight([defaults objectForKey:CSInputTextBaseHeightKey]);
    self.modeIconSize=CSInputTextIconSize([defaults objectForKey:CSInputTextModeIconSizeKey]);
    self.microphoneIconSize=CSInputTextIconSize([defaults objectForKey:CSInputTextMicrophoneIconSizeKey]);
    self.emojiIconSize=CSInputTextIconSize([defaults objectForKey:CSInputTextEmojiIconSizeKey]);
    self.attachmentIconSize=CSInputTextIconSize([defaults objectForKey:CSInputTextAttachmentIconSizeKey]);
    self.voiceText=CSInputTextVoicePlaceholder([defaults objectForKey:CSInputTextVoicePlaceholderKey]);
    BOOL bordered=[defaults boolForKey:@"com.wechat.enhance.inputText.border.enabled"];
    CGFloat radius=CSInputPreviewNumber(defaults,@"cornerRadius",18);
    CGFloat borderWidth=CSInputPreviewNumber(defaults,@"border.width",1);
    CGFloat fontSize=CSInputPreviewNumber(defaults,@"fontSize",15);
    CGFloat alpha=MIN(1,MAX(0,CSInputPreviewNumber(defaults,@"alpha",.5)));
    if (radius<=0) radius=18;
    if (borderWidth<=0) borderWidth=1;
    if (fontSize<=0) fontSize=15;
    self.previewRadius=self.roundedCorners ? radius : 5;
    self.previewBorderWidth=bordered && !self.liquidGlassEnabled ? borderWidth : 0;
    self.previewBorderColor=borderColor ?: UIColor.systemGrayColor;
    self.input.layer.borderColor=[self.previewBorderColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.input.backgroundColor=self.liquidGlassEnabled ? UIColor.clearColor : self.defaultInputColor;
    self.backgroundColor=backgroundColor ?: self.defaultBackgroundColor;
    id content=[defaults objectForKey:@"com.wechat.enhance.inputText.content"];
    self.typingText=self.customTypingEnabled ? ([content isKindOfClass:NSString.class] && [content length] ? content : @"我爱你呀") : @"输入消息…";
    self.customTextColor=[(textColor ?: UIColor.grayColor) colorWithAlphaComponent:alpha];
    BOOL bold=[defaults boolForKey:@"com.wechat.enhance.inputText.bold"];
    self.customFont=bold ? [UIFont boldSystemFontOfSize:fontSize] : [UIFont systemFontOfSize:fontSize];
    self.mode.hidden=!self.showsModeSelector;
    self.isAccessibilityElement=!self.showsModeSelector;
    self.toolbar.isAccessibilityElement=self.showsModeSelector;
    self.userInteractionEnabled=self.showsModeSelector;
    if (self.liquidGlassEnabled && !self.inputGlass) {
        self.inputGlass=[self addMaterialUnderView:self.input];
        self.voiceGlass=[self addMaterialUnderView:self.voice];
        self.emojiGlass=[self addMaterialUnderView:self.emoji];
        self.plusGlass=[self addMaterialUnderView:self.plus];
    }
    [self previewModeChanged];
}

- (BOOL)showsModeSelector {
    return self.liquidGlassEnabled || self.widthPercent>0 || self.baseHeight>0 || self.hasCustomIconSize || self.voiceText.length>0;
}

- (BOOL)hasCustomIconSize {
    return self.modeIconSize>0 || self.microphoneIconSize>0 || self.emojiIconSize>0 || self.attachmentIconSize>0;
}

- (CGFloat)preferredRowHeight {
    return (self.showsModeSelector ? 154 : 128)+ceil(MAX(0,self.baseHeight-36));
}

- (void)previewModeChanged {
    BOOL speech=self.showsModeSelector && self.mode.selectedSegmentIndex==1;
    self.voice.image=speech ? self.keyboardIcon : self.voiceIcon;
    self.plus.image=self.liquidGlassEnabled ? self.glassPlusIcon : self.plusIcon;
    self.microphone.hidden=!(self.liquidGlassEnabled || (!speech && self.hasCustomIconSize));
    self.microphone.image=[UIImage systemImageNamed:speech ? @"speaker.wave.2" : @"mic"];
    self.microphone.tintColor=speech ? UIColor.labelColor : UIColor.secondaryLabelColor;
    self.placeholderLabel.numberOfLines=speech ? 1 : 2;
    self.placeholderLabel.text=speech ? (self.voiceText ?: @"按住 说话") : self.typingText;
    BOOL customText=speech ? self.voiceText.length>0 : self.customTypingEnabled;
    self.placeholderLabel.textColor=customText ? self.customTextColor : (speech ? UIColor.labelColor : UIColor.placeholderTextColor);
    self.previewFont=customText ? self.customFont : [UIFont systemFontOfSize:15 weight:speech ? UIFontWeightMedium : UIFontWeightRegular];
    self.inputGlass.hidden=!self.liquidGlassEnabled;
    self.voiceGlass.hidden=!self.liquidGlassEnabled;
    self.plusGlass.hidden=!self.liquidGlassEnabled;
    self.toolbar.accessibilityLabel=speech ? @"按住说话预览" : @"打字输入栏预览";
    self.toolbar.accessibilityValue=self.placeholderLabel.text;
    self.accessibilityValue=self.placeholderLabel.text;
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    self.input.layer.borderColor=[self.previewBorderColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    [self setNeedsLayout];
}

- (void)layoutMaterial:(CSTabBarMaterialView *)material frame:(CGRect)frame radius:(CGFloat)radius {
    if (material.hidden) return;
    material.frame=frame;
    [material applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:radius traitCollection:self.traitCollection];
}

- (void)layoutIcon:(UIImageView *)icon glass:(CSTabBarMaterialView *)glass centerX:(CGFloat)centerX centerY:(CGFloat)centerY
              size:(CGFloat)size diameter:(CGFloat)diameter scale:(CGFloat)scale {
    icon.frame=CSInputPreviewCenteredRect(centerX,centerY,size*scale,size*scale);
    CGFloat scaledDiameter=diameter*scale;
    [self layoutMaterial:glass frame:CSInputPreviewCenteredRect(centerX,centerY,scaledDiameter,scaledDiameter) radius:scaledDiameter/2];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width=CGRectGetWidth(self.bounds), height=CGRectGetHeight(self.bounds);
    if (width<=0 || height<=0) return;
    CGFloat windowWidth=CGRectGetWidth(self.window.bounds);
    CGFloat referenceWidth=MAX(240,MAX(width,windowWidth>0 ? windowWidth : CGRectGetWidth(UIScreen.mainScreen.bounds)));
    BOOL speech=self.showsModeSelector && self.mode.selectedSegmentIndex==1;
    CGFloat inputHeight=self.baseHeight>0 ? self.baseHeight : 36;
    CGFloat referenceHeight=inputHeight+14;
    CGFloat selectorSpace=self.showsModeSelector ? 36 : 0;
    CGFloat scale=MIN(1,MIN(width/referenceWidth,MAX(0,height-selectorSpace)/referenceHeight));
    CGFloat toolbarWidth=referenceWidth*scale, toolbarHeight=referenceHeight*scale;
    CGFloat top=MAX(0,(height-selectorSpace-toolbarHeight)/2);
    if (self.showsModeSelector) {
        CGFloat selectorWidth=MIN(width,156);
        self.mode.frame=CGRectMake((width-selectorWidth)/2,top,selectorWidth,28);
    }
    self.toolbar.frame=CGRectMake((width-toolbarWidth)/2,top+selectorSpace,toolbarWidth,toolbarHeight);
    CGFloat centerY=toolbarHeight/2;
    CGFloat availableWidth=referenceWidth-136;
    CGFloat inputWidth=availableWidth*(self.widthPercent>0 ? self.widthPercent/100 : 1);
    CGFloat inputLeft=48+(availableWidth-inputWidth)/2;
    CGFloat emojiLeft=referenceWidth-78;
    BOOL groupEmoji=self.liquidGlassEnabled && !speech && emojiLeft-inputLeft-inputWidth<=12;
    self.emojiGlass.hidden=!self.liquidGlassEnabled || groupEmoji;
    if (groupEmoji) {
        emojiLeft=referenceWidth-84;
        inputWidth=referenceWidth-48-inputLeft;
    }
    self.input.frame=CGRectMake(inputLeft*scale,7*scale,inputWidth*scale,inputHeight*scale);
    CGFloat radius=self.liquidGlassEnabled && !self.roundedCorners ? MIN(22,inputHeight/2) : self.previewRadius;
    self.input.layer.cornerRadius=radius*scale;
    self.input.layer.borderWidth=self.previewBorderWidth*scale;
    if (scale<=0) return;
    CGFloat modeSize=self.modeIconSize ?: 28;
    CGFloat emojiSize=self.emojiIconSize ?: 28;
    CGFloat attachmentSize=self.attachmentIconSize ?: 28;
    if (groupEmoji) emojiSize=MIN(emojiSize,inputHeight-2);
    [self layoutIcon:self.voice glass:self.voiceGlass centerX:24*scale centerY:centerY
                size:modeSize diameter:36 scale:scale];
    [self layoutIcon:self.emoji glass:self.emojiGlass centerX:(emojiLeft+14)*scale centerY:centerY
                size:emojiSize diameter:36 scale:scale];
    [self layoutIcon:self.plus glass:self.plusGlass centerX:(referenceWidth-24)*scale centerY:centerY
                size:attachmentSize diameter:36 scale:scale];
    CGRect textFrame=CGRectInset(self.input.bounds,8*scale,3*scale);
    self.placeholderLabel.font=[self.previewFont fontWithSize:self.previewFont.pointSize*scale];
    [self layoutMaterial:self.inputGlass frame:self.input.frame radius:radius*scale];
    if (speech && self.liquidGlassEnabled) {
        CGFloat iconSize=16*scale;
        CGFloat labelWidth=ceil([self.placeholderLabel.text sizeWithAttributes:@{NSFontAttributeName:self.placeholderLabel.font}].width)+2;
        CGFloat iconSpace=iconSize+5*scale;
        self.microphone.hidden=labelWidth+iconSpace>CGRectGetWidth(textFrame);
        if (!self.microphone.hidden) {
            CGFloat center=CGRectGetWidth(self.input.bounds)/2;
            textFrame.origin.x=center-(labelWidth+iconSpace)/2+iconSpace;
            textFrame.size.width=labelWidth;
            self.microphone.frame=CGRectMake(CGRectGetMinX(self.input.frame)+textFrame.origin.x-iconSpace,
                                           centerY-iconSize/2,iconSize,iconSize);
        }
    } else if (!speech && (self.liquidGlassEnabled || self.hasCustomIconSize)) {
        CGFloat micSize=MIN(self.microphoneIconSize ?: 18,inputHeight-4)*scale;
        CGSize imageSize=self.microphone.image.size;
        CGFloat aspectScale=micSize/MAX(1,MAX(imageSize.width,imageSize.height));
        CGFloat micWidth=imageSize.width*aspectScale, micHeight=imageSize.height*aspectScale;
        CGFloat micRight=groupEmoji ? CGRectGetMinX(self.emoji.frame)-6*scale : CGRectGetMaxX(self.input.frame)-8*scale;
        CGFloat micCenter=micRight-micWidth/2;
        self.microphone.hidden=NO;
        self.microphone.frame=CSInputPreviewCenteredRect(micCenter,centerY,micWidth,micHeight);
        textFrame.size.width=MAX(0,CGRectGetMinX(self.microphone.frame)-CGRectGetMinX(self.input.frame)-15*scale);
    }
    self.placeholderLabel.frame=textFrame;
}
@end
