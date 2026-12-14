#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSNotificationName const CSWeatherAccessChanged;

@interface CSWeatherAccess : NSObject
/// Only invoked from an explicit user action on the settings page.
+ (void)requestLocationFrom:(UIViewController *)owner;
+ (void)requestEventsFrom:(UIViewController *)owner;
+ (BOOL)canReadEvents;
+ (BOOL)hasToken;
+ (nullable NSString *)token;
+ (BOOL)saveToken:(NSString *)token;
@end
NS_ASSUME_NONNULL_END
