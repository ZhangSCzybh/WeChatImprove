#import <UIKit/UIKit.h>

FOUNDATION_EXPORT UIColor *CTColor(NSInteger lightHex, NSInteger darkHex);
FOUNDATION_EXPORT UIColor *CTInk(void);
FOUNDATION_EXPORT UIColor *CTMuted(void);
FOUNDATION_EXPORT UIColor *CTAccent(void);
FOUNDATION_EXPORT UIColor *CTPaper(void);
FOUNDATION_EXPORT UIColor *CTSurface(void);
FOUNDATION_EXPORT UIImage *CTArt(NSString *name);
FOUNDATION_EXPORT UILabel *CTLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color);
FOUNDATION_EXPORT UIFont *CTSerif(CGFloat size);
FOUNDATION_EXPORT UIStackView *CTStack(NSArray<UIView *> *views, CGFloat gap, BOOL horizontal);
FOUNDATION_EXPORT UIView *CTCard(UIView *content, UIColor *bg, CGFloat inset, CGFloat radius);
FOUNDATION_EXPORT UIButton *CTButton(NSString *title, NSString *symbol, BOOL primary, dispatch_block_t action);
FOUNDATION_EXPORT void CTTap(UIView *target, dispatch_block_t action);
FOUNDATION_EXPORT UIView *CTAvatar(NSString *name, CGFloat size);
FOUNDATION_EXPORT UIView *CTTabs(NSArray<NSString *> *titles, NSInteger selected, void(^action)(NSInteger));
FOUNDATION_EXPORT UIView *CTUserAvatar(NSString *userID, NSString *name, CGFloat size);
