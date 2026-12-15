#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Pass a local yyyy-MM-dd day to show its memos, or nil to manage all days.
FOUNDATION_EXPORT void CSCalendarPresentMemos(UIViewController *presenter, NSString * _Nullable dateKey);
/// Opens an editable draft. Nothing is persisted until the user taps Save.
FOUNDATION_EXPORT void CSCalendarPresentMessageMemo(UIViewController *presenter, NSDictionary *draft, NSArray<NSDictionary *> *suggestions);

NS_ASSUME_NONNULL_END
