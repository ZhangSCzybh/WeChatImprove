#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSURL * _Nullable CSVideoParseBilibiliMetadataURL(NSURL *resolvedURL);
FOUNDATION_EXPORT NSURL * _Nullable CSVideoParseBilibiliPlaybackURL(NSData *metadata, NSURL *resolvedURL);
FOUNDATION_EXPORT NSArray<NSDictionary *> * _Nullable CSVideoParseBilibiliItems(NSData *page, NSURL *resolvedURL);

NS_ASSUME_NONNULL_END
