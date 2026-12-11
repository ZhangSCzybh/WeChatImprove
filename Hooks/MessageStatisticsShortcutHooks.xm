#import "CSBackupBootstrap.h"
#import "CSChatNativeBridge.h"
#import "CSMessageStatisticsCoordinator.h"
#import <objc/runtime.h>

@interface MMInputToolView : NSObject @end
@interface BaseMsgContentViewController : UIViewController @end

static char CSStatisticsShortcutPressKey;

static UIViewController *CSStatisticsShortcutSource(UIView *view) {
    if (![view isKindOfClass:UIButton.class] || !((UIButton *)view).enabled || !view.window) return nil;
    Class chatClass = NSClassFromString(@"BaseMsgContentViewController");
    for (UIResponder *responder = view.nextResponder; responder; responder = responder.nextResponder) {
        if (![responder isKindOfClass:UIViewController.class]) continue;
        if (![responder isKindOfClass:chatClass]) return nil;
        UIViewController *source = (UIViewController *)responder;
        if (source.viewIfLoaded.window != view.window) return nil;
        id tool = CSMessageNativeObject(source, @"toolView");
        return CSMessageNativeObject(tool, @"attachmentButton") == view ? source : nil;
    }
    return nil;
}

@interface CSStatisticsShortcutPressTarget : NSObject <UIGestureRecognizerDelegate>
- (void)openShortcuts:(UILongPressGestureRecognizer *)press;
@end

@implementation CSStatisticsShortcutPressTarget
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    UIViewController *source = CSStatisticsShortcutSource(gesture.view);
    return source && CSMessageStatisticsCanPresentShortcuts(source);
}
- (void)openShortcuts:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    UIViewController *source = CSStatisticsShortcutSource(press.view);
    if (source) CSMessageStatisticsPresentShortcuts(source, press.view);
}
@end

static void CSStatisticsAttachShortcutPress(id tool) {
    if (!NSThread.isMainThread) return;
    id button = CSMessageNativeObject(tool, @"attachmentButton");
    if (![button isKindOfClass:UIButton.class] || objc_getAssociatedObject(button, &CSStatisticsShortcutPressKey)) return;
    static CSStatisticsShortcutPressTarget *target;
    if (!target) target = [CSStatisticsShortcutPressTarget new];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(openShortcuts:)];
    press.minimumPressDuration = 1.0;
    press.cancelsTouchesInView = YES;
    press.delaysTouchesBegan = NO;
    press.delaysTouchesEnded = NO;
    press.delegate = target;
    [button addGestureRecognizer:press];
    objc_setAssociatedObject(button, &CSStatisticsShortcutPressKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%group CSMessageStatisticsShortcut
%hook MMInputToolView
- (void)initAttachmentButton {
    %orig;
    CSStatisticsAttachShortcutPress(self);
}
- (void)setAttachmentButton:(UIButton *)button {
    %orig;
    CSStatisticsAttachShortcutPress(self);
}
%end

%hook BaseMsgContentViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    // The composer may already exist when plugin storage finishes starting up.
    CSStatisticsAttachShortcutPress(CSMessageNativeObject(self, @"toolView"));
}
%end
%end

%ctor {
    CSBackupWhenReady(^{
        if (NSClassFromString(@"MMInputToolView") && NSClassFromString(@"BaseMsgContentViewController")) {
            %init(CSMessageStatisticsShortcut);
        }
    });
}
