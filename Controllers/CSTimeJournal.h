#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSNotificationName const CSTimeJournalDidChangeNotification;
/// Main-thread generation. Advances only after a verified change to local records.
FOUNDATION_EXPORT NSUInteger CSTimeJournalRevision(void);
/// Modes: saved, after, wish, capsule. nil conversation shows the active account's visible items.
FOUNDATION_EXPORT UIViewController *CSTimeJournalPage(NSString * _Nullable conversation, NSString *mode);
FOUNDATION_EXPORT NSDictionary *CSTimeJournalCounts(NSString * _Nullable conversation);
FOUNDATION_EXPORT NSDictionary *CSTimeJournalYear(NSString *conversation,NSInteger year);
/// Visible saved references by original send time [start, end). Resolve only
/// the selected item against the local message store.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSTimeJournalSavedSources(NSString *chat,NSDate *start,NSDate * _Nullable end);
/// Use after authenticating a time machine page. Item has a date, sender ID and stable message identifiers.
FOUNDATION_EXPORT void CSTimeJournalAddMemory(UIViewController *host, NSDictionary *configuration, NSDictionary *item);
@interface CSTimeJournalMenu : NSObject
+ (nullable instancetype)targetForCell:(id)cell;
- (void)cs_addToTimeJournal:(nullable id)sender;
@end
NS_ASSUME_NONNULL_END
