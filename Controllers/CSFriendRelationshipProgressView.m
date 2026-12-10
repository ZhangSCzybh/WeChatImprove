#import "CSFriendRelationshipProgressView.h"
#include <math.h>

@interface CSFriendRelationshipProgressView ()
@property(nonatomic, strong) UILabel *titleLabel;
@property(nonatomic, strong) UILabel *countLabel;
@property(nonatomic, strong) UILabel *percentageLabel;
@property(nonatomic, strong) CAShapeLayer *ringTrack;
@property(nonatomic, strong) CAShapeLayer *ringProgress;
@end

@implementation CSFriendRelationshipProgressView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = .7;
        self.layer.shadowOpacity = .12;
        self.layer.shadowOffset = CGSizeMake(0, 3);
        self.layer.shadowRadius = 10;

        _ringTrack = [CAShapeLayer layer];
        _ringTrack.fillColor = UIColor.clearColor.CGColor;
        _ringTrack.lineWidth = 3;
        [self.layer addSublayer:_ringTrack];
        _ringProgress = [CAShapeLayer layer];
        _ringProgress.fillColor = UIColor.clearColor.CGColor;
        _ringProgress.lineWidth = 3;
        _ringProgress.lineCap = kCALineCapRound;
        [self.layer addSublayer:_ringProgress];

        _percentageLabel = [UILabel new];
        _percentageLabel.textAlignment = NSTextAlignmentCenter;
        _percentageLabel.adjustsFontForContentSizeCategory = YES;
        _percentageLabel.adjustsFontSizeToFitWidth = YES;
        _percentageLabel.minimumScaleFactor = .5;
        _percentageLabel.userInteractionEnabled = NO;
        [self addSubview:_percentageLabel];

        _titleLabel = [UILabel new];
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = .55;
        _titleLabel.userInteractionEnabled = NO;
        [self addSubview:_titleLabel];

        _countLabel = [UILabel new];
        _countLabel.adjustsFontForContentSizeCategory = YES;
        _countLabel.adjustsFontSizeToFitWidth = YES;
        _countLabel.minimumScaleFactor = .25;
        _countLabel.userInteractionEnabled = NO;
        [self addSubview:_countLabel];

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityHint = @"轻点返回好友检测，可拖动调整位置";
        [self updateFonts];
        [self updateColors];
        [self updateWithTitle:@"好友检测" completed:0 total:0];
    }
    return self;
}
- (void)updateFonts {
    self.titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
        scaledFontForFont:[UIFont systemFontOfSize:11 weight:UIFontWeightMedium] maximumPointSize:20];
    self.countLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2]
        scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold] maximumPointSize:24];
    self.percentageLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2]
        scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:9 weight:UIFontWeightSemibold] maximumPointSize:14];
}
- (void)updateColors {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *green = [UIColor colorWithRed:.035 green:.72 blue:.36 alpha:1];
    UIColor *border = dark ? [UIColor colorWithWhite:1 alpha:.12]
        : [UIColor colorWithRed:230.0 / 255 green:236.0 / 255 blue:232.0 / 255 alpha:1];
    UIColor *track = dark ? [green colorWithAlphaComponent:.18]
        : [UIColor colorWithRed:229.0 / 255 green:242.0 / 255 blue:234.0 / 255 alpha:1];
    self.backgroundColor = dark ? UIColor.secondarySystemBackgroundColor : UIColor.whiteColor;
    self.titleLabel.textColor = dark ? UIColor.secondaryLabelColor
        : [UIColor colorWithRed:.45 green:.48 blue:.52 alpha:1];
    self.countLabel.textColor = dark ? UIColor.labelColor
        : [UIColor colorWithRed:.10 green:.13 blue:.16 alpha:1];
    self.percentageLabel.textColor = dark ? UIColor.systemGreenColor
        : [UIColor colorWithRed:37.0 / 255 green:131.0 / 255 blue:76.0 / 255 alpha:1];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.borderColor = [border resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.layer.shadowColor = [UIColor colorWithRed:23.0 / 255 green:45.0 / 255 blue:36.0 / 255 alpha:1].CGColor;
    self.ringTrack.strokeColor = [track resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.ringProgress.strokeColor = green.CGColor;
    [CATransaction commit];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (![previousTraitCollection.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) {
        [self updateFonts];
        [self invalidateIntrinsicContentSize];
        [self setNeedsLayout];
    }
    if (!previousTraitCollection || [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
        [self updateColors];
    }
}
- (void)updateWithTitle:(NSString *)title completed:(NSUInteger)completed total:(NSUInteger)total {
    completed = MIN(completed, total);
    self.titleLabel.text = title;
    self.countLabel.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)completed, (unsigned long)total];
    CGFloat progress = total ? (CGFloat)((double)completed / (double)total) : 0;
    NSUInteger percentage = (NSUInteger)floor(progress * 100);
    self.percentageLabel.text = [NSString stringWithFormat:@"%lu%%", (unsigned long)percentage];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.ringProgress.strokeEnd = progress;
    [CATransaction commit];
    self.accessibilityLabel = title;
    self.accessibilityValue = [NSString stringWithFormat:@"已检测 %lu 位，共 %lu 位", (unsigned long)completed, (unsigned long)total];
    [self invalidateIntrinsicContentSize];
    [self setNeedsLayout];
}
- (CGFloat)ringDiameter {
    CGFloat percentageWidth = [@"100%" sizeWithAttributes:@{NSFontAttributeName:self.percentageLabel.font}].width;
    return MAX(30, ceil(percentageWidth) + 6);
}
- (CGSize)preferredSize {
    CGSize title = [self.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGSize count = [self.countLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
    CGFloat width = MIN(280, MAX(154, 32 + [self ringDiameter] + ceil(MAX(title.width, count.width))));
    CGFloat height = MAX(50, 18 + ceil(self.titleLabel.font.lineHeight) + ceil(self.countLabel.font.lineHeight));
    return CGSizeMake(width, height);
}
- (CGSize)intrinsicContentSize { return [self preferredSize]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MAX(0, CGRectGetWidth(self.bounds));
    CGFloat height = MAX(0, CGRectGetHeight(self.bounds));
    CGFloat padding = MIN(11, width / 6);
    CGFloat diameter = MIN([self ringDiameter], MAX(0, MIN(height - 16, width - padding * 2)));
    CGRect ringFrame = CGRectMake(padding, (height - diameter) / 2, diameter, diameter);
    CGFloat textX = CGRectGetMaxX(ringFrame) + 9;
    CGFloat textWidth = MAX(0, width - textX - 12);
    CGFloat titleHeight = ceil(self.titleLabel.font.lineHeight);
    CGFloat countHeight = ceil(self.countLabel.font.lineHeight);
    CGFloat textY = MAX(0, (height - titleHeight - countHeight - 2) / 2);
    self.titleLabel.frame = CGRectMake(textX, textY, textWidth, titleHeight);
    self.countLabel.frame = CGRectMake(textX, textY + titleHeight + 2, textWidth, countHeight);
    CGFloat percentageInset = MIN(3, diameter / 2);
    self.percentageLabel.frame = CGRectInset(ringFrame, percentageInset, percentageInset);

    CGFloat radius = MAX(0, (diameter - 3) / 2);
    UIBezierPath *ring = [UIBezierPath bezierPathWithArcCenter:CGPointMake(CGRectGetMidX(ringFrame), CGRectGetMidY(ringFrame))
        radius:radius startAngle:-M_PI_2 endAngle:M_PI * 1.5 clockwise:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.cornerRadius = height / 2;
    self.ringTrack.frame = self.bounds;
    self.ringProgress.frame = self.bounds;
    self.ringTrack.contentsScale = self.traitCollection.displayScale;
    self.ringProgress.contentsScale = self.traitCollection.displayScale;
    self.ringTrack.path = ring.CGPath;
    self.ringProgress.path = ring.CGPath;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath;
    [CATransaction commit];
}
@end
