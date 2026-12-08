#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif
// Give inherited header callbacks a local method slot before the hook shim runs.
FOUNDATION_EXPORT void CSListCornerPrepareSessionHeaderHooks(void);
#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
