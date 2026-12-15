#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const CSWeatherAgendaCacheChanged;

/// Main-thread, in-memory agenda shared by groups with the same source.
/// A nil snapshot means the first read has not finished.
@interface CSWeatherAgendaCache : NSObject
+ (nullable instancetype)agendaForAccount:(nullable NSString *)account source:(NSInteger)source;
- (nullable NSArray<NSDictionary *> *)itemsWithLimit:(NSUInteger)limit;
@property(nonatomic, readonly, nullable) NSString *empty;
@end

NS_ASSUME_NONNULL_END
