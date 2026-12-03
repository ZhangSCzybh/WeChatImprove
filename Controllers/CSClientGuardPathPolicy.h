#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Lexical normalization only: never follows links or queries the filesystem.
FOUNDATION_EXPORT NSString * _Nullable CSClientGuardNormalizedPath(id _Nullable path);
FOUNDATION_EXPORT NSString * _Nullable CSClientGuardFileURLPath(id _Nullable url);
FOUNDATION_EXPORT BOOL CSClientGuardIsRestrictedPath(id _Nullable path);
FOUNDATION_EXPORT BOOL CSClientGuardIsRestrictedChild(id _Nullable directory, id _Nullable item, BOOL URLItems);
FOUNDATION_EXPORT BOOL CSClientGuardIsRestrictedScheme(id _Nullable url);
/// Evidence-derived seeds. A directory matches its root and component descendants.
FOUNDATION_EXPORT NSArray<NSDictionary *> *CSClientGuardRestrictedPathRules(void);
FOUNDATION_EXPORT NSArray<NSString *> *CSClientGuardRestrictedSchemes(void);
NS_ASSUME_NONNULL_END
