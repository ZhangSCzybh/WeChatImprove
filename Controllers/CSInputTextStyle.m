#import "CSInputTextStyle.h"
#import "CSInputTextDimensions.h"
#import "CSPreferenceRefresh.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>

NSString * const CSInputTextBackgroundColorKey = @"com.wechat.enhance.inputText.backgroundColor";
NSString * const CSInputTextVoicePlaceholderKey = CSInputTextVoicePlaceholderPreference;

@protocol CSInputPlaceholder <NSObject>
@property(nonatomic, copy) NSString *placeHolder;
@property(nonatomic, copy) NSAttributedString *attributePlaceholder;
- (id)textView;
- (void)setPlaceHolderColor:(UIColor *)color;
- (void)setPlaceHolderMultiLine:(BOOL)multiline;
@end
@protocol CSInnerPlaceholder <NSObject>
- (UIColor *)placeHolderColor;
- (BOOL)placeholderMultiLine;
@end

@protocol CSInputToolChrome <NSObject>
- (UIView *)toolView;
- (UIView *)recordButton;
@end

@interface CSInputStyleSnapshot : NSObject
@property(nonatomic) BOOL enabled;
@property(nonatomic, strong) UIColor *textColor, *backgroundColor;
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSAttributedString *attributed, *attributedVoice;
@end
@implementation CSInputStyleSnapshot @end

@interface CSInputStyleState : NSObject
@property(nonatomic) BOOL applying, placeholderOwned;
@property(nonatomic) NSUInteger nativeDepth;
@property(nonatomic, copy) NSString *nativeText;
@property(nonatomic, copy) NSAttributedString *nativeAttributed;
@property(nonatomic, strong) UIColor *nativeColor, *renderedColor;
@property(nonatomic, weak) id nativeInner;
@property(nonatomic) BOOL hasNativeColor, hasNativeMultiline, nativeMultiline, multilineApplied;
@property(nonatomic) UIUserInterfaceStyle renderedTrait;
@end
@implementation CSInputStyleState @end

@interface CSInputToolStyleState : NSObject
@property(nonatomic) BOOL applying, updatingRecordTitle;
@property(nonatomic, weak) UIView *backdrop;
@property(nonatomic, weak) UIButton *titledRecordButton;
@property(nonatomic, weak) UIView *hiddenNativeBlur;
@property(nonatomic, copy) NSString *nativeRecordTitle, *renderedRecordTitle;
@property(nonatomic, copy) NSAttributedString *nativeRecordAttributedTitle, *renderedRecordAttributedTitle, *voiceTitle;
@property(nonatomic, strong) UIColor *nativeBackdrop, *renderedBackdrop;
@property(nonatomic, strong) UIView *safeAreaFill;
@end
@implementation CSInputToolStyleState @end

static char CSInputStyleStateKey, CSInputToolStyleStateKey, CSInputChatVisibleKey, CSInputRecordTitleStateKey;
static NSUserDefaults *CSInputDefaults;
static NSDictionary *CSInputRaw;
static CSInputStyleSnapshot *CSInputStyle;
static NSHashTable<UIView *> *CSInputViews;
static NSHashTable *CSInputTools;
static atomic_bool CSInputRefreshPending;

static BOOL CSEqual(id a, id b) { return a == b || [a isEqual:b]; }
static BOOL CSInputBool(id value) { return [value respondsToSelector:@selector(boolValue)] && [value boolValue]; }
static double CSInputNumber(id value, double fallback) {
    double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
    return isfinite(number) ? number : fallback;
}
static UIColor *CSInputDecodeColor(id data, UIColor *fallback) {
    if (![data isKindOfClass:NSData.class]) return fallback;
    @try {
        UIColor *color = [NSKeyedUnarchiver unarchivedObjectOfClass:UIColor.class fromData:data error:NULL];
        return color ?: fallback;
    } @catch (__unused NSException *exception) { return fallback; }
}
static BOOL CSInputLoadPreferences(void) {
    NSMutableDictionary *raw = [NSMutableDictionary dictionary];
    for (NSString *suffix in @[@"enabled", @"content", @"color", @"alpha", @"fontSize", @"bold",
                              @"backgroundColor", @"voicePlaceholder"]) {
        id value = [CSInputDefaults objectForKey:[@"com.wechat.enhance.inputText." stringByAppendingString:suffix]];
        if (value) raw[suffix] = value;
    }
    if (CSEqual(raw, CSInputRaw)) return NO;
    CSInputRaw = [raw copy];
    CSInputStyleSnapshot *p = [CSInputStyleSnapshot new];
    p.enabled = CSInputBool(raw[@"enabled"]);
    p.backgroundColor = CSInputDecodeColor(raw[@"backgroundColor"], nil);
    NSString *voicePlaceholder = CSInputTextVoicePlaceholder(raw[@"voicePlaceholder"]);
    if (p.enabled || voicePlaceholder) {
        CGFloat alpha = MIN(1, MAX(0, CSInputNumber(raw[@"alpha"], .5)));
        p.textColor = [CSInputDecodeColor(raw[@"color"], [UIColor colorWithWhite:.5 alpha:1]) colorWithAlphaComponent:alpha];
        CGFloat size = CSInputNumber(raw[@"fontSize"], 15);
        if (size <= 0) size = 15;
        UIFont *font = CSInputBool(raw[@"bold"]) ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
        NSDictionary *style = @{NSFontAttributeName:font, NSForegroundColorAttributeName:p.textColor};
        if (p.enabled) {
            p.text = [raw[@"content"] isKindOfClass:NSString.class] && [raw[@"content"] length] ? raw[@"content"] : @"我爱你呀";
            NSMutableParagraphStyle *paragraph = [NSMutableParagraphStyle new];
            paragraph.alignment = NSTextAlignmentLeft;
            NSMutableDictionary *attributes = [style mutableCopy];
            attributes[NSParagraphStyleAttributeName] = paragraph;
            p.attributed = [[NSAttributedString alloc] initWithString:p.text attributes:attributes];
        }
        if (voicePlaceholder) {
            p.attributedVoice = [[NSAttributedString alloc] initWithString:voicePlaceholder attributes:style];
        }
    }
    CSInputStyle = p;
    return YES;
}
static UIViewController *CSInputChatOwner(UIView *view) {
    Class chat = NSClassFromString(@"BaseMsgContentViewController");
    if (!chat) return nil;
    for (UIResponder *responder = view.nextResponder; responder; responder = responder.nextResponder) {
        if ([responder isKindOfClass:chat]) return (UIViewController *)responder;
        // A separate presented/embedded controller owns its own input fields.
        if ([responder isKindOfClass:UIViewController.class]) return nil;
    }
    return nil;
}

static UIView *CSInputViewProperty(id object, SEL selector) {
    if (![object respondsToSelector:selector]) return nil;
    id value = ((id (*)(id, SEL))objc_msgSend)(object, selector);
    return [value isKindOfClass:UIView.class] ? value : nil;
}

static BOOL CSInputControlVisible(UIView *view) {
    if (!view.window || CGRectIsEmpty(view.bounds)) return NO;
    for (UIView *parent = view; parent; parent = parent.superview)
        if (parent.hidden || parent.alpha <= .01) return NO;
    return YES;
}

static void CSInputUpdateBackdrop(CSInputToolStyleState *state, id tool, UIView *toolbar, UIView *chatRoot, UIColor *color) {
    if (!color) toolbar = nil;
    UIView *previous = state.backdrop;
    if (previous != toolbar) {
        if (previous && CSEqual(previous.backgroundColor, state.renderedBackdrop))
            previous.backgroundColor = state.nativeBackdrop;
        state.backdrop = toolbar;
        state.nativeBackdrop = toolbar.backgroundColor;
        state.renderedBackdrop = nil;
    }
    if (toolbar) {
        if (!CSEqual(toolbar.backgroundColor, state.renderedBackdrop)) state.nativeBackdrop = toolbar.backgroundColor;
        if (!CSEqual(toolbar.backgroundColor, color)) toolbar.backgroundColor = color;
        state.renderedBackdrop = color;
    }

    // Some host versions end the toolbar at the safe area and draw the bottom inset separately.
    UIView *parent = toolbar.superview;
    if (!parent || !chatRoot || !CSInputControlVisible(toolbar)) {
        [state.safeAreaFill removeFromSuperview];
        return;
    }
    CGRect toolbarInChat = [toolbar convertRect:toolbar.bounds toView:chatRoot];
    CGFloat gap = CGRectGetMaxY(chatRoot.bounds) - CGRectGetMaxY(toolbarInChat);
    if (gap <= .5 || gap > chatRoot.safeAreaInsets.bottom + .5) {
        [state.safeAreaFill removeFromSuperview];
        return;
    }
    if (!state.safeAreaFill) {
        state.safeAreaFill = [UIView new];
        state.safeAreaFill.userInteractionEnabled = NO;
        state.safeAreaFill.accessibilityElementsHidden = YES;
    }
    UIView *fill = state.safeAreaFill;
    CGRect frame = CGRectMake(CGRectGetMinX(toolbarInChat), CGRectGetMaxY(toolbarInChat), CGRectGetWidth(toolbarInChat), gap);
    frame = [chatRoot convertRect:frame toView:parent];
    if (!CGRectEqualToRect(fill.frame, frame)) fill.frame = frame;
    if (!CSEqual(fill.backgroundColor, color)) fill.backgroundColor = color;
    if (fill.superview != parent) [parent addSubview:fill];
    // WeChat can bring the keyboard backdrop to the front on a later layout pass.
    Ivar keyboardBackdropIvar = class_getInstanceVariable(object_getClass(tool), "m_keyboardBackgroundView");
    id keyboardBackdrop = keyboardBackdropIvar ? object_getIvar(tool, keyboardBackdropIvar) : nil;
    if ([keyboardBackdrop isKindOfClass:UIView.class] && [keyboardBackdrop superview] == parent &&
        CGRectIntersectsRect([keyboardBackdrop frame], frame)) {
        NSArray<UIView *> *siblings = parent.subviews;
        if ([siblings indexOfObjectIdenticalTo:keyboardBackdrop] > [siblings indexOfObjectIdenticalTo:fill])
            [parent bringSubviewToFront:fill];
    }
}

static UIView *CSInputNativeToolbarBlur(UIView *toolbar) {
    static const NSInteger nativeBlurTag = 102289;
    for (UIView *view in toolbar.subviews) {
        if (view.tag != nativeBlurTag || ![view isKindOfClass:UIVisualEffectView.class]) continue;
        UIVisualEffectView *effectView = (UIVisualEffectView *)view;
        if ([effectView.effect isKindOfClass:UIBlurEffect.class]) return effectView;
    }
    return nil;
}

NSString *CSInputTextStyleRecordTitle(UIButton *button, NSString *title, UIControlState controlState) {
    if (controlState != UIControlStateNormal || !NSThread.isMainThread) return title;
    CSInputToolStyleState *state = objc_getAssociatedObject(button, &CSInputRecordTitleStateKey);
    if (!state || state.updatingRecordTitle) return title;
    state.nativeRecordTitle = title;
    return button.enabled && !button.highlighted ? state.voiceTitle.string ?: title : title;
}

NSAttributedString *CSInputTextStyleRecordAttributedTitle(UIButton *button, NSAttributedString *title, UIControlState controlState) {
    if (controlState != UIControlStateNormal || !NSThread.isMainThread) return title;
    CSInputToolStyleState *state = objc_getAssociatedObject(button, &CSInputRecordTitleStateKey);
    if (!state || state.updatingRecordTitle) return title;
    state.nativeRecordAttributedTitle = title;
    return button.enabled && !button.highlighted ? state.voiceTitle ?: title : title;
}

static void CSInputApplyRecordTitles(CSInputToolStyleState *state, UIButton *button) {
    NSString *plain = [button titleForState:UIControlStateNormal];
    NSAttributedString *attributed = [button attributedTitleForState:UIControlStateNormal];
    if (!CSEqual(plain, state.renderedRecordTitle)) state.nativeRecordTitle = plain;
    if (!CSEqual(attributed, state.renderedRecordAttributedTitle)) state.nativeRecordAttributedTitle = attributed;

    // UIKit may fall back to the normal attributed title during a press or recording.
    NSAttributedString *voice = button.enabled && !button.highlighted ? state.voiceTitle : nil;
    state.renderedRecordTitle = voice ? voice.string : state.nativeRecordTitle;
    state.renderedRecordAttributedTitle = voice ?: state.nativeRecordAttributedTitle;
    state.updatingRecordTitle = YES;
    if (!CSEqual(plain, state.renderedRecordTitle))
        [button setTitle:state.renderedRecordTitle forState:UIControlStateNormal];
    if (!CSEqual([button attributedTitleForState:UIControlStateNormal], state.renderedRecordAttributedTitle))
        [button setAttributedTitle:state.renderedRecordAttributedTitle forState:UIControlStateNormal];
    state.updatingRecordTitle = NO;
}

void CSInputTextStyleRecordStateChanged(UIButton *button) {
    if (!NSThread.isMainThread) return;
    CSInputToolStyleState *state = objc_getAssociatedObject(button, &CSInputRecordTitleStateKey);
    if (state && !state.updatingRecordTitle) CSInputApplyRecordTitles(state, button);
}

static void CSInputUpdateRecordTitle(CSInputToolStyleState *state, UIView *record, NSAttributedString *title) {
    UIButton *previous = state.titledRecordButton;
    // WeChat fades the same button out after setting its model alpha to zero.
    BOOL retainsStyle = record == previous || CSInputControlVisible(record);
    UIButton *button = title && retainsStyle && [record isKindOfClass:UIButton.class] ? (UIButton *)record : nil;
    if (button != previous) {
        if (previous && objc_getAssociatedObject(previous, &CSInputRecordTitleStateKey) == state) {
            objc_setAssociatedObject(previous, &CSInputRecordTitleStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            state.voiceTitle = nil;
            CSInputApplyRecordTitles(state, previous);
        }
        state.titledRecordButton = button;
        state.nativeRecordTitle = [button titleForState:UIControlStateNormal];
        state.nativeRecordAttributedTitle = [button attributedTitleForState:UIControlStateNormal];
        state.renderedRecordTitle = state.nativeRecordTitle;
        state.renderedRecordAttributedTitle = state.nativeRecordAttributedTitle;
        if (button) objc_setAssociatedObject(button, &CSInputRecordTitleStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!button) return;
    state.voiceTitle = title;
    CSInputApplyRecordTitles(state, button);
}

static void CSInputUpdateToolbarBlur(CSInputToolStyleState *state, UIView *blur) {
    UIView *previous = state.hiddenNativeBlur;
    if (previous != blur) {
        previous.hidden = NO;
        state.hiddenNativeBlur = nil;
    }
    if (blur && !blur.hidden) {
        state.hiddenNativeBlur = blur;
        blur.hidden = YES;
    }
}

void CSInputTextStyleApplyTool(id tool) {
    if (!tool || !NSThread.isMainThread) return;
    CSInputToolStyleState *state = objc_getAssociatedObject(tool, &CSInputToolStyleStateKey);
    if (state.applying) return;
    UIView *grow = CSInputViewProperty(tool, @selector(textView));
    UIView *record = CSInputViewProperty(tool, @selector(recordButton));
    UIView *toolbar = CSInputViewProperty(tool, @selector(toolView));
    UIViewController *owner = CSInputChatOwner(toolbar) ?: CSInputChatOwner(grow) ?: CSInputChatOwner(record);
    if (!owner && !state) return;
    if (!state) {
        state = [CSInputToolStyleState new];
        objc_setAssociatedObject(tool, &CSInputToolStyleStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!CSInputTools) CSInputTools = [NSHashTable weakObjectsHashTable];
        [CSInputTools addObject:tool];
    }
    BOOL active = owner && [objc_getAssociatedObject(owner, &CSInputChatVisibleKey) boolValue];
    state.applying = YES;
    @try {
        CSInputTextStyleApply(grow);
        CSInputUpdateRecordTitle(state, record, active ? CSInputStyle.attributedVoice : nil);
        if (!toolbar && [tool isKindOfClass:UIView.class]) toolbar = tool;
        if (!toolbar) toolbar = grow.superview ?: record.superview;
        UIView *chatRoot = owner.viewIfLoaded;
        if (toolbar == chatRoot) toolbar = nil;
        UIColor *backgroundColor = active ? CSInputStyle.backgroundColor : nil;
        CSInputUpdateBackdrop(state, tool, toolbar, chatRoot, backgroundColor);
        UIView *toolbarBlur = backgroundColor ? CSInputNativeToolbarBlur(toolbar) : nil;
        CSInputUpdateToolbarBlur(state, toolbarBlur);
    } @finally {
        state.applying = NO;
    }
}

static void CSInputCaptureInner(UIView<CSInputPlaceholder> *view, CSInputStyleState *s) {
    id<CSInnerPlaceholder> inner = [view respondsToSelector:@selector(textView)] ? [view textView] : nil;
    s.nativeInner = inner;
    s.hasNativeColor = [inner respondsToSelector:@selector(placeHolderColor)];
    s.hasNativeMultiline = [inner respondsToSelector:@selector(placeholderMultiLine)];
    if (s.hasNativeColor) s.nativeColor = [inner placeHolderColor];
    if (s.hasNativeMultiline) s.nativeMultiline = [inner placeholderMultiLine];
    s.renderedColor = nil;
    s.multilineApplied = NO;
}
static void CSInputCapturePlaceholder(UIView<CSInputPlaceholder> *view, CSInputStyleState *s) {
    s.nativeText = view.placeHolder;
    s.nativeAttributed = view.attributePlaceholder;
    CSInputCaptureInner(view, s);
    s.placeholderOwned = YES;
}

void CSInputTextStyleApply(UIView *candidate) {
    if (!candidate || !NSThread.isMainThread) return;
    UIView<CSInputPlaceholder> *view = (id)candidate;
    CSInputStyleState *s = objc_getAssociatedObject(view, &CSInputStyleStateKey);
    if (s.applying || s.nativeDepth) return;
    CSInputStyleSnapshot *p = CSInputStyle;
    if (s && !p.enabled && !s.placeholderOwned) return;
    UIViewController *owner = CSInputChatOwner(view);
    if (!s && !owner) return;
    if (!s) {
        s = [CSInputStyleState new];
        objc_setAssociatedObject(view, &CSInputStyleStateKey, s, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!CSInputViews) CSInputViews = [NSHashTable weakObjectsHashTable];
        [CSInputViews addObject:view];
    }
    BOOL active = owner && [objc_getAssociatedObject(owner, &CSInputChatVisibleKey) boolValue];
    s.applying = YES;
    @try {
        // WeChat can rebuild the inner text view when switching input modes.
        if (s.placeholderOwned && [view respondsToSelector:@selector(textView)] && [view textView] != s.nativeInner)
            CSInputCaptureInner(view, s);
        if (active && p.enabled) {
            if (!s.placeholderOwned) CSInputCapturePlaceholder(view, s);
            UIUserInterfaceStyle trait = view.traitCollection.userInterfaceStyle;
            if (!CSEqual(s.renderedColor, p.textColor) || s.renderedTrait != trait) {
                // Only override auxiliary native properties when they can be restored.
                if (s.hasNativeColor) [view setPlaceHolderColor:p.textColor];
                s.renderedColor = p.textColor;
                s.renderedTrait = trait;
            }
            if (!s.multilineApplied) {
                if (s.hasNativeMultiline) [view setPlaceHolderMultiLine:YES];
                s.multilineApplied = YES;
            }
            if (!CSEqual(view.placeHolder, p.text)) view.placeHolder = p.text;
            if (!CSEqual(view.attributePlaceholder, p.attributed)) view.attributePlaceholder = p.attributed;
        } else if (s.placeholderOwned) {
            if (s.hasNativeColor) [view setPlaceHolderColor:s.nativeColor];
            if (s.hasNativeMultiline) [view setPlaceHolderMultiLine:s.nativeMultiline];
            view.placeHolder = s.nativeText;
            view.attributePlaceholder = s.nativeAttributed;
            s.placeholderOwned = NO;
            s.renderedColor = nil;
            s.nativeAttributed = nil;
            s.nativeText = nil;
            s.nativeColor = nil;
        }
    } @finally { s.applying = NO; }
}

void CSInputTextStyleNativeBegin(UIView *view, CSInputTextNativeField field, id value) {
    if (!NSThread.isMainThread) return;
    CSInputStyleState *s = objc_getAssociatedObject(view, &CSInputStyleStateKey);
    if (!s || s.applying) return;
    s.nativeDepth++;
    if (!s.placeholderOwned) return;
    switch (field) {
        case CSInputTextNativePlain: s.nativeText = value; break;
        case CSInputTextNativeAttributed: s.nativeAttributed = value; break;
        case CSInputTextNativeColor: s.nativeColor = value; s.hasNativeColor = YES; s.renderedColor = nil; break;
        case CSInputTextNativeMultiline: s.nativeMultiline = [value boolValue]; s.hasNativeMultiline = YES; s.multilineApplied = NO; break;
    }
}
void CSInputTextStyleNativeEnd(UIView *view) {
    if (!NSThread.isMainThread) return;
    CSInputStyleState *s = objc_getAssociatedObject(view, &CSInputStyleStateKey);
    if (!s || s.applying || !s.nativeDepth) return;
    if (--s.nativeDepth == 0) CSInputTextStyleApply(view);
}
static void CSInputRefreshViews(void) {
    for (UIView *view in CSInputViews.allObjects) CSInputTextStyleApply(view);
    for (id tool in CSInputTools.allObjects) CSInputTextStyleApplyTool(tool);
}
void CSInputTextStyleChatVisibility(UIViewController *controller, BOOL visible) {
    if (!controller || !NSThread.isMainThread) return;
    objc_setAssociatedObject(controller, &CSInputChatVisibleKey, @(visible), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    CSInputRefreshViews();
}
void CSInputTextStylePreferencesChanged(void) {
    CSRequestMainRefresh(&CSInputRefreshPending, ^{
        if (CSInputLoadPreferences()) CSInputRefreshViews();
    });
}
static void CSInputDarwinChanged(CFNotificationCenterRef center, void *observer, CFStringRef name,
                                 const void *object, CFDictionaryRef info) {
    CSInputTextStylePreferencesChanged();
}
void CSInputTextStyleInstall(NSUserDefaults *defaults) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CSInputDefaults = defaults;
        CSInputLoadPreferences();
        for (NSString *name in @[NSUserDefaultsDidChangeNotification, @"com.wechat.tweak.local_settings_changed",
                                UIApplicationDidBecomeActiveNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) {
                CSInputTextStylePreferencesChanged();
            }];
        }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, CSInputDarwinChanged,
            CFSTR("com.wechat.enhance.settings_changed"), NULL, CFNotificationSuspensionBehaviorCoalesce);
    });
}
