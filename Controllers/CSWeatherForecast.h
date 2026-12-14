#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CSWeatherForecast : NSObject
/// Uses Caiyun when a token is configured, otherwise Open-Meteo.
/// Completion is called once on the main queue. Missing fields are omitted.
+ (void)fetchLatitude:(double)latitude longitude:(double)longitude
                token:(nullable NSString *)token includeAir:(BOOL)air
           completion:(void (^)(NSDictionary * _Nullable data))completion;
@end

NS_ASSUME_NONNULL_END
