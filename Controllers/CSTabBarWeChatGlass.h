#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

BOOL CSTabBarIsNativeGlassBar(id bar);
BOOL CSTabBarWeChatGlassIsHomeActive(void);
CGRect CSTabBarWeChatGlassFrame(id controller, CGRect nativeFrame);
void CSTabBarWeChatGlassUpdate(id bar);
void CSTabBarWeChatGlassDidUpdateGeometry(id bar);
CGFloat CSTabBarWeChatGlassItemWidth(id bar, CGFloat nativeWidth);
CGPoint CSTabBarWeChatGlassSelectionPosition(id bar, CGPoint nativePosition);
CGFloat CSTabBarWeChatGlassTrackingPosition(id bar, CGFloat nativePosition);
NSUInteger CSTabBarWeChatGlassIndexAtPoint(id bar, CGPoint point, NSUInteger nativeIndex);
BOOL CSTabBarWeChatGlassFunctionRect(id bar, CGRect *rect);
BOOL CSTabBarWeChatGlassContainsFunctionPoint(id bar, CGPoint point);
BOOL CSTabBarWeChatGlassContainsPoint(id bar, CGPoint point, BOOL *handled);
UIView *CSTabBarWeChatGlassHitTest(id bar, CGPoint point, UIEvent *event, BOOL *handled);
UIView *CSTabBarWeChatGlassSnapshot(id bar, UIView *nativeSnapshot);
void CSTabBarWeChatGlassPreferencesDidChange(void);

#ifdef __cplusplus
}
#endif
