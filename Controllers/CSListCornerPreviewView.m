#import "CSListCornerPreviewView.h"
#import "CSListCornerRenderer.h"
#import <math.h>

@interface CSListCornerPreviewView ()
@property(nonatomic, strong) CSListCornerSnapshot *configuration;
@property(nonatomic, strong) UIColor *pendingColor;
@property(nonatomic) CSListCornerColorRole pendingRole;
@property(nonatomic) UIUserInterfaceStyle pendingStyle;
@end

@implementation CSListCornerPreviewView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        self.opaque=NO;
        self.clipsToBounds=YES;
        self.layer.cornerRadius=12;
        self.userInteractionEnabled=NO;
        self.isAccessibilityElement=YES;
        self.accessibilityLabel=@"列表圆角预览，置顶会话与普通会话均为示例";
        self.contentMode=UIViewContentModeRedraw;
    }
    return self;
}

- (void)configureWithSnapshot:(CSListCornerSnapshot *)snapshot {
    self.configuration=snapshot;
    self.pendingColor=nil;
    [self setNeedsDisplay];
}

- (void)previewColor:(UIColor *)color role:(CSListCornerColorRole)role style:(UIUserInterfaceStyle)style {
    self.pendingColor=color;
    self.pendingRole=role;
    self.pendingStyle=style;
    [self setNeedsDisplay];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self setNeedsDisplay];
}

- (void)drawText:(NSString *)text rect:(CGRect)rect font:(UIFont *)font color:(UIColor *)color {
    NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];
    paragraph.lineBreakMode=NSLineBreakByTruncatingTail;
    [text drawInRect:rect withAttributes:@{NSFontAttributeName:font,
        NSForegroundColorAttributeName:color, NSParagraphStyleAttributeName:paragraph}];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CSListCornerSnapshot *configuration=self.configuration;
    CGFloat canvasWidth=CGRectGetWidth(self.bounds), canvasHeight=CGRectGetHeight(self.bounds);
    if (!configuration || canvasWidth<=0 || canvasHeight<=0) return;
    UIUserInterfaceStyle style=self.pendingColor ? self.pendingStyle : self.traitCollection.userInterfaceStyle;
    [CSListCornerCanvasColorForStyle(style) setFill];
    UIRectFill(self.bounds);

    CGFloat referenceWidth=CGRectGetWidth(self.window.bounds);
    if (!isfinite(referenceWidth) || referenceWidth<=0) referenceWidth=canvasWidth;
    CGFloat left=configuration.leftMargin, right=configuration.rightMargin;
    CGFloat pinnedGap=configuration.pinnedGap, normalGap=configuration.normalGap;
    CGFloat rowHeight=64, sampleHeight=pinnedGap+normalGap+rowHeight*2;
    CGFloat scale=MIN(1,MIN(canvasWidth/referenceWidth,canvasHeight/sampleHeight));
    CGFloat rowWidth=MAX(1,referenceWidth-left-right);
    CGContextRef context=UIGraphicsGetCurrentContext();
    if (!context || scale<=0) return;
    CGContextSaveGState(context);
    CGContextTranslateCTM(context,(canvasWidth-referenceWidth*scale)/2,(canvasHeight-sampleHeight*scale)/2);
    CGContextScaleCTM(context,scale,scale);

    UITraitCollection *traits=[UITraitCollection traitCollectionWithUserInterfaceStyle:style];
    UIColor *titleColor=[UIColor.labelColor resolvedColorWithTraitCollection:traits];
    UIColor *detailColor=[UIColor.secondaryLabelColor resolvedColorWithTraitCollection:traits];
    UIColor *timeColor=[UIColor.tertiaryLabelColor resolvedColorWithTraitCollection:traits];
    UIColor *surface=[configuration backgroundForStyle:style];
    if (self.pendingColor && self.pendingRole==CSListCornerColorCard) surface=self.pendingColor;
    CGFloat y=0;
    NSArray<NSString *> *names=@[@"置顶会话",@"普通会话"];
    NSArray<NSString *> *subtitles=@[@"置顶列表的圆角与顶部间距",@"普通列表的边距与背景效果"];
    for (NSUInteger index=0;index<2;index++) {
        CGFloat gap=index==0 ? pinnedGap : normalGap;
        UIColor *gapColor=index==0 ? [configuration pinnedColorForStyle:style] : [configuration normalColorForStyle:style];
        CSListCornerColorRole gapRole=index==0 ? CSListCornerColorPinnedGap : CSListCornerColorNormalGap;
        if (self.pendingColor && self.pendingRole==gapRole)
            gapColor=self.pendingColor;
        [gapColor setFill];
        UIRectFill(CGRectMake(0,y,referenceWidth,gap));
        y+=gap;
        CGRect card=CGRectMake(left,y,rowWidth,rowHeight);
        CGFloat radius=MIN(configuration.radius,MIN(rowWidth,rowHeight)/2);
        [surface setFill];
        [[UIBezierPath bezierPathWithRoundedRect:card cornerRadius:radius] fill];

        CGRect avatar=CGRectMake(left+12,y+12,40,40);
        UIColor *avatarColor=index==0 ? UIColor.systemBlueColor : UIColor.systemGreenColor;
        [[avatarColor colorWithAlphaComponent:.14] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:avatar cornerRadius:9] fill];
        UIImage *symbol=[[UIImage systemImageNamed:index==0 ? @"pin.fill" : @"bubble.left.fill"]
            imageWithTintColor:avatarColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        [symbol drawInRect:CGRectInset(avatar,11,11)];
        CGFloat textX=left+64, textWidth=MAX(1,rowWidth-78);
        [self drawText:names[index] rect:CGRectMake(textX,y+11,MAX(1,textWidth-36),21)
            font:[UIFont systemFontOfSize:16 weight:UIFontWeightMedium] color:titleColor];
        [self drawText:@"12:00" rect:CGRectMake(CGRectGetMaxX(card)-48,y+14,40,16)
            font:[UIFont systemFontOfSize:11] color:timeColor];
        [self drawText:subtitles[index] rect:CGRectMake(textX,y+37,textWidth,18)
            font:[UIFont systemFontOfSize:12] color:detailColor];
        y+=rowHeight;
    }
    CGContextRestoreGState(context);
}

@end
