#import "CSVideoParseCoordinator.h"
#import "CSVideoParseCore.h"
#import "CSVideoParseNativeSend.h"
#import "CSBackupBootstrap.h"
#import "CSChatNativeBridge.h"
#import "CSCloseFriendBridge.h"
#import "CSFriendRelationshipProgressPolicy.h"
#import "CSGroupNativeBridge.h"
#import "CSSettingsPresentation.h"
#import <AVKit/AVKit.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <math.h>

static UIViewController *CSVideoVisiblePage(UIWindow *window) {
    UIViewController *page = window.rootViewController;
    for (NSUInteger depth = 0; page && depth < 24; depth++) {
        UIViewController *next = page.presentedViewController;
        if (next.isBeingDismissed) next = nil;
        if (!next && [page isKindOfClass:UINavigationController.class])
            next = ((UINavigationController *)page).topViewController;
        if (!next && [page isKindOfClass:UITabBarController.class])
            next = ((UITabBarController *)page).selectedViewController;
        if (!next) {
            id selected = CSMessageNativeObject(page, @"selectedViewController");
            if ([selected isKindOfClass:UIViewController.class]) next = selected;
        }
        if (!next || next == page) break;
        page = next;
    }
    return page;
}

static void CSVideoAlert(UIViewController *page, NSString *title, NSString *message) {
    if (!CSSettingsCanPresentFrom(page)) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

static NSString *CSVideoPublicLinkTitle(NSURL *url) {
    return [url.host stringByAppendingString:url.path ?: @""];
}

static NSArray<NSURL *> *CSVideoMessageLinks(id wrap) {
    long long type = CSGroupReadInteger(wrap, @"m_uiMessageType", 0);
    id content = CSMessageNativeObject(wrap, @"m_nsContent");
    if (type == 1 && [content isKindOfClass:NSString.class]) return CSVideoParseLinks(content);
    if (type != 49) return @[];
    for (NSString *selector in @[@"m_nsShareOriginUrl", @"m_nsShareOpenUrl", @"m_nsExternUrl"]) {
        id value = CSMessageNativeObject(wrap, selector);
        if (![value isKindOfClass:NSString.class]) continue;
        NSArray<NSURL *> *links = CSVideoParseLinks(value);
        if (links.count) return links;
    }
    // Restrict XML fallback to the app card's URL, excluding cover and CDN metadata.
    if (![content isKindOfClass:NSString.class] || [content length] > 128000) return @[];
    static NSRegularExpression *urlTag;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        urlTag = [NSRegularExpression regularExpressionWithPattern:@"<url>\\s*(?:<!\\[CDATA\\[([^\\]]+)\\]\\]>|([^<]+))\\s*</url>"
                                                         options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSTextCheckingResult *match = [urlTag firstMatchInString:content options:0 range:NSMakeRange(0, [content length])];
    if (!match) return @[];
    NSRange range = [match rangeAtIndex:1];
    if (range.location == NSNotFound) range = [match rangeAtIndex:2];
    NSString *url = [[content substringWithRange:range] stringByReplacingOccurrencesOfString:@"&amp;" withString:@"&"];
    return CSVideoParseLinks(url);
}

@interface CSVideoParseJob : NSObject
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, copy) NSString *account, *conversation, *status;
@property(nonatomic) NSUInteger epoch, nextToSend;
@property(nonatomic, strong) NSURL *source;
@property(nonatomic, copy) NSDictionary *profile;
@property(nonatomic, copy) dispatch_block_t original;
@property(nonatomic, copy) dispatch_block_t cancelDownload;
@property(nonatomic, copy) NSArray<NSDictionary *> *items;
@property(nonatomic, strong) NSError *error;
@property(nonatomic) BOOL automatic, running, invalidated, submitting, sendUncertain;
@property(nonatomic) double progress;
- (BOOL)isCurrent;
@end

@implementation CSVideoParseJob
- (BOOL)isCurrent {
    return !self.invalidated && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        self.epoch == CSBackupAccountEpoch() && [self.account isEqualToString:CSGroupCurrentAccountID()] &&
        !CSCloseFriendShouldHideUserName(self.conversation, CSCloseFriendSurfaceSession);
}
- (void)dealloc {
    for (NSDictionary *item in _items) {
        for (NSString *key in @[@"file", @"liveVideo"]) {
            NSURL *file = item[key];
            if ([file isKindOfClass:NSURL.class] && file.isFileURL)
                [NSFileManager.defaultManager removeItemAtURL:file error:nil];
        }
    }
}
@end

@interface CSVideoParseResult : UIViewController
@property(nonatomic, strong) CSVideoParseJob *job;
@property(nonatomic, copy) void (^send)(CSVideoParseResult *);
@property(nonatomic, copy) void (^discard)(void);
@end

@interface CSVideoParseResult ()
@property(nonatomic) NSUInteger index;
@property(nonatomic, strong) UIView *mediaView;
@property(nonatomic, strong) UILabel *position;
@property(nonatomic, strong) UIButton *previous, *next, *saveButton, *sendButton;
@property(nonatomic, strong) AVPlayerViewController *playerController;
@property(nonatomic, strong) PHLivePhotoView *liveView;
@end

@implementation CSVideoParseResult

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButtonConfiguration *configuration = [UIButtonConfiguration grayButtonConfiguration];
    configuration.title = title;
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return button;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"解析结果";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"关闭" style:UIBarButtonItemStylePlain
        target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"清除" style:UIBarButtonItemStylePlain
        target:self action:@selector(removeResult)];

    self.mediaView = [UIView new];
    self.mediaView.clipsToBounds = YES;
    self.mediaView.backgroundColor = UIColor.blackColor;
    self.mediaView.layer.cornerRadius = 16;
    self.mediaView.translatesAutoresizingMaskIntoConstraints = NO;
    self.previous = [self button:@"上一项" action:@selector(previousItem)];
    self.next = [self button:@"下一项" action:@selector(nextItem)];
    self.position = [UILabel new];
    self.position.textAlignment = NSTextAlignmentCenter;
    self.position.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.position.adjustsFontForContentSizeCategory = YES;
    UIStackView *pages = [[UIStackView alloc] initWithArrangedSubviews:@[self.previous, self.position, self.next]];
    pages.distribution = UIStackViewDistributionFillEqually;
    pages.alignment = UIStackViewAlignmentCenter;
    pages.spacing = 8;
    pages.hidden = self.job.items.count < 2;

    self.saveButton = [self button:@"保存到相册" action:@selector(saveMedia)];
    self.sendButton = [self button:@"发送到会话" action:@selector(sendMedia)];
    UIStackView *actions = [[UIStackView alloc] initWithArrangedSubviews:@[self.saveButton, self.sendButton]];
    actions.distribution = UIStackViewDistributionFillEqually;
    actions.spacing = 8;
    UIStackView *layout = [[UIStackView alloc] initWithArrangedSubviews:@[self.mediaView, pages, actions]];
    layout.axis = UILayoutConstraintAxisVertical;
    layout.spacing = 10;
    layout.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:layout];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [layout.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [layout.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [layout.topAnchor constraintEqualToAnchor:safe.topAnchor constant:12],
        [layout.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
    ]];
    [self showCurrent];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)removeResult { if (self.discard) self.discard(); [self close]; }
- (void)previousItem { if (self.index) { self.index--; [self showCurrent]; } }
- (void)nextItem { if (self.index + 1 < self.job.items.count) { self.index++; [self showCurrent]; } }

- (void)showCurrent {
    [self.playerController.player pause];
    [self.playerController willMoveToParentViewController:nil];
    [self.playerController.view removeFromSuperview];
    [self.playerController removeFromParentViewController];
    self.playerController = nil;
    for (UIView *view in self.mediaView.subviews) [view removeFromSuperview];
    self.liveView = nil;

    NSDictionary *item = self.job.items[self.index];
    NSURL *file = item[@"file"];
    NSURL *motion = item[@"liveVideo"];
    BOOL video = [item[@"video"] boolValue];
    self.position.text = [NSString stringWithFormat:@"%lu / %lu", (unsigned long)self.index + 1, (unsigned long)self.job.items.count];
    self.previous.enabled = self.index > 0;
    self.next.enabled = self.index + 1 < self.job.items.count;
    self.sendButton.enabled = !self.job.sendUncertain && self.job.nextToSend < self.job.items.count;
    if (video) {
        [self showPlayer:file];
        return;
    }
    UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage imageWithContentsOfFile:file.path]];
    image.contentMode = UIViewContentModeScaleAspectFit;
    [self installMediaView:image];
    if (!motion) return;

    __weak typeof(self) weakSelf = self;
    NSUInteger index = self.index;
    [PHLivePhoto requestLivePhotoWithResourceFileURLs:@[file, motion] placeholderImage:image.image
        targetSize:CGSizeZero contentMode:PHImageContentModeAspectFit resultHandler:^(PHLivePhoto *live, NSDictionary *info) {
        if ([info[PHLivePhotoInfoIsDegradedKey] boolValue]) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self || self.index != index || ![self.job isCurrent]) return;
            if (!live) {
                [image removeFromSuperview];
                [self showPlayer:motion];
                return;
            }
            PHLivePhotoView *liveView = [[PHLivePhotoView alloc] initWithFrame:self.mediaView.bounds];
            liveView.livePhoto = live;
            liveView.contentMode = UIViewContentModeScaleAspectFit;
            [image removeFromSuperview];
            [self.liveView removeFromSuperview];
            self.liveView = liveView;
            [self installMediaView:liveView];
            [liveView startPlaybackWithStyle:PHLivePhotoViewPlaybackStyleHint];
        });
    }];
}

- (void)installMediaView:(UIView *)view {
    view.frame = self.mediaView.bounds;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.mediaView addSubview:view];
}

- (void)showPlayer:(NSURL *)file {
    AVPlayerViewController *player = [AVPlayerViewController new];
    player.player = [AVPlayer playerWithURL:file];
    [self addChildViewController:player];
    [self installMediaView:player.view];
    [player didMoveToParentViewController:self];
    self.playerController = player;
}

- (void)sendMedia { if (self.send) self.send(self); }
- (void)saveMedia {
    if (![self.job isCurrent]) return;
    NSDictionary *item = self.job.items[self.index];
    if (self.job.items.count == 1) { [self authorizeSaveItems:@[item]]; return; }
    UIAlertController *options = [UIAlertController alertControllerWithTitle:@"保存到相册" message:nil preferredStyle:UIAlertControllerStyleAlert];
    __weak UIAlertController *weakOptions = options;
    [options addAction:[UIAlertAction actionWithTitle:@"保存全部" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        CSSettingsAfterDismissingSheet(weakOptions, ^{ [self authorizeSaveItems:self.job.items]; });
    }]];
    [options addAction:[UIAlertAction actionWithTitle:@"保存当前项" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        CSSettingsAfterDismissingSheet(weakOptions, ^{ [self authorizeSaveItems:@[item]]; });
    }]];
    [options addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:options animated:YES completion:nil];
}

- (void)authorizeSaveItems:(NSArray<NSDictionary *> *)items {
    if (![self.job isCurrent] || !self.saveButton.enabled) return;
    self.saveButton.enabled = NO;
    CSVideoParseJob *job = self.job;
    NSBundle *host = NSBundle.mainBundle;
    BOOL addOnly = [[host objectForInfoDictionaryKey:@"NSPhotoLibraryAddUsageDescription"] length] > 0;
    if (!addOnly && ![[host objectForInfoDictionaryKey:@"NSPhotoLibraryUsageDescription"] length]) {
        self.saveButton.enabled = YES;
        CSVideoAlert(self, @"无法保存", @"当前微信没有声明相册权限。");
        return;
    }
    PHAccessLevel access = addOnly ? PHAccessLevelAddOnly : PHAccessLevelReadWrite;
    __weak typeof(self) weakSelf = self;
    [PHPhotoLibrary requestAuthorizationForAccessLevel:access handler:^(PHAuthorizationStatus permission) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) self = weakSelf;
            if (!self) return;
            if (permission != PHAuthorizationStatusAuthorized && permission != PHAuthorizationStatusLimited) {
                self.saveButton.enabled = YES;
                CSVideoAlert(self, @"无法保存", @"请在系统设置中允许微信添加照片。");
                return;
            }
            if (![job isCurrent]) { self.saveButton.enabled = YES; return; }
            [self saveItems:items job:job paired:YES];
        });
    }];
}

- (void)saveItems:(NSArray<NSDictionary *> *)items job:(CSVideoParseJob *)job paired:(BOOL)paired {
    if (![job isCurrent]) { self.saveButton.enabled = YES; return; }
    BOOL containsLivePhoto = NO;
    for (NSDictionary *item in items) if (item[@"liveVideo"]) { containsLivePhoto = YES; break; }
    [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
        for (NSDictionary *item in items) {
            NSURL *file = item[@"file"];
            NSURL *motion = item[@"liveVideo"];
            BOOL video = [item[@"video"] boolValue];
            PHAssetCreationRequest *request = [PHAssetCreationRequest creationRequestForAsset];
            [request addResourceWithType:video ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto fileURL:file options:nil];
            if (motion && paired) [request addResourceWithType:PHAssetResourceTypePairedVideo fileURL:motion options:nil];
            if (motion && !paired) [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:PHAssetResourceTypeVideo
                                                                                           fileURL:motion options:nil];
        }
    } completionHandler:^(BOOL success, NSError *error) {
        (void)error;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.saveButton.enabled = YES;
            if (![job isCurrent] || !CSSettingsCanPresentFrom(self)) return;
            if (!success && containsLivePhoto && paired) {
                UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法合并实况照片"
                    message:@"可以把照片和动态片段分别保存。" preferredStyle:UIAlertControllerStyleAlert];
                [alert addAction:[UIAlertAction actionWithTitle:@"分别保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    self.saveButton.enabled = NO;
                    [self saveItems:items job:job paired:NO];
                }]];
                [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
                [self presentViewController:alert animated:YES completion:nil];
            } else {
                CSVideoAlert(self, success ? @"已保存到相册" : @"保存失败", success ? nil : @"请检查相册权限或可用空间。");
            }
        });
    }];
}
@end

@interface CSVideoParseProgressCard : UIButton
@property(nonatomic, strong) UILabel *headingLabel, *statusLabel, *percentageLabel;
@property(nonatomic, strong) CAShapeLayer *ringTrack, *ringProgress;
@property(nonatomic, strong) UIImageView *stateIcon, *chevron;
@property(nonatomic, strong) UIActivityIndicatorView *spinner;
- (void)updateForJob:(CSVideoParseJob *)job count:(NSUInteger)count;
@end

@implementation CSVideoParseProgressCard

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.layer.borderWidth = .5;
        self.layer.shadowOpacity = .13;
        self.layer.shadowRadius = 10;
        self.layer.shadowOffset = CGSizeMake(0, 3);

        _ringTrack = [CAShapeLayer layer];
        _ringTrack.fillColor = UIColor.clearColor.CGColor;
        _ringTrack.lineWidth = 3;
        [self.layer addSublayer:_ringTrack];
        _ringProgress = [CAShapeLayer layer];
        _ringProgress.fillColor = UIColor.clearColor.CGColor;
        _ringProgress.lineWidth = _ringTrack.lineWidth;
        _ringProgress.lineCap = kCALineCapRound;
        [self.layer addSublayer:_ringProgress];

        _headingLabel = [UILabel new];
        _headingLabel.textColor = UIColor.labelColor;
        _headingLabel.adjustsFontSizeToFitWidth = YES;
        _headingLabel.minimumScaleFactor = .8;
        _statusLabel = [UILabel new];
        _statusLabel.textColor = UIColor.secondaryLabelColor;
        _statusLabel.adjustsFontSizeToFitWidth = YES;
        _statusLabel.minimumScaleFactor = .84;
        _percentageLabel = [UILabel new];
        _percentageLabel.textAlignment = NSTextAlignmentCenter;
        _percentageLabel.adjustsFontSizeToFitWidth = YES;
        _percentageLabel.minimumScaleFactor = .75;
        _stateIcon = [UIImageView new];
        _stateIcon.contentMode = UIViewContentModeCenter;
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.forward"
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]]];
        _chevron.tintColor = UIColor.secondaryLabelColor;
        _chevron.contentMode = UIViewContentModeCenter;
        for (UIView *view in @[_headingLabel, _statusLabel, _percentageLabel, _stateIcon, _spinner, _chevron]) {
            view.userInteractionEnabled = NO;
            [self addSubview:view];
        }
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityIdentifier = @"CSVideoParseProgress";
        [self updateFonts];
        [self updateColors];
    }
    return self;
}

- (void)updateFonts {
    self.headingLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline]
        scaledFontForFont:[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold] maximumPointSize:23];
    self.statusLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1]
        scaledFontForFont:[UIFont systemFontOfSize:12] maximumPointSize:21];
    self.percentageLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2]
        scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold] maximumPointSize:15];
}

- (void)updateColors {
    BOOL dark = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    UIColor *green = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark ? [UIColor colorWithRed:.47 green:.85 blue:.66 alpha:1] :
            [UIColor colorWithRed:.03 green:.49 blue:.34 alpha:1];
    }];
    UIColor *resolvedGreen = [green resolvedColorWithTraitCollection:self.traitCollection];
    self.backgroundColor = dark ? [UIColor colorWithRed:.14 green:.16 blue:.15 alpha:1] : UIColor.whiteColor;
    self.percentageLabel.textColor = green;
    self.spinner.color = green;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.borderColor = [UIColor.separatorColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.ringTrack.strokeColor = [resolvedGreen colorWithAlphaComponent:.16].CGColor;
    self.ringProgress.strokeColor = resolvedGreen.CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!previousTraitCollection || [self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection])
        [self updateColors];
    if (![previousTraitCollection.preferredContentSizeCategory isEqual:self.traitCollection.preferredContentSizeCategory]) {
        [self updateFonts];
        [self.superview setNeedsLayout];
        [self setNeedsLayout];
    }
}

- (CGSize)sizeThatFits:(CGSize)size {
    BOOL largeText = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    CGFloat textHeight = ceil(self.headingLabel.font.lineHeight) + ceil(self.statusLabel.font.lineHeight) + 3;
    return CGSizeMake(MIN(size.width, largeText ? 232 : 156), MAX(50, textHeight + 14));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat padding = MIN(9, width / 8);
    CGFloat diameter = MAX(0, MIN(42, MIN(height - 14, width / 2)));
    CGRect ring = CGRectMake(padding, (height - diameter) / 2, diameter, diameter);
    CGFloat chevronWidth = MIN(12, width / 8);
    CGFloat labelX = CGRectGetMaxX(ring) + 8;
    CGFloat chevronX = width - padding - chevronWidth;
    CGFloat labelWidth = MAX(0, chevronX - labelX - 3);
    CGFloat titleHeight = ceil(self.headingLabel.font.lineHeight);
    CGFloat statusHeight = ceil(self.statusLabel.font.lineHeight);
    CGFloat labelY = MAX(0, (height - titleHeight - statusHeight - 3) / 2);
    self.headingLabel.frame = CGRectMake(labelX, labelY, labelWidth, titleHeight);
    self.statusLabel.frame = CGRectMake(labelX, labelY + titleHeight + 3, labelWidth, statusHeight);
    self.chevron.frame = CGRectMake(chevronX, 0, chevronWidth, height);
    self.percentageLabel.frame = CGRectInset(ring, MIN(4, diameter / 2), 0);
    self.stateIcon.frame = ring;
    CGPoint center = CGPointMake(CGRectGetMidX(ring), CGRectGetMidY(ring));
    self.spinner.center = center;

    CGFloat radius = MAX(0, (diameter - self.ringTrack.lineWidth) / 2);
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:center radius:radius
        startAngle:-M_PI_2 endAngle:1.5 * M_PI clockwise:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.cornerRadius = MIN(width, height) / 2;
    self.ringTrack.frame = self.bounds;
    self.ringProgress.frame = self.bounds;
    self.ringTrack.path = path.CGPath;
    self.ringProgress.path = path.CGPath;
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.layer.cornerRadius].CGPath;
    [CATransaction commit];
}

- (void)updateForJob:(CSVideoParseJob *)job count:(NSUInteger)count {
    self.headingLabel.text = count == 1 ? @"视频解析" : [NSString stringWithFormat:@"视频解析 · %lu", (unsigned long)count];
    if (job.running && [job.status hasPrefix:@"正在下载 "]) {
        NSString *countText = [[job.status substringFromIndex:[@"正在下载 " length]] stringByReplacingOccurrencesOfString:@" / " withString:@"/"];
        NSString *prefix = countText.length > 3 ? @"下载 " : @"下载中 · ";
        self.statusLabel.text = [prefix stringByAppendingString:countText];
    } else if (job.running) self.statusLabel.text = @"解析中";
    else if (job.sendUncertain) self.statusLabel.text = @"查看发送状态";
    else self.statusLabel.text = job.error ? @"解析失败" : @"解析完成";

    BOOL showProgress = job.running && isfinite(job.progress) && job.progress >= 0;
    CGFloat fraction = showProgress ? MIN(1, job.progress) : (!job.running && !job.error && !job.sendUncertain ? 1 : 0);
    self.percentageLabel.hidden = !showProgress;
    self.percentageLabel.text = showProgress ? [NSString stringWithFormat:@"%ld%%", (long)floor(fraction * 100)] : nil;
    self.stateIcon.hidden = job.running;
    if (job.running && !showProgress) [self.spinner startAnimating];
    else [self.spinner stopAnimating];
    if (!job.running) {
        NSString *symbol = @"checkmark";
        UIColor *color = self.percentageLabel.textColor;
        if (job.sendUncertain) { symbol = @"paperplane"; color = UIColor.systemOrangeColor; }
        else if (job.error) { symbol = @"exclamationmark"; color = UIColor.systemRedColor; }
        self.stateIcon.image = [UIImage systemImageNamed:symbol
            withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold]];
        self.stateIcon.tintColor = color;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.ringProgress.strokeEnd = fraction;
    [CATransaction commit];
    self.accessibilityLabel = self.headingLabel.text;
    self.accessibilityValue = showProgress ? [NSString stringWithFormat:@"%@，%@", job.status, self.percentageLabel.text] : job.status;
    self.accessibilityHint = job.running ? @"轻点查看进度或取消解析" : @"轻点查看任务";
}
@end

@interface CSVideoParseProgressOverlay : UIView
@property(nonatomic, strong, readonly) CSVideoParseProgressCard *card;
@property(nonatomic) CGPoint position;
@property(nonatomic) CGRect dragStartFrame;
@property(nonatomic) BOOL hasPosition, dragging;
@end

@implementation CSVideoParseProgressOverlay
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _card = [[CSVideoParseProgressCard alloc] initWithFrame:CGRectZero];
        [self addSubview:_card];
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragCard:)];
        pan.maximumNumberOfTouches = 1;
        pan.cancelsTouchesInView = YES;
        [_card addGestureRecognizer:pan];
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *view = [super hitTest:point withEvent:event];
    return view == self ? nil : view;
}

- (CGRect)availableRect {
    UIEdgeInsets safe = self.safeAreaInsets;
    safe.top += 10;
    safe.left += 2;
    safe.bottom += 10;
    safe.right += 2;
    return UIEdgeInsetsInsetRect(self.bounds, safe);
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.dragging) return;
    CGRect available = [self availableRect];
    CGSize size = [self.card sizeThatFits:available.size];
    size.height = MAX(44, size.height);
    CGPoint position = self.position;
    if (!self.hasPosition) {
        CGRect initial = CSFriendRelationshipProgressFrame(available, size, CGPointMake(1, 0));
        initial.origin.y += 48;
        position = CSFriendRelationshipProgressPosition(available, initial);
    }
    self.card.frame = CSFriendRelationshipProgressFrame(available, size, position);
}

- (void)dragCard:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        [self layoutIfNeeded];
        self.dragStartFrame = self.card.frame;
        self.dragging = YES;
    }
    if (!self.dragging) return;
    if (pan.state == UIGestureRecognizerStateChanged || pan.state == UIGestureRecognizerStateEnded ||
        pan.state == UIGestureRecognizerStateBegan) {
        CGPoint translation = [pan translationInView:self];
        CGRect proposed = CGRectOffset(self.dragStartFrame, translation.x, translation.y);
        CGRect available = [self availableRect];
        CGPoint position = CSFriendRelationshipProgressPosition(available, proposed);
        self.card.frame = CSFriendRelationshipProgressFrame(available, proposed.size, position);
        if (pan.state == UIGestureRecognizerStateEnded) {
            self.position = position;
            self.hasPosition = YES;
        }
    }
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled ||
        pan.state == UIGestureRecognizerStateFailed) {
        self.dragging = NO;
        [self setNeedsLayout];
    }
}
@end

@interface CSVideoParseCoordinator : NSObject
@property(nonatomic, strong) NSMutableArray<CSVideoParseJob *> *jobs;
@property(nonatomic, strong) NSMapTable<UIWindow *, CSVideoParseProgressOverlay *> *cards;
+ (instancetype)shared;
- (void)start:(CSVideoParseJob *)job;
- (void)retainJob:(CSVideoParseJob *)job;
@end

@implementation CSVideoParseCoordinator
+ (instancetype)shared {
    static CSVideoParseCoordinator *coordinator;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ coordinator = [self new]; });
    return coordinator;
}

- (instancetype)init {
    if ((self = [super init])) {
        _jobs = [NSMutableArray array];
        _cards = [NSMapTable weakToStrongObjectsMapTable];
        for (NSString *name in @[@"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification,
                UIApplicationDidBecomeActiveNotification, UISceneDidDisconnectNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(revalidate:) name:name object:nil];
        }
    }
    return self;
}

- (void)revalidate:(NSNotification *)notification {
    (void)notification;
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self revalidate:nil]; }); return; }
    for (CSVideoParseJob *job in self.jobs.copy) {
        if (job.window && [job isCurrent]) continue;
        [self remove:job];
    }
    for (UIWindow *window in self.cards.keyEnumerator.allObjects) {
        UIViewController *page = CSVideoVisiblePage(window);
        if ([page isKindOfClass:CSVideoParseResult.class] && ![((CSVideoParseResult *)page).job isCurrent])
            [page dismissViewControllerAnimated:NO completion:nil];
        [self refreshCard:window];
    }
}

- (NSArray<CSVideoParseJob *> *)jobsForWindow:(UIWindow *)window {
    NSMutableArray *visible = [NSMutableArray array];
    for (CSVideoParseJob *job in self.jobs.reverseObjectEnumerator)
        if (job.window == window && [job isCurrent]) [visible addObject:job];
    return visible;
}

- (void)refreshCard:(UIWindow *)window {
    if (!window) return;
    NSArray<CSVideoParseJob *> *jobs = [self jobsForWindow:window];
    CSVideoParseJob *job = jobs.firstObject;
    CSVideoParseProgressOverlay *overlay = [self.cards objectForKey:window];
    if (!job) {
        overlay.dragging = NO;
        [overlay removeFromSuperview];
        return;
    }
    if (!overlay) {
        overlay = [[CSVideoParseProgressOverlay alloc] initWithFrame:window.bounds];
        [overlay.card addTarget:self action:@selector(openCard:) forControlEvents:UIControlEventTouchUpInside];
        [self.cards setObject:overlay forKey:window];
    }
    if (overlay.superview != window) {
        overlay.frame = window.bounds;
        [window addSubview:overlay];
    }
    [overlay.card updateForJob:job count:jobs.count];
    [overlay setNeedsLayout];
    [window bringSubviewToFront:overlay];
}

- (void)retainJob:(CSVideoParseJob *)job {
    // A repeated long-press on the same link returns to its existing task.
    if (!job.automatic) for (CSVideoParseJob *current in self.jobs.copy) {
        if (!current.automatic && current.window == job.window && [current isCurrent] &&
            [current.conversation isEqual:job.conversation] && [current.source isEqual:job.source] &&
            [current.profile isEqual:job.profile]) {
            [self.jobs removeObjectIdenticalTo:current];
            [self.jobs addObject:current];
            [self refreshCard:current.window];
            return;
        }
    }
    [self.jobs addObject:job];
    [self start:job];
}

- (void)start:(CSVideoParseJob *)job {
    if (job.running || ![job isCurrent]) return;
    job.running = YES;
    job.error = nil;
    job.status = @"正在请求解析";
    job.progress = -1;
    [self refreshCard:job.window];
    job.cancelDownload = CSVideoParseDownload(job.profile, job.source, ^(NSString *status, double fraction) {
        if (![job isCurrent]) return;
        if ([job.status isEqualToString:status] && fabs(job.progress - fraction) < .01) return;
        job.status = status;
        job.progress = fraction;
        [self refreshCard:job.window];
    }, ^(NSArray<NSDictionary *> *items, NSError *error) {
        job.cancelDownload = nil;
        job.items = items;
        job.running = NO;
        if (![job isCurrent]) { [self remove:job]; return; }
        if (!items.count && !error) error = [NSError errorWithDomain:@"CSVideoParse" code:1
            userInfo:@{NSLocalizedDescriptionKey: @"解析接口没有返回可用媒体。"}];
        job.error = error;
        job.status = error ? @"解析失败 · 点按查看" : @"解析完成 · 点按查看";
        [self refreshCard:job.window];
        UIViewController *page = CSVideoVisiblePage(job.window);
        if (job.automatic && [job.conversation isEqual:CSVideoParseConversation(page)] && CSSettingsCanPresentFrom(page)) {
            if (error) [self showJob:job from:page];
            else [self submit:job inChat:page notifyFrom:page];
        }
    });
}

- (void)remove:(CSVideoParseJob *)job {
    job.invalidated = YES;
    job.original = nil;
    job.running = NO;
    dispatch_block_t cancel = job.cancelDownload;
    job.cancelDownload = nil;
    if (cancel) cancel();
    [self.jobs removeObjectIdenticalTo:job];
    [self refreshCard:job.window];
}

- (void)openCard:(UIControl *)sender {
    if ([self.cards objectForKey:sender.window].dragging) return;
    UIViewController *page = CSVideoVisiblePage(sender.window);
    if (!CSSettingsCanPresentFrom(page) || [page isKindOfClass:UIAlertController.class] || [page isKindOfClass:CSVideoParseResult.class]) return;
    NSArray<CSVideoParseJob *> *jobs = [self jobsForWindow:sender.window];
    if (jobs.count < 2) { if (jobs.count) [self showJob:jobs.firstObject from:page]; return; }
    UIAlertController *list = [UIAlertController alertControllerWithTitle:@"视频解析" message:nil preferredStyle:UIAlertControllerStyleAlert];
    __weak UIAlertController *weakList = list;
    for (CSVideoParseJob *job in jobs) {
        NSString *title = [NSString stringWithFormat:@"%@ · %@", job.status, job.source.host];
        [list addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            CSSettingsAfterDismissingSheet(weakList, ^{ [self showJob:job from:page]; });
        }]];
    }
    [list addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:list animated:YES completion:nil];
}

- (void)showJob:(CSVideoParseJob *)job from:(UIViewController *)page {
    if (![job isCurrent] || !CSSettingsCanPresentFrom(page)) return;
    if (job.running) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"视频解析"
            message:job.status preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"取消解析" style:UIAlertActionStyleDestructive
            handler:^(__unused UIAlertAction *action) { [self remove:job]; }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"继续解析" style:UIAlertActionStyleCancel handler:nil]];
        [page presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (job.error || !job.items.count) {
        [self showFailure:job from:page];
        return;
    }
    CSVideoParseResult *result = [CSVideoParseResult new];
    result.job = job;
    result.discard = ^{ [self remove:job]; };
    __weak UIViewController *weakPage = page;
    result.send = ^(CSVideoParseResult *view) {
        UIViewController *current = weakPage;
        if (![job.conversation isEqual:CSVideoParseConversation(current)]) {
            CSVideoAlert(view, @"请返回原会话", @"在发起解析的会话里打开悬浮卡片即可发送。");
            return;
        }
        [view dismissViewControllerAnimated:YES completion:^{
            UIViewController *chat = CSVideoVisiblePage(job.window);
            if ([job.conversation isEqual:CSVideoParseConversation(chat)] && CSSettingsCanPresentFrom(chat))
                [self submit:job inChat:chat notifyFrom:chat];
        }];
    };
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:result];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [page presentViewController:navigation animated:YES completion:nil];
}

- (void)showFailure:(CSVideoParseJob *)job from:(UIViewController *)page {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"视频解析失败"
        message:job.error.localizedDescription ?: @"解析接口没有返回可用媒体。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"重试" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        [self start:job];
    }]];
    if (job.original && !job.nextToSend && [job.conversation isEqual:CSVideoParseConversation(page)]) {
        [alert addAction:[UIAlertAction actionWithTitle:@"直接发送原文" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            if (![job isCurrent] || ![job.conversation isEqual:CSVideoParseConversation(page)]) return;
            dispatch_block_t original = job.original;
            [self remove:job];
            original();
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"清除任务" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [self remove:job];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [page presentViewController:alert animated:YES completion:nil];
}

- (void)submit:(CSVideoParseJob *)job inChat:(UIViewController *)chat notifyFrom:(UIViewController *)page {
    if (job.submitting || job.sendUncertain || ![job isCurrent] || ![job.conversation isEqual:CSVideoParseConversation(chat)] ||
        !CSSettingsCanPresentFrom(chat)) return;
    job.submitting = YES;
    while (job.nextToSend < job.items.count) {
        NSDictionary *item = job.items[job.nextToSend];
        NSURL *motion = item[@"liveVideo"];
        NSURL *file = motion ?: item[@"file"];
        BOOL attempted = NO;
        NSError *failure = nil;
        BOOL accepted = [job isCurrent] && [job.conversation isEqual:CSVideoParseConversation(chat)] &&
            CSVideoParseNativeSend(chat, file, motion != nil || [item[@"video"] boolValue], job.epoch, &attempted, &failure);
        if (!accepted) {
            job.submitting = NO;
            if (attempted) {
                job.sendUncertain = YES;
                job.original = nil;
                job.status = @"请查看微信发送状态";
                [self refreshCard:job.window];
            }
            CSVideoAlert(page, @"未能发送媒体", failure.localizedDescription ?: @"返回原会话后可从悬浮卡片重试。");
            return;
        }
        job.nextToSend++;
    }
    job.submitting = NO;
    [self remove:job];
}
@end

static CSVideoParseJob *CSVideoJob(UIViewController *chat, NSDictionary *profile) {
    if (!NSThread.isMainThread || !CSSettingsCanPresentFrom(chat)) return nil;
    NSString *account = CSGroupCurrentAccountID();
    NSString *conversation = CSVideoParseConversation(chat);
    if (!account.length || !conversation.length) return nil;
    CSVideoParseJob *job = [CSVideoParseJob new];
    job.window = chat.viewIfLoaded.window;
    job.profile = profile;
    job.account = account;
    job.epoch = CSBackupAccountEpoch();
    job.conversation = conversation;
    return [job isCurrent] ? job : nil;
}

static void CSVideoAddLinks(UIAlertController *alert, NSArray<NSURL *> *links, void (^select)(NSURL *)) {
    for (NSURL *link in links) {
        NSString *title = links.count == 1 ? @"解析后发送" : CSVideoPublicLinkTitle(link);
        [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            select(link);
        }]];
    }
}

BOOL CSVideoParseConfirmOutgoing(UIViewController *chat, NSString *text, dispatch_block_t sendOriginal) {
    if (!NSThread.isMainThread || !CSVideoParseAutomaticEnabled() || ![text isKindOfClass:NSString.class] || !sendOriginal)
        return NO;
    NSArray<NSURL *> *links = CSVideoParseLinks(text);
    if (!links.count) return NO;
    NSDictionary *profile = CSVideoParseActiveProfile();
    NSMutableArray<NSURL *> *matching = [NSMutableArray array];
    for (NSURL *link in links)
        if (CSVideoParseProfileSupportsLink(profile, link)) [matching addObject:link];
    if (!matching.count) return NO;
    CSVideoParseJob *job = CSVideoJob(chat, profile);
    if (!job) return NO;
    job.automatic = YES;
    job.original = sendOriginal;

    NSString *message;
    if (CSVideoParseUsesBuiltinProfile(profile)) {
        message = @"将访问该平台的公开分享页。抖音页面未提供媒体时，会尝试兼容解析接口。";
    } else {
        NSString *host = [NSURLComponents componentsWithString:profile[@"endpoint"]].host ?: @"当前接口";
        message = [NSString stringWithFormat:@"所选链接将发给 %@。", host];
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:matching.count == 1 ? @"解析视频链接？" : @"选择要解析的链接"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    CSVideoAddLinks(alert, matching, ^(NSURL *link) {
        if (![job isCurrent]) return;
        job.source = link;
        [CSVideoParseCoordinator.shared retainJob:job];
    });
    [alert addAction:[UIAlertAction actionWithTitle:@"直接发送原文" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        if ([job isCurrent]) sendOriginal();
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [chat presentViewController:alert animated:YES completion:nil];
    return YES;
}

BOOL CSVideoParseCanOfferForMessage(id wrap) {
    return CSVideoParseMenuEnabled() && CSVideoMessageLinks(wrap).count > 0;
}

void CSVideoParseOpenMessage(UIViewController *chat, id wrap) {
    if (!NSThread.isMainThread || !CSVideoParseMenuEnabled()) return;
    NSArray<NSURL *> *links = CSVideoMessageLinks(wrap);
    if (!links.count) return;
    __weak UIViewController *weakChat = chat;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *chat = weakChat;
        if (!chat) return;
        NSDictionary *profile = CSVideoParseActiveProfile();
        CSVideoParseJob *job = CSVideoJob(chat, profile);
        if (!job) return;
        void (^select)(NSURL *) = ^(NSURL *link) {
            if (!CSVideoParseProfileSupportsLink(profile, link)) {
                CSVideoAlert(chat, @"当前接口不支持该链接", @"可在插件的「视频解析」设置中切换接口。");
                return;
            }
            if (![job isCurrent]) return;
            job.source = link;
            [CSVideoParseCoordinator.shared retainJob:job];
        };
        if (links.count == 1) { select(links.firstObject); return; }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"选择要解析的链接" message:nil preferredStyle:UIAlertControllerStyleAlert];
        __weak UIAlertController *weakAlert = alert;
        for (NSURL *link in links) {
            [alert addAction:[UIAlertAction actionWithTitle:CSVideoPublicLinkTitle(link) style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                CSSettingsAfterDismissingSheet(weakAlert, ^{ select(link); });
            }]];
        }
        [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [chat presentViewController:alert animated:YES completion:nil];
    });
}
