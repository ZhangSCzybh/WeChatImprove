#import "CSMessageStatisticsShortcuts.h"
#import "CSMessageStatisticsCommand.h"
#import "CSSettingsPresentation.h"

static void CSStatisticsPromptForShortcutDays(UIViewController *source, BOOL analyze,
    NSString *initialText, NSString *message, BOOL (^isCurrent)(void), CSMessageStatisticsShortcutRun run) {
    if (!CSSettingsCanPresentFrom(source) || !isCurrent()) return;

    UIAlertController *prompt = [UIAlertController alertControllerWithTitle:analyze ? @"AI 总结近 N 天" : @"统计近 N 天"
        message:message preferredStyle:UIAlertControllerStyleAlert];
    [prompt addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.keyboardType = UIKeyboardTypeNumberPad;
        field.placeholder = @"天数";
        field.accessibilityLabel = @"天数";
        field.text = initialText;
    }];
    [prompt addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIViewController *weakSource = source;
    __weak UIAlertController *weakPrompt = prompt;
    [prompt addAction:[UIAlertAction actionWithTitle:@"获取结果" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        UIAlertController *activePrompt = weakPrompt;
        NSString *input = activePrompt.textFields.firstObject.text ?: @"";
        CSSettingsAfterDismissingSheet(activePrompt, ^{
            UIViewController *page = weakSource;
            if (!CSSettingsCanPresentFrom(page) || !isCurrent()) return;

            NSUInteger days = 0;
            CSMessageStatisticsPreset preset = CSMessageStatisticsPresetCustomDays;
            BOOL parsed = analyze ? CSMessageStatisticsParseAICommand([@"/zybh aifx " stringByAppendingString:input], &days)
                : CSMessageStatisticsParseCommand([@"/zybh xxtj " stringByAppendingString:input], &preset, &days);
            if (!parsed || preset != CSMessageStatisticsPresetCustomDays) {
                CSStatisticsPromptForShortcutDays(page, analyze, input, @"请输入正整数天数，包含今天。", isCurrent, run);
            } else if (![CSMessageStatisticsRange rangeForRecentDays:days now:NSDate.date timeZone:NSTimeZone.localTimeZone]) {
                CSStatisticsPromptForShortcutDays(page, analyze, input, @"所选天数超出了微信可以读取的日期范围。", isCurrent, run);
            } else {
                run(preset, days, analyze);
            }
        });
    }]];
    [source presentViewController:prompt animated:YES completion:nil];
}

static void CSStatisticsAddShortcut(UIAlertController *sheet, NSString *title, UIViewController *source,
    CSMessageStatisticsPreset preset, NSUInteger days, BOOL analyze, BOOL (^isCurrent)(void), CSMessageStatisticsShortcutRun run) {
    __weak UIAlertController *weakSheet = sheet;
    __weak UIViewController *weakSource = source;
    [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        CSSettingsAfterDismissingSheet(weakSheet, ^{
            UIViewController *page = weakSource;
            if (!CSSettingsCanPresentFrom(page) || !isCurrent()) return;
            if (preset == CSMessageStatisticsPresetCustomDays && days == 0) {
                CSStatisticsPromptForShortcutDays(page, analyze, @"", @"请输入天数，包含今天。", isCurrent, run);
            } else {
                run(preset, days, analyze);
            }
        });
    }]];
}

void CSMessageStatisticsChooseShortcut(UIViewController *source, UIView *anchor,
    BOOL statisticsEnabled, BOOL aiEnabled, BOOL (^isCurrent)(void), CSMessageStatisticsShortcutRun run) {
    if ((!statisticsEnabled && !aiEnabled) || !CSSettingsCanPresentFrom(source) || !isCurrent()) return;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"消息统计快捷指令"
        message:aiEnabled ? @"AI 总结会将本次统计和可读取的聊天正文发送至所选模型服务。" : nil
        preferredStyle:UIAlertControllerStyleActionSheet];
    if (statisticsEnabled) {
        CSStatisticsAddShortcut(sheet, @"统计今天", source, CSMessageStatisticsPresetToday, 0, NO, isCurrent, run);
        CSStatisticsAddShortcut(sheet, @"统计昨天", source, CSMessageStatisticsPresetYesterday, 0, NO, isCurrent, run);
        CSStatisticsAddShortcut(sheet, @"统计近 7 天", source, CSMessageStatisticsPresetLast7Days, 0, NO, isCurrent, run);
        CSStatisticsAddShortcut(sheet, @"统计近 30 天", source, CSMessageStatisticsPresetLast30Days, 0, NO, isCurrent, run);
        CSStatisticsAddShortcut(sheet, @"统计近 N 天", source, CSMessageStatisticsPresetCustomDays, 0, NO, isCurrent, run);
    }
    if (aiEnabled) {
        CSStatisticsAddShortcut(sheet, @"AI 总结今天", source, CSMessageStatisticsPresetCustomDays, 1, YES, isCurrent, run);
        CSStatisticsAddShortcut(sheet, @"AI 总结近 N 天", source, CSMessageStatisticsPresetCustomDays, 0, YES, isCurrent, run);
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    UIView *popoverAnchor = anchor.window == source.view.window ? anchor : source.view;
    sheet.popoverPresentationController.sourceView = popoverAnchor;
    sheet.popoverPresentationController.sourceRect = popoverAnchor.bounds;
    [source presentViewController:sheet animated:YES completion:nil];
}

static void CSStatisticsInstallShortcutCard(UIView *overlay, UIStackView *card, CGFloat maximumWidth) {
    overlay.backgroundColor = [UIColor colorWithWhite:0 alpha:0.36];
    overlay.accessibilityViewIsModal = YES;

    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.axis = UILayoutConstraintAxisVertical;
    card.spacing = 12;
    card.layoutMarginsRelativeArrangement = YES;
    card.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(18, 18, 14, 18);
    card.backgroundColor = UIColor.systemBackgroundColor;
    card.layer.cornerRadius = 16;
    card.clipsToBounds = YES;
    [overlay addSubview:card];

    UILayoutGuide *safeArea = overlay.safeAreaLayoutGuide;
    NSLayoutConstraint *preferredWidth = [card.widthAnchor constraintEqualToAnchor:safeArea.widthAnchor constant:-44];
    preferredWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:safeArea.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:safeArea.centerYAnchor],
        [card.widthAnchor constraintLessThanOrEqualToAnchor:safeArea.widthAnchor constant:-44],
        [card.widthAnchor constraintLessThanOrEqualToConstant:maximumWidth],
        preferredWidth,
    ]];
}

static void CSStatisticsPresentShortcutOverlay(UIViewController *source, UIViewController *overlay,
    dispatch_block_t completion) {
    overlay.modalPresentationStyle = UIModalPresentationOverFullScreen;
    overlay.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    overlay.modalInPresentation = YES;
    [source presentViewController:overlay animated:YES completion:completion];
}

static UIButton *CSStatisticsShortcutButton(NSString *title, NSString *symbol, UIButtonConfiguration *configuration,
    id target, SEL action) {
    configuration.title = title;
    configuration.image = [UIImage systemImageNamed:symbol];
    configuration.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:12
        weight:UIImageSymbolWeightSemibold];
    configuration.imagePadding = 5;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(8, 7, 8, 7);
    configuration.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    configuration.background.cornerRadius = 11;
    UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:nil];
    [button addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

@interface CSMessageStatisticsShortcutProgressViewController : UIViewController
@property(nonatomic, copy) dispatch_block_t cancel;
@end

@implementation CSMessageStatisticsShortcutProgressViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.isAccessibilityElement = NO;
    [spinner startAnimating];

    UILabel *status = [UILabel new];
    status.text = @"正在生成 AI 总结…";
    status.textColor = UIColor.labelColor;
    status.textAlignment = NSTextAlignmentCenter;
    status.numberOfLines = 0;
    status.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    status.adjustsFontForContentSizeCategory = YES;

    UIButtonConfiguration *cancelStyle = [UIButtonConfiguration grayButtonConfiguration];
    cancelStyle.baseForegroundColor = UIColor.labelColor;
    UIButton *cancel = CSStatisticsShortcutButton(@"取消", @"xmark", cancelStyle, self, @selector(cancelProgress));

    UIStackView *card = [[UIStackView alloc] initWithArrangedSubviews:@[spinner, status, cancel]];
    CSStatisticsInstallShortcutCard(self.view, card, 280);
    [NSLayoutConstraint activateConstraints:@[
        [card.heightAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.heightAnchor],
        [cancel.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
}

- (void)cancelProgress {
    dispatch_block_t cancel = self.cancel;
    self.cancel = nil;
    if (cancel) cancel();
}

- (BOOL)accessibilityPerformEscape {
    [self cancelProgress];
    return YES;
}

@end

@interface CSMessageStatisticsShortcutResultViewController : UIViewController
@property(nonatomic, copy) NSString *result;
@property(nonatomic, copy) CSMessageStatisticsShortcutResultCompletion complete;
@end

@implementation CSMessageStatisticsShortcutResultViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"关闭"
        style:UIBarButtonItemStylePlain target:self action:@selector(closeResult)];
    UIBarButtonItem *copy = [[UIBarButtonItem alloc] initWithTitle:@"复制"
        style:UIBarButtonItemStylePlain target:self action:@selector(copyResult)];
    UIBarButtonItem *send = [[UIBarButtonItem alloc] initWithTitle:@"发送"
        style:UIBarButtonItemStyleDone target:self action:@selector(sendResult)];
    self.navigationItem.rightBarButtonItems = @[send, copy];

    UITextView *textView = [UITextView new];
    textView.translatesAutoresizingMaskIntoConstraints = NO;
    textView.backgroundColor = UIColor.clearColor;
    textView.textColor = UIColor.labelColor;
    textView.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    textView.adjustsFontForContentSizeCategory = YES;
    textView.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    textView.editable = NO;
    textView.selectable = NO;
    textView.text = self.result;
    [self.view addSubview:textView];

    UILayoutGuide *safeArea = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [textView.topAnchor constraintEqualToAnchor:safeArea.topAnchor],
        [textView.bottomAnchor constraintEqualToAnchor:safeArea.bottomAnchor],
        [textView.leadingAnchor constraintEqualToAnchor:safeArea.leadingAnchor],
        [textView.trailingAnchor constraintEqualToAnchor:safeArea.trailingAnchor],
    ]];
}

- (void)finishWithAction:(CSMessageStatisticsShortcutResultAction)action {
    CSMessageStatisticsShortcutResultCompletion complete = self.complete;
    if (!complete) return;
    self.complete = nil;
    [self.navigationController dismissViewControllerAnimated:YES completion:^{ complete(action); }];
}

- (void)closeResult { [self finishWithAction:CSMessageStatisticsShortcutResultActionCancel]; }
- (void)copyResult { [self finishWithAction:CSMessageStatisticsShortcutResultActionCopy]; }
- (void)sendResult { [self finishWithAction:CSMessageStatisticsShortcutResultActionSend]; }

- (BOOL)accessibilityPerformEscape {
    [self closeResult];
    return YES;
}

@end

UIViewController *CSMessageStatisticsShowShortcutProgress(UIViewController *source, dispatch_block_t ready, dispatch_block_t cancel) {
    if (!CSSettingsCanPresentFrom(source)) return nil;

    CSMessageStatisticsShortcutProgressViewController *progress = [CSMessageStatisticsShortcutProgressViewController new];
    progress.cancel = cancel;
    CSStatisticsPresentShortcutOverlay(source, progress, ready);
    return progress;
}

UIViewController *CSMessageStatisticsShowShortcutResult(UIViewController *source, NSString *result,
    BOOL analyze, CSMessageStatisticsShortcutResultCompletion complete) {
    if (!result.length || !CSSettingsCanPresentFrom(source)) return nil;

    CSMessageStatisticsShortcutResultViewController *preview = [CSMessageStatisticsShortcutResultViewController new];
    preview.title = analyze ? @"AI 总结" : @"统计结果";
    preview.result = result;
    preview.complete = complete;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:preview];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    navigation.modalInPresentation = YES;
    [source presentViewController:navigation animated:YES completion:nil];
    return navigation;
}
