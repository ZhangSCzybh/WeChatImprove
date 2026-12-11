#import <UIKit/UIKit.h>
#import "CSMessageStatisticsPolicy.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, CSMessageStatisticsShortcutResultAction) {
    CSMessageStatisticsShortcutResultActionCancel,
    CSMessageStatisticsShortcutResultActionCopy,
    CSMessageStatisticsShortcutResultActionSend,
};

typedef void (^CSMessageStatisticsShortcutRun)(CSMessageStatisticsPreset preset, NSUInteger days, BOOL analyze);
typedef void (^CSMessageStatisticsShortcutResultCompletion)(CSMessageStatisticsShortcutResultAction action);

#ifdef __cplusplus
extern "C" {
#endif

FOUNDATION_EXPORT void CSMessageStatisticsChooseShortcut(UIViewController *source, UIView *anchor,
    BOOL statisticsEnabled, BOOL aiEnabled, BOOL (^isCurrent)(void), CSMessageStatisticsShortcutRun run);

// Ready runs after presentation. The caller dismisses the returned controller on cancellation or completion.
FOUNDATION_EXPORT UIViewController * _Nullable CSMessageStatisticsShowShortcutProgress(UIViewController *source,
    dispatch_block_t ready, dispatch_block_t cancel);

// The caller may dismiss the returned presentation if its result becomes stale.
FOUNDATION_EXPORT UIViewController * _Nullable CSMessageStatisticsShowShortcutResult(UIViewController *source,
    NSString *result, BOOL analyze, CSMessageStatisticsShortcutResultCompletion complete);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
