#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSURL * _Nullable CSVideoParseWeiboStatusURL(NSURL *source);
FOUNDATION_EXPORT NSString * _Nullable CSVideoParseWeiboVideoID(NSURL *source);
FOUNDATION_EXPORT NSArray<NSDictionary *> * _Nullable CSVideoParseWeiboItems(NSData *page, NSURL *resolvedURL);

NS_ASSUME_NONNULL_END
