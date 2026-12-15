#import <UIKit/UIKit.h>

@class CSTimeMachineSession;

/// Called on the main queue from the selected memory row.
FOUNDATION_EXPORT void CSTimeMachineOpenOriginal(UIViewController *source, CSTimeMachineSession *session, NSDictionary *item);

/// Fresh validated local text, or a media label. Does not download or retain the message.
FOUNDATION_EXPORT NSString *CSTimeMachineReadOriginalText(CSTimeMachineSession *session, NSDictionary *item);
