#import <UIKit/UIKit.h>
#import "CSMessageStatisticsPolicy.h"

@class UIView;

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif
// Called for explicit commands from the native chat composer.
FOUNDATION_EXPORT void CSMessageStatisticsRunCommand(NSString *conversation, CSMessageStatisticsPreset preset,
                                                    NSUInteger customDays, UIViewController *source);
FOUNDATION_EXPORT void CSMessageStatisticsRunAICommand(NSString *conversation, NSUInteger days, UIViewController *source);
// Long-press entry from the active chat composer's attachment button.
FOUNDATION_EXPORT BOOL CSMessageStatisticsCanPresentShortcuts(UIViewController *source);
FOUNDATION_EXPORT void CSMessageStatisticsPresentShortcuts(UIViewController *source, UIView *anchor);
// Main-thread entry for an admitted incoming message, scoped to its native account and conversation.
FOUNDATION_EXPORT BOOL CSMessageStatisticsRunIncomingCommand(NSString *account, NSString *conversation, NSString *sender,
    NSUInteger epoch, CSMessageStatisticsPreset preset, NSUInteger days, BOOL analyze);
// The keyword rule authorizes this request and is rechecked through result submission.
FOUNDATION_EXPORT BOOL CSMessageStatisticsRunKeywordCommand(NSString *account, NSString *conversation, NSString *sender,
    NSUInteger epoch, CSMessageStatisticsPreset preset, NSUInteger days, BOOL analyze, BOOL (^isAuthorized)(void));
#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
