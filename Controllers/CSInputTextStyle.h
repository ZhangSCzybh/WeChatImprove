#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, CSInputTextNativeField) {
    CSInputTextNativePlain, CSInputTextNativeAttributed,
    CSInputTextNativeColor, CSInputTextNativeMultiline
};

FOUNDATION_EXPORT void CSInputTextStyleInstall(NSUserDefaults *defaults);
FOUNDATION_EXPORT NSString * const CSInputTextLiquidGlassEnabledKey;
FOUNDATION_EXPORT NSString * const CSInputTextBackgroundColorKey;
FOUNDATION_EXPORT NSString * const CSInputTextWidthPercentKey;
FOUNDATION_EXPORT NSString * const CSInputTextBaseHeightKey;
FOUNDATION_EXPORT NSString * const CSInputTextModeIconSizeKey;
FOUNDATION_EXPORT NSString * const CSInputTextMicrophoneIconSizeKey;
FOUNDATION_EXPORT NSString * const CSInputTextEmojiIconSizeKey;
FOUNDATION_EXPORT NSString * const CSInputTextAttachmentIconSizeKey;
FOUNDATION_EXPORT NSString * const CSInputTextVoicePlaceholderKey;
FOUNDATION_EXPORT void CSInputTextStylePreferencesChanged(void);
FOUNDATION_EXPORT void CSInputTextStyleApply(UIView *view);
FOUNDATION_EXPORT void CSInputTextStyleApplyTool(id tool);
FOUNDATION_EXPORT void CSInputTextStyleDictationPositionChanged(UIView *grow);
FOUNDATION_EXPORT BOOL CSInputTextStyleHasVoicePanelHeight(id tool);
FOUNDATION_EXPORT void CSInputTextStyleApplyVoicePanelHeight(id tool);
FOUNDATION_EXPORT UIImage *CSInputTextStyleRecordBackgroundImage(UIButton *button, UIImage *image, UIControlState controlState);
FOUNDATION_EXPORT UIImage *CSInputTextStyleAttachmentImage(UIButton *button, UIImage *image, UIControlState controlState);
FOUNDATION_EXPORT NSString *CSInputTextStyleRecordTitle(UIButton *button, NSString *title, UIControlState controlState);
FOUNDATION_EXPORT NSAttributedString *CSInputTextStyleRecordAttributedTitle(UIButton *button, NSAttributedString *title, UIControlState controlState);
FOUNDATION_EXPORT void CSInputTextStyleRecordStateChanged(UIButton *button);
FOUNDATION_EXPORT void CSInputTextStyleChatVisibility(UIViewController *controller, BOOL visible);
FOUNDATION_EXPORT void CSInputTextStyleNativeBegin(UIView *view, CSInputTextNativeField field, id value);
FOUNDATION_EXPORT void CSInputTextStyleNativeEnd(UIView *view);
