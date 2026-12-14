#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
#ifdef __cplusplus
extern "C" {
#endif
FOUNDATION_EXPORT BOOL CSVideoParseConfirmOutgoing(UIViewController *chat, NSString *text, dispatch_block_t sendOriginal);
FOUNDATION_EXPORT BOOL CSVideoParseCanOfferForMessage(id wrap);
FOUNDATION_EXPORT void CSVideoParseOpenMessage(UIViewController * _Nullable chat, id wrap);
#ifdef __cplusplus
}
#endif
NS_ASSUME_NONNULL_END
