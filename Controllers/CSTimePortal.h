#import <UIKit/UIKit.h>
#import "CSTimeBook.h"

FOUNDATION_EXPORT BOOL CSTimeMachineActive(void);
FOUNDATION_EXPORT BOOL CSTimeMachineMessageEnabled(void);
FOUNDATION_EXPORT void CSTimeAuthenticate(UIViewController *host, void (^allowed)(void));
FOUNDATION_EXPORT void CSTimeShowPortal(UIViewController *host, NSString *conversation);
FOUNDATION_EXPORT void CSTimeShowProfilePortal(UIViewController *host, NSString *conversation, NSUserDefaults *preferences);
FOUNDATION_EXPORT void CSTimeShowSettings(UIViewController *host);
FOUNDATION_EXPORT NSArray *CSTimeDetailToken(NSString *conversation);
FOUNDATION_EXPORT void CSTimeOpenFeature(UIViewController *host,NSDictionary *config,NSString *mode);
