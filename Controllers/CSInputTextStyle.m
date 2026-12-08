#import "CSInputTextStyle.h"
#import "CSInputTextDimensions.h"
#import "CSPreferenceRefresh.h"
#import "CSTabBarMaterialView.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <math.h>
#import <string.h>

NSString * const CSInputTextLiquidGlassEnabledKey = @"com.wechat.enhance.inputText.liquidGlass.enabled";
NSString * const CSInputTextBackgroundColorKey = @"com.wechat.enhance.inputText.backgroundColor";
NSString * const CSInputTextWidthPercentKey = CSInputTextWidthPercentPreference;
NSString * const CSInputTextBaseHeightKey = CSInputTextBaseHeightPreference;
NSString * const CSInputTextModeIconSizeKey = CSInputTextModeIconSizePreference;
NSString * const CSInputTextMicrophoneIconSizeKey = CSInputTextMicrophoneIconSizePreference;
NSString * const CSInputTextEmojiIconSizeKey = CSInputTextEmojiIconSizePreference;
NSString * const CSInputTextAttachmentIconSizeKey = CSInputTextAttachmentIconSizePreference;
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
@protocol CSInputDictationViews <NSObject>
- (UIView *)dictationIcon;
- (UIView *)getDictationIcon;
- (UIView *)iconButton;
- (UIView *)iconBackroundView;
- (UIView *)textMaskView;
- (UIImageView *)staticIcon;
- (UIImageView *)preparingIcon;
- (UIImageView *)activeIcon;
@end
@protocol CSInputToolChrome <NSObject>
- (UIView *)toolView;
- (UIView *)toolPanelView;
- (UIView *)recordButton;
- (UIView *)inputModeChangeButton;
- (UIView *)expressionButton;
- (UIView *)attachmentButton;
- (UIView *)fakeTextBackgroundView;
- (double)getDefaultTextViewHeight;
- (unsigned long long)positionMode;
- (void)updateToolViewHeight:(BOOL)animated;
@end
@protocol CSInputGrowSizing <NSObject>
@property(nonatomic) double textViewMinHeight;
- (void)resetTextViewOriginHeight:(double)height;
- (CGSize)adjustSize;
@end

@interface CSInputStyleSnapshot : NSObject
@property(nonatomic) BOOL enabled, rounded, bordered, glass;
@property(nonatomic) CGFloat radius, borderWidth;
@property(nonatomic) double widthPercent, baseHeight;
@property(nonatomic) CGFloat modeIconSize, microphoneIconSize, emojiIconSize, attachmentIconSize;
@property(nonatomic, strong) UIColor *textColor, *borderColor, *backgroundColor;
@property(nonatomic, copy) NSString *text, *voicePlaceholder;
@property(nonatomic, copy) NSAttributedString *attributed, *attributedVoice;
@end
@implementation CSInputStyleSnapshot @end

@interface CSInputStyleState : NSObject
@property(nonatomic) BOOL applying, placeholderOwned, cornerOwned, borderOwned;
@property(nonatomic) NSUInteger nativeDepth;
@property(nonatomic, copy) NSString *nativeText;
@property(nonatomic, copy) NSAttributedString *nativeAttributed;
@property(nonatomic, strong) UIColor *nativeColor, *renderedColor;
@property(nonatomic, weak) id nativeInner;
@property(nonatomic) BOOL hasNativeColor, hasNativeMultiline, nativeMultiline, multilineApplied;
@property(nonatomic) UIUserInterfaceStyle renderedTrait;
@property(nonatomic) CGFloat nativeRadius, renderedRadius, nativeWidth, renderedWidth;
@property(nonatomic) BOOL nativeClips, renderedClips;
@property(nonatomic, strong) UIColor *nativeBorder, *renderedBorder;
@property(nonatomic, strong) UIColor *borderSource;
@property(nonatomic, strong) UITraitCollection *borderTraits;
@end
@implementation CSInputStyleState @end

typedef NS_ENUM(NSUInteger, CSInputGlassPart) {
    CSInputGlassCenter, CSInputGlassMode, CSInputGlassEmoji, CSInputGlassAttachment
};

@interface CSInputFrameState : NSObject
@property(nonatomic) CGRect nativeFrame, renderedFrame;
@end
@implementation CSInputFrameState @end

@interface CSInputGlyphState : NSObject
@property(nonatomic) CGAffineTransform nativeTransform, renderedTransform;
@end
@implementation CSInputGlyphState @end

@interface CSInputAttachmentArtwork : NSObject
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, UIImage *> *nativeImages, *glassImages;
@property(nonatomic) BOOL updating, dark;
@end
@implementation CSInputAttachmentArtwork @end

@interface CSInputToolStyleState : NSObject
@property(nonatomic) BOOL applying, clearingRecordImage, sizedForVoice;
@property(nonatomic) BOOL updatingRecordTitle;
@property(nonatomic, weak) UIView *backdrop;
@property(nonatomic, weak) UIButton *glassRecordButton;
@property(nonatomic, weak) UIButton *titledRecordButton;
@property(nonatomic, weak) UIButton *glassAttachmentButton;
@property(nonatomic, strong) UIImage *nativeRecordImage;
@property(nonatomic, copy) NSString *nativeRecordTitle, *renderedRecordTitle;
@property(nonatomic, copy) NSAttributedString *nativeRecordAttributedTitle, *renderedRecordAttributedTitle, *voiceTitle;
@property(nonatomic, strong) UIColor *nativeBackdrop, *renderedBackdrop;
@property(nonatomic, strong) UIView *safeAreaFill;
@property(nonatomic, strong) NSMutableDictionary<NSNumber *, CSTabBarMaterialView *> *glass;
@property(nonatomic, strong) NSMapTable<UIView *, id> *clearedBackgrounds;
@property(nonatomic, strong) NSHashTable<UIView *> *hiddenBackgrounds;
@property(nonatomic, weak) UIView<CSInputGrowSizing> *sizedGrow;
@property(nonatomic) double nativeOrigin, nativeMinimum, renderedMinimum, appliedWidthPercent, appliedBaseHeight;
@property(nonatomic, strong) NSMapTable<UIView *, CSInputFrameState *> *sizedFrames;
@property(nonatomic, strong) NSMapTable<UIView *, CSInputGlyphState *> *glyphs;
@end
@implementation CSInputToolStyleState @end

static char CSInputStyleStateKey, CSInputToolStyleStateKey, CSInputChatVisibleKey, CSInputRecordImageStateKey;
static char CSInputRecordTitleStateKey;
static char CSInputAttachmentArtworkKey;
static NSUserDefaults *CSInputDefaults;
static NSDictionary *CSInputRaw;
static CSInputStyleSnapshot *CSInputStyle;
static NSHashTable<UIView *> *CSInputViews;
static NSHashTable *CSInputTools;
static atomic_bool CSInputRefreshPending;

static BOOL CSEqual(id a, id b) { return a == b || [a isEqual:b]; }
static BOOL CSColorsEqual(CGColorRef a, CGColorRef b) { return a == b || (a && b && CGColorEqualToColor(a, b)); }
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
                              @"roundedCorners", @"cornerRadius", @"border.enabled", @"border.width", @"border.color",
                              @"liquidGlass.enabled", @"backgroundColor", @"dimensions.widthPercent", @"dimensions.baseHeight",
                              @"icons.modeSize", @"icons.microphoneSize", @"icons.emojiSize", @"icons.attachmentSize", @"voicePlaceholder"]) {
        id value = [CSInputDefaults objectForKey:[@"com.wechat.enhance.inputText." stringByAppendingString:suffix]];
        if (value) raw[suffix] = value;
    }
    if (CSEqual(raw, CSInputRaw)) return NO;
    CSInputRaw = [raw copy];
    CSInputStyleSnapshot *p = [CSInputStyleSnapshot new];
    p.enabled = CSInputBool(raw[@"enabled"]);
    p.rounded = CSInputBool(raw[@"roundedCorners"]);
    p.bordered = CSInputBool(raw[@"border.enabled"]);
    p.glass = CSInputBool(raw[@"liquidGlass.enabled"]);
    p.backgroundColor = CSInputDecodeColor(raw[@"backgroundColor"], nil);
    p.widthPercent = CSInputTextWidthPercent(raw[@"dimensions.widthPercent"]);
    p.baseHeight = CSInputTextBaseHeight(raw[@"dimensions.baseHeight"]);
    p.modeIconSize = CSInputTextIconSize(raw[@"icons.modeSize"]);
    p.microphoneIconSize = CSInputTextIconSize(raw[@"icons.microphoneSize"]);
    p.emojiIconSize = CSInputTextIconSize(raw[@"icons.emojiSize"]);
    p.attachmentIconSize = CSInputTextIconSize(raw[@"icons.attachmentSize"]);
    p.voicePlaceholder = CSInputTextVoicePlaceholder(raw[@"voicePlaceholder"]);
    p.radius = CSInputNumber(raw[@"cornerRadius"], 18);
    if (p.radius <= 0) p.radius = 18;
    p.borderWidth = CSInputNumber(raw[@"border.width"], 1);
    if (p.borderWidth <= 0) p.borderWidth = 1;
    if (p.bordered) p.borderColor = CSInputDecodeColor(raw[@"border.color"], UIColor.systemGrayColor);
    if (p.enabled || p.voicePlaceholder) {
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
        if (p.voicePlaceholder) {
            p.attributedVoice = [[NSAttributedString alloc] initWithString:p.voicePlaceholder attributes:style];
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

static UIView *CSInputDictation(UIView *grow) {
    return CSInputViewProperty(grow, @selector(dictationIcon)) ?: CSInputViewProperty(grow, @selector(getDictationIcon));
}

static UIImageView *CSInputButtonGlyph(UIView *button) {
    return [button isKindOfClass:UIButton.class] ? [(UIButton *)button imageView] : nil;
}

static CGSize CSInputGlyphDrawingSize(UIImageView *glyph) {
    CGSize bounds = glyph.bounds.size;
    CGSize image = glyph.image.size;
    if (image.width <= 0 || image.height <= 0 || bounds.width <= 0 || bounds.height <= 0) return bounds;
    // WeChat centers the microphone image in an image view that fills the hit target.
    if (glyph.contentMode == UIViewContentModeCenter) return image;
    if (glyph.contentMode == UIViewContentModeScaleAspectFit) {
        CGFloat scale = MIN(bounds.width / image.width, bounds.height / image.height);
        return CGSizeMake(image.width * scale, image.height * scale);
    }
    return bounds;
}

static CGRect CSInputGlyphRect(UIImageView *glyph, CGAffineTransform transform, UIView *coordinateSpace) {
    if (!glyph.superview) return CGRectZero;
    CGSize drawn = CSInputGlyphDrawingSize(glyph);
    CGRect bounds = CGRectMake(-drawn.width / 2, -drawn.height / 2, drawn.width, drawn.height);
    CGRect frame = CGRectApplyAffineTransform(bounds, transform);
    frame = CGRectOffset(frame, glyph.center.x, glyph.center.y);
    return [glyph.superview convertRect:frame toView:coordinateSpace];
}

static CGAffineTransform CSInputSizedGlyphTransform(CSInputToolStyleState *state, UIImageView *glyph,
                                                    UIView *button, CGFloat size) {
    if (!glyph) return CGAffineTransformIdentity;
    CSInputGlyphState *saved = [state.glyphs objectForKey:glyph];
    CGAffineTransform native = glyph.transform;
    if (saved && CGAffineTransformEqualToTransform(native, saved.renderedTransform)) native = saved.nativeTransform;
    CGSize drawn = CSInputGlyphDrawingSize(glyph);
    CGFloat original = MAX(drawn.width, drawn.height);
    CGFloat limit = MIN(CGRectGetWidth(button.bounds), CGRectGetHeight(button.bounds));
    if (!size || original <= 0 || limit <= 0) return native;
    CGFloat scale = MIN(size, limit) / original;
    return CGAffineTransformScale(native, scale, scale);
}

static void CSInputSetGlyphTransform(CSInputToolStyleState *state, UIView *glyph,
                                     CGAffineTransform transform, NSMutableArray<UIView *> *kept) {
    if (!glyph) return;
    [kept addObject:glyph];
    CSInputGlyphState *saved = [state.glyphs objectForKey:glyph];
    if (!saved && CGAffineTransformEqualToTransform(glyph.transform, transform)) return;
    if (!saved) {
        saved = [CSInputGlyphState new];
        saved.nativeTransform = glyph.transform;
        [state.glyphs setObject:saved forKey:glyph];
    } else if (!CGAffineTransformEqualToTransform(glyph.transform, saved.renderedTransform)) {
        saved.nativeTransform = glyph.transform;
    }
    saved.renderedTransform = transform;
    if (!CGAffineTransformEqualToTransform(glyph.transform, transform)) glyph.transform = transform;
}

static void CSInputUpdateIconGlyphs(CSInputToolStyleState *state, id tool, UIView *dictation, BOOL enabled) {
    CSInputStyleSnapshot *p = CSInputStyle;
    BOOL compact = enabled && p.glass;
    BOOL customize = enabled && (compact || p.modeIconSize || p.microphoneIconSize || p.emojiIconSize || p.attachmentIconSize);
    if (!customize && !state.glyphs.count) return;
    NSMutableArray<UIView *> *kept = [NSMutableArray array];
    if (customize) {
        if (!state.glyphs) state.glyphs = [NSMapTable weakToStrongObjectsMapTable];
        UIView *mode = CSInputViewProperty(tool, @selector(inputModeChangeButton));
        UIView *emoji = CSInputViewProperty(tool, @selector(expressionButton));
        UIView *attachment = CSInputViewProperty(tool, @selector(attachmentButton));
        UIView *microphone = CSInputViewProperty(dictation, @selector(iconButton));
        UIImageView *microphoneGlyph = (UIImageView *)CSInputViewProperty(dictation, @selector(staticIcon));
        UIImageView *emojiGlyph = CSInputButtonGlyph(emoji);
        CGAffineTransform microphoneTransform = CSInputSizedGlyphTransform(state, microphoneGlyph, microphone, p.microphoneIconSize);
        CGAffineTransform emojiTransform = CSInputSizedGlyphTransform(state, emojiGlyph, emoji, p.emojiIconSize);
        CGFloat microphoneShift = 0;
        if (compact && CSInputControlVisible(microphone) && CSInputControlVisible(emoji) && microphoneGlyph && emojiGlyph) {
            UIView *host = emoji.superview;
            CGRect left = CSInputGlyphRect(microphoneGlyph, microphoneTransform, host);
            CGRect right = CSInputGlyphRect(emojiGlyph, emojiTransform, host);
            CGRect microphoneSlot = [microphone convertRect:microphone.bounds toView:host];
            CGRect emojiSlot = [emoji convertRect:emoji.bounds toView:host];
            BOOL microphoneLeading = CGRectGetMidX(left) < CGRectGetMidX(right);
            CGFloat direction = microphoneLeading ? 1 : -1;
            CGFloat gap = microphoneLeading ? CGRectGetMinX(right) - CGRectGetMaxX(left) : CGRectGetMinX(left) - CGRectGetMaxX(right);
            CGFloat reduction = MAX(0, gap - 6);
            CGFloat microphoneSpace = microphoneLeading ? CGRectGetMaxX(microphoneSlot) - CGRectGetMaxX(left) : CGRectGetMinX(left) - CGRectGetMinX(microphoneSlot);
            CGFloat emojiSpace = microphoneLeading ? CGRectGetMinX(right) - CGRectGetMinX(emojiSlot) : CGRectGetMaxX(emojiSlot) - CGRectGetMaxX(right);
            CGFloat slotGap = microphoneLeading ? CGRectGetMinX(emojiSlot) - CGRectGetMaxX(microphoneSlot) : CGRectGetMinX(microphoneSlot) - CGRectGetMaxX(emojiSlot);
            if (slotGap <= 16 && fabs(CGRectGetMidY(left) - CGRectGetMidY(right)) < 10) {
                microphoneShift = direction * MIN(reduction, MAX(0, microphoneSpace - 1));
                microphoneTransform.tx += microphoneShift;
                emojiTransform.tx -= direction * MIN(reduction - fabs(microphoneShift), MAX(0, emojiSpace - 1));
            }
        }
        UIImageView *modeGlyph = CSInputButtonGlyph(mode);
        UIImageView *attachmentGlyph = CSInputButtonGlyph(attachment);
        CSInputSetGlyphTransform(state, modeGlyph, CSInputSizedGlyphTransform(state, modeGlyph, mode, p.modeIconSize), kept);
        CSInputSetGlyphTransform(state, attachmentGlyph, CSInputSizedGlyphTransform(state, attachmentGlyph, attachment, p.attachmentIconSize), kept);
        CSInputSetGlyphTransform(state, emojiGlyph, emojiTransform, kept);
        CSInputSetGlyphTransform(state, microphoneGlyph, microphoneTransform, kept);
        for (NSString *name in @[@"preparingIcon", @"activeIcon"]) {
            UIImageView *glyph = (UIImageView *)CSInputViewProperty(dictation, NSSelectorFromString(name));
            CGAffineTransform transform = CSInputSizedGlyphTransform(state, glyph, microphone, p.microphoneIconSize);
            transform.tx += microphoneShift;
            CSInputSetGlyphTransform(state, glyph, transform, kept);
        }
    }
    for (UIView *glyph in state.glyphs.keyEnumerator.allObjects) {
        if ([kept containsObject:glyph]) continue;
        CSInputGlyphState *saved = [state.glyphs objectForKey:glyph];
        if (CGAffineTransformEqualToTransform(glyph.transform, saved.renderedTransform)) glyph.transform = saved.nativeTransform;
        [state.glyphs removeObjectForKey:glyph];
    }
}

BOOL CSInputTextStyleHasVoicePanelHeight(id tool) {
    if (!NSThread.isMainThread || !CSInputStyle.baseHeight) return NO;
    UIView *record = CSInputViewProperty(tool, @selector(recordButton));
    if (!CSInputControlVisible(record)) return NO;
    UIViewController *owner = CSInputChatOwner(record);
    return owner && [objc_getAssociatedObject(owner, &CSInputChatVisibleKey) boolValue];
}

void CSInputTextStyleApplyVoicePanelHeight(id<CSInputToolChrome> tool) {
    if (!CSInputTextStyleHasVoicePanelHeight(tool) ||
        ![tool respondsToSelector:@selector(getDefaultTextViewHeight)]) return;
    UIView *panel = CSInputViewProperty(tool, @selector(toolPanelView));
    double nativeHeight = [tool getDefaultTextViewHeight];
    if (!panel || !isfinite(nativeHeight) || nativeHeight <= 0) return;
    CGFloat extraHeight = CSInputStyle.baseHeight - nativeHeight;
    CGRect panelFrame = panel.frame;
    if (!extraHeight || CGRectGetHeight(panelFrame) + extraHeight <= 0) return;
    panelFrame.size.height += extraHeight;
    panel.frame = panelFrame;
    // In the docked state the native toolbar includes the panel and the bottom inset.
    UIView *toolbar = CSInputViewProperty(tool, @selector(toolView));
    if (!toolbar || toolbar == panel || ![tool respondsToSelector:@selector(positionMode)]) return;
    unsigned long long position = [tool positionMode];
    if (position == 1 || position == 2) return;
    CGRect toolbarFrame = toolbar.frame;
    toolbarFrame.size.height += extraHeight;
    toolbar.frame = toolbarFrame;
}

static double CSInputGrowOriginHeight(UIView<CSInputGrowSizing> *view) {
    if (![view respondsToSelector:@selector(resetTextViewOriginHeight:)]) return NAN;
    Ivar ivar = class_getInstanceVariable(object_getClass(view), "_textViewOriginHeight");
    if (!ivar || strcmp(ivar_getTypeEncoding(ivar), @encode(double)) != 0) return NAN;
    double height;
    const char *bytes = (__bridge const void *)view;
    memcpy(&height, bytes + ivar_getOffset(ivar), sizeof(height));
    return height;
}

static BOOL CSInputUpdateMinimum(CSInputToolStyleState *state, UIView *grow, double baseHeight) {
    UIView<CSInputGrowSizing> *sized = nil;
    if (baseHeight && [grow respondsToSelector:@selector(textViewMinHeight)] &&
        [grow respondsToSelector:@selector(setTextViewMinHeight:)]) sized = (id)grow;
    UIView<CSInputGrowSizing> *previous = state.sizedGrow;
    BOOL changed = NO;
    if (previous != sized) {
        if (previous) {
            double minimum = previous.textViewMinHeight;
            if (minimum == state.renderedMinimum) minimum = state.nativeMinimum;
            double origin = CSInputGrowOriginHeight(previous);
            if (origin == state.renderedMinimum && isfinite(state.nativeOrigin) && origin != state.nativeOrigin) {
                [previous resetTextViewOriginHeight:state.nativeOrigin];
                changed = YES;
            }
            if (previous.textViewMinHeight != minimum) {
                previous.textViewMinHeight = minimum;
                changed = YES;
            }
        }
        state.sizedGrow = sized;
        state.nativeOrigin = CSInputGrowOriginHeight(sized);
        state.nativeMinimum = sized.textViewMinHeight;
        state.renderedMinimum = sized.textViewMinHeight;
    }
    if (!sized) return changed;
    double height = sized.textViewMinHeight;
    if (height != state.renderedMinimum) state.nativeMinimum = height;
    // WeChat measures empty and multiline input against both the origin and the minimum.
    double origin = CSInputGrowOriginHeight(sized);
    if (isfinite(origin) && origin != state.renderedMinimum) state.nativeOrigin = origin;
    if (isfinite(origin) && origin != baseHeight) {
        [sized resetTextViewOriginHeight:baseHeight];
        changed = YES;
    }
    if (sized.textViewMinHeight != baseHeight) {
        sized.textViewMinHeight = baseHeight;
        changed = YES;
    }
    state.renderedMinimum = baseHeight;
    return changed;
}

static CGRect CSInputNativeFrame(UIView *view, CSInputFrameState *state) {
    CGRect frame = view.frame;
    if (!state) return frame;
    CGRect native = state.nativeFrame;
    CGRect rendered = state.renderedFrame;
    if (frame.origin.x != rendered.origin.x) native.origin.x = frame.origin.x;
    if (frame.origin.y != rendered.origin.y) native.origin.y = frame.origin.y;
    if (frame.size.width != rendered.size.width) native.size.width = frame.size.width;
    if (frame.size.height != rendered.size.height) native.size.height = frame.size.height;
    return native;
}

static void CSInputApplySize(CSInputToolStyleState *state, UIView *view, double widthPercent, double baseHeight,
                             BOOL fixedHeight) {
    if (!view.superview) return;
    CSInputFrameState *saved = [state.sizedFrames objectForKey:view];
    CGRect native = CSInputNativeFrame(view, saved);
    if (CGRectIsEmpty(native)) return;
    CGRect frame = native;
    if (widthPercent) {
        frame.size.width = CGRectGetWidth(native) * widthPercent / 100;
        frame.origin.x = CGRectGetMidX(native) - frame.size.width / 2;
    }
    if (baseHeight) {
        if (fixedHeight) frame.size.height = baseHeight;
        else frame.size.height = MAX(CGRectGetHeight(native), baseHeight);
        if (fixedHeight) frame.origin.y = MAX(CGRectGetMinY(view.superview.bounds), CGRectGetMidY(native) - frame.size.height / 2);
    }
    if (!saved) {
        saved = [CSInputFrameState new];
        [state.sizedFrames setObject:saved forKey:view];
    }
    saved.nativeFrame = native;
    saved.renderedFrame = frame;
    if (!CGRectEqualToRect(view.frame, frame)) view.frame = frame;
}

static void CSInputUpdateDimensions(CSInputToolStyleState *state, id<CSInputToolChrome> tool,
                                    UIView *grow, UIView *record, BOOL active) {
    double widthPercent = active ? CSInputStyle.widthPercent : 0;
    double baseHeight = active ? CSInputStyle.baseHeight : 0;
    UIView *fake = CSInputViewProperty(tool, @selector(fakeTextBackgroundView));
    if (fake == grow || fake.superview != grow.superview || [grow isDescendantOfView:fake]) fake = nil;
    BOOL hasDimensions = widthPercent || baseHeight;
    for (UIView *view in state.sizedFrames.keyEnumerator.allObjects) {
        if (hasDimensions && (view == grow || view == record || view == fake)) continue;
        CGRect native = CSInputNativeFrame(view, [state.sizedFrames objectForKey:view]);
        if (!CGRectEqualToRect(view.frame, native)) view.frame = native;
        [state.sizedFrames removeObjectForKey:view];
    }
    BOOL voice = baseHeight && CSInputControlVisible(record);
    BOOL refresh = CSInputUpdateMinimum(state, grow, baseHeight) || widthPercent != state.appliedWidthPercent ||
        baseHeight != state.appliedBaseHeight || voice != state.sizedForVoice;
    state.appliedWidthPercent = widthPercent;
    state.appliedBaseHeight = baseHeight;
    state.sizedForVoice = voice;
    if (hasDimensions) {
        if (!state.sizedFrames) state.sizedFrames = [NSMapTable weakToStrongObjectsMapTable];
        CSInputApplySize(state, grow, widthPercent, baseHeight, NO);
        CSInputApplySize(state, record, widthPercent, baseHeight, YES);
    }
    if (refresh && active) {
        if ([grow respondsToSelector:@selector(adjustSize)]) [(id<CSInputGrowSizing>)grow adjustSize];
        if ([tool respondsToSelector:@selector(updateToolViewHeight:)]) [tool updateToolViewHeight:NO];
    }
    if (hasDimensions) {
        CSInputApplySize(state, grow, widthPercent, baseHeight, NO);
        CSInputApplySize(state, record, widthPercent, baseHeight, YES);
        CSInputApplySize(state, fake, widthPercent, baseHeight, NO);
    }
}

static UIView *CSInputGrowBackground(UIView *grow) {
    if (!grow) return nil;
    Ivar ivar = class_getInstanceVariable(object_getClass(grow), "_backgroundView");
    id image = ivar ? object_getIvar(grow, ivar) : nil;
    return [image isKindOfClass:UIImageView.class] && [image isDescendantOfView:grow] ? image : nil;
}

static void CSInputUpdateNativeFills(CSInputToolStyleState *state, NSArray<UIView *> *clear, NSArray<UIView *> *hide) {
    if (clear.count && !state.clearedBackgrounds) state.clearedBackgrounds = [NSMapTable weakToStrongObjectsMapTable];
    if (hide.count && !state.hiddenBackgrounds) state.hiddenBackgrounds = [NSHashTable weakObjectsHashTable];
    UIColor *transparent = UIColor.clearColor;
    for (UIView *view in state.clearedBackgrounds.keyEnumerator.allObjects) {
        if ([clear containsObject:view]) continue;
        id color = [state.clearedBackgrounds objectForKey:view];
        if (CSEqual(view.backgroundColor, transparent)) view.backgroundColor = color == NSNull.null ? nil : color;
        [state.clearedBackgrounds removeObjectForKey:view];
    }
    for (UIView *view in clear) {
        if (!CSEqual(view.backgroundColor, transparent)) {
            [state.clearedBackgrounds setObject:view.backgroundColor ?: NSNull.null forKey:view];
            view.backgroundColor = transparent;
        }
    }
    for (UIView *view in state.hiddenBackgrounds.allObjects) {
        if ([hide containsObject:view]) continue;
        if (view.hidden) view.hidden = NO;
        [state.hiddenBackgrounds removeObject:view];
    }
    for (UIView *view in hide) {
        if (!view.hidden) {
            [state.hiddenBackgrounds addObject:view];
            view.hidden = YES;
        }
    }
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
        if (view.tag == nativeBlurTag && [view isKindOfClass:UIVisualEffectView.class]) return view;
    }
    return nil;
}

static void CSInputSetGlass(CSInputToolStyleState *state, CSInputGlassPart part, UIView *control,
                            UIView *joiningControl, CGRect frame, CGFloat radius) {
    CSTabBarMaterialView *glass = state.glass[@(part)];
    UIView *parent = control.superview;
    if (!parent || CGRectIsEmpty(frame)) {
        [glass removeFromSuperview];
        [state.glass removeObjectForKey:@(part)];
        return;
    }
    if (!glass) {
        glass = [CSTabBarMaterialView new];
        glass.accessibilityElementsHidden = YES;
        state.glass[@(part)] = glass;
    }
    if (!CGRectEqualToRect(glass.frame, frame)) glass.frame = frame;
    NSArray<UIView *> *siblings = parent.subviews;
    NSUInteger anchor = [siblings indexOfObjectIdenticalTo:control];
    if (joiningControl) anchor = MIN(anchor, [siblings indexOfObjectIdenticalTo:joiningControl]);
    NSUInteger index = [siblings indexOfObjectIdenticalTo:glass];
    UIView *centerGlass = state.glass[@(CSInputGlassCenter)];
    NSUInteger center = centerGlass ? [siblings indexOfObjectIdenticalTo:centerGlass] : NSNotFound;
    if (glass.superview != parent || index >= anchor || (part != CSInputGlassCenter && center < anchor && index < center)) {
        NSUInteger insertion = index < anchor ? anchor - 1 : anchor;
        [parent insertSubview:glass atIndex:insertion];
    }
    [glass applyMaterial:CSTabBarMaterialLiquidGlass cornerRadius:radius traitCollection:control.traitCollection];
}

static void CSInputSetButtonGlass(CSInputToolStyleState *state, CSInputGlassPart part, UIView *button,
                                  NSMutableArray<UIView *> *clear) {
    CGRect frame = CGRectZero;
    CGFloat diameter = 0;
    if (CSInputControlVisible(button)) {
        CGRect control = button.frame;
        diameter = MIN(CGRectGetWidth(control), CGRectGetHeight(control));
        frame = CGRectMake(CGRectGetMidX(control) - diameter / 2, CGRectGetMidY(control) - diameter / 2, diameter, diameter);
        [clear addObject:button];
    }
    CSInputSetGlass(state, part, button, nil, frame, diameter / 2);
}

UIImage *CSInputTextStyleAttachmentImage(UIButton *button, UIImage *image, UIControlState controlState) {
    if (!NSThread.isMainThread || (controlState != UIControlStateNormal && controlState != UIControlStateHighlighted)) return image;
    CSInputAttachmentArtwork *artwork = objc_getAssociatedObject(button, &CSInputAttachmentArtworkKey);
    if (!artwork || artwork.updating) return image;
    artwork.nativeImages[@(controlState)] = image;
    return image ? artwork.glassImages[@(controlState)] ?: image : nil;
}

static void CSInputUpdateAttachmentImages(CSInputToolStyleState *state, UIView *control) {
    UIButton *button = [control isKindOfClass:UIButton.class] && CSInputControlVisible(control) ? (UIButton *)control : nil;
    UIButton *previous = state.glassAttachmentButton;
    if (previous != button) {
        CSInputAttachmentArtwork *oldArtwork = previous ? objc_getAssociatedObject(previous, &CSInputAttachmentArtworkKey) : nil;
        if (oldArtwork) {
            objc_setAssociatedObject(previous, &CSInputAttachmentArtworkKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [oldArtwork.glassImages enumerateKeysAndObjectsUsingBlock:^(NSNumber *key, UIImage *rendered, BOOL *stop) {
                UIControlState controlState = key.unsignedIntegerValue;
                if ([previous imageForState:controlState] == rendered)
                    [previous setImage:oldArtwork.nativeImages[key] forState:controlState];
            }];
        }
        state.glassAttachmentButton = button;
    }
    if (!button) return;

    BOOL dark = button.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
    CSInputAttachmentArtwork *artwork = objc_getAssociatedObject(button, &CSInputAttachmentArtworkKey);
    BOOL updateImages = !artwork || artwork.dark != dark;
    if (!artwork) {
        artwork = [CSInputAttachmentArtwork new];
        artwork.nativeImages = [NSMutableDictionary dictionary];
        artwork.glassImages = [NSMutableDictionary dictionary];
        objc_setAssociatedObject(button, &CSInputAttachmentArtworkKey, artwork, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    artwork.dark = dark;
    for (NSNumber *key in @[@(UIControlStateNormal), @(UIControlStateHighlighted)]) {
        UIControlState controlState = key.unsignedIntegerValue;
        UIImage *current = [button imageForState:controlState];
        if (current != artwork.glassImages[key]) artwork.nativeImages[key] = current;
        if (updateImages) {
            CGFloat opacity = controlState == UIControlStateHighlighted ? .55 : .92;
            UIColor *tone = [UIColor colorWithWhite:dark ? 1 : 0 alpha:opacity];
            artwork.glassImages[key] = [[UIImage systemImageNamed:@"plus"] imageWithTintColor:tone renderingMode:UIImageRenderingModeAlwaysOriginal];
        }
        UIImage *glyph = artwork.nativeImages[key] ? artwork.glassImages[key] : nil;
        if (glyph && glyph != current) {
            artwork.updating = YES;
            [button setImage:glyph forState:controlState];
            artwork.updating = NO;
        }
    }
}

UIImage *CSInputTextStyleRecordBackgroundImage(UIButton *button, UIImage *image, UIControlState controlState) {
    if (controlState != UIControlStateNormal || !NSThread.isMainThread) return image;
    CSInputToolStyleState *state = objc_getAssociatedObject(button, &CSInputRecordImageStateKey);
    if (!state) return image;
    if (!state.clearingRecordImage) state.nativeRecordImage = image;
    return nil;
}

static void CSInputUpdateRecordBackground(CSInputToolStyleState *state, UIView *control) {
    UIButton *button = [control isKindOfClass:UIButton.class] ? (UIButton *)control : nil;
    UIButton *previous = state.glassRecordButton;
    if (previous != button) {
        if (previous && objc_getAssociatedObject(previous, &CSInputRecordImageStateKey) == state) {
            objc_setAssociatedObject(previous, &CSInputRecordImageStateKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (state.nativeRecordImage && ![previous backgroundImageForState:UIControlStateNormal])
                [previous setBackgroundImage:state.nativeRecordImage forState:UIControlStateNormal];
        }
        state.glassRecordButton = button;
        state.nativeRecordImage = nil;
        if (button) objc_setAssociatedObject(button, &CSInputRecordImageStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Normal-state artwork can sit above the glass even with a clear UIView background.
    // State-specific art, including WeChat's pressed appearance, stays on the native button.
    UIImage *image = [button backgroundImageForState:UIControlStateNormal];
    if (image) {
        state.nativeRecordImage = image;
        state.clearingRecordImage = YES;
        [button setBackgroundImage:nil forState:UIControlStateNormal];
        state.clearingRecordImage = NO;
    }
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

static void CSInputUpdateGlass(CSInputToolStyleState *state, id tool, UIView *grow, UIView *record, UIView *dictation,
                               UIView *toolbarBlur, BOOL enabled) {
    if (!enabled) {
        CSInputUpdateRecordBackground(state, nil);
        for (CSTabBarMaterialView *glass in state.glass.allValues) [glass removeFromSuperview];
        [state.glass removeAllObjects];
        CSInputUpdateNativeFills(state, @[], toolbarBlur ? @[toolbarBlur] : @[]);
        return;
    }
    if (!state.glass) {
        state.glass = [NSMutableDictionary dictionary];
    }
    UIView *mode = CSInputViewProperty(tool, @selector(inputModeChangeButton));
    UIView *emoji = CSInputViewProperty(tool, @selector(expressionButton));
    UIView *attachment = CSInputViewProperty(tool, @selector(attachmentButton));
    UIView *microphone = CSInputViewProperty(dictation, @selector(iconButton));
    BOOL voice = CSInputControlVisible(record);
    UIView *center = voice ? record : CSInputControlVisible(grow) ? grow : nil;
    CGRect frame = center ? center.frame : CGRectZero;
    BOOL sharesCenter = NO;
    if (center && !voice && CSInputControlVisible(emoji) && emoji.superview == center.superview) {
        CGRect emojiFrame = emoji.frame;
        CGFloat overlap = MIN(CGRectGetMaxY(frame), CGRectGetMaxY(emojiFrame)) - MAX(CGRectGetMinY(frame), CGRectGetMinY(emojiFrame));
        CGFloat gap = MAX(CGRectGetMinX(emojiFrame) - CGRectGetMaxX(frame), CGRectGetMinX(frame) - CGRectGetMaxX(emojiFrame));
        sharesCenter = isfinite(overlap) && overlap >= MIN(CGRectGetHeight(frame), CGRectGetHeight(emojiFrame)) / 2 && gap <= 12;
        if (sharesCenter) frame = CGRectUnion(frame, emojiFrame);
    }
    CGFloat radius = CSInputStyle.rounded ? CSInputStyle.radius : MIN(22, CGRectGetHeight(frame) / 2);
    CSInputSetGlass(state, CSInputGlassCenter, center, sharesCenter ? emoji : nil, frame, radius);

    NSMutableArray<UIView *> *clear = [NSMutableArray array];
    NSMutableArray<UIView *> *hide = [NSMutableArray array];
    if (toolbarBlur) [hide addObject:toolbarBlur];
    // Keep the backing clear through the outgoing opacity animation as well.
    BOOL retainsRecordGlass = record && (voice || record == state.glassRecordButton);
    CSInputUpdateRecordBackground(state, retainsRecordGlass ? record : nil);
    if (center) [clear addObject:center];
    if (retainsRecordGlass && record != center) [clear addObject:record];
    if (center && !voice) {
        UIView *editor = CSInputViewProperty(grow, @selector(textView));
        if (editor && [editor isDescendantOfView:grow]) [clear addObject:editor];
        UIView *background = CSInputGrowBackground(grow);
        if (background) [hide addObject:background];
    }
    UIView *fake = CSInputViewProperty(tool, @selector(fakeTextBackgroundView));
    if (center && fake && fake != center && ![center isDescendantOfView:fake] &&
        [fake isDescendantOfView:center.superview]) {
        CGRect backing = [fake convertRect:fake.bounds toView:center.superview];
        if (CGRectIntersectsRect(backing, center.frame)) [hide addObject:fake];
    }
    if (CSInputControlVisible(microphone)) {
        UIView *mask = CSInputViewProperty(dictation, @selector(textMaskView));
        UIView *backing = CSInputViewProperty(dictation, @selector(iconBackroundView));
        if (mask && ![microphone isDescendantOfView:mask]) [hide addObject:mask];
        if (backing) [clear addObject:backing];
        [clear addObject:dictation];
        [clear addObject:microphone];
    }
    if (sharesCenter) [clear addObject:emoji];
    CSInputSetButtonGlass(state, CSInputGlassMode, mode, clear);
    CSInputSetButtonGlass(state, CSInputGlassEmoji, sharesCenter ? nil : emoji, clear);
    CSInputSetButtonGlass(state, CSInputGlassAttachment, attachment, clear);
    CSInputUpdateNativeFills(state, clear, hide);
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
        CSInputUpdateDimensions(state, tool, grow, record, active);
        CSInputTextStyleApply(grow);
        UIView *dictation = CSInputControlVisible(record) ? nil : CSInputDictation(grow);
        CSInputUpdateAttachmentImages(state, active && CSInputStyle.glass ? CSInputViewProperty(tool, @selector(attachmentButton)) : nil);
        CSInputUpdateIconGlyphs(state, tool, dictation, active);
        CSInputUpdateRecordTitle(state, record, active ? CSInputStyle.attributedVoice : nil);
        if (!toolbar && [tool isKindOfClass:UIView.class]) toolbar = tool;
        if (!toolbar) toolbar = grow.superview ?: record.superview;
        UIView *chatRoot = owner.viewIfLoaded;
        if (toolbar == chatRoot) toolbar = nil;
        UIColor *backgroundColor = active ? CSInputStyle.backgroundColor : nil;
        CSInputUpdateBackdrop(state, tool, toolbar, chatRoot, backgroundColor);
        UIView *toolbarBlur = backgroundColor ? CSInputNativeToolbarBlur(toolbar) : nil;
        CSInputUpdateGlass(state, tool, grow, record, dictation, toolbarBlur, active && CSInputStyle.glass);
    } @finally {
        state.applying = NO;
    }
}

void CSInputTextStyleDictationPositionChanged(UIView *grow) {
    if (!NSThread.isMainThread || (!CSInputStyle.glass && !CSInputStyle.microphoneIconSize)) return;
    UIViewController *owner = CSInputChatOwner(grow);
    if (![objc_getAssociatedObject(owner, &CSInputChatVisibleKey) boolValue] || ![owner respondsToSelector:@selector(toolView)]) return;
    id tool = [(id<CSInputToolChrome>)owner toolView];
    if (CSInputViewProperty(tool, @selector(textView)) == grow) CSInputTextStyleApplyTool(tool);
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
    if (s && !p.enabled && !p.rounded && !p.bordered && !p.glass &&
        !s.placeholderOwned && !s.cornerOwned && !s.borderOwned) return;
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

        // Native layout/theme changes can replace layer values. Preserve its latest values
        // instead of restoring an obsolete snapshot when this feature is disabled.
        if (s.cornerOwned) {
            if (view.layer.cornerRadius != s.renderedRadius) s.nativeRadius = view.layer.cornerRadius;
            if (view.clipsToBounds != s.renderedClips) s.nativeClips = view.clipsToBounds;
        }
        if (active && p.rounded) {
            if (!s.cornerOwned) { s.nativeRadius = view.layer.cornerRadius; s.nativeClips = view.clipsToBounds; }
            s.cornerOwned = YES;
            if (view.layer.cornerRadius != p.radius) view.layer.cornerRadius = p.radius;
            if (!view.clipsToBounds) view.clipsToBounds = YES;
            s.renderedRadius = p.radius; s.renderedClips = YES;
        } else if (s.cornerOwned) {
            view.layer.cornerRadius = s.nativeRadius; view.clipsToBounds = s.nativeClips;
            s.cornerOwned = NO;
        }
        if (s.borderOwned) {
            if (view.layer.borderWidth != s.renderedWidth) s.nativeWidth = view.layer.borderWidth;
            if (!CSColorsEqual(view.layer.borderColor, s.renderedBorder.CGColor))
                s.nativeBorder = view.layer.borderColor ? [UIColor colorWithCGColor:view.layer.borderColor] : nil;
        }
        if (active && (p.bordered || p.glass)) {
            if (!s.borderOwned) {
                s.nativeWidth = view.layer.borderWidth;
                s.nativeBorder = view.layer.borderColor ? [UIColor colorWithCGColor:view.layer.borderColor] : nil;
            }
            s.borderOwned = YES;
            if (!p.glass && (s.borderSource != p.borderColor || !s.borderTraits ||
                [view.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:s.borderTraits])) {
                s.renderedBorder = [p.borderColor resolvedColorWithTraitCollection:view.traitCollection];
                s.borderSource = p.borderColor;
                s.borderTraits = view.traitCollection;
            }
            UIColor *color = p.glass ? nil : s.renderedBorder;
            // Track the actual written values so subsequent native layout changes remain restorable.
            s.renderedBorder = color;
            if (p.glass) s.borderSource = nil;
            CGFloat width = p.glass ? 0 : p.borderWidth;
            if (view.layer.borderWidth != width) view.layer.borderWidth = width;
            if (!CSColorsEqual(view.layer.borderColor, color.CGColor)) view.layer.borderColor = color.CGColor;
            s.renderedWidth = width;
        } else if (s.borderOwned) {
            view.layer.borderWidth = s.nativeWidth; view.layer.borderColor = s.nativeBorder.CGColor;
            s.borderOwned = NO; s.nativeBorder = nil; s.renderedBorder = nil;
            s.borderSource = nil; s.borderTraits = nil;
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
        [NSNotificationCenter.defaultCenter addObserverForName:UIAccessibilityReduceTransparencyStatusDidChangeNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                if (CSInputStyle.glass) CSInputRefreshViews();
            }];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, CSInputDarwinChanged,
            CFSTR("com.wechat.enhance.settings_changed"), NULL, CFNotificationSuspensionBehaviorCoalesce);
    });
}
