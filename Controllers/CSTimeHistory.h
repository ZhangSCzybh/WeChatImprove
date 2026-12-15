#import <UIKit/UIKit.h>
@class CSTimeMachineSession;

// These entry points run on the main thread. The owner retains the session and
// cancels it when the binding changes. Results are ephemeral, never backed up.
FOUNDATION_EXPORT UIViewController *CSTimeHistoryPage(NSDictionary *config, NSString *mode);
FOUNDATION_EXPORT void CSTimeHistoryClearCache(void);
FOUNDATION_EXPORT void CSTimeHistoryTotal(CSTimeMachineSession *session, void (^completion)(NSNumber *total));
FOUNDATION_EXPORT void CSTimeHistoryHeat28(CSTimeMachineSession *session, void (^completion)(NSArray<NSNumber *> *counts));
