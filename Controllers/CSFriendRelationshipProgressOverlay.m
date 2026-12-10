#import "CSFriendRelationshipProgressOverlay.h"
#import "CSFriendRelationshipProgressView.h"
#import "CSFriendRelationshipProgressPolicy.h"
#import "CSFriendRelationshipCoordinator.h"
#import "CSFriendRelationshipViewController.h"
#import "CSSettingsPresentation.h"
#import "CSBackupBootstrap.h"
#import "CSGroupNativeBridge.h"
#import "CSCloseFriendBridge.h"
#import <objc/runtime.h>
#import <objc/message.h>

static NSString *const CSFriendProgressPositionKey = @"com.wechat.enhance.friend_check.progress_position";
static CSFriendRelationshipProgressOverlay *CSFriendProgressOverlay;

static BOOL CSFriendProgressClass(id object, Class expected) {
    for (Class cls = object_getClass(object); cls; cls = class_getSuperclass(cls))
        if (cls == expected) return YES;
    return NO;
}

static UIViewController *CSFriendProgressVisibleController(UIWindow *window, BOOL ignoringAlerts) {
    UIViewController *page = window.rootViewController;
    for (NSUInteger depth = 0; page && depth < 24; depth++) {
        UIViewController *next = page.presentedViewController;
        if (next.isBeingDismissed || (ignoringAlerts && CSFriendProgressClass(next, UIAlertController.class))) next = nil;
        if (!next && CSFriendProgressClass(page, UINavigationController.class))
            next = ignoringAlerts ? ((UINavigationController *)page).topViewController : ((UINavigationController *)page).visibleViewController;
        if (!next) {
            SEL selector = @selector(selectedViewController);
            Method method = class_getInstanceMethod(object_getClass(page), selector);
            char type[16] = {0};
            if (method && method_getNumberOfArguments(method) == 2) {
                method_getReturnType(method, type, sizeof(type));
                if (type[0] == '@') {
                    id selected = ((id (*)(id, SEL))objc_msgSend)(page, selector);
                    if (CSFriendProgressClass(selected, UIViewController.class)) next = selected;
                }
            }
        }
        if (!next || next == page) break;
        page = next;
    }
    return page;
}

@interface CSFriendProgressContainer : UIView
@property(nonatomic, strong) CSFriendRelationshipProgressView *card;
@property(nonatomic, copy) void (^layoutHandler)(void);
@end

@implementation CSFriendProgressContainer
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || self.alpha < .01 || !self.userInteractionEnabled) return nil;
    return [self.card hitTest:[self.card convertPoint:point fromView:self] withEvent:event];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.layoutHandler) self.layoutHandler();
}
- (void)safeAreaInsetsDidChange { [super safeAreaInsetsDidChange]; [self setNeedsLayout]; }
@end

@interface CSFriendRelationshipProgressOverlay () <UIGestureRecognizerDelegate>
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, strong) NSMapTable<UIViewController *, NSDictionary *> *settingsPages;
@property(nonatomic, strong) CSFriendProgressContainer *container;
@property(nonatomic, strong) CSFriendRelationshipProgressSnapshot *progress;
@property(nonatomic) CGPoint position, dragOrigin;
@property(nonatomic) CGRect keyboardFrame;
@property(nonatomic) NSTimeInterval finishUntil;
@property(nonatomic) BOOL suppressed, refreshPending, opening, dragging;
- (void)scheduleRefresh;
- (void)refresh;
@end

@implementation CSFriendRelationshipProgressOverlay
+ (instancetype)shared {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ CSFriendProgressOverlay = [self new]; });
    return CSFriendProgressOverlay;
}
- (instancetype)init {
    if ((self = [super init])) {
        _settingsPages = [NSMapTable weakToStrongObjectsMapTable];
        _position = CGPointMake(1, .45);
        _keyboardFrame = CGRectNull;
        NSDictionary *saved = [NSUserDefaults.standardUserDefaults objectForKey:CSFriendProgressPositionKey];
        if ([saved isKindOfClass:NSDictionary.class] &&
            [saved[@"x"] isKindOfClass:NSNumber.class] && [saved[@"y"] isKindOfClass:NSNumber.class])
            _position = CGPointMake([saved[@"x"] doubleValue], [saved[@"y"] doubleValue]);
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserver:self selector:@selector(progressChanged:) name:CSFriendRelationshipDidChangeNotification object:nil];
        for (NSString *name in @[UIApplicationWillResignActiveNotification, UIApplicationDidEnterBackgroundNotification,
                                 UISceneWillDeactivateNotification, UISceneDidEnterBackgroundNotification, UISceneDidDisconnectNotification])
            [center addObserver:self selector:@selector(deactivated:) name:name object:nil];
        for (NSString *name in @[UIApplicationDidBecomeActiveNotification, UISceneDidActivateNotification])
            [center addObserver:self selector:@selector(activated:) name:name object:nil];
        for (NSString *name in @[@"CSBackupAccountChanged", CSCloseFriendPolicyDidChangeNotification])
            [center addObserver:self selector:@selector(accountChanged:) name:name object:nil];
        for (NSString *name in @[UIKeyboardWillChangeFrameNotification, UIKeyboardWillHideNotification])
            [center addObserver:self selector:@selector(keyboardChanged:) name:name object:nil];
        [center addObserver:self selector:@selector(progressChanged:) name:UIContentSizeCategoryDidChangeNotification object:nil];
    }
    return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (void)settingsPageVisibilityChanged:(UIViewController *)page account:(NSString *)account epoch:(NSUInteger)epoch {
    if (!NSThread.isMainThread) return;
    [self.settingsPages setObject:@{@"account":account, @"epoch":@(epoch)} forKey:page];
    UIWindow *window = page.viewIfLoaded.window;
    if (window && window != self.window && epoch == CSBackupAccountEpoch() && [account isEqualToString:CSGroupCurrentAccountID()]) {
        [self hide];
        self.window = window;
        self.keyboardFrame = CGRectNull;
    }
    [self scheduleRefresh];
    id<UIViewControllerTransitionCoordinator> transition = page.transitionCoordinator;
    [transition animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [self scheduleRefresh];
    }];
}
- (BOOL)isActive {
    UIWindow *window = self.window;
    return !self.suppressed && window && !window.hidden && window.alpha > .01 &&
        UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        (!window.windowScene || window.windowScene.activationState == UISceneActivationStateForegroundActive);
}
- (BOOL)isCurrent:(CSFriendRelationshipProgressSnapshot *)snapshot {
    return snapshot.accountID.length && CSBackupIsReady() && !CSBackupAccountIsSuspended() &&
        snapshot.accountEpoch == CSBackupAccountEpoch() &&
        [snapshot.accountID isEqualToString:CSGroupCurrentAccountID()];
}
- (BOOL)settingsPageVisible {
    UIViewController *visible = CSFriendProgressVisibleController(self.window, YES);
    for (UIViewController *page in self.settingsPages.keyEnumerator) {
        NSDictionary *binding = [self.settingsPages objectForKey:page];
        if ([binding[@"epoch"] unsignedIntegerValue] != CSBackupAccountEpoch() ||
            ![binding[@"account"] isEqual:CSGroupCurrentAccountID()]) continue;
        if (page.viewIfLoaded.window != self.window || page.isBeingDismissed) continue;
        for (UIViewController *owner = visible; owner; owner = owner.parentViewController)
            if (owner == page) return YES;
    }
    return NO;
}
- (void)scheduleRefresh {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self scheduleRefresh]; });
        return;
    }
    if (self.refreshPending) return;
    self.refreshPending = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.refreshPending = NO;
        [self refresh];
    });
}
- (void)refresh {
    if (![self isActive]) {
        self.finishUntil = 0;
        [self hide];
        return;
    }
    CSFriendRelationshipProgressSnapshot *snapshot = CSFriendRelationshipCoordinator.shared.progressSnapshot;
    CSFriendRelationshipProgressPresentation state = {
        .active = [self isActive], .accountValid = [self isCurrent:snapshot],
        .pageVisible = [self settingsPageVisible], .running = snapshot.running, .finishUntil = self.finishUntil
    };
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    BOOL sameAccount = self.progress && self.progress.accountEpoch == snapshot.accountEpoch &&
        [self.progress.accountID isEqualToString:snapshot.accountID];
    NSTimeInterval finishUntil = CSFriendRelationshipProgressFinishDeadline(state, self.progress.running,
        sameAccount, self.container.superview != nil, now);
    if (finishUntil > self.finishUntil) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [weakSelf refresh]; });
    }
    self.finishUntil = finishUntil > now ? finishUntil : 0;
    state.finishUntil = self.finishUntil;
    self.progress = snapshot;
    if (!snapshot.totalCount || !CSFriendRelationshipProgressShouldDisplay(state, now)) { [self hide]; return; }
    [self createContainer];
    NSString *title = snapshot.running ? @"好友检测" : snapshot.pauseReason.length ? @"已暂停" : @"检测完成";
    [self.container.card updateWithTitle:title completed:snapshot.completedCount total:snapshot.totalCount];
    if (self.container.superview != self.window) {
        [self.container removeFromSuperview];
        [self.window addSubview:self.container];
    }
    self.container.frame = self.window.bounds;
    [self.window bringSubviewToFront:self.container];
    [self.container setNeedsLayout];
    [self.container layoutIfNeeded];
}
- (void)createContainer {
    if (self.container) return;
    CSFriendProgressContainer *container = [[CSFriendProgressContainer alloc] initWithFrame:self.window.bounds];
    container.backgroundColor = UIColor.clearColor;
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    container.card = [CSFriendRelationshipProgressView new];
    [container.card addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    pan.maximumNumberOfTouches = 1;
    pan.cancelsTouchesInView = YES;
    pan.delegate = self;
    [container.card addGestureRecognizer:pan];
    [container addSubview:container.card];
    __weak typeof(self) weakSelf = self;
    container.layoutHandler = ^{ [weakSelf layoutCard]; };
    self.container = container;
}
- (void)hide {
    self.dragging = NO;
    [self.container removeFromSuperview];
}
- (CGRect)availableRect {
    UIEdgeInsets safe = self.window.safeAreaInsets;
    safe.top += 2; safe.left += 2; safe.bottom += 2; safe.right += 2;
    return UIEdgeInsetsInsetRect(self.window.bounds, safe);
}
- (CGRect)availableRectAboveKeyboard {
    CGRect available = [self availableRect];
    if (!CGRectIsNull(self.keyboardFrame)) {
        CGRect keyboard = [self.window convertRect:self.keyboardFrame fromWindow:nil];
        if (CGRectIntersectsRect(available, keyboard))
            available.size.height = MAX(1, MIN(CGRectGetMaxY(available), CGRectGetMinY(keyboard) - 12) - CGRectGetMinY(available));
    }
    return available;
}
- (void)layoutCard {
    if (self.dragging || !self.container.superview) return;
    CGSize size = self.container.card.preferredSize;
    CGRect frame = CSFriendRelationshipProgressFrame([self availableRect], size, self.position);
    CGRect available = [self availableRectAboveKeyboard];
    self.container.card.frame = CSFriendRelationshipProgressFrame(available, size,
        CSFriendRelationshipProgressPosition(available, frame));
}
- (void)drag:(UIPanGestureRecognizer *)pan {
    if (![self isActive] || !self.container.superview) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.dragging = YES;
        self.dragOrigin = self.container.card.frame.origin;
    }
    if (!self.dragging) return;
    CGPoint translation = [pan translationInView:self.container];
    CGRect frame = self.container.card.frame;
    frame.origin = CGPointMake(self.dragOrigin.x + translation.x, self.dragOrigin.y + translation.y);
    CGRect available = [self availableRectAboveKeyboard];
    self.container.card.frame = CSFriendRelationshipProgressFrame(available, frame.size,
        CSFriendRelationshipProgressPosition(available, frame));
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) {
        self.dragging = NO;
        self.position = CSFriendRelationshipProgressPosition([self availableRect], self.container.card.frame);
        [NSUserDefaults.standardUserDefaults setObject:@{@"x":@(self.position.x), @"y":@(self.position.y)} forKey:CSFriendProgressPositionKey];
        [self layoutCard];
    }
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    (void)gesture;
    return [self isActive] && !self.opening && self.container.superview != nil;
}
- (void)openSettings {
    if (self.opening || self.dragging || ![self isActive] || ![self isCurrent:self.progress]) return;
    UIViewController *source = CSFriendProgressVisibleController(self.window, NO);
    if (!CSSettingsCanPresentFrom(source) || source.transitionCoordinator || source.navigationController.transitionCoordinator ||
        CSFriendProgressClass(source, UIAlertController.class)) return;
    [source.view endEditing:YES];
    UINavigationController *navigation = source.navigationController;
    self.opening = YES;
    for (UIViewController *page in navigation.viewControllers) {
        NSDictionary *binding = [self.settingsPages objectForKey:page];
        if ([binding[@"account"] isEqual:self.progress.accountID] &&
            [binding[@"epoch"] unsignedIntegerValue] == self.progress.accountEpoch) {
            [navigation popToViewController:page animated:YES];
            [self finishOpeningFrom:page];
            return;
        }
    }
    CSFriendRelationshipViewController *page = [CSFriendRelationshipViewController new];
    page.hidesBottomBarWhenPushed = YES;
    if (navigation) [navigation pushViewController:page animated:YES];
    else {
        UINavigationController *host = [[UINavigationController alloc] initWithRootViewController:page];
        host.modalPresentationStyle = UIModalPresentationFormSheet;
        page.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
            target:self action:@selector(closeSettings:)];
        [source presentViewController:host animated:YES completion:nil];
    }
    [self finishOpeningFrom:page];
}
- (void)finishOpeningFrom:(UIViewController *)page {
    id<UIViewControllerTransitionCoordinator> transition = page.transitionCoordinator ?: page.navigationController.transitionCoordinator;
    void (^finish)(void) = ^{ self.opening = NO; [self scheduleRefresh]; };
    if (transition && [transition animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        finish();
    }]) return;
    dispatch_async(dispatch_get_main_queue(), finish);
}
- (void)closeSettings:(UIBarButtonItem *)sender {
    (void)sender;
    UIViewController *page = CSFriendProgressVisibleController(self.window, NO);
    if ([self.settingsPages objectForKey:page]) [page.navigationController dismissViewControllerAnimated:YES completion:nil];
}
- (void)progressChanged:(NSNotification *)notification { (void)notification; [self scheduleRefresh]; }
- (void)deactivated:(NSNotification *)notification {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self deactivated:notification]; }); return; }
    if ([notification.object isKindOfClass:UIScene.class] && notification.object != self.window.windowScene) return;
    self.suppressed = YES;
    self.finishUntil = 0;
    self.keyboardFrame = CGRectNull;
    [self hide];
}
- (void)activated:(NSNotification *)notification {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self activated:notification]; }); return; }
    if ([notification.object isKindOfClass:UIScene.class] && notification.object != self.window.windowScene) return;
    self.suppressed = NO;
    [CSFriendRelationshipCoordinator.shared invalidateProgressSnapshot];
    [self scheduleRefresh];
}
- (void)accountChanged:(NSNotification *)notification {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self accountChanged:notification]; }); return; }
    (void)notification;
    self.progress = nil;
    self.finishUntil = 0;
    [self hide];
    [self scheduleRefresh];
}
- (void)keyboardChanged:(NSNotification *)notification {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self keyboardChanged:notification]; }); return; }
    self.keyboardFrame = [notification.name isEqual:UIKeyboardWillHideNotification] ? CGRectNull :
        [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    [self.container setNeedsLayout];
}
@end

void CSFriendRelationshipProgressWindowDidChange(UIWindow *window) {
    if (!NSThread.isMainThread) return;
    CSFriendRelationshipProgressOverlay *overlay = CSFriendProgressOverlay;
    if (overlay.window == window && (overlay.progress.running || overlay.container.superview || overlay.opening))
        [overlay scheduleRefresh];
}
