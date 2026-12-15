#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSNotificationName const CSWeatherAccessChanged;

@interface CSWeatherAccess : NSObject
/// Permissions are requested only from an explicit tap in settings or date details.
+ (void)requestLocationFrom:(UIViewController *)owner;
+ (void)requestEventsFrom:(UIViewController *)owner;
+ (BOOL)canReadEvents;
/// Background only. Returns value snapshots, never EventKit objects. Notes are for the selected date only.
+ (NSArray<NSDictionary *> *)eventsFrom:(NSDate *)start days:(NSUInteger)days details:(BOOL)details;
+ (BOOL)showCalendarEvents;
+ (void)loadCalendarFrom:(NSDate *)date days:(NSUInteger)days completion:(void (^)(NSDictionary *entries))completion;
+ (BOOL)hasToken;
+ (nullable NSString *)token;
+ (BOOL)saveToken:(NSString *)token;
@end
NS_ASSUME_NONNULL_END
