#import "CSCalendarMemoListViewController.h"
#import "CSCalendarMemoStore.h"
#import "CSCloseFriendBridge.h"
#import "CSSettingsTableViewController.h"
#import "CSSettingTableViewCell.h"

// Local calendar keys sort lexically. Show today and upcoming days first, then
// history in reverse order. The store already puts completed items last.
static NSArray<NSArray<NSDictionary *> *> *CSMemoSections(NSArray<NSDictionary *> *records,
                                                         NSString *today, NSInteger filter, NSString *query) {
    NSMutableDictionary<NSString *, NSMutableArray *> *groups = [NSMutableDictionary dictionary];
    NSString *term = [query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSDictionary *memo in records) {
        BOOL done = [memo[@"completed"] boolValue];
        if ((filter == 1 && done) || (filter == 2 && !done)) continue;
        if (term.length && ![memo[@"content"] localizedCaseInsensitiveContainsString:term]) continue;
        NSString *date = memo[@"date"];
        if (!groups[date]) groups[date] = [NSMutableArray array];
        [groups[date] addObject:memo];
    }
    NSArray *days = [groups.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL pastA = [a compare:today] == NSOrderedAscending;
        BOOL pastB = [b compare:today] == NSOrderedAscending;
        if (pastA != pastB) return pastA ? NSOrderedDescending : NSOrderedAscending;
        return pastA ? [b compare:a] : [a compare:b];
    }];
    NSMutableArray *sections = [NSMutableArray arrayWithCapacity:days.count];
    for (NSString *day in days) [sections addObject:groups[day]];
    return sections;
}

static NSString *CSMemoDayTitle(NSString *key) {
    NSDate *date = CSCalendarMemoDateFromKey(key);
    if (!date) return key;
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *parts = [calendar components:NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitWeekday fromDate:date];
    NSString *prefix = [calendar isDateInToday:date] ? @"今天 · " :
        (parts.year == [calendar component:NSCalendarUnitYear fromDate:NSDate.date] ? @"" :
            [NSString stringWithFormat:@"%ld年", (long)parts.year]);
    return [NSString stringWithFormat:@"%@%ld月%ld日 星期%@", prefix, (long)parts.month, (long)parts.day,
            @[@"日",@"一",@"二",@"三",@"四",@"五",@"六"][parts.weekday-1]];
}

static void CSMemoShowError(UIViewController *controller, NSError *error) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"无法更新备忘录"
        message:error.localizedDescription ?: @"请稍后再试。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [controller presentViewController:alert animated:YES completion:nil];
}

// Keep one account-bound store for the sheet's entire lifetime, including an
// open editor. A different account must never inherit a draft or a row action.
@interface CSCalendarMemoSheet : UINavigationController
@property(nonatomic, strong) CSCalendarMemoStore *store;
@end

@implementation CSCalendarMemoSheet
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.tintColor = UIColor.systemGreenColor;
    for (NSString *name in @[@"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification,
                              UIApplicationWillResignActiveNotification, UIApplicationDidBecomeActiveNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(checkAccount:) name:name object:nil];
    }
}

- (void)checkAccount:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self checkAccount:notification]; });
        return;
    }
    BOOL current = self.store.isCurrent;
    self.viewIfLoaded.hidden = !current || UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        [notification.name isEqual:UIApplicationWillResignActiveNotification];
    if (!current && !self.isBeingDismissed && self.presentingViewController.presentedViewController == self) {
        [self.view endEditing:YES];
        [self.presentingViewController dismissViewControllerAnimated:NO completion:nil];
    }
}
@end

static void CSMemoPresentSheet(UIViewController *presenter, UIViewController *root, CSCalendarMemoStore *store, BOOL compact) {
    CSCalendarMemoSheet *sheet = [[CSCalendarMemoSheet alloc] initWithRootViewController:root];
    sheet.store = store;
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    UISheetPresentationController *presentation = sheet.sheetPresentationController;
    presentation.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    presentation.selectedDetentIdentifier = compact ? UISheetPresentationControllerDetentIdentifierMedium :
        UISheetPresentationControllerDetentIdentifierLarge;
    presentation.prefersGrabberVisible = YES;
    [presenter presentViewController:sheet animated:YES completion:nil];
}

@interface CSCalendarMemoEditor : UIViewController <UITextViewDelegate, UIAdaptivePresentationControllerDelegate>
@property(nonatomic, strong) CSCalendarMemoStore *store;
@property(nonatomic, copy) NSDictionary *memo;
@property(nonatomic, copy) NSString *day;
@property(nonatomic, strong) UIDatePicker *datePicker;
@property(nonatomic, strong) UITextView *textView;
@property(nonatomic, strong) UILabel *placeholder;
@property(nonatomic) BOOL focused;
@end

@implementation CSCalendarMemoEditor
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.memo ? @"编辑备忘录" : @"新增备忘录";
    self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave
        target:self action:@selector(save)];
    UILabel *dateLabel = [UILabel new];
    dateLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    dateLabel.text = @"日期";
    self.datePicker = [UIDatePicker new];
    self.datePicker.datePickerMode = UIDatePickerModeDate;
    self.datePicker.preferredDatePickerStyle = UIDatePickerStyleCompact;
    self.datePicker.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
    self.datePicker.calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    self.datePicker.date = CSCalendarMemoDateFromKey(self.day) ?: NSDate.date;
    [self.datePicker addTarget:self action:@selector(updateEditor) forControlEvents:UIControlEventValueChanged];
    UIStackView *dateRow = [[UIStackView alloc] initWithArrangedSubviews:@[dateLabel, self.datePicker]];
    dateRow.alignment = UIStackViewAlignmentCenter;
    dateRow.layoutMargins = UIEdgeInsetsMake(7, 15, 7, 10);
    dateRow.layoutMarginsRelativeArrangement = YES;
    dateRow.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    dateRow.layer.cornerRadius = 14;
    [dateLabel setContentHuggingPriority:UILayoutPriorityDefaultLow - 1 forAxis:UILayoutConstraintAxisHorizontal];

    self.textView = [UITextView new];
    self.textView.textContainerInset = UIEdgeInsetsMake(14, 10, 14, 10);
    self.textView.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.textView.adjustsFontForContentSizeCategory = YES;
    self.textView.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
    self.textView.layer.cornerRadius = 14;
    self.textView.text = self.memo[@"content"] ?: @"";
    self.textView.accessibilityLabel = @"备忘录内容";
    self.textView.delegate = self;
    self.placeholder = [UILabel new];
    self.placeholder.text = @"写下要记的事…";
    self.placeholder.font = self.textView.font;
    self.placeholder.textColor = UIColor.placeholderTextColor;
    self.placeholder.isAccessibilityElement = NO;
    [self.textView addSubview:self.placeholder];
    [self.view addSubview:dateRow];
    [self.view addSubview:self.textView];
    dateRow.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.placeholder.translatesAutoresizingMaskIntoConstraints = NO;
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [dateRow.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [dateRow.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:18],
        [dateRow.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18],
        [self.textView.topAnchor constraintEqualToAnchor:dateRow.bottomAnchor constant:16],
        [self.textView.leadingAnchor constraintEqualToAnchor:dateRow.leadingAnchor],
        [self.textView.trailingAnchor constraintEqualToAnchor:dateRow.trailingAnchor],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-12],
        [self.placeholder.topAnchor constraintEqualToAnchor:self.textView.topAnchor constant:14],
        [self.placeholder.leadingAnchor constraintEqualToAnchor:self.textView.leadingAnchor constant:15],
    ]];
    [self updateEditor];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.store.isCurrent) return;
    self.navigationController.presentationController.delegate = self;
    if (!self.focused && !self.memo) [self.textView becomeFirstResponder];
    self.focused = YES;
}

- (BOOL)hasChanges {
    return ![self.textView.text isEqual:(self.memo[@"content"] ?: @"")] ||
        ![CSCalendarMemoDateKey(self.datePicker.date) isEqual:self.day];
}

- (void)updateEditor {
    self.placeholder.hidden = self.textView.text.length > 0;
    self.navigationItem.rightBarButtonItem.enabled =
        [self.textView.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length > 0;
    self.navigationController.modalInPresentation = self.hasChanges;
}

- (void)textViewDidChange:(UITextView *)textView { [self updateEditor]; }

- (void)closeEditor {
    [self.view endEditing:YES];
    self.navigationController.modalInPresentation = NO;
    self.navigationController.presentationController.delegate = nil;
    if (self.navigationController.viewControllers.firstObject == self) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
    } else [self.navigationController popViewControllerAnimated:YES];
}

- (void)presentationControllerDidAttemptToDismiss:(UIPresentationController *)presentationController {
    [self cancel];
}

- (void)cancel {
    if (!self.hasChanges) { [self closeEditor]; return; }
    if (self.presentedViewController) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"放弃未保存的修改？"
        message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"继续编辑" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"放弃" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [self closeEditor];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)save {
    if (!self.store.isCurrent) return;
    self.navigationItem.rightBarButtonItem.enabled = NO;
    NSError *error = nil;
    if (![self.store saveMemoID:self.memo[@"id"] date:CSCalendarMemoDateKey(self.datePicker.date)
                          content:self.textView.text error:&error]) {
        [self updateEditor];
        CSMemoShowError(self, error);
        return;
    }
    [self closeEditor];
}
@end

@interface CSCalendarMemoCell : UITableViewCell
@property(nonatomic, strong) UIButton *check;
@property(nonatomic, strong) UILabel *body;
@property(nonatomic, copy) void (^toggle)(void);
@end

@implementation CSCalendarMemoCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.selectedBackgroundView = [UIView new];
        self.selectedBackgroundView.backgroundColor = UIColor.tertiarySystemGroupedBackgroundColor;
        self.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        _check = [UIButton buttonWithType:UIButtonTypeSystem];
        [_check addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        _body = [UILabel new];
        _body.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        _body.adjustsFontForContentSizeCategory = YES;
        _body.numberOfLines = 3;
        for (UIView *view in @[_body, _check]) {
            view.translatesAutoresizingMaskIntoConstraints = NO;
            [self.contentView addSubview:view];
        }
        [NSLayoutConstraint activateConstraints:@[
            [_check.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:7.5],
            [_check.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_check.widthAnchor constraintEqualToConstant:44],
            [_check.heightAnchor constraintEqualToConstant:44],
            [_body.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:54],
            [_body.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-8],
            [_body.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [_body.topAnchor constraintGreaterThanOrEqualToAnchor:self.contentView.topAnchor constant:12],
            [self.contentView.heightAnchor constraintGreaterThanOrEqualToConstant:44],
        ]];
        self.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    }
    return self;
}

- (void)tapped { if (self.toggle) self.toggle(); }
@end

@interface CSCalendarMemoListViewController : CSSettingsTableViewController <UISearchBarDelegate>
@property(nonatomic, strong) CSCalendarMemoStore *store;
@property(nonatomic, copy) NSString *day;
@property(nonatomic, strong) UISearchBar *search;
@property(nonatomic, strong) UISegmentedControl *filter;
@property(nonatomic, copy) NSArray<NSDictionary *> *records;
@property(nonatomic, copy) NSArray<NSArray<NSDictionary *> *> *sections;
@property(nonatomic) BOOL settingsPage;
@end

@implementation CSCalendarMemoListViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = UIColor.systemGroupedBackgroundColor;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [CSSettingTableViewCell registerToTableView:self.tableView];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
        target:self action:@selector(add)];
    if (!self.settingsPage && self.navigationController.viewControllers.firstObject == self)
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(close)];
    [self.tableView registerClass:CSCalendarMemoCell.class forCellReuseIdentifier:@"memo"];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 46;
    if (!self.day) {
        self.search = [UISearchBar new];
        self.search.placeholder = @"搜索备忘录";
        self.search.searchBarStyle = UISearchBarStyleMinimal;
        self.search.searchTextField.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
        self.search.delegate = self;
        self.filter = [[UISegmentedControl alloc] initWithItems:@[@"全部", @"未完成", @"已完成"]];
        self.filter.selectedSegmentIndex = 0;
        [self.filter addTarget:self action:@selector(applyFilter) forControlEvents:UIControlEventValueChanged];
        UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 96)];
        [header addSubview:self.search];
        [header addSubview:self.filter];
        self.tableView.tableHeaderView = header;
    }
    if (self.settingsPage) {
        // A pushed settings page has no CSCalendarMemoSheet to obscure it at an account boundary.
        for (NSString *name in @[@"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification,
                                  UIApplicationWillResignActiveNotification, UIApplicationDidBecomeActiveNotification]) {
            [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(checkSettingsAccount:) name:name object:nil];
        }
    }
    for (NSString *name in @[CSCalendarMemosDidChangeNotification, NSCalendarDayChangedNotification,
                              NSSystemTimeZoneDidChangeNotification, UIApplicationDidBecomeActiveNotification]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:name object:nil];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.search) return;
    UIEdgeInsets margins = self.tableView.layoutMargins;
    CGFloat left = MAX(20, margins.left), right = MAX(20, margins.right);
    CGFloat width = MAX(0, CGRectGetWidth(self.tableView.bounds) - left - right);
    self.search.frame = CGRectMake(left - 8, 0, width + 16, 56);
    self.filter.frame = CGRectMake(left, 60, width, 32);
}

- (void)checkSettingsAccount:(NSNotification *)notification {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self checkSettingsAccount:notification]; });
        return;
    }
    BOOL valid = self.store.isCurrent;
    self.viewIfLoaded.hidden = !valid || UIApplication.sharedApplication.applicationState != UIApplicationStateActive ||
        [notification.name isEqual:UIApplicationWillResignActiveNotification];
    if (valid) return;
    [self.viewIfLoaded endEditing:YES];
    self.records = nil;
    self.sections = nil;
    self.search.text = nil;
    if (self.navigationController.topViewController == self && !self.isMovingFromParentViewController)
        [self.navigationController popViewControllerAnimated:NO];
}

- (void)changed:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.navigationController.topViewController == self) [self reload];
    });
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (self.settingsPage) [self checkSettingsAccount:nil];
    [self reload];
}

- (void)close { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }

- (void)reload {
    if (!self.store.isCurrent) return;
    self.title = self.day ? CSMemoDayTitle(self.day) : @"全部备忘录";
    self.records = [self.store memosForDate:self.day];
    [self applyFilter];
}

- (void)applyFilter {
    if (!self.store.isCurrent) return;
    self.sections = CSMemoSections(self.records, CSCalendarMemoDateKey(NSDate.date),
                                   self.filter.selectedSegmentIndex, self.search.text);
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text { [self applyFilter]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }
- (void)add { [self editMemo:nil]; }

- (void)editMemo:(NSDictionary *)memo {
    if (!self.store.isCurrent || self.navigationController.topViewController != self) return;
    [self.view endEditing:YES];
    CSCalendarMemoEditor *editor = [CSCalendarMemoEditor new];
    editor.store = self.store;
    editor.memo = memo;
    editor.day = memo[@"date"] ?: self.day ?: CSCalendarMemoDateKey(NSDate.date);
    if (self.settingsPage) {
        // Keep the editor's draft and dismissal delegate off WeChat's navigation controller.
        if (!self.presentedViewController) CSMemoPresentSheet(self, editor, self.store, NO);
        return;
    }
    [self.navigationController pushViewController:editor animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return MAX(1, self.sections.count + (self.day ? 1 : 0)); }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == (NSInteger)self.sections.count ? (self.day ? 2 : 1) : self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == (NSInteger)self.sections.count) {
        if (self.day) return self.sections.count ? nil : @"当天暂无备忘录";
        return self.store.count ? @"没有符合条件的备忘录" : @"暂无备忘录";
    }
    NSArray *memos = self.sections[section];
    if (!self.day) return CSMemoDayTitle(memos.firstObject[@"date"]);
    NSUInteger pending = 0;
    for (NSDictionary *memo in memos) if (![memo[@"completed"] boolValue]) pending++;
    return [NSString stringWithFormat:@"%lu 条备忘录 · %lu 条待完成", (unsigned long)memos.count, (unsigned long)pending];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == (NSInteger)self.sections.count) {
        CSSettingTableViewCell *action = [tableView dequeueReusableCellWithIdentifier:CSSettingTableViewCell.reuseIdentifier forIndexPath:path];
        CSSettingItem *item = path.row ?
            [CSSettingItem actionItemWithTitle:@"全部备忘录" iconName:@"list.bullet.rectangle" iconColor:UIColor.systemOrangeColor] :
            [CSSettingItem actionItemWithTitle:@"新增备忘录" iconName:@"plus.circle.fill" iconColor:UIColor.systemGreenColor];
        [action configureWithItem:item];
        return action;
    }
    CSCalendarMemoCell *cell = [tableView dequeueReusableCellWithIdentifier:@"memo" forIndexPath:path];
    NSDictionary *memo = self.sections[path.section][path.row];
    BOOL done = [memo[@"completed"] boolValue];
    cell.body.attributedText = [[NSAttributedString alloc] initWithString:memo[@"content"] attributes:
        @{NSStrikethroughStyleAttributeName:@(done ? NSUnderlineStyleSingle : NSUnderlineStyleNone)}];
    cell.body.textColor = done ? UIColor.secondaryLabelColor : UIColor.labelColor;
    cell.check.accessibilityLabel = done ? @"标记为未完成" : @"标记为已完成";
    cell.check.tintColor = done ? UIColor.systemGreenColor : UIColor.tertiaryLabelColor;
    [cell.check setImage:[UIImage systemImageNamed:done ? @"checkmark.circle.fill" : @"circle"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:22]] forState:UIControlStateNormal];
    __weak typeof(self) weakSelf = self;
    cell.toggle = ^{
        CSCalendarMemoListViewController *page = weakSelf;
        if (!page.store.isCurrent) return;
        NSError *error = nil;
        if (![page.store setCompleted:!done memoID:memo[@"id"] error:&error]) CSMemoShowError(page, error);
    };
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    if (!self.store.isCurrent) return;
    if (path.section < (NSInteger)self.sections.count) { [self editMemo:self.sections[path.section][path.row]]; return; }
    if (path.row == 0) { [self add]; return; }
    CSCalendarMemoListViewController *all = [[CSCalendarMemoListViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    all.store = self.store;
    self.navigationController.sheetPresentationController.selectedDetentIdentifier = UISheetPresentationControllerDetentIdentifierLarge;
    [self.navigationController pushViewController:all animated:YES];
}

- (void)confirmDelete:(NSDictionary *)memo {
    if (!self.store.isCurrent || self.navigationController.topViewController != self) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"删除这条备忘录？"
        message:@"删除后无法撤销。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"删除" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        if (!self.store.isCurrent) return;
        NSError *error = nil;
        if (![self.store deleteMemoID:memo[@"id"] error:&error]) {
            dispatch_async(dispatch_get_main_queue(), ^{ CSMemoShowError(self, error); });
        }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section >= (NSInteger)self.sections.count) return nil;
    NSDictionary *memo = self.sections[path.section][path.row];
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除"
        handler:^(__unused UIContextualAction *action, __unused UIView *view, void (^completion)(BOOL)) {
            completion(NO);
            [self confirmDelete:memo];
        }];
    UISwipeActionsConfiguration *config = [UISwipeActionsConfiguration configurationWithActions:@[remove]];
    config.performsFirstActionWithFullSwipe = NO;
    return config;
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)path
                                    point:(CGPoint)point {
    if (path.section >= (NSInteger)self.sections.count) return nil;
    NSDictionary *memo = self.sections[path.section][path.row];
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(__unused NSArray *suggested) {
        UIAction *copy = [UIAction actionWithTitle:@"复制" image:[UIImage systemImageNamed:@"doc.on.doc"] identifier:nil
            handler:^(__unused UIAction *action) {
                if (self.store.isCurrent) UIPasteboard.generalPasteboard.string = memo[@"content"];
            }];
        UIAction *edit = [UIAction actionWithTitle:@"编辑" image:[UIImage systemImageNamed:@"pencil"] identifier:nil
            handler:^(__unused UIAction *action) { [self editMemo:memo]; }];
        UIAction *remove = [UIAction actionWithTitle:@"删除" image:[UIImage systemImageNamed:@"trash"] identifier:nil
            handler:^(__unused UIAction *action) { [self confirmDelete:memo]; }];
        remove.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:@"" children:@[copy,edit,remove]];
    }];
}
@end

void CSCalendarPresentMemos(UIViewController *presenter, NSString *dateKey) {
    if (!NSThread.isMainThread || !presenter.viewIfLoaded.window || presenter.presentedViewController ||
        presenter.isBeingDismissed || presenter.isMovingFromParentViewController) return;
    CSCalendarMemoStore *store = [CSCalendarMemoStore currentStore];
    if (!store.isCurrent || (dateKey && !CSCalendarMemoDateFromKey(dateKey))) return;
    UIViewController *root;
    if (dateKey && ![store memosForDate:dateKey].count) {
        CSCalendarMemoEditor *editor = [CSCalendarMemoEditor new];
        editor.store = store;
        editor.day = dateKey;
        root = editor;
    } else {
        CSCalendarMemoListViewController *list = [[CSCalendarMemoListViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
        list.store = store;
        list.day = dateKey;
        root = list;
    }
    if (!dateKey && presenter.navigationController) {
        if (presenter.navigationController.topViewController != presenter) return;
        ((CSCalendarMemoListViewController *)root).settingsPage = YES;
        [presenter.navigationController pushViewController:root animated:YES];
        return;
    }
    CSMemoPresentSheet(presenter, root, store, dateKey != nil);
}
