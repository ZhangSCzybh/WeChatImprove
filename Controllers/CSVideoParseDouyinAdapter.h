#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Extracts media published in the official page for the resolved work ID.
FOUNDATION_EXPORT NSArray<NSDictionary *> * _Nullable CSVideoParseDouyinItems(NSData *page, NSURL *resolvedURL, NSString *quality);

NS_ASSUME_NONNULL_END
