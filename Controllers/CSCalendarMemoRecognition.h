#import <Foundation/Foundation.h>

/// Return up to eight local civil dates, optionally with a 24-hour time.
/// Relative expressions refer to the message, never to the time of long-press.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSCalendarMemoSuggestions(NSString *text, NSDate *sent);
