#import <Foundation/Foundation.h>
#include <math.h>

#define CSInputTextWidthPercentPreference @"com.wechat.enhance.inputText.dimensions.widthPercent"
#define CSInputTextBaseHeightPreference @"com.wechat.enhance.inputText.dimensions.baseHeight"
#define CSInputTextModeIconSizePreference @"com.wechat.enhance.inputText.icons.modeSize"
#define CSInputTextMicrophoneIconSizePreference @"com.wechat.enhance.inputText.icons.microphoneSize"
#define CSInputTextEmojiIconSizePreference @"com.wechat.enhance.inputText.icons.emojiSize"
#define CSInputTextAttachmentIconSizePreference @"com.wechat.enhance.inputText.icons.attachmentSize"
#define CSInputTextVoicePlaceholderPreference @"com.wechat.enhance.inputText.voicePlaceholder"

static inline NSArray<NSString *> *CSInputTextIconSizePreferences(void) {
    return @[CSInputTextModeIconSizePreference, CSInputTextMicrophoneIconSizePreference,
             CSInputTextEmojiIconSizePreference, CSInputTextAttachmentIconSizePreference];
}

static inline double CSInputTextWidthPercent(id value) {
    if (![value isKindOfClass:NSNumber.class]) return 0;
    double percentage = [value doubleValue];
    return isfinite(percentage) && percentage >= 50 && percentage <= 100 ? percentage : 0;
}

static inline double CSInputTextBaseHeight(id value) {
    if (![value isKindOfClass:NSNumber.class]) return 0;
    double height = [value doubleValue];
    return isfinite(height) && height >= 30 && height <= 64 ? height : 0;
}

static inline double CSInputTextIconSize(id value) {
    if (![value isKindOfClass:NSNumber.class]) return 0;
    double size = [value doubleValue];
    return isfinite(size) && size >= 16 && size <= 36 ? size : 0;
}

static inline NSString *CSInputTextVoicePlaceholder(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length ? text : nil;
}
