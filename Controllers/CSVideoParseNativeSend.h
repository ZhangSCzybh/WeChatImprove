#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#ifdef __cplusplus
extern "C" {
#endif

NSString * _Nullable CSVideoParseConversation(UIViewController * _Nullable chat);
BOOL CSVideoParseNativeSend(UIViewController *chat, NSURL *fileURL, BOOL video, NSUInteger expectedEpoch,
    BOOL * _Nullable attempted, NSError * _Nullable * _Nullable error);

#ifdef __cplusplus
}
#endif

NS_ASSUME_NONNULL_END
