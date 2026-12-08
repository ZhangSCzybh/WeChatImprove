#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif
// Called on main after the native receive callback. YES reserves the message for statistics.
FOUNDATION_EXPORT BOOL CSMessageStatisticsHandleIncomingMessage(id _Nullable session, id _Nullable wrap, NSUInteger epoch);
#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
