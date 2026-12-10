#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface CSFriendRelationshipProgressView : UIControl
- (void)updateWithTitle:(NSString *)title completed:(NSUInteger)completed total:(NSUInteger)total;
- (CGSize)preferredSize;
@end

NS_ASSUME_NONNULL_END
