#import <UIKit/UIKit.h>
#import "CSTabBarPreferences.h"

NS_ASSUME_NONNULL_BEGIN

/// Configures the dedicated function button and reports whether UIKit supplies its glass surface.
BOOL CSTabBarConfigureFunctionGlass(UIButton *button, BOOL enabled);

/// Shared, non-interactive material for the live bar, selection, and preview.
/// The caller owns its frame, visibility, and legacy solid background color.
@interface CSTabBarMaterialView : UIVisualEffectView
@property(nonatomic, readonly) BOOL usingNativeGlass;
/// Fits the crystal inside the original hit target and returns the icon's side length.
- (CGFloat)applyCenterCrystalInBounds:(CGRect)bounds
                               scale:(CGFloat)scale
                     traitCollection:(UITraitCollection *)traits;
/// Width of the added highlight; native glass keeps its system optical edge.
@property(nonatomic) CGFloat edgeHighlightWidth;
- (void)applyMaterial:(CSTabBarMaterial)material
         cornerRadius:(CGFloat)radius
      traitCollection:(UITraitCollection *)traits;
/// Selection glass keeps its rim and light tint visible at rest and in motion.
/// Standard material renders the existing solid indicator without a blur.
- (void)applySelectionMaterial:(CSTabBarMaterial)material
                cornerRadius:(CGFloat)radius
             traitCollection:(UITraitCollection *)traits
                       color:(nullable UIColor *)color;
@end

NS_ASSUME_NONNULL_END
