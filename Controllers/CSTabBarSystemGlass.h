#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Native UIKit tab bar used by the liquid-glass style. UIKit owns the platter,
/// selection lens, touch tracking, refraction and transition animations.
@interface CSTabBarSystemGlass : UIView
@property(nonatomic, readonly) UITabBar *tabBar;
@property(nonatomic, readonly) NSUInteger selectedIndex;
/// Persistent native glass platter fitted to this wrapper's requested visible
/// size. A stable item row can provide an initial estimate until the backdrop
/// is measurable. Fitting applies a transform to the entire native bar.
@property(nonatomic, readonly) CGRect itemContentRect;
/// Native UITabBar.items order, independent of physical RTL position. An empty
/// array means the current native hierarchy cannot be measured safely.
@property(nonatomic, readonly, copy) NSArray<NSValue *> *itemFrames;
/// Called after a changed native item layout has been captured. No callback is
/// emitted for lens-only movement or an unchanged repeated layout.
@property(nonatomic, copy, nullable) void (^contentLayoutHandler)(void);
@property(nonatomic, copy, nullable) void (^selectionHandler)(NSUInteger index);
+ (BOOL)isAvailable;
/// Returns a floating provider only for the bridge's own UITabBar subclass.
/// The scoped Logos hook forwards every unrelated tab bar to its original IMP.
+ (nullable Class)visualProviderClassForTabBar:(UITabBar *)tabBar;
/// Items are copied and retained by the native bar; the caller's models are not
/// modified. Indices include any disabled spacer supplied by the caller.
- (void)updateWithItems:(NSArray<UITabBarItem *> *)items
         selectedIndex:(NSUInteger)selectedIndex
            hideTitles:(BOOL)hideTitles
             tintColor:(nullable UIColor *)tintColor;
/// Cancels active UIKit tracking without rewriting its animation layers.
- (void)invalidateInteraction;
/// Captures UIKit's actual presentation, including its current liquid lens.
- (nullable UIView *)snapshotAfterScreenUpdates:(BOOL)afterUpdates;
@end

NS_ASSUME_NONNULL_END
