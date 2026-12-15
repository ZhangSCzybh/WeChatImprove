#import <Foundation/Foundation.h>

/// A shared weather request and its last result, never a view or an agenda.
/// Main queue only. A suspended or offscreen card never starts a refresh.
FOUNDATION_EXPORT NSNotificationName const CSWeatherConditionsChanged;
@interface CSWeatherConditions : NSObject
@property(nonatomic,copy,readonly) NSString *place, *status;
@property(nonatomic,copy,readonly) NSDictionary *forecast;
@property(nonatomic,strong,readonly) NSDate *updated;
+ (instancetype)conditionsForAccount:(NSString *)account city:(NSString *)city air:(BOOL)air;
+ (instancetype)conditionsForAccount:(NSString *)account city:(NSString *)city air:(BOOL)air
                             reusing:(CSWeatherConditions *)attached;
+ (void)invalidate;
- (void)refreshIfNeeded;
@end
